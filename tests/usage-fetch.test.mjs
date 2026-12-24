// Replays of how the usage extension fetches, publishes and writes the cache (tests/fixtures/harness.mjs).
import assert from "node:assert/strict";
import * as nodeFs from "node:fs";
import { test } from "node:test";
import {
  CODEX, DAY, HOUR, MINUTE, OPUS, SONNET, T0, cacheDir, claudeUsage, createClock, createOmp, createSession, flush,
  limit, percents, readCache,
} from "./fixtures/harness.mjs";

test("the first fetch's timers are running before the fetch answers", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  const { file } = await cacheDir(t);
  const session = createSession({ clock, omp, file, models: [OPUS] });
  void session.start();
  await flush();
  assert.equal(omp.calls.length, 1);
  // Both the 60 s poll and the 1 s model check are installed while `omp usage` is still running.
  assert.deepEqual([...clock.timers].map((timer) => timer.every).sort((a, b) => a - b), [1000, MINUTE]);
  omp.calls[0].reply(claudeUsage(T0, 0.5, 0.5));
  await flush();
  assert.deepEqual(percents(readCache(file).providers.anthropic.line), ["50", "50"]);
});

test("overlapping requests share one fetch, and a turn that ended during it gets one more", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  const { file } = await cacheDir(t);
  const session = createSession({ clock, omp, file, models: [OPUS, SONNET] });
  void session.start();
  await clock.advance(1000);
  for (let i = 0; i < 4; i++) void session.turnEnd();
  session.use(SONNET);
  await clock.advance(1000);
  assert.equal(omp.calls.length, 1, "one omp usage for five overlapping requests");
  omp.calls[0].reply(claudeUsage(T0, 0.6, 0.6));
  await flush();
  assert.equal(omp.calls.length, 1);
  // The turns ended after that fetch started: one more, once 20 s have passed since its start.
  await clock.advance(17_000);
  assert.equal(omp.calls.length, 1);
  await clock.advance(1000);
  assert.equal(omp.calls.length, 2);
  assert.equal(omp.calls[1].startedAt, T0 + 20_000);
});

test("a burst of turn ends starts at most two fetches in 20 s, and the last turn is fetched after", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  omp.auto = (call) => call.reply(claudeUsage(call.startedAt, 0.8, 0.8));
  const { file } = await cacheDir(t);
  const session = createSession({ clock, omp, file, models: [OPUS] });
  await session.start();
  let lastTurn = 0;
  for (let i = 0; i < 40; i++) {
    await clock.advance(500);
    lastTurn = clock.now();
    void session.turnEnd();
    await flush();
  }
  const within = omp.calls.filter((call) => call.startedAt <= T0 + 20_000);
  assert.ok(within.length <= 2, `${within.length} fetches in the first 20 s`);
  await clock.advance(20_000);
  assert.ok(omp.calls.length <= 3, `${omp.calls.length} fetches in 40 s`);
  assert.ok(omp.calls.at(-1).startedAt >= lastTurn, "a fetch started after the last turn ended");
});

test("a fetch that started first but answered last doesn't replace newer numbers", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  const { file } = await cacheDir(t);
  const slow = createSession({ clock, omp, file, models: [OPUS] });
  const quick = createSession({ clock, omp, file, models: [OPUS] });
  void slow.start();
  await clock.advance(5000);
  void quick.start();
  await flush();
  assert.equal(omp.calls.length, 2);
  omp.calls[1].reply(claudeUsage(T0, 0.2, 0.2));
  await flush();
  await clock.advance(5000);
  omp.calls[0].reply(claudeUsage(T0, 0.9, 0.9));
  await flush();
  const cache = readCache(file);
  assert.deepEqual(percents(cache.providers.anthropic.line), ["20", "20"]);
  assert.deepEqual(percents(cache.models["Opus 5.5"].line), ["20", "20"]);
  assert.equal(cache.providers.anthropic.observedAt, T0 + 5000);
  assert.equal(cache.fetchedAt, T0 + 5000);
});

test("failed fetches keep the numbers' observation time while the heartbeat moves", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  omp.auto = (call) => call.reply(claudeUsage(T0, 0.7, 0.4));
  const { file } = await cacheDir(t);
  const session = createSession({ clock, omp, file, models: [OPUS] });
  await session.start();
  assert.equal(readCache(file).providers.anthropic.observedAt, T0);
  omp.auto = (call) => call.fail();
  await clock.advance(30 * MINUTE);
  assert.ok(omp.calls.length >= 30, "every minute's poll still asks");
  const cache = readCache(file);
  assert.equal(cache.schema, 2);
  assert.equal(cache.fetchedAt, T0);
  assert.equal(cache.providers.anthropic.observedAt, T0);
  assert.equal(cache.models["Opus 5.5"].observedAt, T0);
  assert.ok(cache.generatedAt >= T0 + 28 * MINUTE, "the heartbeat keeps moving");
  assert.deepEqual(percents(cache.providers.anthropic.line), ["70", "40"]);
});

