#!/usr/bin/env node
// The plugin's headless smoke matrix: real Tern (`tern serve`), a real omp in an agent pane, and fixture caches, in a
// throwaway profile (see lib.mjs). Usage: node tests/smoke/matrix.mjs [OUT_DIR] [--only name,name]
// Writes OUT_DIR/results.json and OUT_DIR/results.md (PASS/FAIL per check, with what was seen) and keeps the
// screenshots in OUT_DIR/profile/shots/serve. Needs Windows, tern.com on PATH and Tern's own omp.
import { existsSync, readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import * as F from "./fixtures.mjs";
import { crop, DEFAULT_STATUS, pluginLog, Profile, redact, Serve, sleep, unlike, waitFor } from "./lib.mjs";

const args = process.argv.slice(2);
const onlyAt = args.indexOf("--only");
const only = onlyAt >= 0 ? new Set(args[onlyAt + 1].split(",")) : null;
const outDir = args.find((a, i) => !a.startsWith("--") && !(onlyAt >= 0 && i === onlyAt + 1)) ?? join(tmpdir(), "ompu-smoke");
mkdirSync(outDir, { recursive: true });

const HOST_SEL = ".tn-pane.on .sf-col[data-role^='omp.editor'] > .sf-row[data-role='omp.composer.chips']";
const EDITOR_SEL = ".tn-pane.on .sf-col[data-role^='omp.editor']";
const results = [];
// The overlay's heartbeat keeps omp redrawing: since Tern 0.9.36 / omp 19.2.1 a headless window runs plugin timers only
// while something in it changes, so an idle omp pane would freeze the line between steps.
const profile = new Profile(join(outDir, "profile")).prepare({}, { beatMs: 250 });
const a = new Serve(profile, Number(process.env.SMOKE_PORT_A ?? 47993), "a");

function record(name, pass, seen, evidence = []) {
  const entry = { name, result: pass === null ? "BLOCKED" : pass ? "PASS" : "FAIL", seen: redact(seen), evidence };
  results.push(entry);
  console.log(`${entry.result.padEnd(7)} ${name}\n        ${entry.seen.replaceAll("\n", "\n        ")}`);
}

// Writes `doc` and waits until the line satisfies `test(view)`; returns the view, or null after `timeout`.
async function show(doc, test, timeout = 40_000) {
  if (doc !== undefined) profile.writeCache(doc);
  return waitFor(() => {
    const view = profile.view();
    return view.line && test(view) ? view : null;
  }, timeout, 250);
}

// Waits until the line satisfies `test(view)` after a setting changed: one written to kv.json shows once the plugin
// polls, and a headless window runs its timers only when something in it changes, so a new status each try has omp
// redraw (as the pace checks do). The view, or null.
let nudges = 0;
async function drawn(test) {
  for (let i = 0; i < 9; i += 1) {
    nudges += 1;
    profile.setStatus(nudges % 2 ? DEFAULT_STATUS.replace("33%", "34%") : DEFAULT_STATUS);
    const view = await show(undefined, test, 5_000);
    if (view) return view;
  }
  return null;
}

// A screenshot of the composer (hovered: with its card), cropped to it; the crop's path, else the shot's.
async function snap(name, hover = false) {
  if (hover) {
    a.ctl("hover", HOST_SEL);
    await sleep(1600);
  } else {
    a.ctl("move", 5, 5);
    await sleep(400);
  }
  const png = a.shot(name);
  const editor = a.tree(EDITOR_SEL)[0];
  const above = hover ? 440 : 40;
  const box = editor ? [editor.rect[0], editor.rect[1] - above, editor.rect[2], above + 60] : null;
  return crop(png, box) ?? png;
}

const scenarios = {};

scenarios.freshness = async () => {
  const now = Date.now();
  const fresh = await show(F.doc(now, { observed: now - 60_000 }), (v) => v.line.includes("62% left") && !v.dim);
  const shots = [await snap("fresh", true)];
  const t = Date.now();
  // the start of the minute that reads `11m`, so it still does when `show` gives up
  const dim = await show(F.doc(t, { observed: t - 10 * F.M - 35_000 }), (v) => v.line.includes("62% left") && v.dim && v.card?.includes("as of 11m ago"));
  shots.push(await snap("dim-11m", true));
  const t2 = Date.now();
  const fallback = await show(F.doc(t2, { observed: t2 - 31 * F.M }), (v) => v.line.includes("33% left"));
  shots.push(await snap("fallback-31m"));
  const t3 = Date.now();
  const back = await show(F.doc(t3, { observed: t3 - 30_000 }), (v) => v.line.includes("62% left") && !v.dim);
  record(
    "fresh → 10-min dim → 30-min fallback → recovery",
    Boolean(fresh && dim && fallback && back),
    [
      `fresh: ${fresh?.line ?? "not seen"}`,
      `11 min: dim paint ${dim?.dim ?? "?"}, card age row ${dim?.card?.includes("as of 11m ago") ?? "?"}`,
      `31 min: ${fallback?.line ?? "status not shown"}`,
      `recovered: ${back?.line ?? "not seen"}`,
    ].join("\n"),
    shots
  );
};

scenarios.reset_clock = async () => {
  const clockOf = (card) => card?.match(/5-hour window[^\n]*\n\s+resets in [^·\n]+· ([^\n]+)/)?.[1] ?? null;
  // How many minutes apart two card clocks are (`5:07 AM`; `Mon 5:07 AM` when it isn't today), across midnight and
  // the week's end; null when either isn't a clock.
  const minutesApart = (x, y) => {
    const days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
    const week = 7 * 24 * 60;
    const of = (clock) => {
      const m = /^(?:(Sun|Mon|Tue|Wed|Thu|Fri|Sat) )?(\d{1,2}):(\d\d) (AM|PM)$/.exec(clock ?? "");
      if (!m) return null;
      const day = m[1] ? days.indexOf(m[1]) : new Date().getDay();
      return day * 1440 + ((Number(m[2]) % 12) + (m[4] === "PM" ? 12 : 0)) * 60 + Number(m[3]);
    };
    const [a, b] = [of(x), of(y)];
    if (a === null || b === null) return null;
    const d = Math.abs(a - b) % week;
    return Math.min(d, week - d);
  };
  const t0 = Date.now();
  const at = t0 + 2 * F.H;
  const young = await show(F.doc(t0, { observed: t0 - 60_000, claude: F.claude(t0, { in5: at - t0 }) }), (v) => clockOf(v.card) !== null && v.line.includes("62%"));
  const t1 = Date.now();
  const old = await show(F.doc(t1, { observed: t1 - 9 * F.M, claude: F.claude(t1, { in5: at - t1, r5: 0.61 }) }), (v) => v.line.includes("61%"));
  // first schema: countdowns only, counted from the write and rounded to the minute. The rewrite's countdown is
  // rounded again, so its reset lands up to 30 s either side of the first one's: the clocks may be a minute apart.
  const t2 = Date.now();
  const g = t2 - 8 * F.M;
  const v1old = await show(F.doc(g, { v1: true, written: g, claude: F.claude(g, { in5: 2 * F.H, r5: 0.6 }) }), (v) => v.line.includes("60%"));
  const t3 = Date.now();
  const v1new = await show(F.doc(t3, { v1: true, written: t3, claude: F.claude(t3, { in5: g + 2 * F.H - t3, r5: 0.59 }) }), (v) => v.line.includes("59%"));
  const clocks = [clockOf(young?.card), clockOf(old?.card), clockOf(v1old?.card), clockOf(v1new?.card)];
  const v1apart = minutesApart(clocks[2], clocks[3]);
  record(
    "reset time stays put across cache age",
    clocks.every(Boolean) && clocks[0] === clocks[1] && v1apart !== null && v1apart <= 1,
    `schema 2, observed 1 min vs 9 min ago: ${clocks[0]} / ${clocks[1]}\nschema 1, written 8 min ago vs rewritten now (same reset, countdowns to the minute: ±1 min): ${clocks[2]} / ${clocks[3]} (${v1apart ?? "?"} min apart)`,
    [await snap("reset-clock", true)]
  );
};

scenarios.passed = async () => {
  const t = Date.now();
  const passed = await show(F.doc(t, { claude: F.claude(t, { in5: -5 * F.M }) }), (v) => v.line.includes("5H reset"));
  const shots = [await snap("passed-written", true)];
  const t2 = Date.now();
  profile.writeCache(F.doc(t2, { claude: F.claude(t2, { inf: 20_000 }) }));
  const before = await show(undefined, (v) => v.line.includes("FABLE 7D ━") && v.line.includes("62%"));
  const later = await show(undefined, (v) => v.line.includes("FABLE 7D reset"), 45_000);
  shots.push(await snap("passed-at-read", true));
  record(
    "passed reset reads `reset`",
    Boolean(passed && passed.card?.includes("waiting for new numbers") && before && later),
    [
      `written after the reset: ${passed?.line ?? "not seen"}`,
      `card: ${passed?.card?.split("\n").find((l) => l.includes("waiting")) ?? "no `waiting for new numbers` row"}`,
      `passing 20 s after the write: ${later ? `after ~${Math.round((Date.now() - t2) / 1000)} s: ${later.line}` : "never read `reset`"}`,
    ].join("\n"),
    shots
  );
};

scenarios.pace = async () => {
  const t = Date.now();
  const rows = (view) => (view?.card ?? "").split("\n").filter((l) => l.includes("× pace")).map((l) => l.trim());
  // A step's outcome: how long the card took to get there, else what it still shows. An idle headless window runs
  // no plugin timers (lib.mjs demoStatus), so while a step waits it gives omp a new status to draw every 5 s, which
  // lets the next poll run (a poll that reads a new cache draws it on the poll after). The line is drawn from the
  // cache either way: its 5h window reads 20%, which no status here says.
  let nudges = 0;
  const step = async (kv, test) => {
    profile.writeKv(kv);
    const t0 = Date.now();
    let view = null;
    for (let i = 0; i < 9 && !view; i += 1) {
      nudges += 1;
      profile.setStatus(nudges % 2 ? DEFAULT_STATUS.replace("33%", "34%") : DEFAULT_STATUS);
      view = await show(undefined, (v) => v.line.includes("20%") && test(v), 5_000);
    }
    const now = rows(view ?? profile.view()).join(" | ") || "no pace row";
    return { ok: Boolean(view), text: view ? `after ${((Date.now() - t0) / 1000).toFixed(1)} s: ${now}` : `never; the card still shows: ${now}` };
  };
  const none = (v) => Boolean(v.card) && rows(v).length === 0;
  const one = (v) => rows(v).length === 1 && rows(v)[0].includes("empty ~");
  // 5h runs ahead (80% used, 3h of 5h gone); 7d and Fable 7d last past their resets
  profile.writeCache(F.doc(t, { claude: F.claude(t, { r5: 0.2, in5: 2 * F.H, r7: 0.8, in7: 3.5 * F.D }) }));
  const ahead = await step({}, one);
  const shots = [await snap("pace-ahead", true)];
  // the on/off setting from before the three choices still counts while no choice is stored
  const before = await step({ "omp-usage.show-pace": false }, none);
  const always = await step({ "omp-usage.pace": "always" }, (v) => rows(v).length === 3 && v.card.includes("0.4× pace · ~60% left at reset"));
  shots.push(await snap("pace-always", true));
  const off = await step({ "omp-usage.pace": "off", "omp-usage.show-pace": undefined }, none);
  shots.push(await snap("pace-off", true));
  const back = await step({ "omp-usage.pace": "ahead" }, one);
  profile.writeKv({ "omp-usage.pace": undefined });
  profile.setStatus(DEFAULT_STATUS);
  record(
    "Show pace Off / When ahead / Always each redraw the card",
    Boolean(ahead.ok && before.ok && always.ok && off.ok && back.ok),
    [
      `nothing stored (When ahead): ${ahead.text}`,
      `the old on/off setting, off, with no choice stored: ${before.text}`,
      `Always, over the old setting: ${always.text}`,
      `Off: ${off.text}`,
      `When ahead: ${back.text}`,
    ].join("\n"),
    shots
  );
};

scenarios.card_rows = async () => {
  const t = Date.now();
  const accounts = [];
  const windows = [];
  for (let i = 1; i <= 10; i += 1) {
    const name = `acct${i}`;
    accounts.push(name);
    windows.push(F.win({ label: `${name} 5h`, key: "5h", ms: 5 * F.H, r: 0.5 + i / 100, at: t + 2 * F.H, account: name }));
    windows.push(F.win({ label: `${name} 7d`, key: "7d", ms: 7 * F.D, r: 0.3 + i / 100, at: t + 3 * F.D, account: name }));
  }
  const doc = F.doc(t);
  doc.providers.anthropic = F.provider("anthropic", "Claude", windows, t, { accounts });
  for (const chip of Object.keys(doc.models)) doc.models[chip] = F.model("anthropic", "Claude", windows, t);
  profile.writeKv({ "omp-usage.card-rows": 50 });
  const tall = await show(doc, (v) => (v.card?.match(/\n/g)?.length ?? 0) > 30, 30_000);
  const shots = [await snap("card-rows-50", true)];
  const tallRows = tall?.card?.split("\n").length ?? 0;
  profile.writeKv({ "omp-usage.card-rows": 16 });
  const t0 = Date.now();
  const short = await show(undefined, (v) => v.card && v.card.split("\n").length <= 17, 20_000);
  shots.push(await snap("card-rows-16", true));
  profile.writeKv({ "omp-usage.card-rows": undefined });
  record(
    "card height change alone redraws the card",
    Boolean(tall && short),
    `50 rows: card ${tallRows} rows; 16 rows (only the setting changed): ${short ? `${short.card.split("\n").length} rows after ${((Date.now() - t0) / 1000).toFixed(1)} s` : "card never shrank"}`,
    shots
  );
};

scenarios.combined = async () => {
  const t = Date.now();
  const alice = [
    F.win({ label: "alice 5h", key: "5h", ms: 5 * F.H, r: 0.55, at: t + 2 * F.H, account: "alice" }),
    F.win({ label: "alice 7d", key: "7d", ms: 7 * F.D, r: 0.38, at: t + 3 * F.D, account: "alice" }),
  ];
  const doc = F.doc(t);
  doc.providers.anthropic = F.provider("anthropic", "Claude", alice, t, { accounts: ["alice", "bob"] });
  profile.writeKv({ "omp-usage.mode": "all", "omp-usage.account": { anthropic: "\u0001combined" } });
  const seen = await show(doc, (v) => v.card?.includes("no current numbers for bob"));
  const shots = [await snap("combined-stale-seat", true)];
  profile.writeKv({ "omp-usage.mode": undefined, "omp-usage.account": undefined });
  // the note is the combined view's own: a row of its own, not labelled `Provider ·` as a provider-wide detail is
  const note = seen?.card?.split("\n").find((l) => l.includes("no current numbers for bob")) ?? null;
  record(
    "combined pool with a stale seat",
    Boolean(note?.trim() === "1 of 2 accounts · no current numbers for bob"),
    `line: ${seen?.line ?? "not seen"}\ncard: ${note ?? "no note"}`,
    shots
  );
};

scenarios.zai = async () => {
  const t = Date.now();
  const zai = [
    F.win({ label: "5h", ms: 5 * F.H, r: 0.72, at: t + F.H, provider: "zai" }),
    F.win({ label: "mo", key: "monthly", ms: 30 * F.D, r: 0.64, at: t + 12 * F.D, provider: "zai" }),
  ];
  const coding = [F.win({ label: "5h", ms: 5 * F.H, r: 0.18, at: t + 4 * F.H, provider: "zai-coding-plan" })];
  const doc = F.doc(t, {
    providers: {
      zai: F.provider("zai", "Zai", zai, t),
      "zai-coding-plan": F.provider("zai-coding-plan", "Zai-Coding", coding, t),
    },
  });
  profile.writeKv({ "omp-usage.mode": "selected", "omp-usage.selected": ["zai", "zai-coding-plan"] });
  const seen = await show(doc, (v) => v.line.includes("Zai-Coding"));
  const shots = [await snap("zai-vs-coding", true)];
  profile.writeKv({ "omp-usage.mode": undefined, "omp-usage.selected": undefined });
  const line = seen?.line ?? "";
  const zaiPart = line.split(" · ").find((p) => p.startsWith("Zai ")) ?? "";
  const codingPart = line.split(" · ").find((p) => p.startsWith("Zai-Coding")) ?? "";
  record(
    "zai vs zai-coding-plan stay apart",
    zaiPart.includes("72%") && zaiPart.includes("64%") && codingPart.includes("18%") && !codingPart.includes("72%"),
    `line: ${line || "not seen"}`,
    shots
  );
};

scenarios.v1 = async () => {
  const t = Date.now();
  const seen = await show(F.doc(t, { v1: true, claude: F.claude(t, { r5: 0.57, r7: 0.44 }) }), (v) => v.line.includes("57% left") && v.line.includes("44% left"));
  record("first-version cache", Boolean(seen && !seen.dim), `line: ${seen?.line ?? "not seen"}; dim: ${seen?.dim}`, [await snap("v1", false)]);
};

scenarios.oversize = async () => {
  const t = Date.now();
  await show(F.doc(t, { claude: F.claude(t, { r5: 0.62 }) }), (v) => v.line.includes("62% left"));
  const big = JSON.stringify({ ...F.doc(t, { claude: F.claude(t, { r5: 0.1 }) }), padding: "x".repeat(1100 * 1024) });
  const seen = await show(big, (v) => v.line.includes("too big"));
  await sleep(8000);
  const warnings = pluginLog(profile).filter((l) => l.includes("bytes, over the"));
  const shots = [await snap("oversize", true)];
  await show(F.doc(Date.now()), (v) => !v.line.includes("too big"));
  record(
    "oversize cache says so and keeps the last numbers",
    Boolean(seen?.line.includes("62% left") && warnings.length === 1),
    `line: ${seen?.line ?? "not seen"}\nlog warnings: ${warnings.length} (${warnings[0] ?? "none"})`,
    shots
  );
};

scenarios.model_switch = async () => {
  const t = Date.now();
  const before = await a.waitForChip();
  const claudeChips = [before, "Opus 5.5", "Fable 5.2", "Mythos 5.2"];
  // omp's chip shows a model's display name (`GPT-6 Luna` for gpt-6-luna): both spellings, so the entry is found
  const codexChips = ["GPT-6 Luna", "GPT-6-Luna", "GPT-6 Astra", "GPT-6 Sol", "GPT-6.1 Sol", "GPT-6.2 Sol", "GPT-6.2 Astra", "GPT-6.1 Terra"];
  await show(F.doc(t, { chips: claudeChips, codexChips }), (v) => v.line.startsWith("Claude"));
  a.ctl("key", "alt+p");
  // Only with omp's model picker open: text typed without it would land in the composer, and Enter would send it
  // to the model
  const picker = await waitFor(() => a.tree(".tn-pane.on .sf-layer .pk-sheet")[0] ?? null, 10_000, 250);
  if (!picker) {
    record("model switch: the line follows the chip", null, "omp's model picker didn't open on Alt+P: nothing typed");
    return;
  }
  a.ctl("type", "gpt-6-luna");
  await sleep(800);
  const t0 = Date.now();
  a.ctl("key", "enter");
  const chip = await waitFor(() => {
    const text = a.tree(".tn-pane.on [data-role='omp.composer.model']")[0]?.text;
    return text && text !== before ? text : null;
  }, 15_000, 100);
  const chipAt = Date.now();
  // as usage-remaining.js does within a second of a switch: its status names the new model's provider (with numbers
  // of its own here, so a line from the cache entry shows the entry's 91%, not the status's 50%). Until it does, the
  // wrong-provider guard keeps the line on the old status.
  profile.setStatus("Codex 5h ████░░░░ 50% left (2h) · 7d ███░░░░░ 33% left (4d)");
  // headless timers run late (lib.mjs demoStatus): the plugin's next poll can take a while
  const seen = await show(undefined, (v) => v.line.startsWith("Codex") && v.line.includes("91% left"), 40_000);
  const lineAt = Date.now();
  const shots = [await snap("model-switch", false)];
  profile.setStatus(DEFAULT_STATUS);
  record(
    "model switch: the line follows the chip",
    Boolean(chip && seen),
    `chip ${before} → ${chip ?? "unchanged"} after ${((chipAt - t0) / 1000).toFixed(1)} s; the status set to Codex's then; line followed ${seen ? `${((lineAt - chipAt) / 1000).toFixed(1)} s later, from the cache entry: ${seen.line}` : "never"}`,
    shots
  );
};

scenarios.widget = async () => {
  a.ctl("widgets", "set", "status");
  // omp Usage's segment among the Plugin segments: Tern titles a segment with the command its click runs.
  const find = () => a.tree("#widgetbar .wg-seg").find((n) => /^plugin\.omp-usage\.(panel|details)$/.test(n.title ?? "")) ?? null;
  // the segment's color, as Tern computed it (its tone): the segment and every element inside its box
  const colorOf = (node) => {
    const [x, y, w, h] = node.rect;
    const inside = (a.ctl("dump", "#widgetbar .wg-seg, #widgetbar .wg-seg *").elements ?? []).filter((e) => e.visible && e.rect[0] >= x - 1 && e.rect[1] >= y - 1 && e.rect[0] + e.rect[2] <= x + w + 1 && e.rect[1] + e.rect[3] <= y + h + 1);
    return [...new Set(inside.map((e) => e.color))].join(" / ") || null;
  };
  // Waits until the segment reads `text` ("": its gauge alone), and returns it with its color then; null if it never
  // does. An idle headless window runs no plugin timers (lib.mjs demoStatus), so each try gives omp a new status to
  // draw, which lets the next poll run.
  let nudges = 0;
  const reads = async (text) => {
    for (let i = 0; i < 8; i += 1) {
      nudges += 1;
      profile.setStatus(nudges % 2 ? DEFAULT_STATUS.replace("33%", "34%") : DEFAULT_STATUS);
      const node = await waitFor(() => {
        const seg = find();
        return seg && (seg.text ?? "") === text ? seg : null;
      }, 5_000, 300);
      if (node) return { ...node, color: colorOf(node) };
    }
    return null;
  };
  const said = (node) => (node ? `"${node.text ?? ""}", ${node.rect[2]}px wide, color ${node.color}` : `not seen; the segment reads "${find()?.text ?? ""}"`);
  // every window keeps pace (7d, the closest, at 1.08×)
  const t = Date.now();
  await show(F.doc(t), (v) => v.line.includes("62% left"));
  const calm = await reads("");
  // 8% left, but on pace (0.95×: 92% used with 4h 50m of 5h gone): Tern's own usage widgets show the share
  const t2 = Date.now();
  await show(F.doc(t2, { claude: F.claude(t2, { r5: 0.08, in5: 10 * F.M }) }), (v) => v.line.includes("8% left"));
  const low = await reads("");
  // 5h at 1.3× (80% used, 3h of 5h gone), 7d at 1.6× (80% used, half of it gone): the furthest ahead
  const t3 = Date.now();
  await show(F.doc(t3, { claude: F.claude(t3, { r5: 0.2, in5: 2 * F.H, r7: 0.2, in7: 3.5 * F.D }) }), (v) => v.line.includes("20% left"));
  const ahead = await reads("Claude 1.6× pace");
  const png = a.shot("widget-ahead");
  record(
    "widget bar: the gauge alone while windows keep pace, a warning while one runs ahead",
    Boolean(calm && low && ahead && calm.color !== ahead.color && calm.rect[2] < ahead.rect[2]),
    [`on pace: ${said(calm)}`, `8% left, on pace: ${said(low)}`, `5h at 1.3×, 7d at 1.6×: ${said(ahead)}`].join("\n"),
    [png]
  );
  profile.writeKv({ "omp-usage.pace": "off" });
  const off = await reads("");
  profile.writeKv({ "omp-usage.pace": "always" });
  const always = await reads("Claude 1.6× pace");
  profile.writeKv({ "omp-usage.pace": undefined });
  profile.setStatus(DEFAULT_STATUS);
  record(
    "widget bar follows Show pace",
    Boolean(off && always),
    [`Off: ${said(off)}`, `Always: ${said(always)}`].join("\n"),
    []
  );
};

// The omp Usage widget (Tern 0.9.61's card rows), placed in the widget bar: it names the line's lead window, its card
// draws the hover card's rows (the title, a meter per window, what the card says under it, the last row's buttons),
// its sheet parses, and with All providers its tabs show one provider at a time.
scenarios.widget_card = async () => {
  const ID = "omp-usage/usage";
  a.ctl("widgets", "set", `${ID}@ring`, "status");
  const item = () => a.tree(`#widgetbar .wg[data-widget='${ID}']`)[0] ?? null;
  const card = () => a.tree(`.wgc[data-widget='${ID}']`)[0] ?? null;
  const rows = () => a.tree(`.wgc[data-widget='${ID}'] .wgc-plugin-row`).map((node) => node.text ?? "");
  const tabs = () => a.tree(`.wgc[data-widget='${ID}'] [role='tab']`);
  // A shot of the card and the widget under it, cropped to them; the crop's path, else the shot's.
  const shoot = (name) => {
    const png = a.shot(name);
    const [box, bar] = [card()?.rect, item()?.rect];
    if (!box || !bar) return png;
    const x = Math.min(box[0], bar[0]);
    return crop(png, [x, box[1], Math.max(box[0] + box[2], bar[0] + bar[2]) - x, bar[1] + bar[3] - box[1]]) ?? png;
  };
  const t = Date.now();
  await show(F.doc(t), (v) => v.line.includes("62% left"));
  const named = await waitFor(() => (/^Claude 5H 62%$/.test(item()?.text ?? "") ? item() : null), 15_000, 300);
  a.ctl("widgets", "card", ID);
  const current = await waitFor(() => (rows().some((r) => r.startsWith("5-hour window62% left")) ? rows() : null), 10_000, 300);
  // the sheet's parse errors, from a copy installed for that, then emptied so it can't outlast the plugin's own
  const sheet = profile.sheet("widget");
  const parsed = sheet ? a.ctl("css", "qa:widget", join(profile.data, "qa-widget.css")) : null;
  writeFileSync(join(profile.root, "empty.css"), "");
  a.ctl("css", "qa:widget", join(profile.root, "empty.css"));
  const shots = [shoot("widget-card")];
  profile.writeKv({ "omp-usage.mode": "all", "omp-usage.order": ["anthropic", "openai-codex"] });
  const all = await waitFor(() => (tabs().length === 3 ? tabs() : null), 15_000, 300);
  shots.push(shoot("widget-card-all"));
  const codex = all?.find((tab) => tab.text === "Codex");
  if (codex) a.ctl("click", Math.round(codex.rect[0] + codex.rect[2] / 2), Math.round(codex.rect[1] + codex.rect[3] / 2));
  const alone = await waitFor(() => (rows().includes("Codex usage") ? rows() : null), 10_000, 300);
  shots.push(shoot("widget-card-codex"));
  profile.writeKv({ "omp-usage.mode": undefined, "omp-usage.order": undefined });
  a.ctl("widgets", "card");
  a.ctl("widgets", "set", "status");
  const last = current?.at(-1) ?? "";
  record(
    "widget: names the lead window, its card draws the hover card's rows, its tabs show a provider each",
    Boolean(
      named &&
        current?.[0] === "Claude usage" &&
        // two hours out, give or take the minute the countdown rounds to
        current.some((r) => /^resets in (2h|1h 59m) · /.test(r)) &&
        last === "Current modelDetailsSettings" &&
        parsed?.errors?.length === 0 &&
        all?.map((tab) => tab.text).join(",") === "All,Claude,Codex" &&
        alone &&
        !alone.some((r) => r.startsWith("Claude"))
    ),
    [
      `widget: ${named ? `"${named.text}"` : `never the lead window, it read "${item()?.text ?? "(not in the bar)"}"`}`,
      `Current model card: ${JSON.stringify(current ?? rows())}`,
      `sheet: ${sheet ? `${sheet.length} chars, errors ${JSON.stringify(parsed?.errors ?? parsed)}` : "never installed"}`,
      `All providers tabs: ${JSON.stringify(all?.map((tab) => tab.text) ?? tabs().map((tab) => tab.text))}`,
      `Codex's tab: ${JSON.stringify(alone ?? rows())}`,
    ].join("\n"),
    shots
  );
};

// The panel's Widget tab in a real Tern: its tab shows the widget's settings, On puts the widget in the widget bar
// (Tern's own `widgets` setting, which the plugin sets), Compact gives its card a row per window with its countdown,
// Settings on that card opens the panel on its Widget tab, and Off takes the widget out again.
scenarios.widget_settings = async () => {
  const ID = "omp-usage/usage";
  a.ctl("widgets", "set", "status");
  const t = Date.now();
  await show(F.doc(t), (v) => v.line.includes("62% left"));
  const center = (node) => a.ctl("click", Math.round(node.rect[0] + node.rect[2] / 2), Math.round(node.rect[1] + node.rect[3] / 2));
  const tabOf = (label) => a.tree(".tn-pane:not(.agent) .oup-tab").find((n) => n.text === label) ?? null;
  const closePanel = () => {
    if (!a.tree(".tn-pane:not(.agent).on").length) a.ctl("focus", "right");
    if (a.tree(".tn-pane:not(.agent).on").length) a.ctl("close");
    a.ctl("focus", "left");
  };
  a.ctl("plugins", "run", "plugin.omp-usage.panel");
  const tab = await waitFor(() => tabOf("Widget"), 15_000, 300);
  // the panel slides in: its tabs settle where they stay
  await sleep(1500);
  if (tab) center(tabOf("Widget"));
  // the panel opened beside the omp pane; the window grows tall enough for the preview and the settings under it
  a.ctl("size", 1400, 1600);
  await sleep(1500);
  const section = () => a.tree(".tn-pane:not(.agent) .oup-sec").find((n) => (n.text ?? "").startsWith("Widgeta window of your limits")) ?? null;
  // Clicks the Widget section's first pill labeled `label`; whether there was one.
  const press = (label) => {
    const box = section()?.rect;
    const pill = box && a.tree(".tn-pane:not(.agent) .oup-pill").find((n) => n.text === label && n.rect[1] >= box[1] && n.rect[1] < box[1] + box[3]);
    if (!pill) return false;
    a.ctl("click", Math.round(pill.rect[0] + pill.rect[2] / 2), Math.round(pill.rect[1] + pill.rect[3] / 2));
    return true;
  };
  const ids = () => a.ctl("state").widgets?.ids ?? [];
  const item = () => a.tree(`#widgetbar .wg[data-widget='${ID}']`)[0] ?? null;
  const rows = () => a.tree(`.wgc[data-widget='${ID}'] .wgc-plugin-row`).map((node) => node.text ?? "");
  const opened = await waitFor(() => section(), 10_000, 300);
  const placed = opened && press("On") ? await waitFor(() => (ids().includes(ID) && item()?.text === "Claude 5H 62%" ? item() : null), 10_000, 300) : null;
  const before = ids();
  const stored = press("Compact") ? await waitFor(() => profile.readKv()["omp-usage.widget-card"] === "compact", 10_000, 300) : null;
  // back on the Line tab, and closed: Settings on the widget's card opens it on the Widget tab
  if (tabOf("Line")) center(tabOf("Line"));
  const left = await waitFor(() => !section(), 5_000, 300);
  closePanel();
  // the next poll rebuilds the card
  await sleep(2000);
  a.ctl("widgets", "card", ID);
  const compact = stored ? await waitFor(() => (rows().some((row) => /^5-hour window62% left · \d/.test(row)) ? rows() : null), 10_000, 300) : null;
  const button = a.tree(`.wgc[data-widget='${ID}'] button`).find((n) => n.text === "Settings");
  if (button) center(button);
  const reopened = button ? await waitFor(() => section(), 10_000, 300) : null;
  await sleep(1500);
  // the preview draws the widget as the bar does: Compact's rows, and its text
  const preview = a.tree(".tn-pane:not(.agent) .oup-wcard .oup-wc-row").map((n) => n.text ?? "");
  const previewed = preview.some((row) => /^5-hour window62% left · \d/.test(row)) && a.tree(".tn-pane:not(.agent) .oup-wi")[0]?.text === "Claude 5H 62%";
  // a low window keeps its warning color in the preview, its row's and the widget's
  profile.writeCache(F.doc(Date.now(), { claude: F.claude(Date.now(), { r5: 0.2 }) }));
  const warned = await waitFor(
    () => a.tree(".tn-pane:not(.agent) .oup-wcard .oup-wc-row[data-wtone='warn']").length > 0 && a.tree(".tn-pane:not(.agent) .oup-wi[data-wtone='warn']").length > 0,
    15_000,
    500
  );
  const off = reopened && press("Off") ? await waitFor(() => !ids().includes(ID), 10_000, 300) : null;
  closePanel();
  a.ctl("size", 1400, 640);
  profile.writeKv({ "omp-usage.widget-card": undefined, "omp-usage.panel-tab": undefined });
  a.ctl("widgets", "set", "status");
  record(
    "widget settings: the panel's Widget tab puts the widget in the widget bar, Compact gives its card a row per window, Settings on that card opens the Widget tab and its preview, Off takes it out",
    Boolean(placed && before.join(",") === `${ID},status` && compact && !compact.some((row) => row.startsWith("resets in")) && left && reopened && previewed && warned && off),
    [
      `panel: ${opened ? "its Widget tab" : tab ? "no Widget section on its Widget tab" : "no Widget tab"}`,
      `On: ${placed ? `"${placed.text}" in the bar, ${JSON.stringify(before)}` : `not in the bar: ${JSON.stringify(before)}`}`,
      `Compact card: ${JSON.stringify(compact ?? rows())}`,
      `Settings on the card: ${reopened ? "the Widget tab" : button ? "no Widget tab" : "no Settings button on the card"}${left ? "" : " (the Line tab never showed)"}`,
      `preview: ${previewed ? "as the bar draws it" : JSON.stringify({ rows: preview, widget: a.tree(".tn-pane:not(.agent) .oup-wi")[0]?.text ?? null })}${warned ? ", a low window in amber" : ", a low window not in amber"}`,
      `Off: ${off ? "out of the bar" : JSON.stringify(ids())}`,
    ].join("\n")
  );
};

scenarios.light_dark = async () => {
  const t = Date.now();
  await show(F.doc(t), (v) => v.line.includes("62% left") && !v.dim);
  a.ctl("appearance", "light");
  await sleep(1500);
  const light = await snap("light", true);
  a.ctl("appearance", "dark");
  await sleep(1500);
  const dark = await snap("dark", true);
  record("light and dark", true, "shots taken: compare by eye (the line and card must read on both)", [light, dark]);
};

// Card background: each fill under the card, over omp's opening art, which Glass and a translucent Custom let through,
// frosted. Judged by eye: the card's text must read on each, and the capsule stay solid over the line.
scenarios.card_fill = async () => {
  const t = Date.now();
  await show(F.doc(t), (v) => v.line.includes("62% left"));
  const seen = [];
  const shots = [];
  let pass = true;
  let nudges = 0;
  for (const [name, kv, value] of [
    ["popover", { "omp-usage.card-fill": "popover" }, "--ou-card: var(--ou-glass);"],
    ["deep", { "omp-usage.card-fill": "deep" }, "--ou-card: light-dark(rgb(from var(--bg-5, var(--raise))"],
    ["tinted", { "omp-usage.card-fill": "tinted" }, "--ou-card: color-mix("],
    ["glass", { "omp-usage.card-fill": "glass" }, "--ou-card: rgb(from var(--ou-glass) r g b / 60%);"],
    ["custom", { "omp-usage.card-fill": "custom", "omp-usage.card-color": "#2a1d3a", "omp-usage.card-opacity": 80 }, "--ou-card: rgb(from #2a1d3a r g b / 80%);"],
  ]) {
    profile.writeKv(kv);
    // a headless window runs the plugin's timers only while something changes: a new status each try
    let view = null;
    for (let i = 0; i < 9 && !view; i += 1) {
      nudges += 1;
      profile.setStatus(nudges % 2 ? DEFAULT_STATUS.replace("33%", "34%") : DEFAULT_STATUS);
      view = await waitFor(() => { const v = profile.view(); return v.css.includes(value) ? v : null; }, 5_000, 250);
    }
    pass = pass && Boolean(view);
    seen.push(`${view ? "ok" : "NOT OK"}: ${name}`);
    shots.push(await snap(`card-fill-${name}`, true));
  }
  a.ctl("appearance", "light");
  await sleep(1500);
  shots.push(await snap("card-fill-custom-light", true));
  a.ctl("appearance", "dark");
  profile.writeKv({ "omp-usage.card-fill": undefined, "omp-usage.card-color": undefined, "omp-usage.card-opacity": undefined });
  record("card background", pass, `${seen.join("\n")}\ncompare by eye: the text reads on each, the capsule stays solid`, shots);
};

// Tern 0.9.40 tells plugins nothing of its Reduce Motion (no `.sf-still`, and the media query never matches): the
// plugin's own Motion setting holds the line still.
scenarios.reduce_motion = async () => {
  const t = Date.now();
  await show(F.doc(t, { claude: F.claude(t, { r5: 0.62 }) }), (v) => v.line.includes("62% left"));
  await sleep(2500);
  // a change with motion on: the line prints again and comets run
  profile.writeCache(F.doc(Date.now(), { claude: F.claude(Date.now(), { r5: 0.4 }) }));
  // headless timers run late (lib.mjs demoStatus): the plugin's next cache read can take a while
  const moving = await waitFor(() => (profile.view().css.includes("omp-usage-reveal-") ? profile.view() : null), 40_000, 100);
  a.ctl("motion-at", 250);
  const motionShot = await snap("motion-on-250ms");
  a.ctl("thaw");
  await sleep(2500);
  profile.writeKv({ "omp-usage.motion": "reduced" });
  // Reduced's sheet: the still rules without Tern's `.sf-still` (Full's always carries it)
  const held = await waitFor(() => {
    const css = profile.view().css;
    return css.includes("animation: none !important;") && !css.includes(".sf-still") ? true : null;
  }, 40_000, 250);
  profile.writeCache(F.doc(Date.now(), { claude: F.claude(Date.now(), { r5: 0.2 }) }));
  const changed = await waitFor(() => (profile.view().line?.includes("20% left") ? profile.view() : null), 40_000, 100);
  a.ctl("motion-at", 250);
  const stillShot = await snap("reduce-motion-250ms");
  a.ctl("thaw");
  profile.writeKv({ "omp-usage.motion": undefined });
  const sweep = Boolean(changed?.css.includes("omp-usage-reveal-") || changed?.css.includes("omp-usage-run-"));
  record(
    "Motion Reduced drops the change animation",
    Boolean(moving) && Boolean(held) && Boolean(changed) && !sweep,
    `a change with Motion Full writes the reveal/comet keyframes: ${Boolean(moving)}; Motion Reduced: still rules for the line ${Boolean(held)}, the change drawn ${Boolean(changed)}, with a sweep or comets ${sweep}; compare the two shots, both frozen 250 ms into the change`,
    [motionShot, stillShot]
  );
};

scenarios.short_pane = async () => {
  const t = Date.now();
  await show(F.doc(t), (v) => v.line.includes("62% left"));
  a.ctl("size", 1400, 260);
  await sleep(2000);
  // over the line's left end, then its middle (where a pane this short has its drag grip)
  const host = a.tree(HOST_SEL)[0];
  const middle = host ? a.ctl("pick", Math.round(host.rect[0] + host.rect[2] / 2), Math.round(host.rect[1] + host.rect[3] / 2)) : null;
  if (host) a.ctl("move", Math.round(host.rect[0] + 40), Math.round(host.rect[1] + host.rect[3] / 2));
  await sleep(1600);
  const png = a.shot("short-pane");
  const centre = await snap("short-pane-centre", true);
  a.ctl("size", 1400, 640);
  await sleep(1500);
  const under = String(middle?.path ?? "nothing").split(">").slice(-2).join(">");
  record(
    "short pane",
    true,
    `1400×260 window. Hovered at the line's left end, then its middle; under the middle: ${under}. Check the card in both shots by eye (the plugin can't see a pane's height)`,
    [png, centre]
  );
};

scenarios.unfocused = async () => {
  a.ctl("css", "probe:uncut", join(profile.root, "uncut.css"));
  a.ctl("block", "agent");
  await sleep(3000);
  await a.waitForChip();
  await sleep(8000);
  const t = Date.now();
  const chips = [...new Set(a.tree("[data-role='omp.composer.model']").map((n) => n.text).filter(Boolean))];
  await show(F.doc(t, { chips }), (v) => v.line.includes("62% left"));
  await sleep(20000); // the shared facts sheet is checked every 5 s; headless timers run late
  const factsIn = (sel) => a.tree(`${sel} [data-role='omp.composer.bar'] [data-id*='/hook-']`).map((n) => n.text ?? "");
  const cachedOther = factsIn(".tn-pane.agent:not(.on)");
  const factsSheet = profile.sheet("usage-facts");
  // the other omp pane, folded to one row, draws the line over its composer too
  const unfocused = profile.sheet("usage-unfocused") ?? "";
  const folded = a.tree(".tn-pane.agent:not(.on) .sf-dock.sf-folded").length > 0;
  const otherHost = a.tree(".tn-pane.agent:not(.on) .sf-col[data-role^='omp.editor'] > .sf-row[data-role='omp.composer.chips']")[0]?.rect;
  const otherEditor = a.tree(".tn-pane.agent:not(.on) .sf-col[data-role^='omp.editor']")[0]?.rect;
  const otherDrawn = /\.tn-pane\.agent:not\(\.on\) \.sf-meter\[data-role='omp\.composer\.context'\][^\n{]*::before/.test(unfocused) && unfocused.includes("62% left");
  const otherAbove = Boolean(otherHost && otherEditor && otherHost[1] + otherHost[3] <= otherEditor[1] - 12);
  const png1 = a.shot("unfocused-cached");
  const t2 = Date.now();
  await show(F.doc(t2, { observed: t2 - 31 * F.M }), (v) => v.line.includes("33% left"));
  await sleep(20000);
  const staleOther = factsIn(".tn-pane.agent:not(.on)");
  const png2 = a.shot("unfocused-fallback");
  a.ctl("css", "probe:uncut");
  record(
    "L-13: usage status hidden in unfocused panes while the cache draws their line",
    cachedOther.length > 0 && !cachedOther.some((t) => t.includes("% left")) && cachedOther.includes("demo: other extension") && staleOther.some((t) => t.includes("33% left")),
    `unfocused pane's bar facts, cache fresh: ${JSON.stringify(cachedOther)}\nusage-facts sheet: ${(factsSheet ?? "").replace(/\s+/g, " ").trim() || "(empty)"}\nunfocused pane's bar facts, cache 31 min old: ${JSON.stringify(staleOther)}`,
    [png1, png2]
  );
  record(
    "the unfocused omp pane draws the line above its folded composer",
    folded && otherDrawn && otherAbove,
    `folded: ${folded}; its line in the unfocused sheet: ${otherDrawn}; its target ${JSON.stringify(otherHost)} above its composer ${JSON.stringify(otherEditor)}: ${otherAbove}`,
    [png1]
  );
  // back to one pane
  a.ctl("close");
  await sleep(2000);
};

scenarios.remote = async () => {
  const t = Date.now();
  await show(F.doc(t), (v) => v.line.includes("62% left"));
  const attach = a.ctl("remote", "loopback", "box");
  await sleep(4000);
  a.ctl("block", "agent");
  let chip = null;
  try {
    chip = await a.waitForChip(90_000);
  } catch {
    chip = null;
  }
  await sleep(6000);
  const seen = await show(undefined, (v) => v.line.includes("33% left") || v.line.includes("62% left"), 20_000);
  const png = chip ? a.shot("remote-loopback") : null;
  record(
    "remote pane uses its status, not this machine's cache",
    chip ? Boolean(seen?.line.includes("33% left")) : null,
    chip
      ? `loopback host attached (${JSON.stringify(attach)}); its omp pane's line: ${seen?.line ?? "not seen"} (cache says 62%, its status 33%)`
      : `couldn't open an omp pane on a loopback host (${JSON.stringify(attach)})`,
    png ? [png] : []
  );
};

scenarios.alerts_two_windows = async () => {
  const b = new Serve(profile, Number(process.env.SMOKE_PORT_B ?? 47994), "b");
  await b.start();
  await b.openAgent();
  profile.writeKv({ "omp-usage.alerts": true, "omp-usage.alerts-seen": undefined, "omp-usage.alerts-seed": undefined });
  const seen = { a: [], b: [] };
  const claims = [];
  const watch = async (ms) => {
    const until = Date.now() + ms;
    let lastClaim = profile.readKv()["omp-usage.alerts-claim"];
    while (Date.now() < until) {
      for (const [label, serve] of [["a", a], ["b", b]]) {
        for (const node of serve.tree(".toast")) {
          const text = node.text ?? "";
          if (text.includes("Claude") && !seen[label].includes(text)) seen[label].push(text);
        }
      }
      const claim = profile.readKv()["omp-usage.alerts-claim"];
      if (claim !== lastClaim) {
        claims.push({ at: Date.now(), claim });
        lastClaim = claim;
      }
      await sleep(400);
    }
  };
  const resetAt = Date.now() + 2 * F.H;
  const steps = [
    [0.3, "30% (nothing to say)"],
    [0.2, "20% (a quarter left)"],
    [0.09, "9% (a tenth left)"],
    [0, "0% (used up)"],
  ];
  const log = [];
  for (const [r5, label] of steps) {
    const before = seen.a.length + seen.b.length;
    const t = Date.now();
    profile.writeCache(F.doc(t, { claude: F.claude(t, { r5, in5: resetAt - t }), resets: [] }));
    await watch(40_000);
    log.push(`${label}: a ${seen.a.length} toasts, b ${seen.b.length} toasts (+${seen.a.length + seen.b.length - before})`);
  }
  const png = a.shot("alerts-a");
  await b.quit();
  const total = seen.a.length + seen.b.length;
  record(
    "alerts opt-in, two windows active: one toast per crossing",
    total === 3 && new Set([...seen.a, ...seen.b]).size === 3,
    `${log.join("\n")}\ntoasts in window a: ${JSON.stringify(seen.a)}\ntoasts in window b: ${JSON.stringify(seen.b)}\nclaims written: ${claims.length}`,
    [png]
  );
  profile.writeKv({ "omp-usage.alerts": undefined });
};

// Display: each style's line, then each position with a block right above the composer (an extension's widget, as
// omp's own progress row is): the sheet parses, the hover target lies over the line's place, and the block ends
// clear of it.
scenarios.display = async () => {
  const t = Date.now();
  await show(F.doc(t), (v) => v.line.includes("62% left") && !v.dim);
  const seen = [];
  const shots = [];
  let pass = true;
  const note = (ok, text) => {
    pass = pass && Boolean(ok);
    seen.push(`${ok ? "ok" : "NOT OK"}: ${text}`);
  };
  // (Blocks' bars and Ring's rings, `arc`, are drawn over blank glyphs, eight and two)
  for (const [style, part] of [["blocks", `5H ${" ".repeat(8)} 62% left`], ["ring", "◑ 5H 62% left"], ["arc", `Claude  ${" ".repeat(2)} 5H 62% left`], ["compact", "5H 62%  "], ["instrument", "5H ━━━━━━━━ 62% left"]]) {
    profile.writeKv({ "omp-usage.style": style });
    const view = await drawn((v) => v.line.includes(part));
    note(view, `${style}: ${view?.line ?? "not drawn"}`);
    shots.push(await snap(`display-${style}`));
  }
  profile.writeKv({ "omp-usage.metric": "used" });
  const used = await drawn((v) => v.line.includes("38% used") && v.card?.includes("38% used"));
  note(used, `Shares Used, on the line and in the card: ${used?.line ?? "not drawn"}`);
  profile.writeKv({ "omp-usage.metric": undefined });
  await drawn((v) => v.line.includes("62% left"));

  profile.setWidget("Optimizing skills failed: a row right above the composer, as omp's own progress row is");
  const blockOf = () => a.tree(".tn-pane.on .sf-dock > *").find((n) => (n.text ?? "").includes("Optimizing skills failed")) ?? null;
  await waitFor(blockOf, 30_000, 500);
  const check = join(outDir, "display-check.css");
  // a line well short of the composer, so where it sits across it shows
  profile.writeKv({ "omp-usage.line-parts": { others: false, reset: false, saved: false } });
  for (const [place, align] of [["above", "left"], ["above", "center"], ["above", "right"], ["below", "right"], ["stack", "right"], ["stack", "left"], ["stack", "center"]]) {
    profile.writeKv({ "omp-usage.place": place, "omp-usage.line-align": align });
    // what only that position's sheet has (the line's place on the meter; a stacked line alone is `max-width`ed)
    const stacked = (v) => v.css.includes("max-width: 100%;");
    const aligned = (v) =>
      align === "left"
        ? !v.css.includes("(100% - 0px - 0px -") && (place === "stack" ? v.css.includes("left: 0;\n\tright: auto;") : !v.css.includes("Display's Align"))
        : align === "center"
          ? v.css.includes("(100% - 0px - 0px -")
          : v.css.includes("left: auto;\n\tright: 0;");
    const view = await drawn((v) => aligned(v) && stacked(v) === (place === "stack") && v.css.includes("padding-top: 28px;") === (place === "below"));
    await sleep(1500);
    writeFileSync(check, view?.css ?? "");
    const parsed = a.ctl("css", "probe:display-check", check);
    a.ctl("css", "probe:display-check");
    const host = a.tree(HOST_SEL)[0]?.rect;
    const editor = a.tree(EDITOR_SEL)[0]?.rect;
    const block = blockOf()?.rect;
    const name = `${place === "stack" ? "stacked" : place} ${align}`;
    note(view && parsed.ok && (parsed.errors ?? []).length === 0, `${name}: sheet parses (${(parsed.errors ?? []).length} errors)`);
    if (!host || !editor || !block) {
      note(false, `${name}: no geometry (host ${JSON.stringify(host)}, composer ${JSON.stringify(editor)}, block ${JSON.stringify(block)})`);
      continue;
    }
    const blockEnd = block[1] + block[3];
    if (place === "below") {
      // under the hairline, inside the composer; the block keeps clear of the context bar's labels (12px)
      note(host[1] >= editor[1] && host[1] + host[3] <= editor[1] + 24, `${name}: the line's target sits inside the composer's top (${host[1] - editor[1]}px down, ${host[3]}px tall)`);
      note(blockEnd <= editor[1] - 11, `${name}: the block ends ${editor[1] - blockEnd}px above the composer`);
    } else {
      // above the hairline; the target is 1px taller than the line either side
      note(host[1] + host[3] <= editor[1] - 12, `${name}: the line's target ends ${editor[1] - host[1] - host[3]}px above the composer, clear of the context bar`);
      note(blockEnd <= host[1] + 1, `${name}: the block ends ${host[1] - blockEnd}px above the line's target (${host[3]}px tall)`);
    }
    // across the composer: from its left edge, in its middle, or at its right edge
    const mid = editor[0] + editor[2] / 2;
    const at = align === "left"
      ? host[0] - editor[0] <= 24
      : align === "right"
        ? editor[0] + editor[2] - (host[0] + host[2]) <= 24
        : Math.abs(host[0] + host[2] / 2 - mid) <= 4;
    note(at, `${name}: the line's target is at the composer's ${align} (x ${host[0]}–${host[0] + host[2]} of ${editor[0]}–${editor[0] + editor[2]})`);
    shots.push(await snap(`display-${place}-${align}`));
  }
  profile.setWidget("");
  profile.writeKv({ "omp-usage.style": undefined, "omp-usage.place": undefined, "omp-usage.line-align": undefined, "omp-usage.line-parts": undefined });
  await waitFor(() => (blockOf() ? null : true), 30_000, 500);
  await drawn((v) => !v.css.includes("max-width: 100%;") && !v.css.includes("Display's Align") && v.line.includes("5H ━━━━━━━━ 62% left"));
  profile.setStatus(DEFAULT_STATUS);
  record("Display: styles, Shares, and each position and alignment clear of a block above the composer", pass, seen.join("\n"), shots);
};

// A question omp asks over its composer (a `/live` call and a tool approval sit there the same way): Tern hides the
// context bar the line hangs on, so the line goes with its background and its room, and comes back after.
scenarios.dialog = async () => {
  const seen = [];
  const shots = [];
  let pass = true;
  const note = (ok, text) => {
    pass = pass && Boolean(ok);
    seen.push(`${ok ? "ok" : "NOT OK"}: ${text}`);
  };
  const rect = (sel) => a.tree(sel)[0]?.rect ?? null;
  const spots = () => ({ dialog: rect(".tn-pane.on [data-role='omp.dock.dialog']"), host: rect(HOST_SEL), editor: rect(EDITOR_SEL) });
  // (Tern centers the opening screen's composer to the pixel, up or down by the way it came: 1px is no move)
  const same = (one, two) => Boolean(one && two) && one.every((v, i) => Math.abs(v - two[i]) <= 1);
  // (what ticks on the line, a countdown and the overlay's status, would change its width)
  profile.writeKv({ "omp-usage.line-parts": { others: false, reset: false } });
  await show(F.doc(Date.now()), (v) => v.line.includes("62% left") && !v.line.includes("beat"));
  for (const place of ["above", "below", "stack"]) {
    profile.writeKv({ "omp-usage.place": place });
    await drawn((v) => v.css.includes("max-width: 100%;") === (place === "stack") && v.css.includes("padding-top: 28px;") === (place === "below"));
    await sleep(1500);
    const before = spots();
    profile.setQuestion("Does the line make way for this?");
    await waitFor(() => spots().dialog, 30_000, 500);
    await sleep(1500);
    const asked = spots();
    const png = a.shot(`dialog-${place}`);
    shots.push((asked.dialog && crop(png, [asked.dialog[0], asked.dialog[1] - 60, asked.dialog[2], asked.editor[1] + asked.editor[3] - asked.dialog[1] + 72])) ?? png);
    profile.setQuestion("");
    await waitFor(() => !spots().dialog, 30_000, 500);
    await sleep(1500);
    const after = spots();
    note(before.host && asked.dialog && !asked.host, `${place}: the line shows, and nothing of it under the question (its target: ${JSON.stringify(asked.host)})`);
    // (Tern's own folded composer in Reader, 8px under what it folds for)
    note(asked.editor?.[3] === 36, `${place}: the folded composer is ${asked.editor?.[3]}px tall, Tern's own 36`);
    note(asked.dialog && asked.editor[1] - asked.dialog[1] - asked.dialog[3] === 8, `${place}: right under the question (${asked.dialog && asked.editor[1] - asked.dialog[1] - asked.dialog[3]}px)`);
    note(!after.dialog && same(after.host, before.host) && same(after.editor, before.editor), `${place}: answered, the line and the composer are where they were (${JSON.stringify(before)}, ${JSON.stringify(after)})`);
  }
  profile.writeKv({ "omp-usage.place": undefined, "omp-usage.line-parts": undefined });
  await drawn((v) => !v.css.includes("max-width: 100%;") && !v.css.includes("padding-top: 28px;"));
  profile.setStatus(DEFAULT_STATUS);
  record("A question over the composer: the line goes with its background and room, and comes back", pass, seen.join("\n"), shots);
};

// omp's tab on the composer for a `!` or `$` command and a `?` question on the side (a side chat keeps one): Tern runs
// its context line round it with the pseudo-elements the line is drawn by, so there the line is its target's copy, and
// has to look as it does at rest, clear of the tab, and be back after. The drafts are typed, never sent.
scenarios.tab = async () => {
  const seen = [];
  const shots = [];
  let pass = true;
  const note = (ok, text) => {
    pass = pass && Boolean(ok);
    seen.push(`${ok ? "ok" : "NOT OK"}: ${text}`);
  };
  const TAB = ".tn-pane.on [data-role='omp.composer.line'] > [data-role='omp.composer.mode']";
  const rect = (sel) => a.tree(sel)[0]?.rect ?? null;
  const clear = async () => {
    a.ctl("key", "ctrl+a");
    a.ctl("key", "Backspace");
    await waitFor(() => !rect(TAB), 10_000, 250);
    await sleep(600);
  };
  // (what is behind the capsule shows at its round ends)
  const inside = ([x, y, w, h]) => [x + 8, y, w - 16, h];
  // (what ticks on the line, a countdown and the overlay's status, would differ from one shot to the next)
  profile.writeKv({ "omp-usage.line-parts": { others: false, reset: false } });
  await show(F.doc(Date.now()), (v) => v.line.includes("62% left") && !v.line.includes("beat"));
  a.ctl("click", ".tn-pane.on .sf-editor");
  for (const chat of ["console", "reader"]) {
    await a.chatStyle(chat);
    note(a.tree(".tn-pane.on .sf-dock")[0]?.class.includes(`sf-chat-${chat}`), `Tern's ${chat} chat style`);
    for (const place of ["below", "above", "stack"]) {
      profile.writeKv({ "omp-usage.place": place, "omp-usage.style": "blocks", "omp-usage.backdrop": "solid" });
      await drawn((v) => v.css.includes("max-width: 100%;") === (place === "stack") && v.css.includes("padding-top: 28px;") === (place === "below"));
      a.ctl("move", 5, 5);
      await sleep(1500);
      const rest = a.shot(`tab-${chat}-${place}-rest`);
      const at = rect(HOST_SEL);
      for (const draft of ["!echo x", "$ 1+1", "?why"]) {
        a.ctl("type", `"${draft}"`);
        const tab = await waitFor(() => rect(TAB), 10_000, 250);
        await sleep(900);
        const png = a.shot(`tab-${chat}-${place}-${{ "!": "command", $: "python", "?": "question" }[draft[0]]}`);
        const host = rect(HOST_SEL);
        const differs = at && host && unlike(rest, inside(at), png, inside(host));
        const clearOf = tab && host && (host[1] + host[3] <= tab[1] || host[1] >= tab[1] + tab[3]);
        note(tab && differs !== null && differs <= 0.1, `${chat}, ${place}, ${draft}: the line as at rest (${differs === null ? "no Pillow to compare with" : `${differs?.toFixed(2)}% differs`})`);
        note(clearOf, `${chat}, ${place}, ${draft}: clear of the tab (${JSON.stringify(tab)}, its target ${JSON.stringify(host)})`);
        if (draft[0] === "!") shots.push((host && tab && crop(png, [tab[0] - 12, Math.min(host[1], tab[1]) - 12, 736, 110])) ?? png);
        await clear();
      }
      // (once the opening screen's composer has glided back; Tern centers it to the pixel, up or down by the way it
      // came: 1px is no move)
      const back = await waitFor(() => rect(HOST_SEL)?.every((v, i) => Math.abs(v - at?.[i]) <= 1), 5_000, 250);
      note(back, `${chat}, ${place}: the draft gone, the line is where it was (${JSON.stringify(at)}, ${JSON.stringify(rect(HOST_SEL))})`);
    }
  }
  profile.writeKv({ "omp-usage.place": undefined, "omp-usage.style": undefined, "omp-usage.backdrop": undefined, "omp-usage.line-parts": undefined });
  await drawn((v) => !v.css.includes("max-width: 100%;") && !v.css.includes("padding-top: 28px;"));
  profile.setStatus(DEFAULT_STATUS);
  record("A command's or question's tab on the composer: the line looks as at rest, clear of it", pass, seen.join("\n"), shots);
};

// Tern's quick terminal as a card (its Summon style): its compact composer has no place for the line, so nothing of it
// shows there, whatever its position, and omp's own usage status does. (A window of its own: it stays that card.)
scenarios.quick_card = async () => {
  const seen = [];
  const shots = [];
  let pass = true;
  const note = (ok, text) => {
    pass = pass && Boolean(ok);
    seen.push(`${ok ? "ok" : "NOT OK"}: ${text}`);
  };
  profile.setStatus(DEFAULT_STATUS);
  await show(F.doc(Date.now()), (v) => v.line.includes("62% left"));
  const c = new Serve(profile, Number(process.env.SMOKE_PORT_B ?? 47994), "c");
  try {
    await c.start();
    await c.openAgent();
    note(await waitFor(() => c.tree(HOST_SEL).length > 0, 30_000, 500), "the line shows in the window, before it is the card");
    c.ctl("size", 760, 820);
    c.ctl("quick", "summon");
    note(await waitFor(() => /\bsf-compact\b/.test(c.tree(".tn-pane.on .sf-dock")[0]?.class ?? ""), 20_000, 300), "Tern draws the compact composer");
    // (Tern leaves the statuses out of a bar too short for all of them, as this one is: shown for the check)
    c.ctl("css", "probe:uncut", join(profile.root, "uncut.css"));
    const composers = [];
    for (const place of ["above", "below", "stack"]) {
      profile.writeKv({ "omp-usage.place": place });
      await sleep(4000);
      composers.push(JSON.stringify(c.tree(EDITOR_SEL)[0]?.rect));
      const host = c.tree(HOST_SEL)[0]?.rect;
      const status = c.tree(".tn-pane.on [data-role='omp.composer.extras'] .sf-seg").some((n) => (n.text ?? "").includes("33% left"));
      note(!host, `${place}: nothing of the line (its target: ${JSON.stringify(host)})`);
      note(status, `${place}: omp's own usage status ${status ? "shows" : "is missing"}`);
      shots.push(c.shot(`quick-card-${place}`));
    }
    note(new Set(composers).size === 1, `no room for the line: the composer stands the same in each position (${composers.join(", ")})`);
  } finally {
    await c.quit();
    profile.writeKv({ "omp-usage.place": undefined });
  }
  await drawn((v) => !v.css.includes("max-width: 100%;") && !v.css.includes("padding-top: 28px;"));
  record("The quick terminal's card: no line in its compact composer, omp's own status instead", pass, seen.join("\n"), shots);
};

// Credits: what an account can spend in the place of a used-up window or of all of them, in each position it's drawn
// apart in, with its coins; its row in the card; the panel's control; and the file that has the omp extension read a
// Codex balance, there only while the setting is on.
scenarios.credits = async () => {
  const flag = join(profile.cachePath, "..", "usage-remaining.credits");
  const COINS = "M1 15.4a7.6";
  const seen = [];
  const shots = [];
  let pass = true;
  const note = (ok, text) => {
    pass = pass && Boolean(ok);
    seen.push(`${ok ? "ok" : "NOT OK"}: ${text}`);
  };
  const cache = (o = {}) => {
    const t = Date.now();
    return F.doc(t, {
      claude: F.claude(t, { r5: o.claude ?? 0 }),
      codex: F.codex(t, { r7: 0, saved: 1, ...o.codex }),
      wallets: {
        anthropic: [{ left: 87.6, used: 12.4, cap: 100, currency: "USD", observedAt: t }],
        "openai-codex": [{ left: 48200, general: true, observedAt: t }],
      },
    });
  };
  const only = (id) => ({ "omp-usage.mode": "selected", "omp-usage.selected": [id], "omp-usage.line-parts": { others: false } });
  const check = join(outDir, "credits-check.css");
  // Draws the line with `kv`, until it has `part`: its sheet parses, and it has the coins.
  const step = async (name, kv, part, hover = false) => {
    profile.writeKv(kv);
    const view = await drawn((v) => v.line.includes(part));
    note(view, `${name}: ${view?.line.replaceAll("\n", " / ") ?? `not drawn: ${profile.view().line}`}`);
    if (!view) return null;
    writeFileSync(check, view.css);
    const parsed = a.ctl("css", "probe:credits-check", check);
    a.ctl("css", "probe:credits-check");
    note(parsed.ok && (parsed.errors ?? []).length === 0 && view.css.includes(COINS), `${name}: sheet parses, with the coins`);
    shots.push(await snap(`credits-${name.replaceAll(/[^a-z]+/gi, "-").toLowerCase()}`, hover));
    return view;
  };
  profile.writeCache(cache());
  profile.writeKv(only("openai-codex"));
  const off = await drawn((v) => v.line.includes("7D ━━━━━━━━ 0% left") && !v.css.includes(COINS));
  note(off && !existsSync(flag), `off: ${off?.line ?? "not drawn"}, ${existsSync(flag) ? "but the extension's file is there" : "no file for the extension"}`);
  const used = await step("used up", { "omp-usage.credits": "empty" }, "7D    48,200 credits  5d  +1", true);
  note(used?.card?.match(/Weekly window +0% left/) && used.card.match(/Credits +48,200/), "the card keeps the window and adds the balance");
  note(await waitFor(() => existsSync(flag), 10_000, 250), "the extension's file is there");
  const claude = await step("pay-per-use", only("anthropic"), "5H    $87.60 left", true);
  note(claude?.card?.match(/Pay-per-use +\$87\.60 left\n +\$12\.40 spent of \$100/), "the card says both sides of the cap");
  await step("two providers", { "omp-usage.mode": "all" }, "7D    48.2K +1");
  await step("stacked", { "omp-usage.place": "stack", "omp-usage.hidden": { anthropic: ["fable 7d"] } }, "48,200 credits");
  a.ctl("appearance", "light");
  await sleep(1500);
  shots.push(await snap("credits-light", true));
  a.ctl("appearance", "dark");
  profile.writeKv({ "omp-usage.place": undefined, "omp-usage.hidden": undefined, ...only("openai-codex") });
  await drawn((v) => v.line.startsWith("Codex  5H") && !v.line.includes("\n"));

  profile.writeCache(cache({ codex: { r7: 0.58 } }));
  a.ctl("plugins", "run", "plugin.omp-usage.panel");
  a.ctl("size", 1400, 2000);
  const click = (node) => a.ctl("click", Math.round(node.rect[0] + node.rect[2] / 2), Math.round(node.rect[1] + node.rect[3] / 2));
  const lineTab = () => a.tree(".tn-pane:not(.agent) .oup-tab").find((n) => n.text === "Line") ?? null;
  const section = () => a.tree(".tn-pane:not(.agent) .oup-sec").find((n) => (n.text ?? "").startsWith("Display")) ?? null;
  await waitFor(lineTab, 15_000, 300);
  // the panel slides in: its tabs settle where they stay
  await sleep(1500);
  // it opens on the tab it was last on, which an earlier scenario may have left on Widget
  if (lineTab()) click(lineTab());
  await waitFor(section, 15_000, 300);
  await sleep(1500);
  const box = section()?.rect;
  const pill = box && a.tree(".tn-pane:not(.agent) .oup-pill").find((n) => n.text === "Always" && n.rect[1] >= box[1] && n.rect[1] < box[1] + box[3]);
  if (pill) click(pill);
  note(pill && (await waitFor(() => profile.readKv()["omp-usage.credits"] === "always", 10_000, 250)), "Always, picked in the panel's Display section");
  await sleep(1500);
  const panel = a.shot("credits-panel");
  shots.push(crop(panel, box) ?? panel);
  if (!a.tree(".tn-pane:not(.agent).on").length) a.ctl("focus", "right");
  if (a.tree(".tn-pane:not(.agent).on").length) a.ctl("close");
  a.ctl("focus", "left");
  a.ctl("size", 1400, 640);
  await step("always", {}, "Codex     48,200 credits");

  profile.writeKv({ "omp-usage.credits": undefined, "omp-usage.mode": undefined, "omp-usage.selected": undefined, "omp-usage.line-parts": undefined });
  const t = Date.now();
  await show(F.doc(t), (v) => v.line.includes("62% left"));
  note(await waitFor(() => !existsSync(flag), 10_000, 250), "off again: the extension's file is gone");
  profile.setStatus(DEFAULT_STATUS);
  record("Credits: in the place of used-up windows or all of them, in the card, set from the panel, with the extension's file while on", pass, seen.join("\n"), shots);
};

const order = [
  "freshness",
  "reset_clock",
  "passed",
  "pace",
  "card_rows",
  "combined",
  "zai",
  "v1",
  "oversize",
  "widget",
  "widget_card",
  "widget_settings",
  "light_dark",
  "card_fill",
  "reduce_motion",
  "short_pane",
  "display",
  "dialog",
  "tab",
  "quick_card",
  "credits",
  "model_switch",
  "unfocused",
  "alerts_two_windows",
  "remote",
];
const unknown = [...(only ?? [])].filter((name) => !order.includes(name));
if (unknown.length) {
  console.error(`No check named ${unknown.join(", ")}. The names: ${order.join(", ")}`);
  process.exit(2);
}

try {
  await a.start();
  await a.openAgent();
  a.ctl("appearance", "dark");
  for (const name of order) {
    if (only && !only.has(name)) continue;
    try {
      await scenarios[name]();
    } catch (err) {
      record(name, false, `error: ${err.stack ?? err}`);
    }
  }
} finally {
  const log = pluginLog(profile);
  results.push({ name: "plugin log lines", result: "INFO", seen: log.slice(-40).join("\n"), evidence: [] });
  writeFileSync(join(outDir, "results.json"), JSON.stringify(results, null, 1));
  const md = results.map((r) => `### ${r.result} ${r.name}\n\n\`\`\`\n${r.seen}\n\`\`\`\n${r.evidence.map((e) => `- ${e}`).join("\n")}\n`).join("\n");
  writeFileSync(join(outDir, "results.md"), md);
  await a.quit();
}
process.exitCode = results.every((r) => r.result === "PASS" || r.result === "INFO") ? 0 : 1;
