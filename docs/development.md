# How omp Usage works

To work on it, link a clone (see [From a clone](install.md#from-a-clone)).

| Part | What it does |
| --- | --- |
| `omp/extensions/usage-remaining.js` | The omp extension. Fetches omp's usage and the configured sources' quotas, sets the line as an extension status, and caches every model's and provider's line and details. `omp/package.json` names it, so `omp plugin link` loads the `omp/` folder as omp's plugin `omp-usage` |
| `omp/extensions/usage-sources/` | The CLIProxyAPI and Keeper clients, the sources file, freshness, the amounts and estimates, and which of a provider's numbers an account can spend once its plan runs out (`credits.js`) |
| `plugin.toml`, `bar.css` | The Tern plugin's manifest, and the style sheet for the Update omp Usage pill, the widget bar's gauge and omp's bar |
| `window.luau` | The Tern plugin's entry point. Polls the focused omp pane, draws its line (and the other omp panes' in its tab, while they'd all show the same one), feeds the widget bar's omp Usage widget, and registers the commands and the widget bar's segment (a gauge, with a warning while a window runs ahead of its pace) |
| `widget.luau` | The widget bar's omp Usage widget: the line's lead window (or its lowest), and a card Tern draws from the hover card's rows, in full or a row per window (headings, a meter per window, tabs per provider), with a sheet of its own for the providers' colors and logos. It builds only while the widget is in the bar, puts itself in the bar or takes itself out for the panel's Widget tab and the palette, and gives that tab what it previews |
| `data.luau` | What the views draw from: the cache, the settings in `tern.kv`, the providers and their colors, and omp's composer as read from a pane |
| `render.luau` | The line, its comets and its card, as CSS |
| `credits.luau` | The Credits setting: which windows an account's credits or money stand in for, how amounts read, their rows in the card, and the file that has the extension read a Codex balance |
| `icons.luau` | Providers' logos (LobeHub's lobe-icons, MIT), as data-URL SVGs in a provider's colors, for the line and the quota details' headings |
| `details.luau` | The quota details |
| `alerts.luau` | Alerts: a toast when a window falls to 25%, 10% or 0% left, and 3 days, 1 day and 2 hours before a saved reset expires, each said once across every Tern window |
| `update.luau` | Update checks, the update card, and installing updates |
| `extension.luau` | Linking the omp extension into omp's plugins, for an installed copy |

Each `.luau` file is its own Luau chunk, and a chunk can only hold 200 locals at once (constants don't count). Go
over that and Tern refuses to load the plugin, with nothing but a warning in its log to show for it. A feature that
needs a lot of top-level locals gets a file of its own.

## The cache

The extension caches every line in `~/.omp/cache/usage-remaining.json`. Current model, All and Selected providers,
subagent models, accounts, the card's reset times, pace, the widget bar and alerts all read from it.

How old the numbers are goes by each entry's `observedAt`: when omp actually fetched them. omp answers `omp usage`
from its own cache, refreshing each account about every 5 minutes, and keeps serving the last good report for up to
a day when the provider can't be reached, so a fetch that succeeds doesn't mean new numbers; `observedAt` comes from
omp's own fetch time, and a fetch that fails doesn't move it. Numbers more than 10 minutes past `observedAt` are drawn
faded with their age (`as of 21m ago`); past 30 minutes they aren't drawn at all, and the line falls back to the
focused session's own status (as it does for a pane over SSH or in WSL, whose omp writes no cache here). Pace is
worked out at `observedAt` too, and reset times come from the windows' `resetsAt`, so neither drifts as the numbers
age. A window omp says comes back bit by bit (its `resetLabel` is `regen` or `tick`) is written without one. Credits
that go for good at their `resetsAt` (`resetLabel` `expires`: Kiro's trial and add-on ones) have `expires` set, and are
left out once they're spent. What none of omp's requests use up (Copilot's completions) is in the details only, and what
no longer pays for any (the credits of a Devin plan that has quotas now) is left out. How long a window lasts
(`windowMs`) is what the report says, except for months: omp gives most of them no length, or a round 30 days, so those
last the days of the month up to their reset.

`generatedAt` is a heartbeat, not a freshness stamp: every running session rewrites the file every 2 minutes even
when nothing changed, so it says a session is alive. A file whose heartbeat is more than 30 minutes old (no session
left writing it) is ignored as a whole. `fetchedAt` says when the newest successful `omp usage` run that any session
wrote started.

Every omp session writes the newest numbers it fetched there, which is why every pane shows the same ones. A session
whose numbers are older than the cache's leaves it alone, and one started before the extension was updated stops
writing to it while an updated one does (`writer` names the extension that wrote it), so neither can put older numbers
back. With only old sessions left, right after an update, they go on writing. Each session runs one `omp usage` at a
time, at most one every 20 seconds, and skips it when another session fetched in the last 30 seconds.

A model's entry holds only what differs from its provider's entry (a Fable model's order, a Spark model's own
window), and points at the provider's windows, saved resets and details for the rest. That keeps 32 accounts and
220 models at about 560 KB instead of 15 MB; the plugin reads up to 1 MiB. A cache that would still pass 900 KB is
written without the details, then without the windows too (the lines stay), and omp's log says so once a session.
A provider's entry also lists the windows only some models have (such as Codex Spark 5h) apart from its line, with
their saved resets, so All and Selected providers and alerts keep them whatever models the writing session lists.
Plugin copies up to 0.7.10 don't know this layout: they skip those model entries, so Current model shows the
session's own status there, while All and Selected providers read as before, minus the windows only some models
have (such as Codex Spark 5h), which they took from the model entries.

A provider's entry also has `wallets`: what each of its accounts can spend once its plan runs out (credits left, or
pay-per-use money spent and left of a cap), for those that can. omp's Codex report has the balance from 19.8.16 on
(`credits`). Where it has none, the extension reads it from Codex itself, but only while
`~/.omp/cache/usage-remaining.credits` exists, which the plugin writes and removes with its Credits setting. It takes the
login from `omp token`, uses it for that one request and keeps it nowhere. The sessions share each answer through the
cache (`credits`, by a hash of the account), so together they ask about every 5 minutes per account.

Two models that share a chip name but not their numbers (the same name under two providers) get `null` under the
bare name and their entries under `<provider>/<chip name>`, so the plugin never draws one's numbers for the other. A
file over 1 MiB isn't read at all: the line keeps its last numbers and says `usage cache too big to read (1.1 MB)`.

omp 19.4 draws the model chip as its status line's model segment, with the user's `statusLine.segmentOptions.model`:
the provider before the name (`anthropic/Opus 4.8`), the model's id or `<id> (<name>)` in its place, and its end cut
to a length with `…`. So the file also names each model's chip by its id where they differ (`ids`), and the plugin
reads each of those forms back to a model's entry; a cut chip to the one model whose name or id starts with what's
left. An id two names share (or two sessions name differently) is `null` while a session said so in the last 30
minutes (`sharedIds`, when by id), so sessions with different model lists don't flip it back and forth.

## Tests

The extension's tests only need Node 22 or newer, no packages (`npm install` has nothing to install). They cover the
sources' API contracts (over local HTTP fixtures), freshness, keeping sources separate, the limits on estimates, and
how Current model picks a quota. They don't touch live accounts.

```sh
npm test
```

That runs `node --test "tests/*.test.mjs"`; to run one file, pass it to `node --test` directly. The root
`package.json` holds only this script and `test:luau` (below): Tern loads the plugin from `plugin.toml` and omp loads
the extension from `omp/package.json`, so neither reads it.

GitHub Actions runs the same tests on Node 22 on Ubuntu and Windows for every push and pull request
(`.github/workflows/ci.yml`). The Luau half's tests (below) need the Luau CLI, and the smoke matrix Tern itself, so CI
doesn't run them yet.

Tested with Tern 1.0.8 and omp 19.9.1 on Windows. Alerts toast at the `warning` level, which Tern's SDK gained on
2026-12-12, the day after 0.9.53 shipped, so it needs 0.9.54 or later; older builds were not tried with it. The omp
Usage widget's card needs 0.9.61, which gave widget cards headings, tabs and meters. The quota
details with Keeper data were checked against a redacted Keeper quota-cache replay on Linux (Tern 0.9.18, omp 18.18.9),
not against every CPA quota plugin or a live deployment.

### Luau tests

They test the Luau half without Tern: parsing the extension's line, combining accounts, moving providers, custom
colors, pace and freshness; the line's model from fixture caches (fresh, old, stale, passed resets, reset times,
first-version and compact caches, a cache too big or unreadable, Zai and Zai Coding Plan, remote and WSL panes, and
each form omp 19.4's model chip takes); alert candidates and the alerts across two windows; Credits (which windows
amounts stand in for, how they read and round, and the file for the extension); the line, the widget
segment and the hidden status facts as a window draws them, and the line over the other omp panes in the tab; the
omp Usage widget (its lead window, its card's rows, tabs, row limits and buttons, in the bar or out of it, each of its
settings, set from the panel and from the palette, and the panel's preview of it); the settings panel's tabs (each
tab's sections, and the tab it opens on);
Display (each style's line, shares left and used, the parts on the line, a stacked line's rows, the sheet that
places each position and alignment, Motion Reduced, and settings from before it reading as they did); and Download
Update, in a linked clone and in an installed copy (landing its files, one that can't be written, and windows that load
meanwhile, on a Tern that writes files at once and on 1.0.8 or later).

They need the Luau CLI, `luau`, from the [Luau releases](https://github.com/luau-lang/luau/releases)
(`luau-windows.zip`, `luau-ubuntu.zip` or `luau-macos.zip`). Put it on PATH, or set `LUAU` to it.

```sh
node tests/luau/run.mjs            # every case
node tests/luau/run.mjs combined   # the cases whose name has that text
```

The Luau CLI can't read files, so `tests/luau/run.mjs` writes the plugin's `.luau` files into a temp folder as
strings (`sources.luau`), with the tests, and runs `run.luau` there. `harness.luau` loads them into a simulated
window, a "world":

- a `tern` stand-in: timers on a clock the test moves, a `tern.kv` several windows can share (optionally seeing each
  other's writes late), and a `tern.json` whose arrays carry the protected metatable Tern's do;
- `os.time` on that clock;
- a small disk for `tern.fs` (`w.files`), whose writes are done when the call returns, as up to Tern 1.0.7, or a tick
  later (`w.later`), as from 1.0.8 on, and fail for a file another program holds (`w.held`);
- a `cx` whose `docs:read` returns the cache the test sets, whose panes, surfaces and hosts the test describes, and
  whose `settings:get` and `settings:set` read and write the preferences the test sets (`w.prefs`, such as the widget
  bar's widgets), and whose `pick` keeps each palette picker the plugin opens for the test to answer (`w.picks`).

A test reaches a file's local functions through `expose`: they're added to its return value as `__test` when it
loads, and the file itself doesn't change. `release = "v0.7.10"` loads the last release's reader from git, for what
copies that haven't updated make of today's cache.

A case written as `T.defect("D-…", …)` pins a defect from QA's report. It fails until the defect is fixed, and the
run lists it as known and still passes; once it passes, the run fails until the case becomes a plain `it`. Each
spec file ends with `return true`: the Luau CLI's `require` hands back a file that doesn't compile as an error
string instead of raising it, so `run.mjs` checks for it.

### Smoke matrix (headless Tern)

`tests/smoke/matrix.mjs` drives a headless Tern (`tern.com serve`, `tern.com ctl`) with a real omp in an agent pane
and fixture caches. It checks freshness (fresh, 10 minutes, 30 minutes, back), reset times across cache age, passed
resets, Show pace, card height, a combined pool with a stale seat, Zai and Zai Coding Plan, a first-version and an
oversize cache, the widget segment, the omp Usage widget (its text, its card's rows, its sheet parsing, All providers'
tabs) and the panel's Widget tab (On and Off in the widget bar, a Compact card, its preview), light and dark, each
Card background, Motion Reduced, a short pane, Display (each style, shares used, and each position and alignment with
a block right above the composer: the sheet parses, the block ends clear of the line, and the line sits at the
composer's left, middle or right), a question omp asks over the composer (the line goes with its background and room,
and comes back), the tab a `!` or `$` command and a `?` question put on the composer (in Reader and Console, the line
beside it is compared pixel by pixel with the line at rest; the drafts are typed, never sent), the quick terminal's
card (no line, omp's own status), Credits (used up and Always, one provider and two, stacked, in the card, set from
the panel, and the extension's file), a model switch, the usage status in unfocused panes and the line over an
unfocused pane's folded composer, alerts with two windows open, and a pane on another host (`ctl remote loopback`).
`tests/smoke/updater.mjs` checks a linked clone's Download Update when Tern reloads the plugin during the
fast-forward, and a pending update the clone already has. For an installed copy, it checks Download Update and that it
drops the old `omp-usage/` folder, an update cut off before staging with three windows loading (also setting up the omp
extension once), one cut off while copying in, and one with a file that can't be written until later. Each window has
an omp pane whose overlay sets a status every 250 ms: a headless window runs plugin timers only when something in it
changes.

```sh
node tests/smoke/matrix.mjs [OUT_DIR] [--only freshness,widget]
node tests/smoke/updater.mjs [OUT_DIR] [--only clone,install,resume,staged,held]
```

They need Windows, `tern.com` on PATH, Tern's own omp with an account signed in (the omp pane uses it, read only),
Git, and Python with Pillow (for cropped shots, and to compare pictures). The matrix takes about 15 minutes, the
updater checks about 7.
`OUT_DIR/results.md` (or `updater.md`) says PASS or FAIL per check, with what was seen, and the exit code is 0 only
when every check passed; the shots are in `OUT_DIR/profile/shots/serve`. Light and dark, Motion Reduced (two shots
frozen 250 ms into a change) and the short pane are judged by eye.

They write only to `OUT_DIR`:

- Tern runs with its config, local data, home and fixtures there, and loads a snapshot of the plugin as a fixture,
  with update checks off. The snapshot's `render.luau` and `widget.luau` get a marked scaffold that writes each sheet
  they install to the plugin's data folder: a pseudo-element's text isn't in `ctl tree`, so that's how the matrix
  reads the line and the card, and checks the widget's sheet parses.
- omp runs through a wrapper with a home of its own there, so no extension writes the cache the plugin reads, or
  yours. Its only extension is the overlay's, which sets a usage-shaped status the test controls.
- The updater checks use temp repositories, and a fake `omp`, built with the .NET Framework's `csc.exe` (part of
  Windows), first on PATH for the installed copies.
- No shot shows the computer's name: the host segment is hidden, and a shot whose layout names the computer is
  deleted.