test("a session an update left behind writes only while no updated one does", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  omp.auto = (call) => call.reply(claudeUsage(call.startedAt, 0.7, 0.4));
  const { file } = await cacheDir(t);
  let disk = "old";
  const old = createSession({ clock, omp, file, models: [OPUS], source: "old", readSource: () => disk });
  await old.start();
  const before = readCache(file).writer;
  disk = "new";
  await clock.advance(40 * MINUTE);
  let cache = readCache(file);
  assert.equal(cache.writer, before);
  assert.ok(cache.generatedAt >= clock.now() - 3 * MINUTE, "alone, it keeps the numbers coming after the update");
  const updated = createSession({ clock, omp, file, models: [OPUS], source: "new", readSource: () => disk });
  await updated.start();
  const after = readCache(file).writer;
  assert.notEqual(after, before);
  for (let i = 0; i < 20; i++) {
    await clock.advance(MINUTE);
    cache = readCache(file);
    assert.equal(cache.writer, after, "beside an updated one, it stays quiet");
  }
  assert.ok(cache.generatedAt >= clock.now() - 3 * MINUTE);
});

test("a session that can't fetch still signs the file an older one left", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  omp.auto = (call) => call.fail();
  const { file } = await cacheDir(t);
  nodeFs.writeFileSync(file, JSON.stringify({ schema: 2, generatedAt: T0 - MINUTE, fetchedAt: T0 - MINUTE, models: {}, providers: {} }));
  await createSession({ clock, omp, file, models: [OPUS] }).start();
  await clock.advance(MINUTE);
  assert.equal(typeof readCache(file).writer, "string");
});

test("omp's own report time is the observation time when omp answers from its cache", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  const usage = claudeUsage(T0, 0.5, 0.5);
  usage.reports[0].fetchedAt = T0 - 2 * MINUTE;
  omp.auto = (call) => call.reply(usage);
  const { file } = await cacheDir(t);
  await createSession({ clock, omp, file, models: [OPUS] }).start();
  const cache = readCache(file);
  assert.equal(cache.providers.anthropic.observedAt, T0 - 2 * MINUTE);
  assert.equal(cache.fetchedAt, T0);
});

test("a periodic fetch is skipped while another session's fetch is under 30 s old", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  omp.auto = (call) => call.reply(claudeUsage(call.startedAt, 0.5, 0.5));
  const { file } = await cacheDir(t);
  const first = createSession({ clock, omp, file, models: [OPUS] });
  await first.start();
  await clock.advance(1000);
  // A session without numbers of its own always fetches once.
  await createSession({ clock, omp, file, models: [OPUS] }).start();
  assert.equal(omp.calls.length, 2);
  // At 60 s the first session's poll fetches (the file's fetch is 59 s old); at 61 s the second's finds it 1 s old.
  await clock.advance(MINUTE + 1000);
  assert.equal(omp.calls.length, 3);
  assert.equal(readCache(file).fetchedAt, T0 + MINUTE);
});

test("a model switch redraws at once and fetches only when the last start is over 20 s old", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  const usage = {
    reports: [
      claudeUsage(T0, 0.5, 0.5).reports[0],
      { provider: "openai-codex", metadata: { email: "solo@example.com" }, limits: [limit("openai-codex", "5h", 5 * HOUR, 0.3, T0 + HOUR)] },
    ],
  };
  omp.auto = (call) => call.reply(usage);
  const { file } = await cacheDir(t);
  const session = createSession({ clock, omp, file, models: [OPUS, CODEX] });
  await session.start();
  assert.match(session.statuses.at(-1), /^Claude /);
  await clock.advance(4000);
  session.use(CODEX);
  await clock.advance(1000);
  assert.match(session.statuses.at(-1), /^Codex .*30% left/);
  assert.equal(omp.calls.length, 1);
  await clock.advance(30_000);
  session.use(OPUS);
  await clock.advance(1000);
  assert.match(session.statuses.at(-1), /^Claude /);
  assert.equal(omp.calls.length, 2);
});

