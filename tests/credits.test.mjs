// What an account can spend once its plan runs out: which of a provider's numbers count as that, from CPA and from
// omp's own reports, and how the Codex balance omp leaves out is read, shared between sessions and kept private.
import assert from "node:assert/strict";
import * as nodeFs from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { createCPASource } from "../omp/extensions/usage-sources/cpa.js";
import { walletOf } from "../omp/extensions/usage-sources/credits.js";
import { CODEX, DAY, MINUTE, OPUS, T0, cacheDir, createClock, createOmp, createSession, flush, limit, readRawCache } from "./fixtures/harness.mjs";

// --- From CPA ---------------------------------------------------------------------

const json = (value) => new Response(JSON.stringify(value), { status: 200 });

// The wallet of one CPA credential whose provider answers `bodies[<part of the url>]`, or whose plugin answers `plugin`.
async function cpaWallet(credential, bodies, plugin) {
  const source = createCPASource({ id: "t", type: "cpa", baseUrl: "http://cpa.test", managementKeyEnv: "K" }, {
    env: { K: "key" },
    fetch: async (url, init) => {
      if (url.includes("/credentials")) return json({ files: [{ auth_index: "a", project_id: "p", ...credential }], has_more: false });
      if (url.includes("/plugins/")) return json(plugin);
      const call = JSON.parse(init.body);
      const found = Object.entries(bodies).find(([part]) => call.url.includes(part));
      return json(found ? { status_code: 200, body: JSON.stringify(found[1]) } : { status_code: 404, body: "" });
    },
  });
  const [report] = await source.poll();
  assert.equal(report.error, undefined);
  return walletOf(report);
}

const codex = (extra) => cpaWallet({ provider: "codex" }, { "/wham/usage": { rate_limit: { primary_window: { used_percent: 100, limit_window_seconds: 604800 } }, ...extra } });

test("a Codex balance counts while the account may spend it", async () => {
  const credits = { has_credits: true, unlimited: false, overage_limit_reached: false, balance: "48200.0000000000" };
  assert.deepEqual(await codex({ credits, spend_control: { reached: false, individual_limit: null } }), { left: 48200, general: true });
  assert.deepEqual(await codex({ credits: { ...credits, unlimited: true, balance: null } }), { unlimited: true, general: true });
  assert.equal(await codex({ credits: { ...credits, has_credits: false, balance: "0" } }), undefined);
  assert.equal(await codex({ credits: { ...credits, balance: "0" } }), undefined);
  assert.equal(await codex({ credits: { ...credits, overage_limit_reached: true } }), undefined);
  assert.equal(await codex({ credits, spend_control: { reached: true } }), undefined);
  assert.equal(await codex({}), undefined);
});

test("Claude's extra usage counts while it's on and has any left under its cap", async () => {
  const claude = (extra) => cpaWallet({ provider: "claude" }, { "/oauth/usage": { seven_day: { utilization: 100 }, extra_usage: extra } });
  const limitId = "anthropic:monthly:extra-usage";
  assert.deepEqual(await claude({ is_enabled: true, monthly_limit: 10000, used_credits: 1240 }), { left: 87.6, used: 12.4, cap: 100, currency: "USD", limit: limitId });
  assert.deepEqual(await claude({ is_enabled: true, monthly_limit: null, used_credits: 1240, currency: "eur" }), { used: 12.4, currency: "EUR", limit: limitId });
  assert.equal(await claude({ is_enabled: true, monthly_limit: 10000, used_credits: 10000 }), undefined);
  assert.equal(await claude({ is_enabled: false, monthly_limit: 10000, used_credits: 0 }), undefined);
});

