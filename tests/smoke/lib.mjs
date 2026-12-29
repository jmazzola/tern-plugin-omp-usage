// The smoke matrix's harness: a throwaway Tern profile, headless `tern serve` sessions driven with `tern ctl`, a real
// omp in an agent pane, and the plugin's cache, settings and omp status under the test's control. Nothing here touches
// the user's Tern settings, plugins, plugin data, omp config or ~/.omp/cache:
// - Tern runs with TERN_CONFIG_DIR, LOCALAPPDATA, USERPROFILE and HOME in the profile, and loads a snapshot of the
//   plugin as a fixture (`ctl plugins fixtures`), with an empty `.git` so it acts as a linked clone (no extension
//   setup) and update checks off.
// - omp runs through a wrapper with a home of its own (so no extension writes any cache the plugin reads), temp
//   sessions, the user's agent dir for its accounts (read only), and an overlay whose only extension is
//   demo-status.js: a usage-shaped status the test sets, and another extension's status.
// - The snapshot's render.luau and widget.luau get a marked scaffold that writes each sheet they install to the
//   plugin's data folder, which is how the matrix reads the line and the card (a pseudo-element's text isn't in
//   `ctl tree`) and checks the widget's sheet parses.
import { execFileSync, spawn } from "node:child_process";
import {
  cpSync,
  existsSync,
  mkdirSync,
  openSync,
  readdirSync,
  readFileSync,
  renameSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import { readdir, rm } from "node:fs/promises";
import { homedir, hostname } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { crc32, deflateSync } from "node:zlib";

export const REPO = resolve(dirname(fileURLToPath(import.meta.url)), "..", "..");
// The plugin a profile loads: this repo, or QA_PLUGIN_SRC, another checkout of it (e.g. the last release, as the
// baseline a sweep compares against). The harness itself always comes from this repo.
export const PLUGIN_SRC = process.env.QA_PLUGIN_SRC ? resolve(process.env.QA_PLUGIN_SRC) : REPO;
export const TERN = process.env.TERN_CLI ?? (process.platform === "win32" ? "tern.com" : "tern");
export const OMP = process.env.OMP_EXE ?? join(process.env.LOCALAPPDATA ?? "", "Tern", "omp", "bin", "omp.exe");
export const AGENT_DIR = process.env.PI_CODING_AGENT_DIR ?? join(homedir(), ".omp", "agent");
export const sleep = (ms) => new Promise((done) => setTimeout(done, ms));

// The computer's name, which no screenshot or saved text may show (the composer's footer has it).
const HOST = hostname();
const HOST_WORD = new RegExp(`\\b${HOST.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}\\b`, "i");
export const redact = (text) => String(text).replace(new RegExp(HOST_WORD.source, "gi"), "dev-box");

const SCAFFOLD = "-- QA-SCAFFOLD (smoke matrix only, never in the repo)";
// By file; a file the plugin doesn't have (an older checkout in QA_PLUGIN_SRC) is left alone.
const SCAFFOLDS = {
  "render.luau": [
    ["\t\ttern.css(SHEET, css)\n", `\t\ttern.css(SHEET, css)\n\t\tpcall(tern.fs.write, tern.plugin.data .. "/qa-usage.css", css) ${SCAFFOLD}\n`],
    ["\t\ttern.css(FACTS_SHEET, css)\n", `\t\ttern.css(FACTS_SHEET, css)\n\t\tpcall(tern.fs.write, tern.plugin.data .. "/qa-usage-facts.css", css) ${SCAFFOLD}\n`],
    ["\t\ttern.css(UNFOCUSED_SHEET, css)\n", `\t\ttern.css(UNFOCUSED_SHEET, css)\n\t\tpcall(tern.fs.write, tern.plugin.data .. "/qa-usage-unfocused.css", css) ${SCAFFOLD}\n`],
  ],
  "widget.luau": [
    ["\t\ttern.css(SHEET, css)\n", `\t\ttern.css(SHEET, css)\n\t\tpcall(tern.fs.write, tern.plugin.data .. "/qa-widget.css", css) ${SCAFFOLD}\n`],
  ],
};

export const DEFAULT_STATUS = "Claude 5h ███░░░░░ 33% left (1h 2m) · 7d ██████░░ 77% left (3d 4h)";

// On Windows the rename fails (EPERM, EBUSY) while Tern has the file open to read it: a few tries, 50 ms apart.
function writeAtomic(path, text) {
  mkdirSync(dirname(path), { recursive: true });
  const tmp = `${path}.${process.pid}.tmp`;
  writeFileSync(tmp, text);
  for (let tries = 0; ; tries += 1) {
    try {
      renameSync(tmp, path);
      return;
    } catch (err) {
      if (tries >= 10 || !["EPERM", "EBUSY", "EACCES"].includes(err.code)) throw err;
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 50);
    }
  }
}