test("a session whose own fetch never succeeded still writes its sources' numbers", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  omp.auto = (call) => call.fail();
  const { file } = await cacheDir(t);
  // Another session's numbers, already in the file.
  nodeFs.writeFileSync(file, JSON.stringify({
    schema: 2,
    generatedAt: T0 - 10_000,
    fetchedAt: T0 - 10_000,
    models: { "Opus 5.5": { line: "Claude 5h ████░░░░ 50% left", resets: [], provider: "anthropic", details: [], windows: [], observedAt: T0 - 10_000 } },
    providers: { anthropic: { label: "Claude", line: "Claude 5h ████░░░░ 50% left", resets: [], details: [], baseProvider: "anthropic", windows: [], observedAt: T0 - 10_000 } },
  }));
  const pool = "cpa:pool:openai-codex";
  const sources = {
    poll: async () => [{
      provider: pool,
      observedAt: T0 - 30_000,
      metadata: { sourceId: "pool", sourceType: "cpa", baseProvider: "openai-codex", accountId: "seat" },
      limits: [limit(pool, "5h", 5 * HOUR, 0.25, T0 + HOUR)],
    }],
    resolve: (provider) => (provider === "proxy" ? pool : provider),
  };
  const proxy = { provider: "proxy", id: "gpt-5.6-sol", name: "Proxy Sol" };
  await createSession({ clock, omp, file, models: [OPUS, proxy], sources }).start();
  const cache = readCache(file);
  assert.deepEqual(percents(cache.providers[pool].line), ["25"]);
  assert.equal(cache.providers[pool].observedAt, T0 - 30_000);
  assert.deepEqual(percents(cache.models["Proxy Sol"].line), ["25"]);
  // The other session's newer native numbers stay.
  assert.equal(cache.providers.anthropic.observedAt, T0 - 10_000);
  assert.equal(cache.models["Opus 5.5"].line, "Claude 5h ████░░░░ 50% left");
  assert.equal(cache.fetchedAt, T0 - 10_000);
});

test("a source's long note is written whole, with its kind", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  omp.auto = (call) => call.fail();
  const { file } = await cacheDir(t);
  const pool = "keeper:dashboard:anthropic";
  const metadata = { sourceId: "dashboard", sourceType: "keeper", baseProvider: "anthropic" };
  const failed = "Keeper cannot read quota for this credential type; leave it out with this source's providers list";
  const sources = {
    poll: async () => [
      { provider: pool, observedAt: T0 - 30_000, metadata: { ...metadata, accountId: "alice" }, limits: [limit(pool, "5h", 5 * HOUR, 0.64, T0 + HOUR)] },
      { provider: pool, observedAt: T0 - 30_000, stale: true, metadata: { ...metadata, accountId: "bob" }, limits: [] },
      { provider: pool, observedAt: T0 - 30_000, error: failed, metadata: { ...metadata, accountId: "carol" }, limits: [] },
    ],
    resolve: (provider) => provider,
  };
  await createSession({ clock, omp, file, models: [OPUS], sources }).start();
  const notes = readCache(file).providers[pool].details.filter((row) => row.kind === "stale" || row.kind === "error");
  // Both run past one row of the card (the stale one has a `;` right where a row used to end).
  assert.deepEqual(notes, [
    { text: "Stale Keeper snapshot: Keeper hasn't refreshed this quota recently; turn on its scheduled quota refresh", kind: "stale", account: "bob" },
    { text: failed, kind: "error", account: "carol" },
  ]);
});

test("a failed rename is retried once and never leaves the temporary file", async (t) => {
  for (const failures of [1, 2]) {
    const clock = createClock();
    const omp = createOmp(clock);
    omp.auto = (call) => call.reply(claudeUsage(T0, 0.5, 0.5));
    const { file, list } = await cacheDir(t);
    let renames = 0;
    const fs = {
      ...nodeFs,
      renameSync(from, to) {
        renames++;
        if (renames <= failures) throw Object.assign(new Error("EPERM: file in use"), { code: "EPERM" });
        return nodeFs.renameSync(from, to);
      },
    };
    await createSession({ clock, omp, file, models: [OPUS], fs }).start();
    assert.deepEqual((await list()).filter((name) => name.endsWith(".tmp")), [], `no temporary file after ${failures} failure(s)`);
    if (failures === 1) {
      assert.equal(renames, 2);
      assert.equal(readCache(file).schema, 2);
    } else {
      assert.equal(nodeFs.existsSync(file), false);
      // The next poll writes it.
      await clock.advance(MINUTE);
      assert.equal(readCache(file).schema, 2);
    }
  }
});