test("Google's credits and xAI's pay-as-you-go count, its included allowance doesn't", async () => {
  const tier = { paidTier: { id: "g1-pro-tier", availableCredits: [{ creditType: "SPENT", creditAmount: "0" }, { creditType: "GOOGLE_ONE_AI", creditAmount: "250" }] } };
  const buckets = { buckets: [{ modelId: "gemini-2.5-pro", tokenType: "REQUESTS", remainingFraction: 0 }] };
  const groups = { groups: [{ displayName: "Gemini Models", buckets: [{ window: "5h", remainingFraction: 0 }] }] };
  assert.deepEqual(await cpaWallet({ provider: "gemini-cli" }, { retrieveUserQuota: buckets, loadCodeAssist: tier }), { left: 250 });
  assert.deepEqual(await cpaWallet({ provider: "antigravity" }, { retrieveUserQuotaSummary: groups, loadCodeAssist: tier }), { left: 250 });
  const billing = { config: { monthly_limit: 1000, used: 1250, on_demand_cap: 500 } };
  assert.deepEqual(await cpaWallet({ provider: "xai" }, { "/v1/billing": billing }), { left: 2.5, used: 2.5, cap: 5, currency: "USD", limit: "xai:monthly:on-demand" });
  assert.equal(await cpaWallet({ provider: "xai" }, { "/v1/billing": { config: { monthly_limit: 1000, used: 400 } } }), undefined);
});

test("a quota plugin's metric counts only when it's a balance in money or credits", async () => {
  const plugin = (...summary) => cpaWallet({ provider: "deepseek", quota_plugin_id: "p" }, {}, { summary });
  assert.deepEqual(await plugin({ key: "balance", label: "Balance", value: 12.5, format: "currency", currency: "usd" }), { left: 12.5, currency: "USD" });
  assert.deepEqual(await plugin({ key: "month", label: "Cost this month", value: 9, format: "currency", currency: "USD" }, { key: "c", label: "Credits left", value: 40, unit: "credits" }), { left: 40 });
  assert.equal(await plugin({ key: "credits_used", label: "Balance used", value: 9, unit: "credits" }), undefined);
  assert.equal(await plugin({ key: "tokens", label: "Tokens left", value: 900, unit: "tokens" }), undefined);
  assert.equal(await plugin({ key: "balance", label: "Balance", value: 0, format: "currency", currency: "USD" }), undefined);
});

test("a stale report has nothing to spend", () => {
  assert.equal(walletOf({ provider: "cpa:p:openai-codex", stale: true, wallet: { left: 5 }, limits: [] }), undefined);
});

// --- From omp's own logins --------------------------------------------------------

const token = (account) => `h.${Buffer.from(JSON.stringify({ "https://api.openai.com/auth": { chatgpt_account_id: account } })).toString("base64url")}.s`;
const usageOf = (...accounts) => ({
  reports: accounts.map(({ id, email, credits }) => ({
    provider: "openai-codex",
    metadata: { accountId: id, email },
    limits: [limit("openai-codex", "7d", 7 * DAY, 0, T0 + 3 * DAY)],
    ...(credits ? { credits } : {}),
  })),
});
// `credits` of a Codex report, as omp 19.8.16 writes it.
const SAID = {
  balance: "60068.7482950000", unit: "credits", hasCredits: true, unlimited: false,
  overageLimitReached: false, spendCapReached: false, includedUsageAllowed: true, funding: "included",
};

// omp with `accounts` signed in to Codex, whose balances are `balances[id]` (an Error: the request fails); Credits is
// on unless `off`. `asked`: the accounts Codex was asked about; `tokens`: the `omp token` calls.
async function codexWorld(t, accounts, { off = false } = {}) {
  const { dir, file } = await cacheDir(t);
  const flag = join(dir, "usage-remaining.credits");
  if (!off) nodeFs.writeFileSync(flag, "");
  const clock = createClock();
  const omp = createOmp(clock);
  const world = { clock, omp, file, flag, balances: {}, asked: [], headers: [], tokens: () => omp.calls.filter((call) => call.args[0] === "token") };
  omp.execFile = ((plain) => (bin, args, options, callback) => {
    if (args[0] !== "token") return plain(bin, args, options, callback);
    omp.calls.push({ args, startedAt: clock.now() });
    const at = args.indexOf("--account");
    const account = accounts[at < 0 ? 0 : Number(args[at + 1]) - 1];
    queueMicrotask(() => (account ? callback(null, `${token(account.id)}\n`, "") : callback(new Error("no such account"), "", "")));
  })(omp.execFile);
  omp.auto = (call) => call.reply(usageOf(...accounts));
  const fetch = async (url, init) => {
    assert.equal(url, "https://chatgpt.com/backend-api/wham/usage");
    const id = init.headers["ChatGPT-Account-Id"];
    assert.equal(init.headers.Authorization, `Bearer ${token(id)}`);
    world.asked.push(id);
    const balance = world.balances[id];
    if (balance instanceof Error) throw balance;
    return json({ account_id: id, email: accounts.find((a) => a.id === id).email, credits: { has_credits: balance > 0, balance: String(balance) } });
  };
  world.session = () => createSession({ clock, omp, file, models: [CODEX], fetch });
  world.wallets = () => readRawCache(file).providers["openai-codex"].wallets;
  return world;
}

