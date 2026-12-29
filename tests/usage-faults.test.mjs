// Faults of omp/extensions/usage-remaining.js, unchanged since 1.2.3. Copy into `tests/` and run
// `node --test tests/faults.test.mjs`: each fails on 1.3.0 and passes with fix.diff.
// Sessions get the empty sources omp gives them; the harness's own `sources = null` keeps an idle session from ever
// writing again, which hides the third one.
import assert from "node:assert/strict";
import { execFile as nodeExecFile } from "node:child_process";
import { writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { createUsageSources } from "../omp/extensions/usage-sources/index.js";
import { DAY, HOUR, MINUTE, OPUS, SONNET, T0, cacheDir, createClock, createOmp, createSession, limit, percents, readCache } from "./fixtures/harness.mjs";

const account = (email, fetchedAt, left) => ({ provider: "anthropic", fetchedAt, metadata: { email }, limits: [limit("anthropic", "7d", 7 * DAY, left, T0 + 3 * DAY)] });
const open = (clock, omp, file, models = [OPUS]) => createSession({ clock, omp, file, models, sources: createUsageSources({}, { now: clock.now }) });
const shown = (file) => percents(readCache(file).providers.anthropic.line);

for (const [name, restart] of [["a running session", false], ["a session started afterwards", true]]) {
  test(`the clock ran 5 h ahead and is set right: ${name} goes on updating`, async (t) => {
    const base = createClock(), state = { ahead: 5 * HOUR }, clock = { ...base, now: () => base.now() + state.ahead };
    const omp = createOmp(clock), { file } = await cacheDir(t);
    let left = 0.9;
    omp.auto = (call) => call.reply({ reports: [account("a@x.io", call.startedAt, left)] });
    await open(clock, omp, file).start();
    state.ahead = 0;
    left = 0.3;
    if (restart) {
      base.timers.clear();
      await open(clock, omp, file).start();
    }
    await base.advance(HOUR);
    assert.deepEqual(shown(file), ["30"], "an hour later");
  });
}

test("an account omp can't refresh doesn't make the others' fresh numbers old", async (t) => {
  const clock = createClock(), omp = createOmp(clock), { file } = await cacheDir(t);
  omp.auto = (call) => call.reply({ reports: [account("stuck@x.io", T0 - MINUTE, 0.5), account("bob@x.io", call.startedAt, 0.4)] });
  await open(clock, omp, file).start();
  await clock.advance(31 * MINUTE);
  const age = (clock.now() - readCache(file).providers.anthropic.observedAt) / MINUTE;
  assert.ok(age <= 30, `Claude's entry is ${age} minutes old: past 30 the plugin leaves all of it out`);
});

test("an idle session doesn't put older numbers back", async (t) => {
  const clock = createClock(), omp = createOmp(clock), { file } = await cacheDir(t);
  omp.auto = (call) => call.reply({ reports: [account("stuck@x.io", T0 - MINUTE, 0.5), account("bob@x.io", call.startedAt, 0.9 - (call.startedAt - T0) / HOUR)] });
  await open(clock, omp, file).start();
  await clock.advance(20_000);
  await open(clock, omp, file).start();
  const bob = [];
  for (let i = 0; i < 24; i++) {
    await clock.advance(30_000);
    bob.push(Number(shown(file).at(-1)));
  }
  assert.deepEqual(bob, [...bob].sort((a, b) => b - a), "bob's share only goes down");
});

test("omp's start doesn't wait for a slow fetch", async (t) => {
  const clock = createClock(), omp = createOmp(clock), { file } = await cacheDir(t); // `omp usage` never answers
  const started = open(clock, omp, file).start().then(() => true);
  assert.ok(await Promise.race([started, new Promise((r) => setTimeout(r, 2000, false))]), "session_start's handler still waits after 2 s");
});

test("an idle session's own status follows the usage another session fetches", async (t) => {
  const clock = createClock(), omp = createOmp(clock), { file } = await cacheDir(t);
  let left = 0.9;
  omp.auto = (call) => call.reply({ reports: [account("a@x.io", call.startedAt, left)] });
  await open(clock, omp, file).start();
  await clock.advance(20_000);
  const idle = open(clock, omp, file);
  await idle.start();
  for (let i = 0; i < 60; i++) {
    left = 0.8 - i / 100;
    await clock.advance(MINUTE);
  }
  // (a percent a minute: at most 25 minutes behind, OWN_FRESH_MS)
  const behind = Number(percents(idle.statuses.at(-1))[0]) - Number(shown(file)[0]);
  assert.ok(behind <= 26, `an hour later: ${idle.statuses.at(-1)}, the file: ${shown(file)}% left`);
});

test("a model only one session lists keeps its entry while another session writes", async (t) => {
  const clock = createClock(), omp = createOmp(clock), { file } = await cacheDir(t);
  omp.auto = (call) => call.reply({ reports: [account("a@x.io", call.startedAt, 0.9 - (call.startedAt - T0) / (4 * HOUR))] });
  await open(clock, omp, file).start();
  await clock.advance(20_000);
  await open(clock, omp, file, [SONNET, OPUS]).start();
  const there = [];
  for (let i = 0; i < 60; i++) {
    await clock.advance(10_000);
    there.push(readCache(file).models["Sonnet 5"] ? 1 : 0);
  }
  assert.ok(!there.includes(0), `Sonnet 5 in the file, every 10 s: ${there.join("")}`);
});

test("omp usage's answer for 800 accounts is read", async (t) => {
  const clock = createClock(), { dir, file } = await cacheDir(t);
  const print = join(dir, "print.cjs"), reports = Array.from({ length: 800 }, (_, i) => account(`user${i}@example.com`, T0, 0.5));
  for (const report of reports) report.limits = [1, 2, 3].flatMap(() => report.limits);
  writeFileSync(join(dir, "usage.json"), JSON.stringify({ reports }, null, 2));
  writeFileSync(print, `process.stdout.write(require("node:fs").readFileSync(${JSON.stringify(join(dir, "usage.json"))}, "utf8"));`);
  let code;
  const execFile = (_file, _args, options, cb) => nodeExecFile(process.execPath, [print], options, (err, ...rest) => { code = err?.code; cb(err, ...rest); });
  await open(clock, { execFile }, file).start();
  assert.equal(code, undefined, "the answer is dropped");
});