test("a window whose reset time has passed reads reset, not its old percent", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  omp.auto = (call) => call.reply({
    reports: [{
      provider: "anthropic",
      metadata: { email: "solo@example.com" },
      limits: [limit("anthropic", "5h", 5 * HOUR, 0.05, T0 - MINUTE), limit("anthropic", "7d", 7 * DAY, 0.4, T0 + DAY)],
    }],
  });
  const { file } = await cacheDir(t);
  await createSession({ clock, omp, file, models: [OPUS] }).start();
  const { line, windows } = readCache(file).providers.anthropic;
  assert.match(line, /^Claude 5h reset · 7d /);
  assert.doesNotMatch(line, /soon/);
  assert.deepEqual(percents(line), ["40"]);
  assert.equal(windows[0].resetsAt, T0 - MINUTE);
});

test("a time that gives back only part of a window isn't its reset", async (t) => {
  for (const [provider, windowId, durationMs, resetLabel] of [["synthetic", "7d", 7 * DAY, "regen"], ["umans", "5h", 5 * HOUR, "tick"]]) {
    const clock = createClock();
    const omp = createOmp(clock);
    const window = limit(provider, windowId, durationMs, 0.18, T0 + 4 * MINUTE);
    window.window.resetLabel = resetLabel;
    omp.auto = (call) => call.reply({ reports: [{ provider, metadata: {}, limits: [window] }] });
    const { file } = await cacheDir(t);
    await createSession({ clock, omp, file, models: [{ provider, id: "model", name: "Model" }] }).start();
    const read = () => readCache(file).providers[provider];
    assert.match(read().line, / 18% left$/, `${provider}: no countdown`);
    assert.equal(read().windows[0].resetsAt, undefined, `${provider}: nor a reset time for the card, its pace and the alerts`);
    // the time passes: what's left is still what's left
    await clock.advance(6 * MINUTE);
    assert.match(read().line, / 18% left$/, `${provider}: not reset`);
  }
});

test("percents round down, and anything left under 1% reads <1%", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  const used = (windowId, durationMs, fraction) => ({
    id: `anthropic:${windowId}`,
    scope: { provider: "anthropic", windowId, shared: true },
    window: { id: windowId, durationMs },
    amount: { usedFraction: fraction, unit: "percent" },
  });
  omp.auto = (call) => call.reply({
    reports: [{
      provider: "anthropic",
      metadata: { email: "solo@example.com" },
      limits: [
        limit("anthropic", "5h", 5 * HOUR, 0.004),
        limit("anthropic", "1d", DAY, 0.996),
        limit("anthropic", "7d", 7 * DAY, 0),
        used("monthly", 30 * DAY, 0.71),
      ],
    }],
  });
  const { file } = await cacheDir(t);
  await createSession({ clock, omp, file, models: [OPUS] }).start();
  const { line, windows } = readCache(file).providers.anthropic;
  assert.deepEqual(percents(line), ["<1", "99", "0", "29"]);
  assert.deepEqual(windows.map((w) => w.remaining.toFixed(3)), ["0.004", "0.996", "0.000", "0.290"]);
});

test("providers that would share a label get distinct ones, and windows name their provider", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  omp.auto = (call) => call.reply({
    reports: [
      { provider: "zai", metadata: {}, limits: [limit("zai", "5h", 5 * HOUR, 0.5)] },
      { provider: "zai-coding-plan", metadata: {}, limits: [limit("zai-coding-plan", "5h", 5 * HOUR, 0.25)] },
    ],
  });
  const { file } = await cacheDir(t);
  await createSession({ clock, omp, file, models: [{ provider: "zai", id: "glm-5", name: "GLM-5" }] }).start();
  const { providers } = readCache(file);
  assert.equal(providers.zai.label, "Zai");
  assert.equal(providers["zai-coding-plan"].label, "Zai-Coding");
  assert.match(providers["zai-coding-plan"].line, /^Zai-Coding 5h /);
  assert.deepEqual(providers["zai-coding-plan"].windows.map((w) => w.provider), ["zai-coding-plan"]);
  assert.deepEqual(providers.zai.windows.map((w) => w.provider), ["zai"]);
});

test("two models with one chip name both resolve under their provider, and the bare name under neither", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  omp.auto = (call) => call.reply({
    reports: [
      { provider: "openai", metadata: {}, limits: [limit("openai", "5h", 5 * HOUR, 0.9)] },
      { provider: "openai-codex", metadata: {}, limits: [limit("openai-codex", "5h", 5 * HOUR, 0.1)] },
    ],
  });
  const { file } = await cacheDir(t);
  const models = [{ provider: "openai", id: "gpt-5", name: "GPT-5" }, { provider: "openai-codex", id: "gpt-5", name: "GPT-5" }];
  await createSession({ clock, omp, file, models }).start();
  const cache = readCache(file);
  assert.deepEqual(percents(cache.models["openai/GPT-5"].line), ["90"]);
  assert.deepEqual(percents(cache.models["openai-codex/GPT-5"].line), ["10"]);
  // A reader that knows only the chip name keeps omp's status instead of showing the other model's numbers.
  assert.equal(cache.models["GPT-5"], null);
});