const SOLO = { id: "acct-solo", email: "solo@example.com" };

test("with Credits off, no login token is taken and Codex isn't asked", async (t) => {
  const world = await codexWorld(t, [SOLO], { off: true });
  await world.session().start();
  await world.clock.advance(20 * MINUTE);
  assert.deepEqual([world.tokens().length, world.asked.length], [0, 0]);
  assert.equal(world.wallets(), undefined);
  assert.equal(readRawCache(world.file).credits, undefined);
});

test("a balance in omp's own Codex report counts while the account may spend it", () => {
  const wallet = (credits, provider = "openai-codex") => walletOf({ provider, limits: [], credits: { ...SAID, ...credits } });
  assert.deepEqual(wallet({}), { left: 60068.748295, general: true });
  assert.deepEqual(wallet({ unlimited: true, balance: null }), { unlimited: true, general: true });
  assert.equal(wallet({ balance: null }), undefined);
  assert.equal(wallet({ balance: "0", hasCredits: false }), undefined);
  assert.equal(wallet({ overageLimitReached: true, funding: "blocked" }), undefined);
  assert.equal(wallet({ spendCapReached: true, funding: "blocked" }), undefined);
  assert.equal(wallet({}, "some-provider"), undefined);
});

test("a balance omp reports itself is taken from there: no login token is taken and Codex isn't asked", async (t) => {
  const world = await codexWorld(t, [{ ...SOLO, credits: SAID }]);
  await world.session().start();
  await world.clock.advance(20 * MINUTE);
  assert.deepEqual([world.tokens().length, world.asked.length], [0, 0]);
  const [wallet, ...more] = world.wallets();
  assert.deepEqual([wallet.left, wallet.general, more.length], [60068.748295, true, 0]);
  assert.deepEqual(readRawCache(world.file).providers["openai-codex"].details, [{ text: "Credit balance: 60.07K credits" }]);
  // and with the setting off, no view says it
  nodeFs.rmSync(world.flag);
  await world.clock.advance(2 * MINUTE);
  assert.deepEqual(readRawCache(world.file).providers["openai-codex"].details, []);
});

test("what an older session read apart doesn't stand in once omp's report says nothing can be spent", async (t) => {
  const account = { ...SOLO };
  const world = await codexWorld(t, [account]);
  world.balances[SOLO.id] = 48200;
  await world.session().start();
  await flush();
  assert.equal(world.wallets()[0].left, 48200);
  account.credits = { ...SAID, spendCapReached: true, funding: "blocked" };
  await world.clock.advance(2 * MINUTE);
  assert.equal(world.wallets(), undefined);
  assert.deepEqual(readRawCache(world.file).providers["openai-codex"].details, []);
});

test("with Credits on, the Codex balance joins its provider's entry, and neither the token nor the account id is written", async (t) => {
  const world = await codexWorld(t, [SOLO]);
  world.balances[SOLO.id] = 48200;
  await world.session().start();
  await flush();
  assert.deepEqual(world.wallets(), [{ left: 48200, general: true, observedAt: T0 }]);
  assert.deepEqual(readRawCache(world.file).providers["openai-codex"].details, [{ text: "Credit balance: 48.20K credits" }]);
  const text = nodeFs.readFileSync(world.file, "utf8");
  for (const secret of [token(SOLO.id), SOLO.id, SOLO.email]) assert.ok(!text.includes(secret), secret);
});