export class Profile {
  constructor(root) {
    this.root = root;
    this.cfg = join(root, "cfg");
    this.local = join(root, "local");
    this.home = join(root, "home");
    this.omphome = join(root, "omphome");
    this.work = join(root, "work");
    this.fx = join(root, "fx");
    this.plugin = join(root, "plugin");
    this.shots = join(root, "shots");
    this.data = join(this.cfg, "plugin-data", "omp-usage");
    this.cachePath = join(this.home, ".omp", "cache", "usage-remaining.json");
    this.wrapper = join(root, "omp-smoke.cmd");
    this.probe = join(root, "probe.css");
  }

  // A fresh profile: the plugin snapshot (with the scaffold), its settings, and omp's wrapper and overlay. `beatMs`:
  // the overlay also sets a status that counts every beatMs ms (see demoStatus).
  prepare(kv = {}, { beatMs = 0 } = {}) {
    // a serve that was just quit can still hold omp's native module for a few seconds (EPERM on Windows)
    rmSync(this.root, { recursive: true, force: true, maxRetries: 60, retryDelay: 500 });
    for (const dir of [this.cfg, this.local, dirname(this.cachePath), this.omphome, this.work, this.shots, this.data]) {
      mkdirSync(dir, { recursive: true });
    }
    mkdirSync(join(this.fx, "app", "tern", "goldens"), { recursive: true });
    mkdirSync(join(this.fx, "app", "tern-plugins", "fixtures"), { recursive: true });
    this.snapshot();
    writeFileSync(join(this.fx, "app", "tern-plugins", "fixtures", "omp-usage.path"), this.plugin);
    this.writeKv({ "omp-usage.update-every": "off", ...kv });
    writeFileSync(
      join(this.cfg, "settings.json"),
      JSON.stringify({ theme: "Dark", theme_dark: "titanium", widgets: [{ id: "cwd" }, { id: "spacer" }, { id: "status" }] }, null, 1)
    );
    writeFileSync(this.probe, ".sf-status .sf-st-l > .sf-seg:first-child { display: none !important; }\n");
    // what Tern leaves out of a bar short of room: single facts (`.sf-drop`), or all of them at once (`.sf-cut`).
    // `div` ranks it between two rules with three and four classes: over Tern's own (it is in an `@scope`, which wins a
    // tie), and under the plugin's that hides the facts its line redraws, whichever sheet came last.
    writeFileSync(join(this.root, "uncut.css"), "div .sf-row[data-role='omp.composer.bar'] :is(.sf-drop, .sf-cut) { display: flex !important; }\n");
    writeFileSync(join(this.root, "demo-status.js"), demoStatus(beatMs));
    this.setStatus(DEFAULT_STATUS);
    const slash = (p) => p.replaceAll("\\", "/");
    // QA_OMP_OVERLAY: more omp settings for a sweep (YAML, top-level keys), e.g. a cheap model for subagents
    const more = process.env.QA_OMP_OVERLAY ?? "";
    // the model the fixture caches have an entry for (fixtures.mjs, sweep-caches.mjs: chip Opus 5.5), whatever the
    // user's own default is: under any other, Current model finds no entry and the line shows the overlay's status
    const model = /^modelRoles:/m.test(more) ? "" : "modelRoles:\n  default: anthropic/claude-opus-5-5\n";
    writeFileSync(
      join(this.root, "overlay.yml"),
      `statusLine:\n  showHookStatus: true\nextensions:\n  - ${slash(join(this.root, "demo-status.js"))}\n${model}${more}`
    );
    writeFileSync(
      this.wrapper,
      [
        "@echo off",
        "rem Smoke matrix only: omp with its own home, temp sessions, the user's agent dir read only, and the test overlay.",
        `set "USERPROFILE=${this.omphome}"`,
        `set "HOME=${this.omphome}"`,
        `set "PI_CODING_AGENT_DIR=${AGENT_DIR}"`,
        `set "PI_CONFIG_FILES=${join(this.root, "overlay.yml")}"`,
        `set "PI_CODING_AGENT_SESSION_DIR=${join(this.root, "sessions")}"`,
        `cd /d "${this.work}"`,
        `"${OMP}" %*`,
        "",
      ].join("\r\n")
    );
    return this;
  }