test("a clash is keyed by the provider each line is drawn from, as its status names it", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  omp.auto = (call) => call.reply({
    reports: [{ provider: "openai-codex", metadata: {}, limits: [limit("openai-codex", "5h", 5 * HOUR, 0.9)] }],
  });
  const pool = "cpa:pool:openai-codex";
  const sources = {
    poll: async () => [{
      provider: pool,
      observedAt: T0,
      metadata: { sourceId: "pool", sourceType: "cpa", baseProvider: "openai-codex", accountId: "seat" },
      limits: [limit(pool, "5h", 5 * HOUR, 0.25)],
    }],
    resolve: (provider, bare) => (provider === "proxy" || bare === "gpt-5-pool" ? pool : provider),
  };
  const { file } = await cacheDir(t);
  // Native Codex, a Codex model sent to the pool, and a proxy model sent to the same pool: all read "GPT-5".
  const models = [
    { provider: "openai-codex", id: "gpt-5", name: "GPT-5" },
    { provider: "openai-codex", id: "gpt-5-pool", name: "GPT-5" },
    { provider: "proxy", id: "gpt-5", name: "GPT-5" },
  ];
  await createSession({ clock, omp, file, models, sources }).start();
  const cache = readCache(file);
  assert.equal(cache.models["GPT-5"], null);
  assert.match(cache.models["openai-codex/GPT-5"].line, /^Codex 5h .*90% left/);
  assert.match(cache.models[`${pool}/GPT-5`].line, /^Codex@pool 5h .*25% left/);
  assert.equal(cache.models["proxy/GPT-5"], undefined);
});

test("a session that lists fewer models keeps another session's clash", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  omp.auto = (call) => call.reply({
    reports: [{ provider: "openai-codex", metadata: {}, limits: [limit("openai-codex", "5h", 5 * HOUR, 0.9)] }],
  });
  const pool = "cpa:pool:openai-codex";
  const sources = {
    poll: async () => [{
      provider: pool,
      observedAt: clock.now(),
      metadata: { sourceId: "pool", sourceType: "cpa", baseProvider: "openai-codex", accountId: "seat" },
      limits: [limit(pool, "5h", 5 * HOUR, 0.25)],
    }],
    resolve: (provider) => (provider === "proxy" ? pool : provider),
  };
  const { file } = await cacheDir(t);
  const native = { provider: "openai-codex", id: "gpt-5", name: "GPT-5" };
  const proxy = { provider: "proxy", id: "gpt-5", name: "GPT-5" };
  // A lists both and polls the pool; B (another project's config) lists only the native one and has no sources.
  await createSession({ clock, omp, file, models: [native, proxy], sources }).start();
  await clock.advance(2 * MINUTE);
  await createSession({ clock, omp, file, models: [native] }).start();
  const cache = readCache(file);
  assert.equal(cache.models["GPT-5"], null);
  assert.match(cache.models["openai-codex/GPT-5"].line, /90% left/);
  assert.equal(cache.models["openai-codex/GPT-5"].observedAt, T0 + 2 * MINUTE);
  assert.match(cache.models[`${pool}/GPT-5`].line, /25% left/);
  assert.match(cache.providers[pool].line, /25% left/);
});

test("the cache lists each line's windows with their numbers", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  omp.auto = (call) => call.reply(claudeUsage(T0, 0.4567, 0.9));
  const { file } = await cacheDir(t);
  await createSession({ clock, omp, file, models: [OPUS] }).start();
  const cache = readCache(file);
  assert.equal(cache.schema, 2);
  assert.equal(cache.generatedAt, T0);
  assert.equal(cache.fetchedAt, T0);
  assert.deepEqual(cache.providers.anthropic.windows, [
    { provider: "anthropic", key: "5h", label: "5h", remaining: 0.4567, resetsAt: T0 + 2 * HOUR, windowMs: 5 * HOUR, text: "5h ████░░░░ 45% left (2h)" },
    { provider: "anthropic", key: "7d", label: "7d", remaining: 0.9, resetsAt: T0 + 3 * DAY, windowMs: 7 * DAY, text: "7d ███████░ 90% left (3d)" },
  ]);
  assert.deepEqual(cache.models["Opus 5.5"].windows, cache.providers.anthropic.windows);
  assert.equal(cache.models["Opus 5.5"].observedAt, T0);
  assert.equal(cache.providers.anthropic.line, "Claude 5h ████░░░░ 45% left (2h) · 7d ███████░ 90% left (3d)");
});

