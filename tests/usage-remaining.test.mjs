import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import { mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { promisify } from "node:util";
import { wholeCache } from "./fixtures/harness.mjs";

const run = promisify(execFile);
const extensionUrl = new URL("../omp/extensions/usage-remaining.js", import.meta.url).href;
const percentages = (line) => Array.from(line.matchAll(/(\d+(?:\.\d+)?)%/g), (match) => Number(match[1])).sort((a, b) => a - b);

test("CPA Spark quota applies to the Spark model, not an ordinary model or an unresolvable proxy alias", async (t) => {
  const home = await mkdtemp(join(tmpdir(), "omp-quota-scope-"));
  t.after(() => rm(home, { recursive: true, force: true }));
  const window = (used) => ({ used_percent: used, limit_window_seconds: 18000, reset_after_seconds: 7200 });
  const quota = {
    rate_limit: { primary_window: window(25) },
    additional_rate_limits: [{
      limit_name: "GPT-5.3-Codex-Spark",
      metered_feature: "codex_bengalfox",
      rate_limit: { primary_window: window(40) },
    }],
  };
  const server = createServer((req, res) => {
    res.setHeader("Content-Type", "application/json");
    if (req.headers.authorization !== "Bearer scope-test-key") {
      res.writeHead(401).end("{}");
    } else if (req.method === "GET" && req.url.startsWith("/proxy/v8/management/credentials?")) {
      res.end(JSON.stringify({ files: [{ auth_index: "scope-account", provider: "codex" }], total: 1, has_more: false }));
    } else if (req.method === "POST" && req.url === "/proxy/v8/management/requests/api-call") {
      res.end(JSON.stringify({ status_code: 200, header: {}, body: JSON.stringify(quota) }));
    } else {
      res.writeHead(404).end("{}");
    }
  });
  await new Promise((resolve, reject) => {
    server.once("error", reject);
    server.listen(0, "127.0.0.1", resolve);
  });
  t.after(() => new Promise((resolve, reject) => {
    server.close((error) => error ? reject(error) : resolve());
    server.closeAllConnections();
  }));
  const config = join(home, ".omp", "agent", "usage-sources.json");
  await mkdir(join(home, ".omp", "agent"), { recursive: true });
  await writeFile(config, JSON.stringify({
    sources: [{ id: "scopes", type: "cpa", baseUrl: `http://127.0.0.1:${server.address().port}/proxy`, managementKeyEnv: "CPA_SCOPE_TEST_KEY" }],
    modelMappings: [{ provider: "proxy", source: "scopes", quotaProvider: "codex" }],
  }));

  // The child isolates HOME and builtin patching. Only native OAuth reads are
  // suppressed; the CPA adapter still crosses a real local HTTP boundary.
  const script = `
    import childProcess from 'node:child_process';
    import { readFileSync } from 'node:fs';
    import { syncBuiltinESMExports } from 'node:module';
    import { join } from 'node:path';
    childProcess.execFile = (_file, _args, _options, callback) => {
      queueMicrotask(() => callback(null, '{"reports":[]}', ''));
    };
    syncBuiltinESMExports();
    const { default: extension } = await import(process.env.USAGE_EXTENSION_URL);
    const handlers = {}, statuses = [];
    const models = [
      { provider: 'proxy', id: 'gpt-5.3-codex-spark', name: 'Spark model' },
      { provider: 'proxy', id: 'gpt-5.3-codex', name: 'Base model' },
      { provider: 'proxy', id: 'local-alias', name: 'Alias model' },
    ];
    const ctx = {
      models: { current: () => models[0], list: async () => models },
      ui: { setStatus: (_key, value) => statuses.push(value), notify() {} },
      setInterval() {},
    };
    extension({ on: (event, callback) => { handlers[event] = callback; } });
    await handlers.session_start({}, ctx);
    const cache = JSON.parse(readFileSync(join(process.env.HOME, '.omp', 'cache', 'usage-remaining.json'), 'utf8'));
    console.log(JSON.stringify({ cache, status: statuses.at(-1) }));
  `;
  const { stdout } = await run(process.execPath, ["--input-type=module", "-e", script], {
    env: { ...process.env, HOME: home, USERPROFILE: home, OMP_USAGE_SOURCES_FILE: config, CPA_SCOPE_TEST_KEY: "scope-test-key", USAGE_EXTENSION_URL: extensionUrl },
    timeout: 15000,
  });
  const { cache: written, status } = JSON.parse(stdout);
  const cache = wholeCache(written);
  assert.deepEqual(percentages(cache.models["Spark model"].line), [60, 75]);
  assert.deepEqual(percentages(status), [60, 75]);
  assert.deepEqual(percentages(cache.models["Base model"].line), [75]);
  assert.deepEqual(percentages(cache.models["Alias model"].line), [75]);
  assert.deepEqual(percentages(cache.providers["cpa:scopes:openai-codex"].line), [60, 75]);
});

// Runs the extension in a child against `omp usage` JSON `usage` with `models` available (the first active), in
// an isolated HOME (`home`, else a new one), and returns the cache it wrote.
async function nativeCache(t, usage, models, home) {
  if (!home) {
    home = await mkdtemp(join(tmpdir(), "omp-native-"));
    t.after(() => rm(home, { recursive: true, force: true }));
  }
  const script = `
    import childProcess from 'node:child_process';
    import { readFileSync } from 'node:fs';
    import { syncBuiltinESMExports } from 'node:module';
    import { join } from 'node:path';
    childProcess.execFile = (_file, _args, _options, callback) => {
      queueMicrotask(() => callback(null, process.env.USAGE_JSON, ''));
    };
    syncBuiltinESMExports();
    const { default: extension } = await import(process.env.USAGE_EXTENSION_URL);
    const handlers = {};
    const models = JSON.parse(process.env.USAGE_MODELS);
    const ctx = {
      models: { current: () => models[0], list: async () => models },
      ui: { setStatus() {}, notify() {} },
      setInterval() {},
    };
    extension({ on: (event, callback) => { handlers[event] = callback; } });
    await handlers.session_start({}, ctx);
    console.log(readFileSync(join(process.env.HOME, '.omp', 'cache', 'usage-remaining.json'), 'utf8'));
  `;
  const { stdout } = await run(process.execPath, ["--input-type=module", "-e", script], {
    env: {
      ...process.env, HOME: home, USERPROFILE: home, OMP_USAGE_SOURCES_FILE: join(home, "none.json"),
      USAGE_JSON: JSON.stringify(usage), USAGE_MODELS: JSON.stringify(models), USAGE_EXTENSION_URL: extensionUrl,
    },
    timeout: 15000,
  });
  return wholeCache(JSON.parse(stdout));
}

test("omp's own reports name each account's plan for the card and for combining by plan", async (t) => {
  const weekly = (provider) => ({
    id: `${provider}:7d`,
    scope: { provider, windowId: "7d", shared: true },
    window: { id: "7d", durationMs: 604800000, resetsAt: Date.now() + 86400000 },
    amount: { usedFraction: 0.25, remainingFraction: 0.75, unit: "percent" },
  });
  const usage = {
    reports: [
      { provider: "anthropic", metadata: { email: "solo@example.com", subscriptionPlan: "Max 20x" }, limits: [weekly("anthropic")] },
      { provider: "openai-codex", metadata: { email: "alice@example.com", planType: "pro" }, limits: [weekly("openai-codex")] },
      { provider: "openai-codex", metadata: { email: "bob@example.com", planType: "team_business" }, limits: [weekly("openai-codex")] },
      { provider: "kiro", metadata: { planType: "Kiro Pro" }, limits: [weekly("kiro")] },
    ],
  };
  const cache = await nativeCache(t, usage, [{ provider: "anthropic", id: "claude-opus-5-5", name: "Opus 5.5" }]);
  const plans = (details) => details.filter((d) => d.kind === "plan").map(({ account, valueText }) => ({ account, valueText }));
  // One account: the plan names the provider's heading, so it has no account. omp's `Max 20x` is sold as Ultra.
  assert.deepEqual(plans(cache.providers.anthropic.details), [{ account: undefined, valueText: "Ultra" }]);
  assert.deepEqual(plans(cache.models["Opus 5.5"].details), [{ account: undefined, valueText: "Ultra" }]);
  // Several: each account's plan under the name its windows carry; Codex's `pro` reads as the Pro 200 it's sold
  // as, and an unknown plan code reads as words.
  assert.deepEqual(cache.providers["openai-codex"].accounts, ["alice", "bob"]);
  assert.deepEqual(plans(cache.providers["openai-codex"].details), [
    { account: "alice", valueText: "Pro 200" },
    { account: "bob", valueText: "Team Business" },
  ]);
  // A plan named after its provider drops the provider's name.
  assert.deepEqual(plans(cache.providers.kiro.details), [{ account: undefined, valueText: "Pro" }]);
});

test("a Fable or Mythos model leads with the Fable weekly window it draws on", async (t) => {
  const limit = (id, scope, left) => ({
    id,
    scope: { provider: "anthropic", windowId: "7d", ...scope },
    window: { id: "7d", durationMs: 604800000, resetsAt: Date.now() + 86400000 },
    amount: { remainingFraction: left, usedFraction: 1 - left, unit: "percent" },
  });
  const fiveHour = {
    id: "anthropic:5h",
    scope: { provider: "anthropic", windowId: "5h", shared: true },
    window: { id: "5h", durationMs: 18000000, resetsAt: Date.now() + 3600000 },
    amount: { remainingFraction: 0.9, usedFraction: 0.1, unit: "percent" },
  };
  const usage = {
    reports: [{
      provider: "anthropic",
      metadata: { email: "solo@example.com" },
      limits: [fiveHour, limit("anthropic:7d", { shared: true }, 0.54), limit("anthropic:7d:fable", { tier: "fable" }, 0.14)],
    }],
  };
  const cache = await nativeCache(t, usage, [
    { provider: "anthropic", id: "claude-opus-5-5", name: "Opus 5.5" },
    { provider: "anthropic", id: "claude-fable-5-2", name: "Fable 5.2" },
    { provider: "anthropic", id: "claude-mythos-5-2", name: "Mythos 5.2" },
  ]);
  const order = (line) => Array.from(line.matchAll(/(?:^Claude |· )((?:Fable )?\w+) /g), (m) => m[1]);
  assert.deepEqual(order(cache.models["Opus 5.5"].line), ["5h", "7d", "Fable 7d"]);
  assert.deepEqual(order(cache.models["Fable 5.2"].line), ["Fable 7d", "5h", "7d"]);
  assert.deepEqual(order(cache.models["Mythos 5.2"].line), ["Fable 7d", "5h", "7d"]);
  // The provider's own line names no model, so it keeps the usual order.
  assert.deepEqual(order(cache.providers.anthropic.line), ["5h", "7d", "Fable 7d"]);
});

// Cursor's limits as omp 19.8.14 reports them (its usage/cursor.ts): told apart by id alone, two of them or all three
// in one window.
test("a model on Cursor leads with the quota it draws on, and each quota and the money after it has its own window", async (t) => {
  const day = 86400000;
  const week = { id: "weekly", durationMs: 7 * day, resetsAt: Date.now() + 3 * day };
  const month = { id: "monthly", resetsAt: Date.now() + 12 * day };
  const prepaid = { id: "prepaid" };
  const percent = (used) => ({ used, usedFraction: used / 100, unit: "percent" });
  const dollars = (used, cap) => ({ used, limit: cap, remaining: cap - used, usedFraction: cap ? used / cap : 1, remainingFraction: cap ? 1 - used / cap : 0, unit: "usd" });
  const limit = (id, window, amount) => ({ id: `cursor:usd:individual-${id}`, scope: { provider: "cursor", windowId: window.id }, window, amount });
  const own = ["grok-4.7-xhigh", "composer-2.5", "default"];
  const others = ["claude-opus-5-high", "gpt-5.6-sol", "gemini-3-pro"];
  const models = [...others, ...own].map((id) => ({ provider: "cursor", id, name: id }));
  // Each plan's limits, the windows of Cursor's own models, of the others and of the provider as a whole, and what the
  // account can go on spending.
  const plans = {
    "monthly, other makers' quota used up, on-demand on": {
      limits: [limit("auto", month, percent(37)), limit("api", month, percent(100)), limit("ondemand", month, dollars(4, 20))],
      own: ["mo 63%", "Other mo 0%", "On-demand mo 80%"],
      others: ["Other mo 0%", "mo 63%", "On-demand mo 80%"],
      wallet: { left: 16, used: 4, cap: 20, currency: "USD", window: "On-demand mo" },
    },
    "weekly": {
      limits: [limit("auto", week, percent(37)), limit("api", week, percent(81))],
      own: ["7d 63%", "Other 7d 19%"],
      others: ["Other 7d 19%", "7d 63%"],
    },
    "X Subscription with prepaid credit": {
      limits: [limit("auto", week, dollars(200, 500)), limit("api", prepaid, dollars(5, 50))],
      own: ["7d 60%", "Other prepaid 90%"],
      others: ["Other prepaid 90%", "7d 60%"],
      wallet: { left: 45, used: 5, cap: 50, currency: "USD", window: "Other prepaid" },
    },
    // no credit isn't a quota run out: only the models that need it say so
    "X Subscription, never topped up": {
      limits: [limit("auto", week, dollars(200, 500)), limit("api", prepaid, dollars(0, 0))],
      own: ["7d 60%"],
      others: ["Other prepaid 0%", "7d 60%"],
    },
    "one quota for every model": {
      limits: [limit("plan", month, dollars(14, 20)), limit("ondemand", month, dollars(4, 20))],
      own: ["mo 30%", "On-demand mo 80%"],
      others: ["mo 30%", "On-demand mo 80%"],
      wallet: { left: 16, used: 4, cap: 20, currency: "USD", window: "On-demand mo" },
    },
  };
  const shown = (entry) => entry.windows.map((w) => `${w.label} ${Math.round(w.remaining * 100)}%`);
  for (const [name, plan] of Object.entries(plans)) {
    const cache = await nativeCache(t, { reports: [{ provider: "cursor", metadata: { email: "solo@example.com" }, limits: plan.limits }] }, models);
    for (const id of own) assert.deepEqual(shown(cache.models[id]), plan.own, `${name}: ${id}`);
    for (const id of others) assert.deepEqual(shown(cache.models[id]), plan.others, `${name}: ${id}`);
    const provider = cache.providers.cursor;
    assert.deepEqual(shown(provider), plan.own, `${name}: the provider`);
    assert.equal(provider.modelWindows, undefined, `${name}: nothing more for All providers or the alerts`);
    const { observedAt, ...wallet } = provider.wallets?.[0] ?? {};
    assert.deepEqual(wallet, plan.wallet ?? {}, `${name}: what it can go on spending`);
    if (plan.wallet) {
      // the money's amounts are under its own window, not under the quota of the same month
      const cap = provider.details.filter((d) => d.text === `Limit: USD ${plan.wallet.cap}.00`).map((d) => d.window);
      assert.ok(cap.includes(plan.wallet.window), `${name}: its amounts are under ${cap}`);
    }
  }
});

// Kiro's limits as omp 19.8.14 reports them (its usage/kiro.ts). It spends the plan's credits first, then trial and
// add-on ones, and paid overage last.
test("Kiro's trial, add-on and overage credits each show, and Credits says what pays next", async (t) => {
  const day = 86400000;
  const month = { id: "monthly", durationMs: 30 * day, resetsAt: Date.now() + 8 * day };
  const credits = (used, cap) => ({ used, limit: cap, remaining: Math.max(0, cap - used), usedFraction: Math.min(1, used / cap), remainingFraction: Math.max(0, 1 - used / cap), unit: "credits" });
  const limit = (id, window, used, cap) => ({ id: `kiro:${id}`, scope: { provider: "kiro", windowId: window.id, shared: true }, window, amount: credits(used, cap) });
  const plan = (used) => limit("credits", month, used, 638);
  const overage = (used, cap) => limit("overage", month, used, cap);
  const grant = (kind, place, used, cap, days = 345) => limit(`${kind}:${place}`, { id: `${kind}-${place}`, resetLabel: "expires", resetsAt: Date.now() + days * day }, used, cap);
  // Each account's limits, its windows, and what Credits says it can go on with.
  const accounts = {
    "plan with trial credits": [[plan(100), grant("bonus", 0, 0, 500)], ["mo 84%", "Bonus 100%"], { left: 500, window: "Bonus" }],
    // a spent grant is listed until it expires, up to a year on: it's gone, not at 0%
    "trial spent, one pack left, overage on": [
      [plan(638), grant("bonus", 0, 500, 500), grant("add-on", 0, 4.5, 250), overage(0, 10000)],
      ["mo 0%", "Overage mo 100%", "Add-on 98%"],
      { left: 245.5, window: "Add-on" },
    ],
    "two packs": [[plan(638), grant("add-on", 0, 100, 125), grant("add-on", 1, 0, 250)], ["mo 0%", "Add-on 20%", "Add-on 2 100%"], { left: 275 }],
    "overage alone": [[plan(638), overage(12.5, 10000)], ["mo 0%", "Overage mo 100%"], { left: 9987.5, used: 12.5, cap: 10000, window: "Overage mo" }],
    "overage at its cap": [[plan(638), overage(500, 500)], ["mo 0%", "Overage mo 0%"], undefined],
    "a pack past its end": [[plan(638), grant("add-on", 0, 0, 250, -1)], ["mo 0%"]],
  };
  for (const [name, [limits, windows, wallet]] of Object.entries(accounts)) {
    const cache = await nativeCache(t, { reports: [{ provider: "kiro", metadata: { planType: "Kiro Pro" }, limits }] }, [{ provider: "kiro", id: "claude-opus-5-5", name: "Opus 5.5" }]);
    const kiro = cache.providers.kiro;
    assert.deepEqual(kiro.windows.map((w) => `${w.label} ${Math.round(w.remaining * 100)}%`), windows, name);
    // only a grant's credits go for good at its date; a month comes back
    assert.deepEqual(kiro.windows.filter((w) => w.expires).map((w) => w.label), windows.map((w) => w.replace(/ \d+%$/, "")).filter((w) => /^(Bonus|Add-on)/.test(w)), name);
    if (windows.length > 1 || wallet) {
      const { observedAt, ...said } = kiro.wallets?.[0] ?? {};
      assert.deepEqual(said, wallet ?? {}, name);
    }
    // the overage's numbers aren't listed under the plan's month
    const months = kiro.details.filter((d) => d.window === "mo" && d.text.startsWith("Limit:"));
    assert.deepEqual(months.map((d) => d.text), ["Limit: 638 credits"], name);
  }
});

// Z.ai's limits as omp 19.8.14 reports them (its usage/zai.ts).
test("Z.ai's web search quota doesn't pass for its models', and of two meters in one window the tighter one shows", async (t) => {
  const hour = 3600000;
  const spans = { "5h": 5 * hour, "1w": 168 * hour, "1mo": 720 * hour };
  const limit = (kind, id, used, scope = { shared: true }) => ({
    id: `zai:${kind}:${id}`,
    scope: { provider: "zai", windowId: id, ...scope },
    window: { id, durationMs: spans[id], resetsAt: Date.now() + spans[id] / 2 },
    amount: { usedFraction: used / 100, remainingFraction: 1 - used / 100, unit: "tokens" },
  });
  const search = limit("features:zread", "1mo", 100, { shared: false, tier: "zread" });
  const shown = async (...limits) => {
    const models = [{ provider: "zai", id: "glm-5.4", name: "GLM-5.4" }];
    const cache = await nativeCache(t, { reports: [{ provider: "zai", metadata: {}, limits }] }, models);
    assert.deepEqual(cache.models["GLM-5.4"].windows, cache.providers.zai.windows);
    return cache.providers.zai.windows.map((w) => `${w.label} ${Math.round(w.remaining * 100)}%`);
  };
  assert.deepEqual(await shown(search, limit("tokens", "5h", 82), limit("tokens", "1w", 38)), ["5h 18%", "7d 62%", "Tools mo 0%"]);
  const [loose, tight] = [limit("credits", "5h", 12), limit("tokens", "5h", 82)];
  assert.deepEqual(await shown(loose, tight), ["5h 18%"]);
  assert.deepEqual(await shown(tight, loose), ["5h 18%"]);
});

// Devin's reports as omp 19.8.15 makes them (its usage/devin.ts): the plan's name is every limit's tier, and the money
// that pays once a quota has run out is in the metadata alone.
test("Devin's plans show what they count, and Credits says what pays next", async (t) => {
  const day = 86400000;
  const quota = (id, left) => {
    const window = id === "daily" ? { id: "1d", durationMs: day, resetsAt: Date.now() + day / 2 } : { id: "7d", durationMs: 7 * day, resetsAt: Date.now() + 3 * day };
    return { id: `devin:quota:${id}`, window, amount: { used: 100 - left, limit: 100, remaining: left, usedFraction: 1 - left / 100, remainingFraction: left / 100, unit: "percent" } };
  };
  const month = { id: "monthly", label: "Plan Period", durationMs: 31 * day, resetsAt: Date.now() + 12 * day };
  const credits = (id, cap, used, left) => ({
    id: `devin:credits:${id}`, label: `${id[0].toUpperCase()}${id.slice(1)} Credits`, window: month,
    amount: { used, limit: cap, remaining: left, usedFraction: used / cap, remainingFraction: Math.max(0, 1 - used / cap), unit: "unknown" },
  });
  const spend = (id, unit, used, cap) => ({
    id: `devin:${id}`, label: id === "acu" ? "ACU" : "Spend", window: month,
    amount: { used, ...(cap ? { limit: cap, remaining: cap - used, usedFraction: used / cap, remainingFraction: 1 - used / cap } : {}), unit },
  });
  // Each account's plan, extra usage in dollars, limits, windows, what Credits says it can go on with, and a row of its
  // details.
  const accounts = [
    // called what some of Devin's models are: not a meter of theirs
    ["Max", 1829.59, [quota("weekly", 100)], ["7d 100%"], { left: 1829.59, currency: "USD" }, "Extra usage: Remaining: USD 1,829.59"],
    // credits of the days before the plan's quotas: not a month that ran out
    ["Pro", 150, [credits("prompt", 500, 500, 0), quota("daily", 40), quota("weekly", 0)], ["1d 40%", "7d 0%"], { left: 150, currency: "USD" }, "Extra usage: Remaining: USD 150.00"],
    ["Pro", -5, [quota("weekly", 82)], ["7d 82%"], undefined, "Extra usage: Overdrawn: USD 5.00"],
    ["Pro", undefined, [quota("weekly", 82)], ["7d 82%"], undefined, "Plan: Pro"],
    // both quotas hidden by the plan
    ["Max", 40, [], [], { left: 40, currency: "USD" }, "Extra usage: Remaining: USD 40.00"],
    // a plan on credits: those bought on top carry over, so they aren't a second month
    ["Enterprise", undefined, [credits("prompt", 500, 500, 0), credits("flex", 200, 50, 150)], ["mo 0%"], { left: 150 }, "Flex Credits: Remaining: 150 credits"],
    ["Enterprise", undefined, [credits("prompt", 500, 125, 375), credits("flow", 1000, 900, 100)], ["mo 75%", "Flow mo 10%"], undefined, "Remaining: 375 credits"],
    // a period capped in ACUs, in dollars, in both (the cap that's reached first shows), or in neither
    ["Enterprise", undefined, [spend("acu", "credits", 100, 500)], ["mo 80%"], undefined, "Remaining: 400 credits"],
    ["Enterprise", undefined, [spend("dollars", "usd", 1250, 5000)], ["mo 75%"], undefined, "Remaining: USD 3,750.00"],
    ["Enterprise", undefined, [spend("acu", "credits", 100, 500), spend("dollars", "usd", 900, 1000)], ["mo 10%"], undefined, "Remaining: 400 credits"],
    ["Enterprise", undefined, [spend("acu", "credits", 450, 500), spend("dollars", "usd", 100, 1000)], ["mo 10%"], undefined, "Remaining: USD 900.00"],
    ["Enterprise", undefined, [spend("dollars", "usd", 42.5)], [], undefined, "mo: Used: USD 42.50"],
  ];
  const models = ["swe-2-max", "gemini-3-pro", "claude-opus-5-5"].map((id) => ({ provider: "devin", id, name: id }));
  for (const [plan, extra, limits, windows, wallet, row] of accounts) {
    const metadata = { source: "seat-management", email: "solo@example.com", planType: plan, ...(extra ? { overageBalanceUsd: extra } : {}) };
    const scoped = limits.map((limit) => ({ ...limit, scope: { provider: "devin", tier: plan, windowId: limit.window.id } }));
    const cache = await nativeCache(t, { reports: [{ provider: "devin", metadata, limits: scoped }] }, models);
    const devin = cache.providers.devin;
    const name = `${plan}, ${extra} left, ${limits.map((limit) => limit.id)}`;
    assert.deepEqual(devin.windows.map((w) => `${w.label} ${Math.round(w.remaining * 100)}%`), windows, name);
    for (const { id } of models) assert.deepEqual(cache.models[id].windows, devin.windows, `${name}: ${id}`);
    const { observedAt, ...said } = devin.wallets?.[0] ?? {};
    assert.deepEqual(said, wallet ?? {}, name);
    assert.ok(devin.details.some((d) => d.text === row), `${name}: ${devin.details.map((d) => d.text)}`);
  }
});

// Copilot's reports as omp 19.8.14 makes them (its usage/github-copilot.ts), of an account GitHub's own endpoint
// answers for.
test("Copilot's chats, premium requests and completions don't pass for one another", async (t) => {
  const count = (id, cap, used) => ({
    id: `copilot:${id}`, label: { premium: "Premium Requests", chat: "Chat Requests", completions: "Completions" }[id],
    scope: { provider: "github-copilot", tier: "free", windowId: "monthly" }, window: { id: "monthly", resetsAt: Date.now() + 12 * 86400000 },
    amount: { used, limit: cap, remaining: cap - used, ...(cap ? { usedFraction: used / cap, remainingFraction: 1 - used / cap } : {}), unit: "requests" },
  });
  const shown = async (...limits) => {
    const cache = await nativeCache(t, { reports: [{ provider: "github-copilot", metadata: { plan: "free" }, limits }] }, [{ provider: "github-copilot", id: "gpt-5-mini", name: "GPT-5 mini" }]);
    const { windows, details } = cache.providers["github-copilot"];
    return { windows: windows.map((w) => `${w.label} ${Math.round(w.remaining * 100)}%`), left: details.filter((d) => /Remaining: .* requests$/.test(d.text)).map((d) => `${d.window ?? "-"} ${d.text}`) };
  };
  const typed = "- Completions: Remaining: 0 requests";
  // Free: chats are its month. It has no premium requests, and an editor's completions stop nothing in omp.
  assert.deepEqual(await shown(count("premium", 0, 0), count("chat", 50, 38), count("completions", 2000, 2000)), {
    windows: ["mo 24%"], left: ["mo Remaining: 12 requests", typed],
  });
  // with premium requests, chats that ran out don't hide behind them
  assert.deepEqual(await shown(count("premium", 50, 15), count("chat", 50, 50), count("completions", 2000, 2000)), {
    windows: ["mo 70%", "Chat mo 0%"], left: ["mo Remaining: 35 requests", "Chat mo Remaining: 0 requests", typed],
  });
});

test("a month's window lasts the days that month has, unless its report says how long", async (t) => {
  const day = 86400000;
  const at = (date) => Date.parse(`${date}T08:00:31Z`);
  // what a report says of its window, and the days it lasts
  const months = [
    [{ id: "monthly", resetsAt: at("2027-01-01") }, 31],
    [{ id: "monthly", resetsAt: at("2026-12-08") }, 30],
    [{ id: "monthly", durationMs: 30 * day, resetsAt: at("2027-03-01") }, 28], // the round 30 days of a month nobody measured
    [{ id: "1mo", durationMs: 30 * day, resetsAt: at("2028-03-01") }, 29],
    // bought on a day the month before doesn't have
    [{ id: "monthly", resetsAt: at("2027-03-31") }, 31],
    [{ id: "monthly", resetsAt: at("2027-03-30") }, 30],
    // from one month's last day to the next's: a reset on the 1st in Asia
    [{ id: "monthly", resetsAt: at("2027-02-28") }, 28],
    [{ id: "monthly", resetsAt: at("2027-04-30") }, 30],
    // measured
    [{ id: "1mo", durationMs: 28 * day, resetsAt: at("2027-01-15") }, 28],
    [{ id: "monthly", durationMs: 14 * day, resetsAt: at("2027-01-15") }, 14],
    [{ id: "30d", durationMs: 30 * day, resetsAt: at("2027-01-15") }, 30],
    // no reset, so no pace either
    [{ id: "monthly" }, 30],
  ];
  const reports = months.map(([window], i) => ({
    provider: `month-${i}`,
    metadata: { email: "solo@example.com" },
    limits: [{ id: "plan", scope: { windowId: window.id }, window, amount: { remainingFraction: 0.5, usedFraction: 0.5, unit: "percent" } }],
  }));
  const cache = await nativeCache(t, { reports }, [{ provider: "month-0", id: "some-model", name: "Some model" }]);
  const lasts = months.map((_, i) => cache.providers[`month-${i}`].windows.map((w) => [w.label, w.windowMs / day]));
  assert.deepEqual(lasts, months.map(([, days]) => [["mo", days]]));
});

test("right after a limit reset, Claude's weekly window shows full instead of nothing", async (t) => {
  const models = [
    { provider: "anthropic", id: "claude-opus-5-5", name: "Opus 5.5" },
    { provider: "anthropic", id: "claude-fable-5-2", name: "Fable 5.2" },
  ];
  const credits = { availableCount: 1, credits: [{ title: "Claude limit reset", remainingCount: 1, status: "available", clears: ["anthropic:7d", "anthropic:7d:fable"] }] };
  const pieces = (line) => line.split(" · ").map((piece) => piece.replace(/^Claude /, ""));
  // Every window idle: omp's report has no limits at all, only the reset credits.
  const reset = await nativeCache(t, { reports: [{ provider: "anthropic", metadata: { email: "solo@example.com" }, limits: [], resetCredits: credits }] }, models);
  for (const line of [reset.models["Opus 5.5"].line, reset.models["Fable 5.2"].line, reset.providers.anthropic.line]) {
    assert.deepEqual(pieces(line), ["7d ████████ 100% left (+1)"]);
  }
  // The Fable meter started again, the shared weekly window not yet: omp names it idle. The 5-hour one stays out.
  const fable = {
    id: "anthropic:7d:fable",
    scope: { provider: "anthropic", windowId: "7d", tier: "fable" },
    window: { id: "7d", durationMs: 604800000, resetsAt: Date.now() + 6 * 86400000 },
    amount: { remainingFraction: 0.98, usedFraction: 0.02, unit: "percent" },
  };
  const started = await nativeCache(t, { reports: [{ provider: "anthropic", metadata: { email: "solo@example.com", inactiveSharedGates: ["5h", "7d"] }, limits: [fable] }] }, models);
  const heads = (line) => pieces(line).map((piece) => piece.split(" ").slice(0, 2).join(" "));
  assert.deepEqual(pieces(started.models["Opus 5.5"].line)[0], "7d ████████ 100% left");
  assert.deepEqual(heads(started.models["Opus 5.5"].line), ["7d ████████", "Fable 7d"]);
  assert.deepEqual(heads(started.models["Fable 5.2"].line), ["Fable 7d", "7d ████████"]);
  // A running weekly window is left as omp reports it.
  const weekly = { ...fable, id: "anthropic:7d", scope: { provider: "anthropic", windowId: "7d", shared: true }, amount: { remainingFraction: 0.4, usedFraction: 0.6, unit: "percent" } };
  const running = await nativeCache(t, { reports: [{ provider: "anthropic", metadata: { email: "solo@example.com", inactiveSharedGates: ["5h"] }, limits: [weekly] }] }, models);
  assert.match(running.models["Opus 5.5"].line, /^Claude 7d █+░+ 40% left \(\d+d( \d+h)?\)$/);
});

test("a provider omp reports with no windows stays, with a quiet row instead of its windows", async (t) => {
  const weekly = {
    id: "openai-codex:7d",
    scope: { provider: "openai-codex", windowId: "7d", shared: true },
    window: { id: "7d", durationMs: 604800000, resetsAt: Date.now() + 86400000 },
    amount: { remainingFraction: 0.5, usedFraction: 0.5, unit: "percent" },
  };
  const usage = {
    reports: [
      { provider: "google-gemini-cli", metadata: { email: "solo@example.com" }, limits: [] },
      { provider: "openai-codex", metadata: { email: "alice@example.com" }, limits: [weekly] },
      { provider: "openai-codex", metadata: { email: "bob@example.com" }, limits: [] },
    ],
  };
  const cache = await nativeCache(t, usage, [
    { provider: "google-gemini-cli", id: "gemini-3-pro", name: "Gemini 3 Pro" },
    { provider: "openai-codex", id: "gpt-6-luna", name: "GPT-6 Luna" },
  ]);
  const quiet = { text: "No usage windows reported right now" };
  for (const entry of [cache.providers["google-gemini-cli"], cache.models["Gemini 3 Pro"]]) {
    assert.equal(entry.line, "Gemini quota details");
    assert.deepEqual(entry.details, [quiet]);
  }
  // Among several accounts, the one with no windows gets the row, under its name; the others draw as before.
  assert.deepEqual(cache.providers["openai-codex"].accounts, ["alice", "bob"]);
  assert.match(cache.providers["openai-codex"].line, /^Codex alice 7d █+░+ 50% left/);
  assert.deepEqual(cache.providers["openai-codex"].details.filter((d) => d.text === quiet.text), [{ ...quiet, account: "bob" }]);
});

test("accounts omp can't read usage for, or turned off, show with why instead of vanishing", async (t) => {
  const weekly = {
    id: "anthropic:7d",
    scope: { provider: "anthropic", windowId: "7d", shared: true },
    window: { id: "7d", durationMs: 604800000, resetsAt: Date.now() + 86400000 },
    amount: { remainingFraction: 0.5, usedFraction: 0.5, unit: "percent" },
  };
  const usage = {
    reports: [{ provider: "anthropic", metadata: { email: "alice@example.com" }, limits: [weekly] }],
    accountsWithoutUsage: [
      { provider: "muse-code", type: "oauth", email: "solo@example.com", usageAuthRejected: 403 },
      { provider: "kimi-code", type: "api_key" },
      // also turned off: the disabled entry says why, once
      { provider: "anthropic", type: "oauth", email: "bob@example.com" },
    ],
    disabledCredentials: [{ id: 7, provider: "anthropic", type: "oauth", email: "bob@example.com", cause: "refresh token revoked." }],
    capacity: {},
  };
  const cache = await nativeCache(t, usage, [
    { provider: "muse-code", id: "muse-ember", name: "Muse Ember" },
    { provider: "anthropic", id: "claude-opus-5-5", name: "Opus 5.5" },
  ]);
  // the provider refused omp's sign-in: Muse stays, saying so in the warning tone
  assert.equal(cache.providers["muse-code"].line, "Muse quota details");
  assert.deepEqual(cache.providers["muse-code"].details, [
    { text: "Usage unavailable: the provider refused omp's sign-in (403). Log in again with /login", kind: "error" },
  ]);
  assert.equal(cache.models["Muse Ember"].line, "Muse quota details");
  // nothing reported, no reason given: the quiet row
  assert.deepEqual(cache.providers["kimi-code"].details, [{ text: "No usage windows reported right now" }]);
  // a second account turned off: it keeps its name beside the one that reports, which draws as before
  assert.deepEqual(cache.providers.anthropic.accounts, ["alice", "bob"]);
  assert.match(cache.providers.anthropic.line, /^Claude alice 7d █+░+ 50% left/);
  assert.deepEqual(cache.providers.anthropic.details.filter((d) => d.account === "bob"), [
    { text: "Turned off in omp: refresh token revoked. Log in again with /login", kind: "error", account: "bob" },
  ]);
});

// Stencil's limits as omp 19.9.0 and later report them on a plan with a media budget (its usage/stencil.ts).
test("Stencil's budget for images, speech and video says it is that, not the plan's month", async (t) => {
  const day = 86400000;
  const limit = (id, durationMs, left, scope) => ({
    id: `stencil:${id}`,
    label: scope.tier ? "omp pass media" : "omp pass",
    scope: { provider: "stencil", windowId: id, ...scope },
    window: { id, label: id, durationMs, resetsAt: Date.now() + durationMs / 2 },
    amount: { used: 100 - left, limit: 100, remaining: left, usedFraction: 1 - left / 100, remainingFraction: left / 100, unit: "percent" },
  });
  const limits = [limit("5h", 5 * 3600000, 80, { shared: true }), limit("7d", 7 * day, 60, { shared: true }), limit("30d", 30 * day, 0, { tier: "media" })];
  const model = { provider: "stencil", id: "deepseek-v4.1-flash", name: "DeepSeek V4.1 Flash" };
  const cache = await nativeCache(t, { reports: [{ provider: "stencil", metadata: {}, limits }] }, [model]);
  assert.deepEqual(cache.providers.stencil.windows.map((w) => `${w.label} ${Math.round(w.remaining * 100)}%`), ["5h 80%", "7d 60%", "Media mo 0%"]);
  assert.deepEqual(cache.models[model.name].windows, cache.providers.stencil.windows, "a model's line has it after the plan's own");
  assert.equal(cache.providers.stencil.windows[2].windowMs, 30 * day);
});

test("a window past its limit says how far it's used, one at it doesn't", async (t) => {
  const window = (id, durationMs, usedFraction) => ({
    id: `stencil:${id}`,
    label: "omp pass",
    scope: { provider: "stencil", windowId: id, shared: true },
    window: { id, durationMs, resetsAt: Date.now() + 3600000 },
    amount: { used: usedFraction * 100, limit: 100, remaining: 0, usedFraction, remainingFraction: 0, unit: "percent" },
  });
  const usage = { reports: [{ provider: "stencil", metadata: {}, limits: [window("5h", 18000000, 1.07), window("7d", 604800000, 1)] }] };
  const cache = await nativeCache(t, usage, [{ provider: "stencil", id: "deepseek-v4.1-flash", name: "DeepSeek V4.1 Flash" }]);
  const [five, seven] = cache.providers.stencil.windows;
  assert.deepEqual([five.remaining, five.used], [0, 1.07]);
  assert.equal(seven.remaining, 0);
  assert.ok(!("used" in seven));
  assert.match(five.text, /^5h ░+ 0% left/, "its piece keeps the grammar older plugin copies read");
});

test("omp's balances with no window read by their names, in dollars and kWh, overdrawn ones as such", async (t) => {
  const usage = { reports: [{ provider: "neuralwatt", limits: [
    {
      id: "neuralwatt:daily-free", label: "Daily free", scope: { provider: "neuralwatt" },
      window: { id: "1d", label: "Daily free", durationMs: 86400000, resetsAt: Date.now() + 3600000 },
      amount: { used: 1.5, limit: 5, remaining: 3.5, usedFraction: 0.3, remainingFraction: 0.7, unit: "kwh" },
    },
    { id: "neuralwatt:credits", label: "API credits", scope: { provider: "neuralwatt" }, amount: { used: 6.5, limit: 5, remaining: -1.5, unit: "usd" } },
  ] }] };
  const cache = await nativeCache(t, usage, [{ provider: "neuralwatt", id: "glm-5", name: "GLM 5" }]);
  assert.match(cache.providers.neuralwatt.line, /^Neuralwatt 1d █+░+ 70% left/);
  assert.deepEqual(cache.providers.neuralwatt.details.map((d) => d.text), [
    "Remaining: 3.5 kWh",
    "Used: 1.5 kWh",
    "Limit: 5 kWh",
    "API credits: Overdrawn: USD 1.50",
    "API credits: Used: USD 6.50",
    "API credits: Limit: USD 5.00",
  ]);
});

test("an account omp reports only amounts for stays, saying them", async (t) => {
  const month = { id: "monthly", resetsAt: Date.UTC(2099, 0, 1) };
  const usage = { reports: [
    // no end to it
    { provider: "github-copilot", metadata: { plan: "enterprise" }, limits: [
      { id: "copilot:premium", label: "Premium Requests", scope: { provider: "github-copilot", tier: "enterprise", windowId: "monthly" }, window: month, amount: { unit: "requests" }, notes: ["Unlimited"] },
    ] },
    // no cap on it
    { provider: "litellm", metadata: {}, limits: [
      { id: "litellm:key:budget", label: "Key budget", scope: { provider: "litellm", shared: true }, amount: { used: 3.21, unit: "usd" } },
    ] },
    // no start to it, under a window id that says nothing
    { provider: "venice", metadata: {}, limits: [
      { id: "venice:diem-credits:epoch", label: "DIEM balance", scope: { provider: "venice", windowId: "epoch" }, window: { id: "epoch" }, amount: { remaining: 3.5, unit: "credits" } },
    ] },
  ] };
  const cache = await nativeCache(t, usage, [{ provider: "venice", id: "llama-5", name: "Llama 5" }]);
  const said = Object.entries(cache.providers).map(([id, p]) => [id, p.line, p.windows.length, p.details.filter((d) => d.kind !== "plan").map((d) => d.text)]);
  assert.deepEqual(said, [
    ["github-copilot", "Copilot quota details", 0, ["mo: Unlimited", "mo resets 2099-01-01 00:00 UTC"]],
    ["litellm", "Litellm quota details", 0, ["Key budget: Used: USD 3.21"]],
    ["venice", "Venice quota details", 0, ["DIEM balance: Remaining: 3.5 credits"]],
  ]);
  assert.equal(cache.models["Llama 5"].line, "Venice quota details");
});

test("the cache names each model's chip by its id, for a chip that shows the id", async (t) => {
  const usage = {
    reports: [{
      provider: "anthropic",
      metadata: { email: "solo@example.com" },
      limits: [{
        id: "anthropic:7d",
        scope: { provider: "anthropic", windowId: "7d", shared: true },
        window: { id: "7d", durationMs: 604800000, resetsAt: Date.now() + 86400000 },
        amount: { remainingFraction: 0.5, usedFraction: 0.5, unit: "percent" },
      }],
    }],
  };
  const cache = await nativeCache(t, usage, [
    { provider: "anthropic", id: "claude-opus-5-5", name: "Claude Opus 5.5" },
    { provider: "anthropic", id: "same-name", name: "same-name" },
    { provider: "openai", id: "shared-id", name: "One" },
    { provider: "openai-codex", id: "shared-id", name: "Two" },
  ]);
  // the chip drops "Claude "; an id that is its name needs nothing, and one two names share can't say which
  assert.deepEqual(cache.ids, { "claude-opus-5-5": "Opus 5.5", "shared-id": null });
  assert.ok(cache.models["Opus 5.5"].line.startsWith("Claude"));
});

test("an id two sessions name differently stays unnamed, whichever wrote last", async (t) => {
  const usage = {
    reports: [{
      provider: "openai-codex",
      metadata: { email: "solo@example.com" },
      limits: [{
        id: "openai-codex:7d",
        scope: { provider: "openai-codex", windowId: "7d", shared: true },
        window: { id: "7d", durationMs: 604800000, resetsAt: Date.now() + 86400000 },
        amount: { remainingFraction: 0.5, usedFraction: 0.5, unit: "percent" },
      }],
    }],
  };
  const home = await mkdtemp(join(tmpdir(), "omp-native-"));
  t.after(() => rm(home, { recursive: true, force: true }));
  const both = [{ provider: "openai", id: "shared-id", name: "One" }, { provider: "openai-codex", id: "shared-id", name: "Two" }];
  assert.equal((await nativeCache(t, usage, both, home)).ids["shared-id"], null);
  const one = await nativeCache(t, usage, [{ provider: "openai-codex", id: "shared-id", name: "Two" }], home);
  assert.equal(one.ids["shared-id"], null, "a session that knows only one of them doesn't name it");
  // once no session has said so for the keep-unheard window (30 minutes), the one name left names it again
  const file = join(home, ".omp", "cache", "usage-remaining.json");
  const doc = JSON.parse(await readFile(file, "utf8"));
  doc.sharedIds["shared-id"] = Date.now() - 31 * 60_000;
  await writeFile(file, JSON.stringify(doc));
  const later = await nativeCache(t, usage, [{ provider: "openai-codex", id: "shared-id", name: "Two" }], home);
  assert.equal(later.ids["shared-id"], "Two");
});