  // The plugin as it is in PLUGIN_SRC now, with the scaffold: a new profile's, or a running one's again (`ctl plugins
  // fixtures` then loads it).
  snapshot() {
    mkdirSync(join(this.plugin, ".git"), { recursive: true });
    for (const name of readdirSync(PLUGIN_SRC)) {
      if (name.endsWith(".luau") || name === "plugin.toml" || name === "bar.css") {
        cpSync(join(PLUGIN_SRC, name), join(this.plugin, name));
      }
    }
    cpSync(join(PLUGIN_SRC, "omp"), join(this.plugin, "omp"), { recursive: true });
    for (const [file, pairs] of Object.entries(SCAFFOLDS)) {
      const path = join(this.plugin, file);
      if (!existsSync(path)) continue;
      let text = readFileSync(path, "utf8");
      for (const [from, to] of pairs) {
        if (!text.includes(from)) throw new Error(`scaffold anchor not found in ${file}: ${JSON.stringify(from)}`);
        text = text.replace(from, to);
      }
      writeFileSync(path, text);
    }
  }

  // Ends a profile once every serve on it has quit: deletes all of it but the PNG shots (what a QA report points to)
  // and the serves' own logs, so a sweep of many serves doesn't leave omp's native module (170 MB a profile), Tern's
  // and omp's data, and the shots' layout JSON behind. Retries while a serve that just quit still holds files (EPERM,
  // EBUSY on Windows); two at once are fine. Returns how many shots it kept.
  async dispose() {
    const list = (dir, opts) => readdir(dir, opts).catch((err) => (err.code === "ENOENT" ? [] : Promise.reject(err)));
    const kept = (name) => name === "shots" || /^serve-.*\.log$/.test(name);
    const doomed = (await list(this.root)).filter((name) => !kept(name)).map((name) => join(this.root, name));
    const files = (await list(this.shots, { recursive: true, withFileTypes: true })).filter((entry) => entry.isFile());
    for (const entry of files) if (!entry.name.endsWith(".png")) doomed.push(join(entry.parentPath, entry.name));
    const settled = await Promise.allSettled(doomed.map((path) => rm(path, { recursive: true, force: true, maxRetries: 20, retryDelay: 250 })));
    const failed = settled.filter((result) => result.status === "rejected").map((result) => result.reason.message);
    if (failed.length) throw new Error(`couldn't delete all of ${this.root}:\n${failed.join("\n")}`);
    return files.filter((entry) => entry.name.endsWith(".png")).length;
  }

  env() {
    return {
      ...process.env,
      TERN_CONFIG_DIR: this.cfg,
      LOCALAPPDATA: this.local,
      USERPROFILE: this.home,
      HOME: this.home,
      STENCIL_FIXTURE_ROOT: join(this.fx, "app", "tern"),
    };
  }

  writeCache(docOrText) {
    writeAtomic(this.cachePath, typeof docOrText === "string" ? docOrText : JSON.stringify(docOrText));
  }

  kvPath() {
    return join(this.data, "kv.json");
  }