test("a window omp reports with no length is left out", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  // as omp 19.5 reports Codex's second window when Codex's API gives it a length of 0
  const timeless = { id: "openai-codex:secondary", label: "1 hour", scope: { provider: "openai-codex", windowId: "1h", shared: true }, window: { id: "1h", label: "1 hour", durationMs: 0 }, amount: { unit: "percent", usedFraction: 0, remainingFraction: 1 } };
  const report = { provider: "openai-codex", metadata: { email: "solo@example.com" }, limits: [limit("openai-codex", "7d", 7 * DAY, 0.99, T0 + 3 * DAY), timeless] };
  omp.auto = (call) => call.reply({ reports: [report] });
  const { file } = await cacheDir(t);
  await createSession({ clock, omp, file, models: [OPUS] }).start();
  const codex = readCache(file).providers["openai-codex"];
  assert.deepEqual(codex.windows.map((w) => w.key), ["7d"]);
  assert.doesNotMatch(codex.line, /1h/);
});

test("a saved reset past its expiry counts nowhere, also from a source that doesn't say what it clears", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  const credit = (expiresAt) => ({ title: "Claude limit reset", remainingCount: 1, status: "available", expiresAt: new Date(expiresAt).toISOString() });
  const usage = (credits) => ({
    reports: [{ provider: "anthropic", metadata: { email: "solo@example.com" }, limits: [limit("anthropic", "7d", 7 * DAY, 0.37, T0 + 3 * DAY)], resetCredits: { availableCount: credits.length, credits } }],
  });
  const { file } = await cacheDir(t);
  omp.auto = (call) => call.reply(usage([credit(T0 - MINUTE), credit(T0 + 2 * HOUR)]));
  await createSession({ clock, omp, file, models: [OPUS] }).start();
  assert.equal(readCache(file).providers.anthropic.line, "Claude 7d ███░░░░░ 37% left (3d) (!1 - 2h left)");
  const { file: only } = await cacheDir(t);
  omp.auto = (call) => call.reply(usage([credit(T0 - MINUTE)]));
  await createSession({ clock, omp, file: only, models: [OPUS] }).start();
  assert.equal(readCache(only).providers.anthropic.line, "Claude 7d ███░░░░░ 37% left (3d)");
});

test("a window only some models have is in its provider's entry, whatever models the session lists", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  const spark = { ...limit("openai-codex", "5h", 5 * HOUR, 0.03, T0 + HOUR), id: "openai-codex:5h:spark", scope: { provider: "openai-codex", modelId: "gpt-5.3-codex-spark", windowId: "5h", tier: "spark", shared: true } };
  omp.auto = (call) => call.reply({ reports: [{ provider: "openai-codex", metadata: { planType: "pro" }, limits: [limit("openai-codex", "5h", 5 * HOUR, 0.52, T0 + 2 * HOUR), spark] }] });
  const { file } = await cacheDir(t);
  await createSession({ clock, omp, file, models: [CODEX] }).start();
  const codex = readCache(file).providers["openai-codex"];
  assert.equal(codex.line, "Codex 5h ████░░░░ 52% left (2h)", "the line counts toward every model");
  assert.deepEqual(codex.modelWindows.map((w) => [w.label, w.remaining, w.text]), [["Spark 5h", 0.03, "Spark 5h ░░░░░░░░ 3% left (1h)"]]);
});

test("a saved reset already expired when fetched counts nowhere, whatever its status says", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  const credit = (expiresAt) => ({ title: "Claude limit reset", remainingCount: 1, status: "available", clears: ["anthropic:7d"], expiresAt: new Date(expiresAt).toISOString() });
  const usage = (credits) => ({
    reports: [{ provider: "anthropic", metadata: { email: "solo@example.com" }, limits: [limit("anthropic", "7d", 7 * DAY, 0.37, T0 + 3 * DAY)], resetCredits: { availableCount: credits.length, credits } }],
  });
  const { file } = await cacheDir(t);
  omp.auto = (call) => call.reply(usage([credit(T0 - MINUTE), credit(T0 + 2 * HOUR)]));
  await createSession({ clock, omp, file, models: [OPUS] }).start();
  const claude = readCache(file).providers.anthropic;
  assert.equal(claude.line, "Claude 7d ███░░░░░ 37% left (3d) (!1 - 2h left)");
  assert.deepEqual(claude.resets, [{ expiresAt: T0 + 2 * HOUR, count: 1, window: "7d" }]);
});

