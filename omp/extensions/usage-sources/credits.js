// What an account can go on spending once its plan's limits run out: prepaid credits, or pay-per-use money up to a
// cap. A wallet is { left?, used?, cap?, unlimited?, currency?, general?, limit? }, with an amount only where the
// provider reports one:
// - a balance (Codex credits, Google AI credits, Devin's extra usage) is `left` alone: nothing says what it started
//   from, so it has no share
// - capped spend (Claude extra usage, xAI pay-as-you-go, Cursor on-demand, Kiro overage) has `used`, `cap` and `left`;
//   uncapped spend only `used`
// - `currency`: an ISO code for money; without one, the amounts are credits
// - `general`: it pays only for the plan's general windows, not a separate meter's (Codex Spark)
// - `limit`: the id of the report's limit that measures the same money, so no view says it twice
// An account that can't spend any now (none left, switched off, its cap reached) has no wallet.
import { finite, request } from "./common.js";

const CODEX_BASE = "https://chatgpt.com/backend-api";
const CODEX_CLAIMS = "https://api.openai.com/auth";

function isRecord(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

// Codex's balance (`credits` of its usage answer), unless its overage limit or its spend control stops the spending:
// the same tests omp makes before it keeps using an account whose plan has run out.
export function codexWallet(credits, spendControl) {
  if (!isRecord(credits) || (credits.has_credits === false && credits.unlimited !== true)) return undefined;
  if (credits.overage_limit_reached === true || spendControl?.reached === true) return undefined;
  if (credits.unlimited === true) return { unlimited: true, general: true };
  const left = finite(credits.balance);
  return left > 0 ? { left, general: true } : undefined;
}

// The same from omp's own Codex report, which says it from 19.8.16 on, in words of its own.
function reportedWallet({ provider, credits }) {
  if (provider !== "openai-codex" || !isRecord(credits)) return undefined;
  return codexWallet(
    { balance: credits.balance, has_credits: credits.hasCredits, unlimited: credits.unlimited, overage_limit_reached: credits.overageLimitReached },
    { reached: credits.spendCapReached },
  );
}

// A balance in `currency`, or in credits without one.
export function balanceWallet(value, currency) {
  return value > 0 ? { left: value, ...(currency ? { currency } : {}) } : undefined;
}

// Which of a provider's limits is pay-per-use money beyond the plan, and how many of its units make one of its
// currency: omp's own reports, then CPA's.
const SPEND = {
  anthropic: (limit) => (limit.id === "anthropic:extra" || limit.scope?.tier === "extra-usage" ? 1 : 0),
  // omp passes xAI's amounts on as they come, in US cents, and doesn't say so.
  "xai-oauth": (limit) => (limit.id === "xai-oauth:on-demand" ? 100 : 0),
  xai: (limit) => (limit.scope?.tier === "on-demand" ? 1 : 0),
  // Cursor's monthly plans go on with on-demand usage, its X Subscription with prepaid credit, whichever quota ran out.
  cursor: (limit) => (limit.id === "cursor:usd:individual-ondemand" || limit.window?.id === "prepaid" ? 1 : 0),
  kiro: (limit) => (limit.id === "kiro:overage" ? 1 : 0),
};

// Whether a limit counts credits granted or bought on top of the plan, which go for good at its reset time instead of
// coming back: omp's `resetLabel` `expires`, for Kiro's trial credits and add-on packs, which last a year.
export function isGrant(limit) {
  return limit?.window?.resetLabel === "expires";
}

// What's left of a report's grants. They go after the plan's credits and before any overage, so while there are some
// they are what pays.
function grantWallet(report) {
  const grants = (report.limits ?? []).filter((limit) => isGrant(limit) && limit.amount?.remaining > 0);
  const left = grants.reduce((sum, limit) => sum + limit.amount.remaining, 0);
  return left > 0 ? { left, ...(grants.length === 1 ? { limit: grants[0].id } : {}) } : undefined;
}

// Bought ahead and carried over until it's spent: Devin's extra usage, or the add-on credits of its credit plans (omp's
// `flex`).
const PREPAID = new Set(["devin:extra-usage", "devin:credits:flex"]);
function prepaidWallet(report) {
  const { amount } = (report.limits ?? []).find((limit) => PREPAID.has(limit.id) && limit.amount?.remaining > 0) ?? {};
  return balanceWallet(amount?.remaining, amount?.unit === "usd" ? "USD" : undefined);
}

function spendWallet(report, provider) {
  const per = SPEND[provider];
  for (const limit of per ? report.limits ?? [] : []) {
    const units = per(limit);
    const amount = limit.amount ?? {};
    const used = finite(amount.used);
    // (a limit without amounts, as Keeper's utilization of Claude's extra usage, says nothing in money)
    if (!units || !(used >= 0)) continue;
    const money = amount.unit === "credits" ? {} : { currency: amount.currency ?? "USD" };
    const cap = finite(amount.limit);
    if (cap === undefined) return { used: used / units, ...money, limit: limit.id };
    const left = Math.max(0, cap - used);
    return left > 0 ? { left: left / units, used: used / units, cap: cap / units, ...money, limit: limit.id } : undefined;
  }
  return undefined;
}

// The wallet a report states: its source's own or its Codex account's (a balance), else its extra credits', else what it
// has bought ahead, else its pay-per-use limit's. Old numbers have none.
export function walletOf(report) {
  if (!report || report.stale) return undefined;
  return report.wallet ?? reportedWallet(report) ?? grantWallet(report) ?? prepaidWallet(report)
    ?? spendWallet(report, report.metadata?.baseProvider ?? String(report.provider ?? "").toLowerCase());
}

// The ChatGPT account a Codex login token is for, from its claims; undefined when it can't be read.
function codexAccount(token) {
  try {
    const id = JSON.parse(Buffer.from(token.split(".")[1], "base64url").toString("utf8"))[CODEX_CLAIMS]?.chatgpt_account_id;
    return typeof id === "string" && /^[\x21-\x7e]{1,256}$/.test(id) ? id : undefined;
  } catch {
    return undefined;
  }
}

// The balance of the Codex account `token` signs in, with who that is, for an omp that leaves it out of its report.
// Read-only.
export async function fetchCodexWallet(fetchImpl, token) {
  const account = codexAccount(token);
  const response = await request(fetchImpl, CODEX_BASE, "wham/usage", {
    headers: {
      Authorization: `Bearer ${token}`,
      Accept: "application/json",
      "User-Agent": "tern-plugin-omp-usage",
      ...(account ? { "ChatGPT-Account-Id": account } : {}),
    },
  });
  const body = await response.json();
  if (!isRecord(body)) throw new Error("Codex returned an invalid usage answer");
  return { accountId: account ?? body.account_id, email: body.email, wallet: codexWallet(body.credits, body.spend_control) };
}