  readKv() {
    try {
      return JSON.parse(readFileSync(this.kvPath(), "utf8"));
    } catch {
      return {};
    }
  }

  // Sets (or with undefined, removes) settings in the plugin's tern.kv, as another window would.
  writeKv(patch) {
    const kv = this.readKv();
    for (const [key, value] of Object.entries(patch)) {
      if (value === undefined) delete kv[key];
      else kv[key] = value;
    }
    writeAtomic(this.kvPath(), JSON.stringify(kv, null, 1));
  }

  // The usage status demo-status.js sets (it reads this every 2 s).
  setStatus(text) {
    writeAtomic(join(this.root, "status.txt"), text);
  }

  // A widget demo-status.js shows above the composer, as an extension's would (it reads this every 2 s): the kind
  // of block that sits right above the line. Empty: none.
  setWidget(text) {
    writeAtomic(join(this.root, "widget.txt"), text);
  }

  // A yes/no question demo-status.js has omp ask over the composer, which folds under it as it does under a `/live`
  // call or a tool approval (it reads this every 2 s). Empty: withdrawn.
  setQuestion(text) {
    writeAtomic(join(this.root, "question.txt"), text);
  }

  // The plugin's last installed sheet (`usage`, `usage-facts`, `usage-unfocused` or `widget`), as the scaffold wrote
  // it; null before any.
  sheet(name = "usage") {
    const path = join(this.data, `qa-${name}.css`);
    return existsSync(path) ? readFileSync(path, "utf8") : null;
  }