test("a window that comes without its length is labeled by its id", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  // CPA names a Codex window that came without `limit_window_seconds` by its role; spaces in an id become dashes
  const bare = (windowId, left) => ({ ...limit("openai-codex", windowId, undefined, left, T0 + HOUR), id: `openai-codex:${windowId}` });
  const report = { provider: "openai-codex", metadata: { planType: "pro" }, limits: [limit("openai-codex", "7d", 7 * DAY, 0.82, T0 + 2 * DAY), bare("primary", 0.04), bare("Burst Pool", 0.5), bare("2w", 0.6)] };
  omp.auto = (call) => call.reply({ reports: [report] });
  const { file } = await cacheDir(t);
  await createSession({ clock, omp, file, models: [CODEX] }).start();
  const codex = readCache(file).providers["openai-codex"];
  assert.deepEqual(codex.windows.map((w) => w.label), ["7d", "primary", "Burst-Pool", "2w"]);
  assert.equal(codex.line, "Codex 7d ███████░ 82% left (2d) · primary ░░░░░░░░ 4% left (1h) · Burst-Pool ████░░░░ 50% left (1h) · 2w █████░░░ 60% left (1h)");
});

test("a source that lists only some of its saved resets counts the rest, undated, and none past its date", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  // as CPA lists Codex's credits: only those with an expiry date, beside the count of all of them
  const credit = (expiresAt) => ({ status: "available", expiresAt: new Date(expiresAt).toISOString() });
  const usage = (availableCount, credits) => ({
    reports: [{ provider: "openai-codex", metadata: { planType: "pro" }, limits: [limit("openai-codex", "7d", 7 * DAY, 0.82, T0 + 2 * DAY)], resetCredits: { availableCount, credits } }],
  });
  const line = async (availableCount, credits) => {
    const { file } = await cacheDir(t);
    omp.auto = (call) => call.reply(usage(availableCount, credits));
    await createSession({ clock, omp, file, models: [CODEX] }).start();
    return readCache(file).providers["openai-codex"];
  };
  const partial = await line(2, [credit(T0 + 60 * HOUR)]);
  assert.equal(partial.line, "Codex 7d ███████░ 82% left (2d) (!2 - 2d 12h left)", "one dated, one not");
  assert.deepEqual(partial.resets, [{ expiresAt: T0 + 60 * HOUR, count: 1, window: "7d" }], "the dated one's expiry");
  assert.equal((await line(2, [credit(T0 + 40 * HOUR), credit(T0 + 60 * HOUR)])).line, "Codex 7d ███████░ 82% left (2d) (!2 - 1d 16h left)", "both dated");
  assert.equal((await line(2, [credit(T0 - MINUTE), credit(T0 + 60 * HOUR)])).line, "Codex 7d ███████░ 82% left (2d) (!1 - 2d 12h left)", "a dated one expired");
  assert.equal((await line(2, [credit(T0 - MINUTE)])).line, "Codex 7d ███████░ 82% left (2d) (+1)", "a dated one expired, one not dated");
});

test("the saved resets of a window only some models have are in its provider's entry", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  const opusWeek = { ...limit("anthropic", "7d", 7 * DAY, 0.51, T0 + DAY), id: "anthropic:7d:model", scope: { provider: "anthropic", modelId: "claude-opus-5-5", windowId: "7d", tier: "opus", shared: true } };
  const credit = (expiresAt) => ({ title: "Claude reset", status: "available", remainingCount: 1, clears: ["anthropic:7d:model"], expiresAt: new Date(expiresAt).toISOString() });
  omp.auto = (call) => call.reply({
    reports: [{ provider: "anthropic", metadata: { email: "solo@example.com" }, limits: [limit("anthropic", "5h", 5 * HOUR, 0.72, T0 + 2 * HOUR), opusWeek], resetCredits: { availableCount: 2, credits: [credit(T0 + MINUTE), credit(T0 + 23 * HOUR)] } }],
  });
  const { file } = await cacheDir(t);
  await createSession({ clock, omp, file, models: [SONNET] }).start();
  const claude = readCache(file).providers.anthropic;
  assert.deepEqual(claude.modelWindows.map((w) => w.text), ["Opus 7d ████░░░░ 51% left (1d) (!2 - 1m left)"]);
  assert.deepEqual(claude.resets, [
    { expiresAt: T0 + MINUTE, count: 1, window: "Opus 7d" },
    { expiresAt: T0 + 23 * HOUR, count: 1, window: "Opus 7d" },
  ]);
});

