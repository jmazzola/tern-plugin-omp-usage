#!/usr/bin/env node
// QA sweep only: one plan against a running `sweep.mjs start` serve. Sets each cell's state (plugin settings, the
// overlay's row above the composer, an attachment chip), waits for the plugin's sheet to say it, measures the
// composer's geometry, checks the line's hover target against everything around it, and shoots it.
//   node tests/smoke/sweep-run.mjs PORT PLAN_JSON
// PLAN: { label, cells: [{ kv, row, chips }], hover: bool, out } — results go to QA_SWEEP_DIR/results.jsonl, shots to
// QA_SWEEP_DIR/ev/<label>/.
import { appendFileSync, copyFileSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { attachPng, crop, Profile, Serve, sleep, waitFor } from "./lib.mjs";

const ROOT = process.env.QA_SWEEP_DIR ?? join(tmpdir(), "qa-sweep");
const [, , portArg, planArg] = process.argv;
const port = Number(portArg);
const plan = JSON.parse(planArg);
const profile = new Profile(join(ROOT, `prof-${port}`));
const serve = new Serve(profile, port, "x");
const ev = join(ROOT, "ev", plan.label);
mkdirSync(ev, { recursive: true });

const CHIPS = ".tn-pane.on .sf-col[data-role^='omp.editor'] > .sf-row[data-role='omp.composer.chips']";
const HOST_SEL = `${CHIPS}:is(.sf-hidden, .sf-void), ${CHIPS} > .sf-card:first-child > .sf-card-head > .sf-card-end:is(.sf-hidden, .sf-void)`;
const EDITOR_SEL = ".tn-pane.on .sf-col[data-role^='omp.editor']";
const ROWS = {
  none: null,
  progress: ["Optimizing skills failed: QA progress row, as omp's own sits right above the composer"],
  widget: ["QA widget line 1: an extension's widget above the editor", "QA widget line 2", "QA widget line 3"],
};
const KEYS = ["style", "place", "align", "line-align", "motion", "metric", "line-parts", "backdrop", "mode", "selected", "account", "pace", "card-rows", "order", "hidden", "account-order", "account-hidden", "plan-hidden", "colors", "show-pace"];
// Display's Align as data.luau reads it: its own key, else 0.9's side for a stacked line, else left (stacked: right)
const alignOf = (kv) => {
  const place = kv["omp-usage.place"] ?? "above";
  const set = kv["omp-usage.line-align"];
  if (["left", "center", "right"].includes(set)) return set;
  const side = kv["omp-usage.align"];
  if (place === "stack" && (side === "left" || side === "right")) return side;
  return place === "stack" ? "right" : "left";
};

const ctlPath = join(profile.root, "ctl.json");
function setCtl(patch) {
  let cur = {};
  try {
    cur = JSON.parse(readFileSync(ctlPath, "utf8"));
  } catch {}
  const next = { ...cur, ...patch };
  for (const [k, v] of Object.entries(next)) if (v === undefined || v === null) delete next[k];
  writeFileSync(ctlPath, JSON.stringify(next));
}

const pick = (sel) => serve.tree(sel).map((n) => ({ rect: n.rect, cls: n.class ?? "", text: n.text ?? "" }));
function geo() {
  const widgetNodes = pick(".tn-pane.on .sf-dock *").filter((n) => /^(QA widget|Optimizing skills failed)/.test(n.text));
  const activity = pick(".tn-pane.on [data-role='omp.hud.activity']")[0] ?? null;
  const labels = pick(".tn-pane.on .sf-meter[data-role='omp.composer.context'] *").filter((n) => /\S/.test(n.text) && n.rect[3] > 2);
  return {
    pane: pick(".tn-pane.on")[0]?.rect ?? null,
    dockCls: pick(".tn-pane.on .sf-dock")[0]?.cls ?? "",
    editor: pick(EDITOR_SEL)[0]?.rect ?? null,
    input: pick(".tn-pane.on .sf-editor")[0]?.rect ?? null,
    meter: pick(".tn-pane.on .sf-meter[data-role='omp.composer.context']")[0]?.rect ?? null,
    labels: labels.map((n) => ({ rect: n.rect, text: n.text })),
    host: pick(HOST_SEL)[0]?.rect ?? null,
    chips: pick(".tn-pane.on [data-role='omp.composer.chips'] > .sf-card").map((n) => n.rect),
    widget: widgetNodes.length ? union(widgetNodes.map((n) => n.rect)) : null,
    activity: activity && !/sf-void|sf-hidden/.test(activity.cls) && /\S/.test(activity.text.replace(/\+0$/, "")) ? textRect(".tn-pane.on [data-role='omp.hud.activity'] *", activity.rect) : null,
    jobs: pick(".tn-pane.on [data-role='omp.hud.jobs']")[0]?.rect ?? null,
    tray: pick(".tn-pane.on .sf-col.sf-tray")[0] ?? null,
    // the tray's cards take room only in its full and row tiers (the dots tier keeps them at height 0)
    trayCards: /tier-(full|row)/.test(pick(".tn-pane.on .sf-col.sf-tray")[0]?.cls ?? "") && !/\bclosed\b/.test(pick(".tn-pane.on .sf-col.sf-tray")[0]?.cls ?? "")
      ? pick(".tn-pane.on .sf-tray-card").map((n) => n.rect).filter((r) => r[2] > 0 && r[3] > 0)
      : [],
    pips: pick(".tn-pane.on .sf-tray-dots > .sf-tray-pip").map((n) => n.rect),
  };
}
// The inked part of the activity row: its children with text.
function textRect(sel, fallback) {
  const kids = pick(sel).filter((n) => /\S/.test(n.text) && n.rect[2] > 0 && n.rect[3] > 0 && !/^\+0$/.test(n.text));
  return kids.length ? union(kids.map((n) => n.rect)) : fallback;
}
function union(rects) {
  const x0 = Math.min(...rects.map((r) => r[0]));
  const y0 = Math.min(...rects.map((r) => r[1]));
  const x1 = Math.max(...rects.map((r) => r[0] + r[2]));
  const y1 = Math.max(...rects.map((r) => r[1] + r[3]));
  return [x0, y0, x1 - x0, y1 - y0];
}
// How much two rects overlap, as "WxH"; 0 when they are clear of each other. `touching`: rects that only touch (one's
// edge on the other's, "Wx0") count too, for the line's target against text and cards: a capsule drawn flush on a row
// of text isn't clear of it. Not against a box with room of its own inside (a widget's block, Spine's context labels,
// which the target sits right under), nor between omp's own rows, which stack edge to edge.
function overlap(a, b, touching = false) {
  if (!a || !b) return 0;
  const w = Math.min(a[0] + a[2], b[0] + b[2]) - Math.max(a[0], b[0]);
  const h = Math.min(a[1] + a[3], b[1] + b[3]) - Math.max(a[1], b[1]);
  return w > 0.5 && h > (touching ? -0.5 : 0.5) ? Math.round(w * 10) / 10 + "x" + Math.max(0, Math.round(h * 10) / 10) : 0;
}
// A cell's crop: from `above` px over the composer, or over the line's target where that is higher (over Tern's
// tray), down `below` px into the composer; with attachments down to the composer's foot, since the line can sit
// under them (Console) and the composer's top is the attachments'.
function cropBox(g, above, below) {
  if (!g.editor || !g.pane) return null;
  const top = Math.max(g.pane[1], Math.min(g.editor[1], g.host?.[1] ?? g.editor[1]) - above);
  const bottom = g.chips.length ? g.editor[1] + g.editor[3] + 12 : g.editor[1] + below;
  return [g.pane[0], top, g.pane[2], bottom - top];
}

// What the sheet must say for a cell's settings to be the ones drawn.
function drawnFor(kv) {
  const style = kv["omp-usage.style"] ?? "instrument";
  const place = kv["omp-usage.place"] ?? "above";
  const align = alignOf(kv);
  const metric = kv["omp-usage.metric"] ?? "left";
  const parts = kv["omp-usage.line-parts"] ?? {};
  return (v) => {
    if (!v.line) return false;
    const css = v.css;
    const stacked = css.includes("max-width: 100%;");
    if ((place === "stack") !== stacked) return false;
    if (place === "stack" && !css.includes(align === "right" ? "left: auto;\n\tright: 0;" : align === "left" ? "left: 0;\n\tright: auto;" : "(100% - 0px - 0px -")) return false;
    if (place !== "stack" && (align === "left") === css.includes("Display's Align")) return false;
    // Under the bar moves the input down: the composer's padding rule
    if (place === "below" && !/:not\(\.sf-chat-spine\):not\(\.sf-chat-console\) \.sf-col\[data-role\^='omp\.editor'\] \{\n\tpadding-top/.test(css)) return false;
    if (place === "above" && !css.includes(".sf-col.sf-tray.under {")) return false;
    const has = { instrument: /━/, ring: /[○◔◑◕●]/ };
    // Blocks' bars and Ring's rings are the sheet's, over blank glyphs (render.luau: `blocks_on`, `arc_on`)
    const paints = { blocks: "linear-gradient(116.565deg", arc: "conic-gradient(" };
    const barOn = parts.bar !== false && style !== "compact";
    for (const [s, paint] of Object.entries(paints)) if (css.includes(paint) !== (barOn && s === style)) return false;
    for (const [s, re] of Object.entries(has)) {
      // a stacked Instrument bar is painted over blanks (render.luau stack_of: `boxed`)
      if (barOn && s === style && !(s === "instrument" && place === "stack") && !re.test(v.line)) return false;
      if ((s !== style || !barOn) && re.test(v.line)) return false;
    }
    // shares say the metric's word, except where the line goes compact (several providers, Compact): never the
    // other one's
    if (parts.share !== false || !barOn) {
      const other = metric === "used" ? /\d% left/ : /\d% used/;
      if (other.test(v.line)) return false;
    }
    return true;
  };
}

function checks(g, cell) {
  const place = cell.kv["omp-usage.place"] ?? "above";
  const align = alignOf(cell.kv);
  const out = [];
  const bad = (what) => out.push(what);
  const h = g.host;
  if (!h || h[2] <= 0 || h[3] <= 0) {
    bad(`no hover target (${JSON.stringify(h)})`);
    return out;
  }
  if (g.pane && (h[0] < g.pane[0] - 0.5 || h[0] + h[2] > g.pane[0] + g.pane[2] + 0.5 || h[1] < g.pane[1] - 0.5)) bad(`target ${JSON.stringify(h)} outside pane ${JSON.stringify(g.pane)}`);
  for (const l of g.labels) {
    const o = overlap(h, l.rect);
    if (o) bad(`target overlaps context label "${l.text}" ${JSON.stringify(l.rect)} by ${o}`);
  }
  const o1 = overlap(h, g.widget);
  if (o1) bad(`target overlaps the row above ${JSON.stringify(g.widget)} by ${o1}`);
  const o2 = overlap(h, g.activity, true);
  if (o2) bad(`target overlaps the working row text ${JSON.stringify(g.activity)} by ${o2}`);
  const o3 = overlap(h, g.jobs, true);
  if (o3) bad(`target overlaps the job rows ${JSON.stringify(g.jobs)} by ${o3}`);
  // the tray's box while its cards show, its edge and the progress bar under the cards included: what of it is over
  // the composer (Tern tucks its foot under the composer's top)
  const t = g.trayCards.length && g.tray && g.editor ? [g.tray.rect[0], g.tray.rect[1], g.tray.rect[2], Math.min(g.tray.rect[3], g.editor[1] - g.tray.rect[1])] : null;
  const o4 = t && t[3] > 0 ? overlap(h, t, true) : 0;
  if (o4) bad(`target overlaps the tray ${JSON.stringify(t)} by ${o4}`);
  for (const p of g.pips) {
    const o = overlap(h, p, true);
    if (o) bad(`target overlaps a tray pip ${JSON.stringify(p)} by ${o}`);
  }
  for (const c of g.chips) {
    const o = overlap(h, c, true);
    if (o) bad(`target overlaps an attachment chip ${JSON.stringify(c)} by ${o}`);
  }
  if (g.input) {
    const o = overlap(h, g.input, true);
    if (o) bad(`target overlaps the input ${JSON.stringify(g.input)} by ${o}`);
  }
  // the row above against the working row and the tray (omp's own layout, but the plugin's room rules move them)
  if (g.widget && g.activity) {
    const o = overlap(g.widget, g.activity);
    if (o) bad(`row above overlaps the working row by ${o}`);
  }
  if (g.editor && g.meter) {
    const spine = g.dockCls.includes("sf-chat-spine");
    if (place === "below" && !spine) {
      if (h[1] + 0.5 < g.meter[1] + g.meter[3] - 3) bad(`Under the bar: target top ${h[1]} above the hairline (meter ${JSON.stringify(g.meter)})`);
    }
    if ((place === "above" || place === "stack") && !spine) {
      if (h[1] + h[3] > g.meter[1] + 1.5) bad(`target bottom ${h[1] + h[3]} below the meter top ${g.meter[1]}`);
    }
    // across the composer, where the line is narrower than it: from its left, in its middle, at its right (Console's
    // across its context bar, which starts past the prompt's gutter)
    const box = g.dockCls.includes("sf-chat-console") ? g.meter : g.editor;
    if (h[2] < box[2] - 60) {
      const mid = box[0] + box[2] / 2;
      const off = align === "left" ? h[0] - box[0] : align === "right" ? box[0] + box[2] - (h[0] + h[2]) : Math.abs(h[0] + h[2] / 2 - mid);
      if (off > (align === "center" ? 4 : 40)) bad(`${align}: target ${JSON.stringify(h)} isn't at the composer's ${align} (${JSON.stringify(box)})`);
    }
  }
  return out;
}

// Returns a problem when the composer doesn't end up with the chips the cell asks for, so a cell never passes
// without the attachment it's meant to test.
async function setChips(n) {
  const have = pick(".tn-pane.on [data-role='omp.composer.chips'] > .sf-card").length;
  if (n > 0 && have === 0) {
    const input = pick(".tn-pane.on .sf-editor")[0]?.rect;
    const png = attachPng(ROOT);
    serve.ctl("drop", Math.round(input[0] + input[2] / 2), Math.round(input[1] + input[3] / 2), "file", `"${png}"`);
    if (!(await waitFor(() => pick(".tn-pane.on [data-role='omp.composer.chips'] > .sf-card").length > 0, 10_000, 250))) return `no attachment chip 10 s after dropping ${png}`;
  } else if (n === 0 && have > 0) {
    serve.ctl("click", ".tn-pane.on .sf-editor");
    serve.ctl("key", "ctrl+a");
    serve.ctl("key", "Backspace");
    if (!(await waitFor(() => pick(".tn-pane.on [data-role='omp.composer.chips'] > .sf-card").length === 0, 10_000, 250))) return "attachment chip still there 10 s after clearing the composer";
  }
  // nothing is ever sent: the composer must not hold text that isn't an attachment's token
  return null;
}

const results = [];
let kvNow = {};
for (const [i, cell] of plan.cells.entries()) {
  const name = `${String(i).padStart(3, "0")}-${cell.name}`;
  // the sheet before this cell's writes: a cell is judged on a sheet drawn after them (or, when nothing it shows
  // changed, on the same one once a poll or two has gone by)
  const before = profile.sheet("usage");
  // settings: the cell's, the rest back to their defaults
  const patch = {};
  for (const key of KEYS) patch[`omp-usage.${key}`] = undefined;
  Object.assign(patch, cell.kv);
  profile.writeKv(patch);
  kvNow = cell.kv;
  if (cell.row !== undefined) setCtl({ widget: ROWS[cell.row] ?? null });
  if (cell.ctl) setCtl(cell.ctl);
  const chipProblem = cell.chips !== undefined ? await setChips(cell.chips) : null;
  if (cell.cache) {
    const { build } = await import("./sweep-caches.mjs");
    profile.writeCache(await build(cell.cache, Date.now(), cell.age ?? 0));
  }
  // first-version, oversize and missing caches (fixtures.mjs, as the matrix writes them)
  if (cell.fixture) {
    const F = await import("./fixtures.mjs");
    const now = Date.now();
    if (cell.fixture === "v1") profile.writeCache(F.doc(now, { v1: true, claude: F.claude(now, { r5: 0.57, r7: 0.44 }) }));
    else if (cell.fixture === "oversize") profile.writeCache(JSON.stringify({ ...F.doc(now, { claude: F.claude(now, { r5: 0.1 }) }), padding: "x".repeat(1100 * 1024) }));
    else if (cell.fixture === "missing") rmSync(profile.cachePath, { force: true });
    else if (cell.fixture === "garbage") profile.writeCache("{ not json");
  }
  if (cell.status !== undefined) profile.setStatus(cell.status);
  for (const args of cell.app ?? []) serve.ctl(...args);
  if (cell.size) serve.ctl("size", cell.size[0], cell.size[1]);
  const t0 = Date.now();
  const test = drawnFor(cell.kv);
  const extra = cell.expect ? new RegExp(cell.expect) : null;
  const lineExtra = cell.lineExpect ? new RegExp(cell.lineExpect) : null;
  const cssExtra = cell.cssExpect ? new RegExp(cell.cssExpect) : null;
  const view = await waitFor(() => {
    const v = profile.view();
    const fresh = v.css !== (before ?? "") || Date.now() - t0 > (cell.grace ?? 3500);
    return fresh && test(v) && (!extra || extra.test(v.line + "\n" + (v.card ?? ""))) && (!lineExtra || lineExtra.test(v.line)) && (!cssExtra || cssExtra.test(v.css)) && (cell.dim === undefined || v.dim === cell.dim) ? v : null;
  }, cell.timeout ?? 25_000, 250);
  const drawnMs = Date.now() - t0;
  if (cell.row !== undefined) {
    const wantRow = ROWS[cell.row];
    await waitFor(() => {
      const w = pick(".tn-pane.on .sf-dock *").some((n) => /^(QA widget|Optimizing skills failed)/.test(n.text));
      return Boolean(wantRow) === w ? true : null;
    }, 10_000, 300);
  }
  await sleep(cell.settle ?? 1600);
  const g1 = geo();
  const line1 = profile.view().line;
  await sleep(cell.idle ?? 0);
  const g = cell.idle ? geo() : g1;
  // a countdown ticking over ("2h" to "1h 59m") changes the line's text, and so the target's width, legitimately
  const retexted = cell.idle && profile.view().line !== line1;
  const want = [cell.expect && `/${cell.expect}/`, cell.lineExpect && `line /${cell.lineExpect}/`, cell.cssExpect && `css /${cell.cssExpect}/`, cell.dim !== undefined && `dim ${cell.dim}`].filter(Boolean).join(", ");
  const problems = view ? checks(g, cell) : [`not drawn within ${drawnMs} ms${want ? ` (waiting for ${want})` : ""}; line: ${profile.view().line}\n   card: ${(profile.view().card ?? "").replaceAll("\n", " | ")}\n   dim: ${profile.view().dim}`];
  if (chipProblem) problems.push(chipProblem);
  if (view && cell.lineNot && new RegExp(cell.lineNot).test(view.line)) problems.push(`line shows /${cell.lineNot}/: ${view.line.replaceAll("\n", " | ")}`);
  if (view && cell.cssNot && new RegExp(cell.cssNot).test(view.css)) problems.push(`sheet has /${cell.cssNot}/`);
  if (view && cell.cardRowsMax && (view.card ?? "").split("\n").length > cell.cardRowsMax) problems.push(`card has ${(view.card ?? "").split("\n").length} rows, over ${cell.cardRowsMax}`);
  if (view && cell.cardRowsMin && (view.card ?? "").split("\n").length < cell.cardRowsMin) problems.push(`card has ${(view.card ?? "").split("\n").length} rows, under ${cell.cardRowsMin}`);
  if (view && cell.notExpect && new RegExp(cell.notExpect).test(view.line + "\n" + (view.card ?? ""))) {
    problems.push(`saw /${cell.notExpect}/ that shouldn't show: line ${view.line.replaceAll("\n", " | ")} card ${(view.card ?? "").replaceAll("\n", " | ")}`);
  }
  // every share the line says is one the card says too (the card shows every window either way)
  if (view && view.card && cell.consistent !== false) {
    const nums = (s) => [...s.matchAll(/(>99|<1|\d+)%/g)].map((m) => m[1]);
    const card = nums(view.card);
    const missing = nums(view.line).filter((n) => !card.includes(n));
    if (missing.length) problems.push(`line shares ${JSON.stringify(missing)} not in the card (line ${view.line.replaceAll("\n", " | ")})`);
  }
  if (cell.idle) {
    for (const k of ["editor", "host", "meter"]) {
      if (k === "host" && retexted) continue;
      if (JSON.stringify(g1[k]) !== JSON.stringify(g[k])) problems.push(`idle layout shift: ${k} ${JSON.stringify(g1[k])} → ${JSON.stringify(g[k])} over ${cell.idle} ms`);
    }
  }
  let parse = null;
  if (cell.parse) {
    const f = join(ev, `${name}.css`);
    writeFileSync(f, view?.css ?? "");
    const reply = serve.ctl("css", "probe:qa-check", f);
    serve.ctl("css", "probe:qa-check");
    parse = (reply.errors ?? []).length;
    if (!reply.ok || parse) problems.push(`sheet parse errors: ${JSON.stringify(reply.errors ?? reply).slice(0, 300)}`);
  }
  let shotPath = null;
  if (cell.shot !== false) {
    serve.ctl("move", 5, 5);
    await sleep(300);
    const png = serve.shot(`${plan.label}-${name}`);
    const c = crop(png, cropBox(g, cell.above ?? 130, cell.below ?? 50), 0) ?? png;
    shotPath = join(ev, `${name}.png`);
    copyFileSync(c, shotPath);
  }
  let hoverPath = null;
  if (cell.hover) {
    serve.ctl("hover", HOST_SEL);
    await sleep(1800);
    const h = g.host;
    const hit = h ? serve.ctl("pick", Math.round(h[0] + h[2] / 2), Math.round(h[1] + h[3] / 2)) : null;
    const path = String(hit?.path ?? "");
    // the target itself (the empty chips row or the first chip's end slot) must be what the pointer finds there; its
    // width may have moved with a redraw since it was measured
    const last = path.split(">").slice(-1)[0] ?? "";
    const isHost = /sf-card-end/.test(last) || (/sf-row/.test(last) && /sf-void|sf-hidden/.test(last) && hit?.rect?.[1] === h?.[1]);
    if (h && !isHost) problems.push(`hover target not hit at its centre: ${path.split(">").slice(-2).join(">")} ${JSON.stringify(hit?.rect)}`);
    const png = serve.shot(`${plan.label}-${name}-hover`);
    const c = crop(png, cropBox(g, 520, 60), 0) ?? png;
    hoverPath = join(ev, `${name}-hover.png`);
    copyFileSync(c, hoverPath);
    serve.ctl("move", 5, 5);
  }
  const entry = { label: plan.label, name, kv: cell.kv, row: cell.row, chips: cell.chips, cache: cell.cache, age: cell.age, drawnMs, pass: problems.length === 0, problems, line: view?.line ?? null, card: view?.card ?? null, dim: view?.dim, geo: g, dock: g.dockCls, shot: shotPath, hover: hoverPath };
  results.push(entry);
  appendFileSync(join(ROOT, "results.jsonl"), JSON.stringify(entry) + "\n");
  console.log(`${entry.pass ? "PASS" : "FAIL"} ${plan.label} ${name} (${drawnMs} ms)${problems.length ? "\n   " + problems.join("\n   ") : ""}`);
}
// leave the cell state neutral
setCtl({ widget: null });
console.log(`DONE ${plan.label}: ${results.filter((r) => r.pass).length}/${results.length} pass`);