  // The line and the hover card's text, from the last `usage` sheet (no-break spaces read as spaces, and without the
  // word joiners that keep a part of the line from wrapping).
  view() {
    const css = this.sheet("usage") ?? "";
    const contents = [...css.matchAll(/content: "((?:[^"\\]|\\.)*)"/g)].map((m) => m[1]).filter((s) => s !== "");
    const decode = (s) => s.replace(/\\A ?/g, "\n").replace(/\\(["\\])/g, "$1").replaceAll("\u00a0", " ").replaceAll("\u2060", "");
    return {
      line: contents.length ? decode(contents[0]) : null,
      card: contents.length > 1 ? decode(contents[contents.length - 1]) : null,
      dim: css.includes("r g b / 45%)"),
      css,
    };
  }
}

// Smoke tests only: a usage-shaped status (from status.txt beside this file) and another extension's status. With
// `beatMs`, a third status counts every beatMs ms: omp redraws, and Tern runs the window's plugin timers on time. A
// headless window runs them only when something in it changes: never without an omp pane, and about every 10 s with
// an idle one.
const demoStatus = (beatMs) => `// Smoke tests only: a usage-shaped status (from status.txt beside this file) and another extension's status.
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
const here = dirname(fileURLToPath(import.meta.url));
const read = (name) => { try { return readFileSync(join(here, name), "utf8").trim(); } catch { return ""; } };
const usage = () => read("status.txt");
export default function demoStatus(pi) {
  pi.on("session_start", async (_event, ctx) => {
    let last = usage();
    let widget = "";
    let question = "";
    let asked;
    ctx.ui.setStatus("qa-usage", last);
    ctx.ui.setStatus("qa-other", "demo: other extension");
    setInterval(() => {
      const now = usage();
      if (now !== last) { last = now; ctx.ui.setStatus("qa-usage", now); }
      const block = read("widget.txt");
      if (block !== widget) { widget = block; ctx.ui.setWidget("qa-widget", block ? block.split("\\n") : undefined); }
      const ask = read("question.txt");
      if (ask !== question) {
        question = ask;
        asked?.abort();
        asked = ask ? new AbortController() : undefined;
        if (ask) ctx.ui.confirm("QA question", ask, { signal: asked.signal }).catch(() => {});
      }
    }, 2000);${
  beatMs > 0 ? `\n    let beat = 0;\n    setInterval(() => { beat += 1; ctx.ui.setStatus("qa-beat", "beat " + beat); }, ${beatMs});` : ""
}
  });
}
`;

export class Serve {
  constructor(profile, port, label) {
    this.profile = profile;
    this.port = port;
    this.label = label;
    this.log = join(profile.root, `serve-${label}.log`);
  }

  async start() {
    const out = openSync(this.log, "a");
    this.child = spawn(TERN, ["serve", "--control", String(this.port), "--out", this.profile.shots], {
      env: this.profile.env(),
      cwd: this.profile.work,
      stdio: ["ignore", out, out],
      windowsHide: true,
    });
    // generous: with several serves starting at once (a QA sweep) or a game on the GPU, the control endpoint can take
    // minutes to come up
    const until = Date.now() + 300_000;
    while (Date.now() < until) {
      // a ctl that can't connect comes back without `ok`: only a reply counts
      if (this.ctl("stats").ok === true) return this;
      await sleep(500);
    }
    throw new Error(`tern serve on ${this.port} didn't start (see ${this.log})`);
  }

  // One `tern ctl` command; the reply as JSON when it is.
  ctl(...args) {
    let text;
    try {
      text = execFileSync(TERN, ["ctl", "--control", String(this.port), ...args.map(String)], {
        encoding: "utf8",
        timeout: 90_000,
        stdio: ["ignore", "pipe", "pipe"],
      });
    } catch (err) {
      text = String(err.stdout ?? "") || String(err.message);
    }
    try {
      return JSON.parse(text);
    } catch {
      return { raw: text };
    }
  }

  // Visible nodes for a selector: [{ text, class, rect, … }].
  tree(selector) {
    return this.ctl("tree", selector).nodes ?? [];
  }

  // Opens one omp pane alone in the window and waits for its composer; loads the plugin first unless `plugins` is
  // false (a test that loads it later, in several windows at once).
  async openAgent({ width = 1400, height = 640, plugins = true } = {}) {
    if (plugins) this.ctl("plugins", "fixtures");
    this.ctl("size", width, height);
    this.ctl("agent-command", this.profile.wrapper);
    this.ctl("block", "agent");
    this.ctl("focus", "left");
    this.ctl("close");
    await this.waitForChip();
    this.ctl("css", "probe:hidehost", this.profile.probe);
    return this;
  }

  async waitForChip(timeout = 300_000) {
    const until = Date.now() + timeout;
    while (Date.now() < until) {
      const chip = this.tree(".tn-pane.on [data-role='omp.composer.model']")[0];
      if (chip?.text) return chip.text;
      await sleep(1000);
    }
    throw new Error("no omp composer appeared");
  }

  // Tern's chat style, picked from the palette: a headless serve takes it neither from settings.json nor from a reload.
  async chatStyle(name) {
    this.ctl("palette", `chat style: ${name}`);
    await sleep(900);
    const found = (this.tree(".tn-pl-item.sel")[0]?.text ?? "").toLowerCase() === `chat style: ${name}`;
    this.ctl("key", found ? "Enter" : "Escape");
    await sleep(1500);
  }

  // A screenshot, kept only if the computer's name shows nowhere in it.
  shot(name) {
    this.ctl("css", "probe:hidehost", this.profile.probe);
    const visible = this.tree(".sf-status .sf-seg").map((node) => node.text ?? "");
    if (visible.some((text) => HOST_WORD.test(text))) throw new Error("the computer's name is visible: not shooting");
    const reply = this.ctl("shot", name);
    const layout = reply.layout && existsSync(reply.layout) ? readFileSync(reply.layout, "utf8") : "";
    if (HOST_WORD.test(layout)) {
      rmSync(reply.png, { force: true });
      rmSync(reply.layout, { force: true });
      throw new Error(`shot ${name} had the computer's name in it: deleted`);
    }
    return reply.png;
  }

  async quit() {
    this.ctl("quit");
    await sleep(1500);
    try {
      this.child?.kill();
    } catch {
      // gone already
    }
  }
}

// A 64×48 picture to drop into the composer as an attachment, written into `dir` when it isn't there yet, so a fresh
// QA_SWEEP_DIR has one. Returns its path with forward slashes, as `ctl drop` takes it.
export function attachPng(dir) {
  const path = join(dir, "qa-attach.png");
  if (!existsSync(path)) {
    const [w, h] = [64, 48];
    const raw = Buffer.alloc((w * 3 + 1) * h);
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) raw.set([70 + x, 110 + y, 200], y * (w * 3 + 1) + 1 + x * 3);
    const chunk = (type, data) => {
      const body = Buffer.concat([Buffer.from(type, "latin1"), data]);
      const head = Buffer.alloc(4);
      head.writeUInt32BE(data.length);
      const tail = Buffer.alloc(4);
      tail.writeUInt32BE(crc32(body));
      return Buffer.concat([head, body, tail]);
    };
    const ihdr = Buffer.alloc(13);
    ihdr.writeUInt32BE(w, 0);
    ihdr.writeUInt32BE(h, 4);
    ihdr.set([8, 2, 0, 0, 0], 8);
    mkdirSync(dir, { recursive: true });
    const signature = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    writeFileSync(path, Buffer.concat([signature, chunk("IHDR", ihdr), chunk("IDAT", deflateSync(raw)), chunk("IEND", Buffer.alloc(0))]));
  }
  return path.replaceAll("\\", "/");
}

// Waits until `test()` returns something truthy (polling every `every` ms); returns it, or null at the timeout.
export async function waitFor(test, timeout = 30_000, every = 250) {
  const until = Date.now() + timeout;
  for (;;) {
    const value = await test();
    if (value) return value;
    if (Date.now() >= until) return null;
    await sleep(every);
  }
}

// Crops a 2x shot to a CSS-px box (with a margin) with Python's PIL, when it's there; returns the crop's path or null.
export function crop(png, box, margin = 12) {
  if (!png || !box) return null;
  const [x, y, w, h] = box;
  const out = png.replace(/\.png$/, "-crop.png");
  const script = [
    "import sys",
    "from PIL import Image",
    "im = Image.open(sys.argv[1])",
    "x, y, w, h, m = (float(v) for v in sys.argv[3:8])",
    "box = (max(0, int((x - m) * 2)), max(0, int((y - m) * 2)), min(im.size[0], int((x + w + m) * 2)), min(im.size[1], int((y + h + m) * 2)))",
    "im.crop(box).save(sys.argv[2])",
  ].join("\n");
  try {
    execFileSync("python", ["-c", script, png, out, x, y, w, h, margin], { stdio: "ignore", timeout: 30_000 });
    return out;
  } catch {
    return null;
  }
}

// How much of a CSS-px box, in percent of its pixels, looks different (by over 24 of 255) in another 2x shot, where the
// box may lie elsewhere; null without Python's PIL.
export function unlike(png, [x, y, w, h], other, [ox, oy]) {
  const script = [
    "import sys",
    "from PIL import Image, ImageChops",
    "n = [round(float(v) * 2) for v in sys.argv[3:9]]",
    "def cut(path, x, y): return Image.open(path).convert('RGB').crop((x, y, x + n[4], y + n[5]))",
    "seen = ImageChops.difference(cut(sys.argv[1], n[0], n[1]), cut(sys.argv[2], n[2], n[3])).convert('L').histogram()",
    "print(100 * sum(seen[25:]) / sum(seen))",
  ].join("\n");
  try {
    return Number(execFileSync("python", ["-c", script, png, other, x, y, ox, oy, w, h], { encoding: "utf8", timeout: 30_000 }));
  } catch {
    return null;
  }
}

// Lines of a serve log (Tern writes it under the profile's LOCALAPPDATA) that mention the plugin.
export function pluginLog(profile) {
  const dir = join(profile.local, "Tern", "Logs");
  if (!existsSync(dir)) return [];
  const lines = [];
  for (const name of readdirSync(dir)) {
    const path = join(dir, name);
    if (!statSync(path).isFile()) continue;
    for (const line of readFileSync(path, "utf8").split(/\r?\n/)) {
      if (/omp-usage|omp Usage/.test(line)) lines.push(redact(line));
    }
  }
  return lines;
}