test("a window whose reset has passed carries no estimates from its old numbers", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  omp.auto = (call) => call.fail();
  const { file } = await cacheDir(t);
  const pool = "keeper:dashboard:anthropic";
  const metered = (windowId, ms, left, resetsAt, tokens) => ({ ...limit(pool, windowId, ms, left, resetsAt), usage: { tokens, cost: 18.4, currency: "USD" }, estimateEligible: true });
  const sources = {
    poll: async () => [{
      provider: pool,
      observedAt: T0 - 2 * MINUTE,
      metadata: { sourceId: "dashboard", sourceType: "keeper", baseProvider: "anthropic", accountId: "a", email: "alice@acme.io" },
      limits: [metered("5h", 5 * HOUR, 0.64, T0 - MINUTE, 1_210_000), metered("7d", 7 * DAY, 0.41, T0 + 3 * DAY, 18_600_000)],
    }],
    resolve: (provider) => provider,
  };
  await createSession({ clock, omp, file, models: [OPUS], sources }).start();
  const estimates = readCache(file).providers[pool].details.filter((row) => row.kind?.endsWith("-estimate")).map((row) => row.window);
  assert.ok(estimates.length > 0, "the running window's");
  assert.ok(estimates.every((window) => window === "7d"), "none for the 5-hour window that has started over");
});

test("saved resets of a second window that draws no meter stay a count in the details, never on that window", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  omp.auto = (call) => call.reply({ reports: [] });
  const pool = "cpa:proxy:openai-codex";
  // CPA's secondary window with a reset time and `allowed`, but neither a length nor a share: no meter to show
  const secondary = { id: "openai-codex:secondary", scope: { windowId: "secondary" }, window: { id: "secondary", resetsAt: T0 + 60 * HOUR }, amount: {}, allowed: true };
  const sources = {
    poll: async () => [{
      provider: pool,
      observedAt: T0,
      metadata: { sourceId: "proxy", sourceType: "cpa", baseProvider: "openai-codex", accountId: "cx" },
      limits: [limit(pool, "5h", 5 * HOUR, 0.04, T0 + HOUR), secondary],
      resetCredits: { availableCount: 2, credits: [{ status: "available", expiresAt: new Date(T0 + 2 * HOUR).toISOString() }] },
    }],
    resolve: (provider) => provider,
  };
  const { file } = await cacheDir(t);
  await createSession({ clock, omp, file, models: [CODEX], sources }).start();
  const codex = readCache(file).providers[pool];
  assert.equal(codex.line, "Codex@proxy 5h ░░░░░░░░ 4% left (1h)");
  assert.deepEqual(codex.resets, [], "no expiry on a window nothing shows");
  assert.ok(codex.details.some((row) => row.text === "Reported saved reset credits: 2"), "the count, in the details");
});

test("one saved reset that clears the general weekly window and a model's counts once, on the general one", async (t) => {
  const clock = createClock();
  const omp = createOmp(clock);
  const week = limit("anthropic", "7d", 7 * DAY, 0.82, T0 + 4 * DAY);
  const opusWeek = { ...limit("anthropic", "7d", 7 * DAY, 0.42, T0 + DAY), id: "anthropic:7d:model", scope: { provider: "anthropic", modelId: "claude-opus-5-5", windowId: "7d", tier: "opus", shared: true } };
  const credit = { title: "Claude reset", status: "available", remainingCount: 1, clears: ["anthropic:7d", "anthropic:7d:model"], expiresAt: new Date(T0 + HOUR).toISOString() };
  omp.auto = (call) => call.reply({ reports: [{ provider: "anthropic", metadata: { email: "solo@example.com" }, limits: [week, opusWeek], resetCredits: { availableCount: 1, credits: [credit] } }] });
  const { file } = await cacheDir(t);
  await createSession({ clock, omp, file, models: [OPUS, SONNET] }).start();
  const cache = readCache(file);
  const claude = cache.providers.anthropic;
  assert.equal(claude.line, "Claude 7d ███████░ 82% left (4d) (!1 - 1h left)");
  assert.deepEqual(claude.modelWindows.map((w) => w.text), ["Opus 7d ███░░░░░ 42% left (1d)"]);
  assert.deepEqual(claude.resets, [{ expiresAt: T0 + HOUR, count: 1, window: "7d" }]);
  assert.equal(cache.models["Opus 5.5"].line, "Claude 7d ███████░ 82% left (4d) (!1 - 1h left) · Opus 7d ███░░░░░ 42% left (1d)");
  assert.equal(cache.models["Opus 5.5"].resets.length, 1);
});