test("sessions share one read every 5 minutes", async (t) => {
  const world = await codexWorld(t, [SOLO]);
  world.balances[SOLO.id] = 100;
  await world.session().start();
  await flush();
  for (let i = 0; i < 3; i++) await world.session().start();
  await flush();
  assert.equal(world.asked.length, 1);
  await world.clock.advance(4 * MINUTE);
  assert.equal(world.asked.length, 1);
  world.balances[SOLO.id] = 90;
  await world.clock.advance(2 * MINUTE);
  assert.equal(world.asked.length, 2);
  await world.clock.advance(MINUTE);
  assert.equal(world.wallets()[0].left, 90);
});

test("an account without credits is remembered as such, not asked about again and again", async (t) => {
  const world = await codexWorld(t, [SOLO]);
  world.balances[SOLO.id] = 0;
  await world.session().start();
  await flush();
  await world.session().start();
  await world.clock.advance(4 * MINUTE);
  assert.equal(world.asked.length, 1);
  assert.equal(world.wallets(), undefined);
});

test("a failed read keeps the last balance with its own time, and is retried no faster", async (t) => {
  const world = await codexWorld(t, [SOLO]);
  world.balances[SOLO.id] = 100;
  await world.session().start();
  await flush();
  world.balances[SOLO.id] = new Error("offline");
  await world.clock.advance(21 * MINUTE);
  assert.deepEqual(world.wallets(), [{ left: 100, general: true, observedAt: T0 }]);
  assert.ok(world.asked.length <= 5, `${world.asked.length} requests in 21 minutes`);
});

test("several Codex accounts each get their own balance, whatever order omp numbers them in", async (t) => {
  const accounts = [{ id: "acct-a", email: "alice@example.com" }, { id: "acct-b", email: "bob@example.com" }];
  const world = await codexWorld(t, accounts);
  Object.assign(world.balances, { "acct-a": 10, "acct-b": 20 });
  world.omp.auto = (call) => call.reply(usageOf(accounts[1], accounts[0]));
  await world.session().start();
  await flush();
  assert.deepEqual(world.wallets().map(({ account, left }) => [account, left]), [["bob", 20], ["alice", 10]]);
});

test("switching Credits on brings the balance in seconds, and off takes it out", async (t) => {
  const world = await codexWorld(t, [SOLO], { off: true });
  world.balances[SOLO.id] = 48200;
  await world.session().start();
  await world.clock.advance(2 * MINUTE);
  nodeFs.writeFileSync(world.flag, "");
  await world.clock.advance(6000);
  assert.equal(world.wallets()?.[0].left, 48200);
  nodeFs.rmSync(world.flag);
  await world.clock.advance(2 * MINUTE);
  assert.equal(world.wallets(), undefined);
});

test("omp's own Claude and xAI reports carry their money, xAI's in cents, and name the window that measures it", async (t) => {
  const { file } = await cacheDir(t);
  const clock = createClock();
  const omp = createOmp(clock);
  const spend = (id, scope, used, cap) => ({ id, scope, amount: { used, limit: cap, remaining: cap - used, usedFraction: used / cap, remainingFraction: 1 - used / cap, unit: "usd" } });
  omp.auto = (call) => call.reply({
    reports: [
      { provider: "anthropic", metadata: { email: "a@example.com" }, limits: [limit("anthropic", "7d", 7 * DAY, 0, T0 + DAY), spend("anthropic:extra", { windowId: "extra" }, 12.4, 100)] },
      { provider: "xai-oauth", metadata: { email: "x@example.com" }, limits: [limit("xai-oauth", "1w", 7 * DAY, 0, T0 + DAY), spend("xai-oauth:on-demand", { shared: true }, 250, 500)] },
    ],
  });
  await createSession({ clock, omp, file, models: [OPUS] }).start();
  const { providers } = readRawCache(file);
  assert.deepEqual(providers.anthropic.wallets, [{ left: 87.6, used: 12.4, cap: 100, currency: "USD", window: "extra", observedAt: T0 }]);
  assert.match(providers.anthropic.line, /extra /);
  assert.deepEqual(providers["xai-oauth"].wallets, [{ left: 2.5, used: 2.5, cap: 5, currency: "USD", observedAt: T0 }]);
});
