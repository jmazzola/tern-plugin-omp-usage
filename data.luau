--!strict
-- What omp Usage draws, before it is drawn: the providers and their colors, the settings in `tern.kv`, the
-- extension's cache, the facts read from an omp pane's composer, and the model of the line built from them.
-- render.luau draws the model; window.luau, the pickers (pickers.luau) and the settings panel (panel.luau) read
-- and change the settings through here.

-- What accounts can spend once their plan runs out (credits.luau).
local credits = require("./credits")

-- omp's composer bar extras: one `hook-N` fact per `ctx.ui.setStatus` key with `statusLine.showHookStatus`,
-- or one `status` fact (all keys joined) with the `status` statusline segment, beside the status line's own
-- segments (branch, git, …). Ids carry a generated prefix (`k.` in omp 18.6, `3.` in 18.7) or, with omp 19.2
-- on Tern 0.9.36, a `~N` mark on some segments (`dock/composer/0/bar/extras~1/hook-2`), so they are matched by
-- suffix, without the marks, inside the dock region, whose root id is `dock`. Tern renders each fact as a
-- `.sf-seg` whose `data-id` is the fact's full id, which is how the line's facts are hidden in the bar.
-- Since omp 19.2 all of that is inside the composer (`dock/composer`), which is read alone: omp's agents tray comes
-- before it in the dock, and a tray of a few dozen subagents fills the 500 nodes a surface read returns by default, so
-- a read of the whole dock lost the composer. An omp without that id has the whole dock read, as before.
local COMPOSER_ROOT = "dock/composer"
local DOCK_ROOT = "dock"
local EXTRAS_SUFFIX = "bar/extras"
local FACT_PATTERNS = { "/status$", "/hook%-%d+$" }
-- omp's own usage segment among the bar's facts (`…/bar/extras~1/usage`)
local OMP_USAGE_SUFFIX = "/usage"
-- In the same tree: the row omp adds while a subagent's transcript is viewed, and the model chip, whose text
-- node (id ending `/name`) is the chip name the cache is keyed by.
local FOCUS_ROLE = "omp.composer.focus"
local MODEL_ROLE = "omp.composer.model"
local NAME_SUFFIX = "/name"
local SEPARATOR = " · " -- omp joins setStatus values with it; usage-remaining joins its windows with it too
local CONTEXT_PREFIX = "◫" -- context-used.js
-- The extension's cache, under the home directory. A file over CACHE_MAX_BYTES isn't read (the line says so).
local CACHE_FILE = "/.omp/cache/usage-remaining.json"
local CACHE_MAX_BYTES = 1048576
-- How old numbers may be: past FRESH_MS since they were observed they show dimmed, with how old they are; past
-- FALLBACK_MS they aren't shown at all (the line falls back to the status). omp's own usage reports are served
-- from a cache of about 5 minutes (up to 7.5), so healthy numbers are often that old: dimming starts past it. A
-- file whose writer has stopped (no heartbeat for FALLBACK_MS) is ignored as a whole.
local FRESH_MS = 10 * 60 * 1000
local FALLBACK_MS = 30 * 60 * 1000
-- usage-remaining.js window labels, spelled out in the card.
local WINDOW_NAMES: { [string]: string } = { ["5h"] = "5-hour", ["1d"] = "Daily", ["7d"] = "Weekly", mo = "Monthly" }
local WEEKDAYS = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }
local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
-- "N% left" at or below these tints a window (and rings the hover capsule).
local WARN_AT = 25
local BAD_AT = 10

-- Providers, in the order the line lists them (anything else follows, by label), and the extension's one-word
-- labels for them.
local PROVIDER_ORDER = {
	"anthropic",
	"openai-codex",
	"openai",
	"kimi-code",
	"google-gemini-cli",
	"google-antigravity",
	"minimax-code",
	"opencode-go",
	"alibaba-token-plan",
	"synthetic",
	"devin",
	"xai",
	"muse-code",
	"github-copilot",
	"cursor",
	"zai",
	"zai-coding-plan",
	"factory-droid",
	"stencil",
}
local LABEL_IDS: { [string]: string } = {
	Claude = "anthropic",
	Codex = "openai-codex",
	OpenAI = "openai",
	Kimi = "kimi-code",
	Gemini = "google-gemini-cli",
	Antigravity = "google-antigravity",
	MiniMax = "minimax-code",
	Go = "opencode-go",
	Qwen = "alibaba-token-plan",
	Synthetic = "synthetic",
	Devin = "devin",
	Grok = "xai",
	Muse = "muse-code",
	Copilot = "github-copilot",
	Cursor = "cursor",
	Zai = "zai",
	Factory = "factory-droid",
	Stencil = "stencil",
}
-- A provider's colors: `a` for its label and the start of its bars, `b` (else `a`) for where they end, their
-- tips and its comets. Each is a shade per theme, so it reads on light and dark alike. They follow each brand as
-- its own site, logo and style sheets show it (checked 2026-11-17, Stencil 2026-12-24), so brands that share a color
-- look alike here too: Gemini and Antigravity are both Google's #3186ff, and only how their bars end tells them apart.
-- A logo needs one: it's an image, which can't take the theme accent.
export type Palette = { name: string, a: string, b: string? }
local PRESETS: { [string]: Palette } = {
	anthropic = { name = "Clay", a = "light-dark(#c6613f, #d97757)" },
	["openai-codex"] = { name = "Ultramarine", a = "light-dark(#3a35ff, #808cff)", b = "light-dark(#6987ff, #576dff)" },
	openai = { name = "Monochrome", a = "light-dark(#000000, #ffffff)" },
	["kimi-code"] = { name = "Kimi blue", a = "light-dark(#1170e8, #1a88ff)" },
	["google-gemini-cli"] = { name = "Aurora", a = "light-dark(#0b57d0, #3186ff)", b = "light-dark(#4c96ff, #e7f1ff)" },
	["google-antigravity"] = { name = "Arch", a = "light-dark(#3279f9, #3186ff)", b = "#00b95c" },
	["minimax-code"] = { name = "Magenta to coral", a = "light-dark(#e21680, #ff276f)", b = "light-dark(#ff643b, #ff7038)" },
	["opencode-go"] = { name = "Go steel", a = "light-dark(#4e81b1, #6c99c6)" },
	["alibaba-token-plan"] = { name = "Qwen blue", a = "light-dark(#082dff, #5c74ff)" },
	devin = { name = "Blue to ink", a = "light-dark(#317cff, #49b0ff)", b = "light-dark(#191919, #fcfcfc)" },
	xai = { name = "Grok mono", a = "light-dark(#52525b, #a1a1aa)", b = "light-dark(#18181b, #fafafa)" },
	["muse-code"] = { name = "Meta blue", a = "light-dark(#0064e0, #0082fb)", b = "light-dark(#0082fb, #9bcbff)" },
	["github-copilot"] = { name = "Lilac to green", a = "light-dark(#8250df, #c898fd)", b = "light-dark(#08872b, #23ea57)" },
	cursor = { name = "Ink to orange", a = "light-dark(#26251e, #edecec)", b = "#f54e00" },
	zai = { name = "Ink to silver", a = "light-dark(#141618, #f4f6f8)", b = "light-dark(#8d8e99, #a0a5b3)" },
	["zai-coding-plan"] = { name = "Ink to silver", a = "light-dark(#141618, #f4f6f8)", b = "light-dark(#8d8e99, #a0a5b3)" },
	["factory-droid"] = { name = "Orange to ink", a = "light-dark(#d15010, #ef6f2e)", b = "light-dark(#020202, #eeeeee)" },
	synthetic = { name = "Indigo to emerald", a = "light-dark(#625fff, #7d87ff)", b = "light-dark(#009767, #00bb7f)" },
	stencil = { name = "Stencil cyan", a = "light-dark(#0a7cb5, #44cfff)" },
}
local ACCENT: Palette = { name = "Theme accent", a = "var(--accent)" }
-- The alternatives the settings offer for any provider.
local NAMED: { { key: string, palette: Palette } } = {
	{ key = "ember", palette = { name = "Ember", a = "light-dark(#c2410c, #fb923c)" } },
	{ key = "sunset", palette = { name = "Sunset", a = "light-dark(#c2410c, #fb923c)", b = "light-dark(#be123c, #fb7185)" } },
	{ key = "moss", palette = { name = "Moss", a = "light-dark(#4d7c0f, #a3e635)" } },
	{ key = "ocean", palette = { name = "Ocean", a = "light-dark(#0369a1, #38bdf8)", b = "light-dark(#0e7490, #67e8f9)" } },
	{ key = "orchid", palette = { name = "Orchid", a = "light-dark(#7e22ce, #c084fc)" } },
	{ key = "slate", palette = { name = "Slate", a = "light-dark(#475569, #94a3b8)", b = "light-dark(#1e293b, #e2e8f0)" } },
	{ key = "accent", palette = ACCENT },
}

-- Settings in `tern.kv` (every window shares them, so each refresh reads them again): the mode, the providers
-- `selected` shows, color choices by provider id (`named:<key>`, or one or two `#rrggbb`), the providers'
-- order (ids; providers it doesn't name follow in the preset order) and the windows hidden from the line, by
-- provider id (lowercased window labels: `5h`, `fable 7d`). For a provider with several accounts, by provider
-- id: the one account the line and card show (none: every account shown), the accounts' order (names; accounts it
-- doesn't name follow in omp's order) and the accounts switched off, which the line and card leave out entirely.
local KV_MODE = "omp-usage.mode"
local KV_SELECTED = "omp-usage.selected"
local KV_COLORS = "omp-usage.colors"
local KV_ORDER = "omp-usage.order"
local KV_HIDDEN = "omp-usage.hidden"
local KV_ACCOUNT = "omp-usage.account"
local KV_ACCOUNT_ORDER = "omp-usage.account-order"
local KV_ACCOUNT_HIDDEN = "omp-usage.account-hidden"
-- By provider id, the accounts whose plan pill the card and the quota details leave out ("" for a provider with
-- one account). Combining by plan still groups by it.
local KV_PLAN_HIDDEN = "omp-usage.plan-hidden"
-- The card's height limit in rows: one of CARD_ROWS, 26 unless set. Rows are 18px, so 26 rows are a card about
-- 480px tall, which a full-height pane on a 1080p screen holds; the plugin can't see a pane's height, so taller
-- (or split) panes are the user's to set.
local KV_CARD_ROWS = "omp-usage.card-rows"
local CARD_ROWS = { 16, 20, 26, 32, 40, 50 }
local CARD_ROWS_DEFAULT = 26
-- What sits behind the line while it isn't hovered (see render.luau's LINE_CSS): Tern's chats scroll under the
-- composer, so a line over bare transcript text can be hard to read. Glass unless set.
local KV_BACKDROP = "omp-usage.backdrop"
local BACKDROPS: { { id: string, label: string, detail: string } } = {
	{ id = "glass", label = "Glass", detail = "Liquid Glass: the chat behind shows through, softened" },
	{ id = "solid", label = "Solid", detail = "the card's glass, opaque" },
	{ id = "clear", label = "Clear", detail = "nothing: the line over whatever is behind it" },
}
local BACKDROP_DEFAULT = "glass"
-- What fills the card and the capsule the hovered line lifts into (see render.luau's `palette_css`): Tern's popover
-- face unless set. Custom takes your colors (`omp-usage.card-color`: one hex, or a light theme's and a dark one's)
-- at an opacity (`omp-usage.card-opacity`, an OPACITIES step); below 100% the chat behind shows through, dimmed.
local CARD_FILL = {
	KV = "omp-usage.card-fill",
	KV_COLOR = "omp-usage.card-color",
	KV_OPACITY = "omp-usage.card-opacity",
	CHOICES = {
		{ id = "popover", label = "Popover", detail = "Tern's popover face, solid" },
		{ id = "deep", label = "Deep", detail = "Tern's card color, a shade deeper, solid" },
		{ id = "tinted", label = "Tinted", detail = "the popover face tinted in your model's provider color" },
		{ id = "glass", label = "Glass", detail = "Tern's Liquid Glass: the chat behind shows through, dimmed" },
		{ id = "custom", label = "Custom", detail = "your own color, at the opacity you pick" },
	},
	OPACITIES = { 100, 90, 80, 70, 60 },
}
-- What a click on the gauge in the widget bar's Plugin segments opens (see window.luau's STATUS). The settings panel
-- unless set.
local KV_USAGE_OPENS = "omp-usage.usage-opens"
local USAGE_OPENS: { { id: string, label: string, detail: string } } = {
	{ id = "panel", label = "Settings panel", detail = "every setting; its bottom bar opens the quota details" },
	{ id = "details", label = "Quota details", detail = "every account and window in full" },
}
local USAGE_OPENS_DEFAULT = "panel"
-- The widget bar's omp Usage widget (widget.luau), set in the panel's Widget section: what it shows (`line`: what the
-- line does, else a Show of its own), which window it names (the line's lead, or the one with the least left), what
-- its text says of that window, whether its card is the hover card's rows in full or a row per window, whether that
-- card has a tab per provider, and what a click on it does (`card`: Tern shows the card). Each list's first unless
-- set; the text's parts and the tabs on unless switched off.
local WIDGET = {
	KV_MODE = "omp-usage.widget-mode",
	MODES = {
		{ id = "line", label = "Same as the line", detail = "the line's Show, whatever it is" },
		{ id = "current", label = "Current model", detail = "the provider of the omp pane you're in" },
		{ id = "all", label = "All providers", detail = "every provider with limits" },
		{ id = "selected", label = "Selected providers", detail = "the ones switched on under Providers" },
	},
	KV_LEAD = "omp-usage.widget-lead",
	LEADS = {
		{ id = "lead", label = "Lead window", detail = "the first window that hasn't reset, of the provider you're using" },
		{ id = "lowest", label = "Lowest window", detail = "whichever window it shows has the least left" },
	},
	KV_PARTS = "omp-usage.widget-parts",
	PARTS = {
		{ id = "provider", label = "Provider", detail = "Claude" },
		{ id = "window", label = "Window", detail = "5H, 7D, FABLE 7D" },
		{ id = "share", label = "Share", detail = "62%" },
	},
	KV_CARD = "omp-usage.widget-card",
	CARDS = {
		{ id = "full", label = "Full", detail = "the hover card's rows: each window's reset, pace and saved resets under its bar" },
		{ id = "compact", label = "Compact", detail = "a row per window: its share and countdown over its bar" },
	},
	KV_TABS = "omp-usage.widget-tabs",
	TABS = {
		{ id = "on", label = "On", detail = "a tab per provider, while two to five fit across the card" },
		{ id = "off", label = "Off", detail = "every provider on one card" },
	},
	KV_CLICK = "omp-usage.widget-click",
	CLICKS = {
		{ id = "card", label = "Its card", detail = "as resting the pointer on it does; its buttons open the details and the settings" },
		{ id = "panel", label = "Settings panel", detail = "every setting" },
		{ id = "details", label = "Quota details", detail = "every account and window in full" },
	},
}
-- How the line looks (render.luau's `line_of`), set in the panel's Display section: which of its parts show (by
-- part id, those switched from their default), whether a share is what's left of a window or what's gone (the
-- card and the quota details say it the same way), the style its windows are drawn in, and where it sits. A part's
-- `default` is whether it shows unless switched; the plan shows in the card either way.
local KV_PARTS = "omp-usage.line-parts"
-- `logo`: a provider's logo, where there's one (icons.luau), before its name (or in its place, with Provider off);
-- the card and the quota details have it either way.
local PARTS: { { id: string, label: string, detail: string, default: boolean } } = {
	{ id = "logo", label = "Provider logo", detail = "its logo, where there's one", default = false },
	{ id = "provider", label = "Provider", detail = "its name; accounts always keep theirs", default = true },
	{ id = "window", label = "Window", detail = "5H, 7D, Fable 7D", default = true },
	{ id = "bar", label = "Bar", detail = "the bar, blocks, dial or ring the style draws", default = true },
	{ id = "share", label = "Share", detail = "54%", default = true },
	{ id = "reset", label = "Countdown", detail = "to the window's reset, with one provider on the line", default = true },
	{ id = "saved", label = "Saved resets", detail = "+1, +2F", default = true },
	{ id = "plan", label = "Plan", detail = "a gold pill after the provider or account", default = false },
	{ id = "others", label = "Other statuses", detail = "what omp's other extensions set; off, they stay in omp's bar", default = true },
}
local KV_METRIC = "omp-usage.metric"
local METRICS: { { id: string, label: string, detail: string } } = {
	{ id = "left", label = "Left", detail = "what's left of each window" },
	{ id = "used", label = "Used", detail = "how much of each window is gone" },
}
local KV_STYLE = "omp-usage.style"
local STYLES: { { id: string, label: string, detail: string, sample: string } } = {
	{ id = "instrument", label = "Instrument", detail = "a slim bar with a lit tip", sample = "7D ━━━━━━ 54%" },
	{ id = "blocks", label = "Blocks", detail = "slanted or vertical blocks, filled to the percent", sample = "7D ▰▰▰▱▱▱ 54%" },
	-- (Dial keeps the id it had as Ring, its name until 1.3.0: saved settings hold the id)
	{ id = "ring", label = "Dial", detail = "a dial before each window, in quarter steps", sample = "◑ 7D 54%" },
	{ id = "arc", label = "Ring", detail = "a ring before each window, filled to the percent", sample = "7D 54%" },
	{ id = "compact", label = "Compact", detail = "text only", sample = "5H 64% · 7D 54%" },
}
-- How Blocks' blocks stand (Display's Blocks, there while that is the style). Slanted unless set.
local BLOCKS = {
	KV = "omp-usage.blocks",
	CHOICES = {
		{ id = "slanted", label = "Slanted", detail = "leaning blocks" },
		{ id = "vertical", label = "Vertical", detail = "upright blocks, like a battery's charge" },
	},
}
local KV_PLACE = "omp-usage.place"
local PLACES: { { id: string, label: string, detail: string } } = {
	{ id = "above", label = "Above the bar", detail = "over the context bar (in Spine, under it)" },
	{ id = "below", label = "Under the bar", detail = "between the context bar and the input, in every chat style" },
	{ id = "stack", label = "Stacked", detail = "a block over the chat, a row per window, up to 4" },
}
-- Where the line sits across the composer (Display's Align), in every Position: from its left edge, in its middle,
-- or at its right edge. Unset, a single line starts at the left and a stacked one sits at the right, as each did
-- before the choice covered both; 0.9's side for a stacked line (KV_STACKED_SIDE, Left or Right) still places a
-- stacked line, and only that, until Align is set.
local KV_ALIGN = "omp-usage.line-align"
local KV_STACKED_SIDE = "omp-usage.align"
local ALIGNS: { { id: string, label: string, detail: string } } = {
	{ id = "left", label = "Left", detail = "from the composer's left edge" },
	{ id = "center", label = "Center", detail = "in the middle of the composer" },
	{ id = "right", label = "Right", detail = "at the composer's right edge" },
}
-- Motion (Display's Motion): whether the line moves. Full: a change prints the line again while comets run its
-- bars to their new levels, and the capsule and the card fade and rise. Reduced: all of that shows at once. Tern
-- 0.9.40 no longer tells a plugin when its own Reduce Motion is on, so this is the plugin's own; where Tern still
-- says so (`.sf-still`, `prefers-reduced-motion`), Full follows it. Full unless set.
local KV_MOTION = "omp-usage.motion"
local MOTIONS: { { id: string, label: string, detail: string } } = {
	{ id = "full", label = "Full", detail = "a change prints again while comets run its bars; the card rises into place" },
	{ id = "reduced", label = "Reduced", detail = "nothing moves: a change, the capsule and the card show at once" },
}
-- In KV_ACCOUNT, in place of an account's name: show the provider's accounts combined, all in one set of windows
-- (COMBINED), or a set per plan (COMBINED_PLANS: the plan each account reports, else the accounts that report the
-- same windows); each window's share their average (see `combined`).
local COMBINED = "\1combined"
local COMBINED_PLANS = "\1plans"
-- Show pace: which windows say their pace in the card and the quota details (`1.4× pace · empty ~9h`), and so
-- which can raise the widget bar's warning (see `furthest_ahead`). Those running ahead (PACE_AHEAD or more) unless
-- set.
local KV_PACE = "omp-usage.pace"
local PACES: { { id: string, label: string, detail: string } } = {
	{ id = "off", label = "Off", detail = "no window says how fast you're using it up" },
	{ id = "ahead", label = "When ahead", detail = "only a window you're using up too fast says so, like 1.4× pace" },
	{ id = "always", label = "Always", detail = "every window says how fast you're using it up, like 0.7× pace" },
}
local PACE_DEFAULT = "ahead"
local PACE_AHEAD = 1.1
-- Pace on bars: whether the bars and meters of the windows Show pace covers also draw their forecast (see Window's
-- `forecast`). On unless switched off; the pace rows and the widget bar's warning are Show pace's either way.
local KV_PACE_BARS = "omp-usage.pace-bars"
-- Time on bars: whether every window's bars and meters also mark its time (see Window's `gone`), whatever Show pace
-- and Pace on bars are. Off unless switched on.
local KV_TIME_BARS = "omp-usage.time-bars"
-- Show pace as it was kept before it had three choices: on unless false. Read only while KV_PACE is unset.
local KV_SHOW_PACE_BEFORE = "omp-usage.show-pace"
-- Whether low quota and expiring saved resets raise alerts (window.luau): off unless set on.
local KV_ALERTS = "omp-usage.alerts"

-- With several accounts, a window's `account` and its label without it (`bare`: `Fable 7d` for `alice Fable
-- 7d`), and `lead` on the first window of each account, where the line and card name the account. Combined (see
-- `combined`), a group's lead window's `plan` is its heading in the card, in place of its name, and a window only
-- some of the group's accounts have says how many in `covers` (`5 of the 10 accounts`), under it in the card.
-- A detail's `text` is always the readable row (older caches write only that). When the writer also says what
-- the row is (`kind`) and the value it already formatted (`value`), the card can pair a window's observed
-- amounts with its estimates; the text still stands in when a kind is unknown or a value is missing.
-- `whole`: a note about the combined view itself (how many accounts it covers), never labelled as the provider's.
export type Detail = { text: string, account: string?, window: string?, kind: string?, value: string?, whole: boolean? }
-- A window's pace: how fast its quota goes, as the share used over the share of the window gone (1: it lasts
-- exactly to the reset), and, when it goes faster, how long until it runs out at that rate (only when that is
-- before the reset and still ahead: old numbers can project a time already gone).
export type Pace = { ratio: number, empty_in_ms: number? }
-- `under`: below 1% left (the share reads `<1%`). `passed`: its reset time has gone by, so the share shown is
-- the old window's; it reads `reset` (and `pct` is 100). `resets_at`: when it resets (epoch ms; `exact` to the
-- minute or not), from the cache's own time, never from when it was read. `remaining`: the share left as a
-- fraction, unrounded when the cache says it. `pace`: see Pace, while the settings show it. `forecast`: the share
-- used by its reset if that pace holds, which is the pace's ratio, to the percent (0.4× ends with 40% used; 1 or
-- more runs out first), while Pace on bars has the bars and meters draw it: strong for what stays, paler for what
-- goes between now and then. Nil for a window that says no pace or is used up. `gone`: with Time on bars, how much of
-- its time is gone, which a line on its bars and meters marks, and `day`: how far along it is (see `time_gone`). `past`:
-- a window used past its limit (Stencil's plan goes on a while), its share used in percent (`107`); `pct` is 0.
-- `ends`: at `resets_at` its credits go for good instead of coming back (Kiro's trial and add-on credits).
export type Window = {
	label: string,
	pct: number,
	reset: string?,
	saved: number?,
	expires: string?,
	account: string?,
	bare: string?,
	lead: boolean?,
	plan: string?,
	covers: string?,
	under: boolean?,
	passed: boolean?,
	resets_at: number?,
	exact: boolean?,
	remaining: number?,
	pace: Pace?,
	forecast: number?,
	gone: number?,
	day: string?,
	past: number?,
	ends: boolean?,
	-- on the line, what the account can spend, in the place of this window's bar and share (see credits.luau's
	-- `on_line`); `solo`: it stands for the account as a whole, without this window's label, countdown and saved
	-- resets; `coin`: the account's amount is on another window, so the coins alone
	credit: credits.Wallet?,
	solo: boolean?,
	coin: boolean?,
}
-- A window as the cache (schema 2) states it: provider id, window key (`5h`, `7d`, `monthly`), the label its
-- line uses, the share left (0–1, unrounded), when it resets and how long it runs (ms); `used`: the share used, for
-- a window past its limit (over 1); `ends`: see Window; `observed_at`: when its entry was observed.
export type CacheWindow = {
	provider: string?,
	key: string,
	label: string,
	account: string?,
	scope: string?,
	remaining: number,
	used: number?,
	resets_at: number?,
	ends: boolean?,
	window_ms: number?,
	observed_at: number?,
}
export type Reset = { at: number, count: number, window: string? }
-- A provider on the line: its key (provider id when known, else its label), label, windows and saved resets
-- (nil when the cache has none for it); `rest`, while one of its accounts is chosen, the other accounts' windows.
-- `as_of`: while its numbers are older than FRESH_MS, how old (`as of 25m ago`, and `age` in ms); the line draws
-- it faint. With the Credits setting on, `wallets` is what its accounts can spend (by name, "" without accounts), for
-- the card, and `line` its windows as the line shows them, where a wallet stands in for some (nil: as they are).
export type Group = {
	key: string,
	id: string?,
	label: string,
	windows: { Window },
	resets: { Reset }?,
	rest: { Window }?,
	details: { Detail }?,
	as_of: string?,
	age: number?,
	wallets: { [string]: credits.Wallet }?,
	line: { Window }?,
}
-- What the line and card show, where it came from (a change counts only between two lines from the same
-- source), the card's title, whether shares are said as used (Display's Shares; a window's `pct` is always
-- what's left), and what is wrong with the cache file, when something is (the last of `others`: the line says it
-- even with Other statuses off).
export type Model = {
	groups: { Group },
	others: { string },
	source: string,
	title: string,
	signature: string,
	used: boolean,
	trouble: string?,
	-- the focused agent's provider, where it can be told: with several providers on the line, the one whose color
	-- the card glows in and Tinted tints it with
	current: string?,
}
-- `hide`: the ids of the status facts the line redraws, to hide in the bar; `texts`: every status fact's text, by
-- id; `remote`: the pane is on another machine (its omp writes no cache here); `seen`: its surface could be read;
-- `omp_usage`: the id of omp's own usage segment in the bar (omp 19.4.1's `full` and `nerd` presets show it), which
-- says what the line does: hidden while the line shows numbers (see `redrawn_facts`).
export type Dock = {
	status: string?,
	chip: string?,
	viewing: boolean,
	hide: { string },
	texts: { [string]: string },
	remote: boolean,
	seen: boolean,
	omp_usage: string?,
}
-- `windows`: every window the provider's accounts report, its plan's and those only some of its models have.
-- `accounts`: with several, their names in omp's order (as the line's labels start); else empty.
-- `observed_at`: when its numbers were observed (the entry's own time, else the cache's last fetch, else the
-- file's heartbeat); `exact`: its windows as the cache states them (schema 2; empty before).
export type Provider = {
	id: string,
	label: string,
	line: string,
	resets: { Reset },
	windows: { Window },
	accounts: { string },
	details: { Detail }?,
	observed_at: number?,
	exact: { CacheWindow }?,
	wallets: { credits.Wallet }?,
}
export type Entry = { line: string, resets: { Reset }, provider: string?, details: { Detail }?, observed_at: number?, exact: { CacheWindow }? }
-- `at`: the writer's heartbeat (generatedAt); `fetched_at`: its last successful fetch, when it says.
-- `ids`: a model's chip name by its id, where they differ (for a chip that shows the id). `writer`: the extension that
-- wrote it, which sessions started before 1.0.2 don't say.
export type Cache = { at: number, fetched_at: number?, models: { [string]: Entry }, providers: { Provider }?, ids: { [string]: string }?, writer: string? }
export type Settings = {
	mode: string,
	selected: { string },
	colors: { [string]: string },
	order: { string },
	hidden: { [string]: { string } },
	account: { [string]: string },
	account_order: { [string]: { string } },
	account_hidden: { [string]: { string } },
	plan_hidden: { [string]: { string } },
	card_rows: number,
	backdrop: string,
	card_fill: string,
	card_color: string?,
	card_opacity: number,
	usage_opens: string,
	pace: string,
	pace_bars: boolean,
	time_bars: boolean,
	alerts: boolean,
	parts: { [string]: boolean },
	metric: string,
	credits: string,
	style: string,
	blocks: string,
	place: string,
	align: string,
	motion: string,
	widget_mode: string,
	widget_lead: string,
	widget_parts: { [string]: boolean },
	widget_card: string,
	widget_tabs: boolean,
	widget_click: string,
}

-- The cache file as last read (decoded or not: each text is decoded once), the last parse that decoded, the
-- last providers it listed (see `read_cache`), and what is wrong with the file, when something is: the line
-- shows it.
local cache_raw: string? = nil
-- A text whose parse began and never finished (cut off by Tern's time limit): not tried again until the file has
-- been read again, so a newer file is read first (see `read_cache`).
local cache_cut: string? = nil
local cache_parsed: Cache? = nil
local providers_seen: { at: number, list: { Provider } }? = nil
local cache_problem: string? = nil

local function now_ms(): number
	return os.time() * 1000
end

-- A node id without the `~N` segment marks omp 19.2 ids carry (`…/bar/extras~1/hook-2` reads `…/bar/extras/hook-2`).
local function plain_id(id: string): string
	return (string.gsub(id, "~%d+", ""))
end

local function is_status_fact(id: any): boolean
	if type(id) ~= "string" then
		return false
	end
	local plain = plain_id(id)
	for _, pattern in FACT_PATTERNS do
		if string.find(plain, pattern) then
			return true
		end
	end
	return false
end

local function fact_text(node: any): string
	local spans = node.p and node.p.spans
	if type(spans) ~= "table" then
		return ""
	end
	local text = ""
	for _, span in ipairs(spans) do
		text ..= tostring(span.t or "")
	end
	return text
end

-- The first node, depth first, that `test` accepts.
local function find_node(node: any, test: (any) -> boolean): any
	if type(node) ~= "table" then
		return nil
	end
	if test(node) then
		return node
	end
	if type(node.c) == "table" then
		for _, child in ipairs(node.c) do
			local found = find_node(child, test)
			if found then
				return found
			end
		end
	end
	return nil
end

local function id_ends(suffix: string): (any) -> boolean
	return function(node: any): boolean
		return type(node.id) == "string" and string.sub(plain_id(node.id), -#suffix) == suffix
	end
end

local function role_is(role: string): (any) -> boolean
	return function(node: any): boolean
		return type(node.p) == "table" and node.p.role == role
	end
end

-- The status's ` · `-separated parts, without context-used.js's gauge.
local function usage_pieces(status: string): { string }
	local kept: { string } = {}
	local start = 1
	while true do
		local i, j = string.find(status, SEPARATOR, start, true)
		local piece = string.sub(status, start, if i then i - 1 else nil)
		if piece ~= "" and string.sub(piece, 1, #CONTEXT_PREFIX) ~= CONTEXT_PREFIX then
			table.insert(kept, piece)
		end
		if i == nil then
			break
		end
		start = (j :: number) + 1
	end
	return kept
end

local function usage_part(status: string): string
	return table.concat(usage_pieces(status), SEPARATOR)
end

-- From a dock tree (`cx.session:surface`'s answer): the status facts joined, the ones the line redraws, the
-- model chip's name, and whether a subagent's transcript is being viewed.
local function dock_facts(tree: any): Dock
	local dock: Dock = { status = nil, chip = nil, viewing = false, hide = {}, texts = {}, remote = false, seen = false }
	if type(tree) ~= "table" then
		return dock
	end
	dock.seen = true
	local function find(test: (any) -> boolean): any
		return find_node(tree.main, test) or find_node(tree.dock, test)
	end
	local extras = find(id_ends(EXTRAS_SUFFIX))
	if extras ~= nil and type(extras.c) == "table" then
		local parts: { string } = {}
		for _, child in ipairs(extras.c) do
			if type(child) == "table" and is_status_fact(child.id) then
				local text = fact_text(child)
				if text ~= "" then
					dock.texts[child.id] = text
					table.insert(parts, text)
					if #usage_pieces(text) > 0 then
						table.insert(dock.hide, child.id)
					end
				end
			elseif type(child) == "table" and type(child.id) == "string" and string.sub(plain_id(child.id), -#OMP_USAGE_SUFFIX) == OMP_USAGE_SUFFIX then
				dock.omp_usage = child.id
			end
		end
		dock.status = table.concat(parts, SEPARATOR)
	end
	local chip = find(role_is(MODEL_ROLE))
	local name = if chip then find_node(chip, id_ends(NAME_SUFFIX)) else nil
	local spans = if name and type(name.p) == "table" then name.p.spans else nil
	local first = if type(spans) == "table" then spans[1] else nil
	if type(first) == "table" and type(first.t) == "string" then
		local text = string.match(first.t, "^%s*(.-)%s*$")
		if text and text ~= "" then
			dock.chip = text
		end
	end
	dock.viewing = find(role_is(FOCUS_ROLE)) ~= nil
	return dock
end

-- Whether `pane` runs somewhere whose omp writes no cache here: on a remote host (a machine Tern reaches over SSH),
-- or, on Windows, in WSL (a Linux working directory, or one under `\\wsl$` / `\\wsl.localhost`).
local WINDOWS = tern.getenv("OS") == "Windows_NT"
local function on_remote(cx: WindowCx, pane: number): boolean
	local ok, hosts = pcall(function(): any
		return cx.hosts:list()
	end)
	if ok and type(hosts) == "table" then
		for _, host in hosts do
			if host.kind == "remote" and type(host.panes) == "table" and table.find(host.panes, pane) then
				return true
			end
		end
	end
	if WINDOWS then
		local found, info = pcall(function(): any
			return cx.session:pane(pane)
		end)
		local cwd = if found and type(info) == "table" and type(info.cwd) == "string" then string.lower(info.cwd) else ""
		return string.sub(cwd, 1, 1) == "/" or string.sub(cwd, 1, 5) == "\\\\wsl"
	end
	return false
end

local function read_dock(cx: WindowCx, pane: number): Dock
	local ok, tree = pcall(function()
		return cx.session:surface(pane, { root = COMPOSER_ROOT }) or cx.session:surface(pane, { root = DOCK_ROOT })
	end)
	local dock = dock_facts(if ok then tree else nil)
	dock.remote = on_remote(cx, pane)
	return dock
end

-- usage-remaining.js countdowns (`45m`, `2h 11m`, `5h`, `6d 4h`): minutes, and whether they are exact to the
-- minute (past a day the extension drops the minutes); nil for anything else.
local function countdown_minutes(s: string): (number?, boolean)
	if not string.match(s, "^%d+[dhm]") then
		return nil, false
	end
	local d = tonumber(string.match(s, "(%d+)d") or "0") :: number
	local h = tonumber(string.match(s, "(%d+)h") or "0") :: number
	local m = tonumber(string.match(s, "(%d+)m") or "0") :: number
	return d * 1440 + h * 60 + m, d == 0
end

local function clock(t: any): string
	local hour = t.hour % 12
	if hour == 0 then
		hour = 12
	end
	return string.format("%d:%02d %s", hour, t.min, if t.hour < 12 then "AM" else "PM")
end

-- A reset time to the nearest minute: omp states some resets from a countdown at fetch time, a few hundred ms either
-- side of the minute (…27999873, …28000246), and the same reset must read the same everywhere (`5:00 AM`, not
-- `4:59 AM` beside `5:00 AM`).
local function to_minute(at: number): number
	return math.floor(at / 60000 + 0.5) * 60000
end

-- The date of `t` (os.date's table), with its year when it isn't `today`'s: `Oct 22`, `Jan 5 2027`.
local function date_of(t: any, today: any): string
	local date = string.format("%s %d", MONTHS[t.month], t.day)
	return if t.year == today.year then date else date .. " " .. tostring(t.year)
end

-- From this far away a weekday no longer says which one, so a time shows as its date.
local FAR_MS = 7 * 24 * 3600 * 1000

-- The local time at `at` (epoch ms), to the nearest minute: `1:12 AM`, `Mon 1:12 AM` past today, `~Mon 3 AM` when
-- only the hour is known (not `exact`); from FAR_MS on the date alone (`Jan 5 2027`).
local function clock_of(at: number, exact: boolean): string?
	local ok_now, today = pcall(os.date :: any, "*t", os.time())
	local ok_at, t = pcall(os.date :: any, "*t", to_minute(at) // 1000)
	if not ok_now or not ok_at or type(today) ~= "table" or type(t) ~= "table" then
		return nil
	end
	if at - now_ms() >= FAR_MS then
		return date_of(t, today)
	end
	local time = if exact then clock(t) else string.format("%d %s", if (t :: any).hour % 12 == 0 then 12 else (t :: any).hour % 12, if (t :: any).hour < 12 then "AM" else "PM")
	local same_day = (t :: any).yday == (today :: any).yday and (t :: any).year == (today :: any).year
	if not same_day then
		time = WEEKDAYS[(t :: any).wday] .. " " .. time
	end
	return if exact then time else "~" .. time
end

-- How long until `ms` from now, as the extension writes countdowns: `45m`, `2h 11m`, `6d 4h`.
local function span(ms: number): string
	local minutes = math.max(1, math.floor(ms / 60000 + 0.5))
	if minutes < 60 then
		return string.format("%dm", minutes)
	end
	local hours, rest = math.floor(minutes / 60), minutes % 60
	if hours < 24 then
		return if rest > 0 then string.format("%dh %dm", hours, rest) else string.format("%dh", hours)
	end
	local days = math.floor(hours / 24)
	return if hours % 24 > 0 then string.format("%dd %dh", days, hours % 24) else string.format("%dd", days)
end

-- The countdown from `now` to a reset at `at` (epoch ms), taken to the nearest minute first (see `to_minute`), so
-- one reset stated a little apart counts down the same: `2h 11m`.
local function span_to(at: number, now: number): string
	return span(to_minute(at) - now)
end

-- A rough length for a projection: `40m`, `9h`, `1d 23h`, `3d` (to the hour past a day, as the reset countdowns go).
local function rough(ms: number): string
	local minutes = math.max(1, math.floor(ms / 60000 + 0.5))
	if minutes < 60 then
		return string.format("%dm", minutes)
	end
	local hours = math.floor(minutes / 60 + 0.5)
	if hours < 24 then
		return string.format("%dh", hours)
	end
	local days, rest = math.floor(hours / 24), hours % 24
	return if rest > 0 then string.format("%dd %dh", days, rest) else string.format("%dd", days)
end

-- How old something seen `ms` ago is, for a note: `as of 25m ago`.
local function as_of(ms: number): string
	return "as of " .. span(ms) .. " ago"
end

-- A window's pace from the cache (see Pace): nil without a length and a reset time, once the reset has passed,
-- or while less than a tenth of the window has gone (too early to tell). Worked out at the time the numbers were
-- observed, so an older reading doesn't skew it; `empty_in_ms` counts from `now`.
local function pace(window: CacheWindow, now: number): Pace?
	local length, at = window.window_ms, window.resets_at
	if length == nil or at == nil or length <= 0 or length == math.huge then
		return nil
	end
	local seen = window.observed_at or now
	local left_ms = at - seen
	if left_ms <= 0 or at <= now then
		return nil
	end
	local gone = length - left_ms
	if gone < length * 0.1 then
		return nil
	end
	local remaining = math.clamp(window.remaining, 0, 1)
	local used = 1 - remaining
	local result: Pace = { ratio = used / (gone / length) }
	if used > 0 then
		local empty_at = seen + remaining * gone / used
		-- a projection that ran out before now (old numbers) promises nothing: the ratio stays, the time goes
		if empty_at < at and empty_at > now then
			result.empty_in_ms = empty_at - now
		end
	end
	return result
end

-- How much of a window's time was gone when its numbers were read (0–1, to the half percent; nil in its first percent,
-- where a line would sit on its bar's end): the share it is held against is as old, and so is its pace, so the three
-- never disagree. And how far along it is now, in words: `day 3 of 7`, or for one shorter than two days `hour 2 of 5`
-- (than two hours, in minutes). By whole minutes left, as its countdown goes, so the two add up. Nothing without a
-- length and a reset time.
local function time_gone(window: CacheWindow, now: number): (number?, string?)
	local length, at = window.window_ms, window.resets_at
	if length == nil or at == nil or length <= 0 or length == math.huge or at <= now then
		return nil, nil
	end
	local gone = length - math.max(1, math.floor((to_minute(at) - now) / 60000 + 0.5)) * 60000
	if gone < 0 then
		return nil, nil
	end
	local name, unit = "day", 24 * 3600 * 1000
	if length < 2 * 3600 * 1000 then
		name, unit = "minute", 60000
	elseif length < 2 * unit then
		name, unit = "hour", 3600 * 1000
	end
	-- (a month can be reported as some hours more than its days: its last ones are still its last day)
	local count = math.max(1, math.floor(length / unit + 0.5))
	local words = string.format("%s %d of %d", name, math.min(count, gone // unit + 1), count)
	local share = math.min(1, 1 - (at - (window.observed_at or now)) / length)
	return if share >= 0.01 then math.floor(share * 200 + 0.5) / 200 else nil, words
end

-- A pace as its row in the card says it, and whether it runs ahead (PACE_AHEAD or more: the row warns):
-- `1.4× pace · empty ~9h` when at that rate it runs out before the reset, `1.4× pace` alone when it would have run
-- out by now, and when it wouldn't run out at all what is left at the reset if the pace holds, as the bars
-- forecast it: `0.4× pace · ~60% left at reset` (`empty at reset` right on pace), with shares used (`used`)
-- `~40% used at reset`. Nil when unknown or already empty.
local function pace_text(p: Pace?, remaining: number?, used: boolean?): (string?, boolean)
	if p == nil or (remaining ~= nil and remaining <= 0) then
		return nil, false
	end
	-- (`1.1×` is the warning's: a quiet pace never reads as one; one that would round to `0.0×` reads `<0.1×`)
	local text = if p.ratio < 0.05 then "<0.1× pace"
		else string.format("%.1f× pace", if p.ratio < PACE_AHEAD then math.min(p.ratio, 1) else p.ratio)
	if p.empty_in_ms then
		text ..= " · empty ~" .. rough(p.empty_in_ms :: number)
	elseif p.ratio <= 1 then
		-- (never less than is used now, which reads rounded up)
		local spent = math.max(math.floor(p.ratio * 100 + 0.5), if remaining then 100 - math.floor(remaining * 100 + 1e-9) else 0)
		text ..= if used then string.format(" · ~%d%% used at reset", spent)
			elseif spent >= 100 then " · empty at reset"
			else string.format(" · ~%d%% left at reset", 100 - spent)
	end
	return text, p.ratio >= PACE_AHEAD
end

-- A share left (0–1) as usage-remaining.js's `pctText` writes it, so the widget and the alerts read what the line
-- reads: whole percents rounded down (the epsilon keeps 1 - 0.71 at 29%), `<1%` below one percent.
local function share_text(remaining: number): string
	if remaining <= 0 then
		return "0%"
	elseif remaining < 0.01 then
		return "<1%"
	end
	return string.format("%d%%", math.floor(remaining * 100 + 1e-9))
end

-- A `<1%` share without the cache's own number stands in as half a percent: it reads `<1%` and isn't used up.
local UNDER_SHARE = 0.005

-- A window's share left (0–1): the cache's, else its percent (`<1%`: UNDER_SHARE).
local function left_of(window: Window): number
	return window.remaining or (if window.under then UNDER_SHARE else window.pct / 100)
end

-- A window's share as the line writes it: `64%`, `<1%`; `reset` once its reset has passed.
local function pct_text(window: Window): string
	if window.passed then
		return "reset"
	end
	return (if window.under then "<1" else tostring(window.pct)) .. "%"
end

-- A saved reset's card row: `saved reset · in 10d 18h · Oct 22` (`2 saved resets · …` for a credit of two; the
-- year after the date when it isn't this year's), short so the card stays narrow; nil once it has expired.
local function reset_text(reset: Reset, now: number, fable: boolean): string?
	if reset.at <= now then
		return nil
	end
	local ok, t = pcall(os.date :: any, "*t", to_minute(reset.at) // 1000)
	local ok_now, today = pcall(os.date :: any, "*t", math.floor(now / 1000))
	if not ok or type(t) ~= "table" or not ok_now or type(today) ~= "table" then
		return nil
	end
	local kind = if fable then "Fable reset" else "saved reset"
	local what = if reset.count > 1 then string.format("%d %ss", reset.count, kind) else kind
	return string.format("%s · in %s · %s", what, span_to(reset.at, now), date_of(t, today))
end

-- One usage-remaining.js window, `[Provider ][Scope ]<span> <meter> <N>% left[ (<reset>)][ (+N) | (!N - <left> left)]`
-- (`<1% left` below one percent), or `[Provider ][Scope ]<span> reset[ (+N)…]` once its reset time has passed, and
-- the provider in front of it, if any. A window metered for one tier or model of the plan carries its scope
-- (`Fable 7d`), which stays in its label so it is told apart from the general window of the same span. The
-- provider's one-word label leads only a line's `first` window.
local function parse_window(piece: string, first: boolean): (Window?, string?)
	local head, span, under, pct, rest = string.match(piece, "^(.-)(%S+) %S+ (<?)(%d+)%% left(.*)$")
	local passed = false
	if span == nil then
		-- a reset window: its span must look like one (`5h`, `7d`, `mo`), so other statuses ending `reset` stay text
		head, span, rest = string.match(piece, "^(.-)(%S+) reset(.*)$")
		if span == nil or not (string.match(span :: string, "^%d+%a+$") or span == "mo") then
			return nil, nil
		end
		if rest ~= "" and string.sub(rest :: string, 1, 2) ~= " (" then
			return nil, nil
		end
		passed, under, pct = true, "", "100"
	end
	local provider: string? = nil
	local scope = string.match(head :: string, "^%s*(.-)%s*$") :: string
	if first then
		local word, after = string.match(scope, "^(%S*)%s*(.*)$")
		provider, scope = word, after :: string
	end
	local label = if scope ~= "" then scope .. " " .. (span :: string) else span :: string
	local window: Window = { label = label, pct = tonumber(pct) :: number }
	if passed then
		window.passed = true
	elseif under == "<" then
		window.pct, window.under = 0, true
	end
	for group in string.gmatch(rest :: string, "%((.-)%)") do
		local plus = string.match(group, "^%+(%d+)$")
		local n, expires = string.match(group, "^!(%d+) %- (.+) left$")
		if plus then
			window.saved = tonumber(plus)
		elseif n then
			window.saved, window.expires = tonumber(n), expires
		else
			window.reset = group
		end
	end
	return window, if provider and provider ~= "" then provider else nil
end

-- A usage line, `<Label> <window> · <window>`, or a status with other parts between: the label in front of
-- the first window, the windows, and the other parts as they are.
local function parse_line(text: string): (string?, { Window }, { string })
	local label: string? = nil
	local windows: { Window } = {}
	local others: { string } = {}
	for _, piece in usage_pieces(text) do
		local window, provider = parse_window(piece, #windows == 0)
		if window then
			table.insert(windows, window)
			label = label or provider
		else
			table.insert(others, piece)
		end
	end
	return label, windows, others
end

local function tone_of(pct: number): string
	return if pct <= BAD_AT then "bad" elseif pct <= WARN_AT then "warn" else "ok"
end

local function resets_of(value: any): { Reset }
	local resets: { Reset } = {}
	if type(value) == "table" then
		for _, item in ipairs(value) do
			if type(item) == "table" and type(item.expiresAt) == "number" then
				local count = if type(item.count) == "number" and item.count >= 1 then item.count else 1
				table.insert(resets, { at = item.expiresAt, count = count, window = if type(item.window) == "string" then string.lower(item.window) else nil })
			end
		end
	end
	table.sort(resets, function(a, b)
		return a.at < b.at
	end)
	return resets
end

local function provider_rank(id: string): number
	return table.find(PROVIDER_ORDER, id) or #PROVIDER_ORDER + 1
end

local function sort_providers(list: { Provider })
	table.sort(list, function(a, b)
		local ra, rb = provider_rank(a.id), provider_rank(b.id)
		if ra ~= rb then
			return ra < rb
		end
		return a.label < b.label
	end)
end

-- Whether a window is Claude's Fable meter (`Fable 7d`; `alice Fable 7d` with several accounts, whose `bare` label
-- is `Fable 7d`): its saved resets are Fable resets, marked `+NF` on the line. By the label without its account,
-- so an account named `fable` (`fable 7d`) has a general weekly window like any other.
local function is_fable(provider: string?, window: Window): boolean
	-- an external source's provider keeps its own id after the source's (`keeper:dashboard:anthropic`)
	provider = if provider then (string.match(provider, "^[^:]+:[^:]+:(.+)$") or provider) else nil
	return provider == "anthropic" and string.lower(window.bare or window.label) == "fable 7d"
end

-- The saved resets of `resets` that window `label` counts: those written for it (without case), and for a writer
-- that named no window, the 7d window's.
local function resets_for(resets: { Reset }?, label: string): { Reset }
	local key = string.lower(label)
	local list: { Reset } = {}
	for _, reset in (resets or {}) :: { Reset } do
		if reset.window == key or (reset.window == nil and key == "7d") then
			table.insert(list, reset)
		end
	end
	return list
end

-- The account of `accounts` a window's label starts with (`alice` for `alice Fable 7d`), and the label without it.
local function account_of(label: string, accounts: { string }): (string?, string?)
	local key = string.lower(label)
	for _, name in accounts do
		local prefix = string.lower(name) .. " "
		if string.sub(key, 1, #prefix) == prefix then
			return name, string.sub(label, #prefix + 1)
		end
	end
	return nil, nil
end

-- Whether `windows` has one labeled `label` (without case: `fable 7d` is `Fable 7d`).
local function has_window(windows: { Window }, label: string): boolean
	local key = string.lower(label)
	for _, window in windows do
		if string.lower(window.label) == key then
			return true
		end
	end
	return false
end

-- The detail kinds the card understands. A kind it doesn't know (or one whose value is missing) leaves the row
-- as text: an older writer, or a newer one with more to say, never loses what it already said.
local detail_kinds: { [string]: boolean } = {
	["tokens-used"] = true,
	["cost-used"] = true,
	["tokens-estimate"] = true,
	["cost-estimate"] = true,
	plan = true,
	observed = true,
	stale = true,
	error = true,
}
-- The kinds whose `value` is the fact itself, so without one they can only be text.
local detail_values: { [string]: boolean } = {
	["tokens-used"] = true,
	["cost-used"] = true,
	["tokens-estimate"] = true,
	["cost-estimate"] = true,
	plan = true,
	observed = true,
}

-- Before 0.9 the extension broke a note longer than WRAPPED_AT characters into rows that wide, as plain text (a
-- cache a session that hasn't restarted still writes): a row that only fits that pattern reads on as the note it
-- was, so no view shows the first row alone, cut off mid-sentence.
local WRAPPED_AT = 67
local function details_of(value: any): { Detail }
	local details: { Detail } = {}
	-- how long the row before is, while it is plain text that the next may carry on
	local open: number? = nil
	if type(value) == "table" then
		for _, item in ipairs(value) do
			if type(item) == "table" and type(item.text) == "string" and item.text ~= "" then
				local kind = if type(item.kind) == "string" and detail_kinds[item.kind] then item.kind else nil
				local value_text = if type(item.valueText) == "string" and item.valueText ~= "" then item.valueText else nil
				if kind ~= nil and detail_values[kind] and value_text == nil then
					kind = nil
				end
				local account = if type(item.account) == "string" then item.account else nil
				local window = if type(item.window) == "string" then item.window else nil
				local plain = item.kind == nil and item.valueText == nil
				local last = details[#details]
				local word = string.match(item.text, "^%S+") or ""
				if plain and open and last and last.account == account and last.window == window and (open :: number) + (utf8.len(word) or #word) > WRAPPED_AT then
					last.text ..= " " .. item.text
				else
					table.insert(details, {
						text = item.text,
						account = account,
						window = window,
						kind = kind,
						value = if kind ~= nil then value_text else nil,
					})
				end
				local length = utf8.len(item.text) or #item.text
				open = if plain and length <= WRAPPED_AT then length else nil
			end
		end
	end
	return details
end

local function number_or_nil(value: any): number?
	return if type(value) == "number" and value == value then value else nil
end

-- An entry's windows as the cache states them (schema 2), each knowing when it was observed.
local function exact_of(value: any, provider: string?, observed_at: number?): { CacheWindow }
	local list: { CacheWindow } = {}
	if type(value) ~= "table" then
		return list
	end
	for _, item in ipairs(value) do
		if type(item) == "table" and type(item.label) == "string" and type(item.remaining) == "number" then
			table.insert(list, {
				provider = if type(item.provider) == "string" then item.provider else provider,
				key = if type(item.key) == "string" then item.key else item.label,
				label = item.label,
				account = if type(item.account) == "string" then item.account else nil,
				scope = if type(item.scope) == "string" then item.scope else nil,
				remaining = item.remaining,
				used = number_or_nil(item.used),
				resets_at = number_or_nil(item.resetsAt),
				ends = if item.expires == true then true else nil,
				window_ms = number_or_nil(item.windowMs),
				observed_at = number_or_nil(item.observedAt) or observed_at,
			})
		end
	end
	return list
end

-- A model entry made whole: the entry itself when it has its `line`; else (a compact one, see usage-remaining.js
-- compactEntry) with what it leaves out taken from `base`, its provider's entry: `windows`, `resets` and
-- `details` list base's items by index (from 0) beside their own, all of base's when left out; the line is `text`,
-- else base's line (with base's windows), else base's label and its windows' texts. nil when it doesn't resolve.
local function whole_entry(item: any, base: any): any
	if type(item) ~= "table" or type(item.line) == "string" then
		return item
	end
	if type(base) ~= "table" or type(base.line) ~= "string" then
		return nil
	end
	local ok = true
	local function pick(own: any, from: any): { any }
		local list = if type(from) == "table" then from else {}
		if own == nil then
			return list
		end
		local out = {}
		if type(own) ~= "table" then
			ok = false
			return out
		end
		for _, x in ipairs(own) do
			local found = if type(x) == "number" then list[x + 1] else x
			if type(found) ~= "table" then
				ok = false
			else
				table.insert(out, found)
			end
		end
		return out
	end
	local windows = pick(item.windows, base.windows)
	local line: string? = if type(item.text) == "string" then item.text elseif item.windows == nil then base.line else nil
	if line == nil then
		local texts: { string } = {}
		for _, window in windows do
			if type(window.text) ~= "string" then
				return nil
			end
			table.insert(texts, window.text)
		end
		line = if #texts == 0 then "" elseif type(base.label) == "string" then base.label .. " " .. table.concat(texts, " · ") else nil
	end
	local whole = {
		line = line,
		resets = pick(item.resets, base.resets),
		provider = item.provider,
		details = pick(item.details, base.details),
		windows = windows,
		observedAt = item.observedAt,
	}
	return if ok and line ~= nil then whole else nil
end

-- The cache as decoded JSON: model entries by chip name (`null` ones, two models sharing a chip name, are
-- dropped by the decoder, which reads the same as missing; a writer that tells them apart also keys each by
-- `<provider>/<chip name>`), each whole or compact against its provider's entry (see `whole_entry`; one that
-- doesn't resolve reads as missing too), and the providers in the preset order (decoding loses the file's).
-- `providers` is nil when the file has none, as written before it listed them. Each entry knows when it was
-- observed: its own `observedAt`, else the file's last fetch (`fetchedAt`), else its heartbeat (`generatedAt`, all
-- a first-version file has).
local function parse_cache(doc: any): Cache?
	if type(doc) ~= "table" or type(doc.generatedAt) ~= "number" then
		return nil
	end
	local fetched = number_or_nil(doc.fetchedAt)
	local cache: Cache = {
		at = doc.generatedAt,
		fetched_at = if fetched and fetched > 0 then fetched else nil,
		models = {},
		providers = nil,
		writer = if type(doc.writer) == "string" then doc.writer else nil,
	}
	if type(doc.ids) == "table" then
		local ids: { [string]: string } = {}
		for id, name in pairs(doc.ids) do
			if type(id) == "string" and type(name) == "string" then
				ids[id] = name
			end
		end
		cache.ids = ids
	end
	local base = cache.fetched_at or cache.at
	-- Each line is parsed once: a compact file's models all carry their provider's line (see `whole_entry`), and a
	-- big pool's line is long. What it returns is shared: copied, never changed.
	local parsed: { [string]: { label: string?, windows: { Window } } } = {}
	local function line_windows(line: string): (string?, { Window })
		local found = parsed[line]
		if found == nil then
			local label, windows = parse_line(line)
			found = { label = label, windows = windows }
			parsed[line] = found
		end
		return found.label, found.windows
	end
	-- Each detail list too, by the list itself: a compact file's models all list their provider's, and a big pool's
	-- has thousands of rows. Shared the same way.
	local listed: { [any]: { Detail } } = {}
	local function details(value: any): { Detail }
		if type(value) ~= "table" then
			return details_of(value)
		end
		local found = listed[value]
		if found == nil then
			found = details_of(value)
			listed[value] = found
		end
		return found
	end
	if type(doc.models) == "table" then
		local bases = if type(doc.providers) == "table" then doc.providers else {}
		-- a compact entry's windows are its provider's, the same list: stated once, for every entry with the same
		-- provider and time (they are only read)
		local stated: { [any]: { provider: string?, observed: number, list: { CacheWindow } } } = {}
		for name, raw in pairs(doc.models) do
			local item = whole_entry(raw, if type(raw) == "table" and type(raw.provider) == "string" then bases[raw.provider] else nil)
			if type(name) == "string" and type(item) == "table" and type(item.line) == "string" then
				local provider = if type(item.provider) == "string" then item.provider else nil
				local observed = number_or_nil(item.observedAt) or base
				line_windows(item.line)
				local exact: { CacheWindow }
				local known = if type(item.windows) == "table" then stated[item.windows] else nil
				if known and known.provider == provider and known.observed == observed then
					exact = known.list
				else
					exact = exact_of(item.windows, provider, observed)
					if type(item.windows) == "table" then
						stated[item.windows] = { provider = provider, observed = observed, list = exact }
					end
				end
				cache.models[name] = {
					line = item.line,
					resets = resets_of(item.resets),
					provider = provider,
					details = details(item.details),
					observed_at = observed,
					exact = exact,
				}
			end
		end
	end
	if type(doc.providers) == "table" then
		local list: { Provider } = {}
		for id, item in pairs(doc.providers) do
			if type(id) == "string" and type(item) == "table" and type(item.line) == "string" and item.line ~= "" then
				local label = if type(item.label) == "string" and item.label ~= "" then item.label else id
				local windows: { Window } = {}
				for _, window in select(2, line_windows(item.line)) do
					table.insert(windows, table.clone(window))
				end
				-- a provider's accounts, listed only when it has several
				local accounts: { string } = {}
				if type(item.accounts) == "table" then
					for _, name in ipairs(item.accounts) do
						if type(name) == "string" and name ~= "" and not table.find(accounts, name) then
							table.insert(accounts, name)
						end
					end
				end
				local observed = number_or_nil(item.observedAt) or base
				local exact = exact_of(item.windows, id, observed)
				-- the windows only some models have (Codex Spark's), which the line leaves out: listed apart, so they
				-- show whatever models the writing session lists
				if type(item.modelWindows) == "table" then
					for _, raw in ipairs(item.modelWindows) do
						local window = if type(raw) == "table" and type(raw.text) == "string" then parse_window(raw.text, false) else nil
						if window and not has_window(windows, window.label) then
							table.insert(windows, window)
						end
					end
					for _, stated in exact_of(item.modelWindows, id, observed) do
						table.insert(exact, stated)
					end
				end
				table.insert(list, {
					id = id,
					label = label,
					line = item.line,
					resets = resets_of(item.resets),
					windows = windows,
					accounts = if #accounts > 1 then accounts else {},
					details = details(item.details),
					observed_at = observed,
					exact = exact,
					wallets = credits.parse(item.wallets),
				})
			end
		end
		-- after the plan's windows, those only some models have (Codex Spark's), from those models' lines: a model
		-- goes with its provider by id (by label for a writer that didn't name it). Only a scoped window (`Spark 5h`,
		-- of one of the provider's accounts when it has several) is one: a plain one the provider's line lacks is
		-- from an entry another session wrote before the accounts changed, and would show as a window of no account.
		local function model_only(provider: Provider, label: string): boolean
			local bare: string? = label
			if #provider.accounts > 1 then
				bare = select(2, account_of(label, provider.accounts))
			end
			return bare ~= nil and string.find(bare :: string, " ", 1, true) ~= nil
		end
		local names: { string } = {}
		for name in cache.models do
			table.insert(names, name)
		end
		table.sort(names)
		-- by provider: the lines and stated lists already taken in (many models share them), and its stated windows'
		-- labels without case
		local lines_done: { [Provider]: { [string]: boolean } } = {}
		local lists_done: { [Provider]: { [any]: boolean } } = {}
		local stated_labels: { [Provider]: { [string]: boolean } } = {}
		for _, name in names do
			local entry = cache.models[name]
			local label, windows = line_windows(entry.line)
			for _, provider in list do
				if (entry.provider and entry.provider == provider.id) or (entry.provider == nil and provider.label == label) then
					local lines = lines_done[provider] or {}
					lines_done[provider] = lines
					if not lines[entry.line] then
						lines[entry.line] = true
						for _, window in windows do
							if model_only(provider, window.label) and not has_window(provider.windows, window.label) then
								table.insert(provider.windows, table.clone(window))
							end
						end
					end
					local lists = lists_done[provider] or {}
					lists_done[provider] = lists
					local own = entry.exact
					if own and not lists[own] then
						lists[own] = true
						local exact = provider.exact :: { CacheWindow }
						local labels: { [string]: boolean } = stated_labels[provider] or {}
						if stated_labels[provider] == nil then
							for _, other in exact do
								labels[string.lower(other.label)] = true
							end
							stated_labels[provider] = labels
						end
						for _, window in own :: { CacheWindow } do
							local key = string.lower(window.label)
							if not labels[key] then
								labels[key] = true
								table.insert(exact, window)
							end
						end
					end
				end
			end
		end
		sort_providers(list)
		cache.providers = list
	end
	return cache
end

-- How long ago `x` (a cache, or one of its entries or providers) was observed; nil when it doesn't say.
local function age_ms(x: any, now: number): number?
	if type(x) ~= "table" then
		return nil
	end
	local at = x.observed_at or x.fetched_at or x.at
	return if type(at) == "number" then math.max(0, now - at) else nil
end

-- Whether `x`'s numbers are fresh, to be shown dimmed with their age, or too old to show (see FRESH_MS).
local function freshness(x: any, now: number): string
	local age = age_ms(x, now)
	if age == nil or age > FALLBACK_MS then
		return "fallback"
	end
	return if age > FRESH_MS then "dim" else "fresh"
end

-- The cache to use now: nil when missing, never decoded, or its writer has stopped (no heartbeat for
-- FALLBACK_MS). A read that doesn't decode (a half-replaced file) keeps the last good one, and a file without
-- providers (an omp session still running an extension from before they were listed) borrows the last ones seen,
-- while they are recent. How old each entry's numbers are is the model's to judge (see `build_model`).
local function usable_cache(parsed: Cache?, seen: { at: number, list: { Provider } }?, now: number): Cache?
	if parsed == nil or now - parsed.at > FALLBACK_MS then
		return nil
	end
	if parsed.providers == nil and seen and now - seen.at <= FALLBACK_MS then
		return { at = parsed.at, fetched_at = parsed.fetched_at, models = parsed.models, providers = seen.list, ids = parsed.ids }
	end
	return parsed
end

-- The cache file's text as last read (nil until it has been). `tern.fs.read` would read it on the window's thread,
-- and opening the file just after omp rewrites it can wait on another program (a virus scan) for longer than a
-- timer's 50 ms budget, which, tripped, turns off every timer of the plugin until a reload; so it is read with
-- `cx.docs:read`, whose answer comes back later, every few seconds while something shows it (an omp pane, the
-- settings panel, the quota details: see `set_watching`), else every IDLE_POLL_MS.
local CACHE_POLL_MS = 3000
local IDLE_POLL_MS = 15000
local cache_text: string? = nil
-- The size of a file too big to read, while it is (see `cache_problem`).
local oversize: number? = nil
local watching: ((WindowCx) -> boolean)? = nil
local last_read: number? = nil

-- Tells the poll whether anything shows the cache's numbers now (window.luau's test).
local function set_watching(test: (WindowCx) -> boolean)
	watching = test
end

local CACHE_PATH: string? = (function(): string?
	local home = tern.getenv("USERPROFILE") or tern.getenv("HOME")
	return if home and home ~= "" then home .. CACHE_FILE else nil
end)()

local function poll_cache(cx: WindowCx?)
	tern.timer(CACHE_POLL_MS, poll_cache)
	local path = CACHE_PATH
	if cx == nil or path == nil then
		return
	end
	local now = tern.now()
	if watching and last_read and now - (last_read :: number) < IDLE_POLL_MS then
		local ok, on = pcall(watching :: (WindowCx) -> boolean, cx :: WindowCx)
		if ok and not on then
			return
		end
	end
	last_read = now
	local ok, reading = pcall(function(): any
		return (cx :: WindowCx).docs:read(path :: string)
	end)
	if ok and reading then
		-- a failed read (the file being replaced, or gone) keeps the last text: it goes stale on its own. A file
		-- too big to read keeps it too, and says so.
		reading:next(function(text: string?, _err: string?, _later: WindowCx?)
			if type(text) ~= "string" then
				return
			end
			-- read again: a text cut off is tried again if it is still the file's, else the new one is read
			cache_cut = nil
			if #text > CACHE_MAX_BYTES then
				if oversize ~= #text then
					tern.log.warn("omp-usage: usage cache is " .. tostring(#text) .. " bytes, over the " .. tostring(CACHE_MAX_BYTES) .. " the plugin reads")
				end
				oversize = #text
			else
				oversize = nil
				cache_text = text
			end
		end)
	end
end

tern.timer(0, poll_cache)

-- Decodes the cache text once per text (a text that doesn't decode isn't tried again), and returns the last good
-- parse while it is usable (see `usable_cache`). A text counts as read once its parse has finished: one cut off
-- (a callback over Tern's time limit) is tried again once the file has been read again and still holds it, never
-- left behind its older numbers for good. Until then the last good parse stands: Tern pauses a plugin's timers after
-- one runs over, and a retry first thing after the pause would run over again before the poll could read a newer
-- (smaller) file.
local function read_cache(now: number): Cache?
	local raw = cache_text
	if raw ~= nil and raw ~= cache_raw and raw ~= cache_cut then
		cache_cut = raw
		local decoded, doc = pcall(tern.json.decode, raw)
		local parsed = if decoded then parse_cache(doc) else nil
		cache_raw = raw
		cache_cut = nil
		if parsed then
			cache_parsed = parsed
			cache_problem = nil
			if parsed.providers then
				providers_seen = { at = parsed.at, list = parsed.providers :: { Provider } }
			end
		else
			cache_problem = "usage cache unreadable"
		end
	end
	return usable_cache(cache_parsed, providers_seen, now)
end

-- What is wrong with the cache file, for the line to say: too big to read, or unreadable; nil when nothing is.
local function cache_trouble(): string?
	if oversize then
		return string.format("usage cache too big to read (%.1f MB)", (oversize :: number) / 1048576)
	end
	return cache_problem
end

-- The providers to offer: the cache's, else the known ones.
local function offered_providers(cache: Cache?): { Provider }
	if cache and cache.providers then
		return cache.providers :: { Provider }
	end
	local list: { Provider } = {}
	for label, id in LABEL_IDS do
		table.insert(list, { id = id, label = label, line = "", resets = {}, windows = {}, accounts = {} })
	end
	sort_providers(list)
	return list
end

-- What the settings read and write: `tern.kv`, and the providers to offer, in one place.
local store = {
	get = function(key: string): any
		local ok, value = pcall(tern.kv.get, key)
		return if ok then value else nil
	end,
	set = function(key: string, value: any)
		tern.kv.set(key, value)
	end,
	providers = function(): { Provider }
		return offered_providers(read_cache(now_ms()))
	end,
}

-- The USAGE_OPENS id set, else the default. Read on its own by every poll (window.luau), panel or not.
local function usage_opens(): string
	local opens = store.get(KV_USAGE_OPENS)
	for _, choice in USAGE_OPENS do
		if opens == choice.id then
			return choice.id
		end
	end
	return USAGE_OPENS_DEFAULT
end

-- A stored list of ids, each once.
local function id_list(value: any): { string }
	local list: { string } = {}
	if type(value) == "table" then
		for _, id in ipairs(value) do
			if type(id) == "string" and not table.find(list, id) then
				table.insert(list, id)
			end
		end
	end
	return list
end

-- One or two hex colors (`#d97757`, `#9aa7b4, #5b8def`; `#rgb` too) as `#rrggbb`; else nil and the part that
-- isn't one.
local function parse_colors(text: string): ({ string }?, string?)
	local colors: { string } = {}
	for part in string.gmatch(text, "[^,%s]+") do
		local hex = string.lower(part)
		if string.match(hex, "^#%x%x%x$") then
			hex = "#"
				.. string.rep(string.sub(hex, 2, 2), 2)
				.. string.rep(string.sub(hex, 3, 3), 2)
				.. string.rep(string.sub(hex, 4, 4), 2)
		end
		if not string.match(hex, "^#%x%x%x%x%x%x$") then
			return nil, part
		end
		table.insert(colors, hex)
	end
	if #colors == 0 or #colors > 2 then
		return nil, text
	end
	return colors, nil
end

-- The choice of `list` (BACKDROPS, STYLES, …) whose id `value` is, else the list's first (its default).
local function choice_in(list: { { id: string, label: string, detail: string } }, value: any): string
	for _, choice in list do
		if value == choice.id then
			return choice.id
		end
	end
	return list[1].id
end

-- The parts the line shows, as `settings.parts` and the style have them: a style without a bar (Compact) has
-- none to show, and a window always shows at least its bar or its share, so with neither on it shows its share.
local function line_parts(settings: Settings): { [string]: boolean }
	local on = table.clone(settings.parts)
	if settings.style == "compact" then
		on.bar = false
	end
	if not on.bar and not on.share then
		on.share = true
	end
	return on
end

local function load_settings(): Settings
	local settings: Settings = {
		mode = "current",
		selected = id_list(store.get(KV_SELECTED)),
		colors = {},
		order = id_list(store.get(KV_ORDER)),
		hidden = {},
		account = {},
		account_order = {},
		account_hidden = {},
		plan_hidden = {},
		card_rows = CARD_ROWS_DEFAULT,
		backdrop = BACKDROP_DEFAULT,
		card_fill = choice_in(CARD_FILL.CHOICES, store.get(CARD_FILL.KV)),
		card_color = nil,
		card_opacity = 100,
		usage_opens = usage_opens(),
		pace = PACE_DEFAULT,
		pace_bars = store.get(KV_PACE_BARS) ~= false,
		time_bars = store.get(KV_TIME_BARS) == true,
		alerts = store.get(KV_ALERTS) == true,
		parts = {},
		metric = choice_in(METRICS, store.get(KV_METRIC)),
		credits = choice_in(credits.CHOICES, store.get(credits.KV)),
		style = choice_in(STYLES :: any, store.get(KV_STYLE)),
		blocks = choice_in(BLOCKS.CHOICES, store.get(BLOCKS.KV)),
		place = choice_in(PLACES, store.get(KV_PLACE)),
		align = "left",
		motion = choice_in(MOTIONS, store.get(KV_MOTION)),
		widget_mode = choice_in(WIDGET.MODES, store.get(WIDGET.KV_MODE)),
		widget_lead = choice_in(WIDGET.LEADS, store.get(WIDGET.KV_LEAD)),
		widget_parts = {},
		widget_card = choice_in(WIDGET.CARDS, store.get(WIDGET.KV_CARD)),
		widget_tabs = store.get(WIDGET.KV_TABS) ~= false,
		widget_click = choice_in(WIDGET.CLICKS, store.get(WIDGET.KV_CLICK)),
	}
	local parts = store.get(KV_PARTS)
	for _, part in PARTS do
		local stored = if type(parts) == "table" then parts[part.id] else nil
		settings.parts[part.id] = if type(stored) == "boolean" then stored else part.default
	end
	local widget_parts = store.get(WIDGET.KV_PARTS)
	for _, part in WIDGET.PARTS do
		settings.widget_parts[part.id] = not (type(widget_parts) == "table" and widget_parts[part.id] == false)
	end
	local mode = store.get(KV_MODE)
	if mode == "all" or mode == "selected" then
		settings.mode = mode
	end
	local align = store.get(KV_ALIGN)
	if align ~= "left" and align ~= "center" and align ~= "right" then
		local side = if settings.place == "stack" then store.get(KV_STACKED_SIDE) else nil
		align = if side == "left" or side == "right" then side elseif settings.place == "stack" then "right" else "left"
	end
	settings.align = align
	local rows = store.get(KV_CARD_ROWS)
	if type(rows) == "number" and table.find(CARD_ROWS, rows) then
		settings.card_rows = rows
	end
	local backdrop = store.get(KV_BACKDROP)
	for _, choice in BACKDROPS do
		if backdrop == choice.id then
			settings.backdrop = choice.id
		end
	end
	local card_color = store.get(CARD_FILL.KV_COLOR)
	if type(card_color) == "string" and parse_colors(card_color) then
		settings.card_color = card_color
	end
	local opacity = store.get(CARD_FILL.KV_OPACITY)
	if type(opacity) == "number" and table.find(CARD_FILL.OPACITIES, opacity) then
		settings.card_opacity = opacity
	end
	local shown_pace = store.get(KV_PACE)
	if shown_pace == nil and store.get(KV_SHOW_PACE_BEFORE) == false then
		shown_pace = "off"
	end
	for _, choice in PACES do
		if shown_pace == choice.id then
			settings.pace = choice.id
		end
	end
	local colors = store.get(KV_COLORS)
	if type(colors) == "table" then
		for id, spec in pairs(colors) do
			if type(id) == "string" and type(spec) == "string" then
				settings.colors[id] = spec
			end
		end
	end
	local hidden = store.get(KV_HIDDEN)
	if type(hidden) == "table" then
		for id, labels in pairs(hidden) do
			local list = id_list(labels)
			if type(id) == "string" and #list > 0 then
				settings.hidden[id] = list
			end
		end
	end
	local account = store.get(KV_ACCOUNT)
	if type(account) == "table" then
		for id, name in pairs(account) do
			if type(id) == "string" and type(name) == "string" and name ~= "" then
				settings.account[id] = name
			end
		end
	end
	local account_order = store.get(KV_ACCOUNT_ORDER)
	if type(account_order) == "table" then
		for id, names in pairs(account_order) do
			local list = id_list(names)
			if type(id) == "string" and #list > 0 then
				settings.account_order[id] = list
			end
		end
	end
	local account_hidden = store.get(KV_ACCOUNT_HIDDEN)
	if type(account_hidden) == "table" then
		for id, names in pairs(account_hidden) do
			local list = id_list(names)
			if type(id) == "string" and #list > 0 then
				settings.account_hidden[id] = list
			end
		end
	end
	local plan_hidden = store.get(KV_PLAN_HIDDEN)
	if type(plan_hidden) == "table" then
		for id, names in pairs(plan_hidden) do
			local list = id_list(names)
			if type(id) == "string" and #list > 0 then
				settings.plan_hidden[id] = list
			end
		end
	end
	return settings
end

-- The windows of provider `id` the settings leave on the line, in order.
local function shown_windows(settings: Settings, id: string?, windows: { Window }): { Window }
	local hidden = if id then settings.hidden[id :: string] else nil
	if hidden == nil then
		return windows
	end
	local kept: { Window } = {}
	for _, window in windows do
		if not table.find(hidden, string.lower(window.label)) then
			table.insert(kept, window)
		end
	end
	return kept
end

-- A provider's accounts in the user's order: those `order` names first, as it has them, then the rest in omp's.
local function accounts_in_order(accounts: { string }, order: { string }?): { string }
	local list: { string } = {}
	for _, name in (order or {}) :: { string } do
		if table.find(accounts, name) and not table.find(list, name) then
			table.insert(list, name)
		end
	end
	for _, name in accounts do
		if not table.find(list, name) then
			table.insert(list, name)
		end
	end
	return list
end

-- Whether provider `id`'s account `name` is switched off.
local function account_off(settings: Settings, id: string, name: string): boolean
	local off = settings.account_hidden[id]
	return off ~= nil and table.find(off, name) ~= nil
end

-- Whether the plan of provider `id`'s account `name` ("" with one account) is left out of the card and details.
local function plan_off(settings: Settings, id: string, name: string): boolean
	local off = settings.plan_hidden[id]
	return off ~= nil and table.find(off, name) ~= nil
end

-- The plan `details` name for an account (`account` nil: the provider's single account), if they name one.
local function plan_in(details: { Detail }?, account: string?): string?
	for _, detail in (details or {}) :: { Detail } do
		if detail.kind == "plan" and detail.value and detail.window == nil and detail.account == account then
			return detail.value
		end
	end
	return nil
end

-- The one account the line and card show for provider `id` (of `accounts`), while it is still signed in and
-- switched on; nil for every account that is.
local function chosen_account(settings: Settings, id: string, accounts: { string }): string?
	local chosen = settings.account[id]
	return if chosen and table.find(accounts, chosen) and not account_off(settings, id, chosen) then chosen else nil
end

-- A window's name in the card: `Weekly`, and a scoped one's with its scope, `Fable weekly`.
local function window_name(label: string): string
	local scope, span = string.match(label, "^(.-)%s*(%S+)$")
	local name = WINDOW_NAMES[span :: string] or span :: string
	return if scope ~= nil and scope ~= "" then scope .. " " .. string.lower(name) else name
end

-- A window's label as a sentence says it (`5h`, `Fable 7d`). The extension calls a month `mo`, and so do saved
-- settings and alerts; it reads `1M`, in capitals wherever it stands, as `1m` would be a minute.
local function window_said(label: string): string
	local scope, span = string.match(label, "^(.-)(%S+)$")
	return if span == "mo" then (scope :: string) .. "1M" else label
end

-- A window's short name, beside its number: `5H`, `FABLE 7D`, `1M`.
local function window_short(label: string): string
	return string.upper(window_said(label))
end

-- A provider's accounts (`on`: each one's windows, in order, the first leading) combined, all in one group, or, `by
-- plan`, by plan: the plan each account is on (`reported`, by account name) when the provider names one for all of
-- them, else the accounts that report the same windows together (most likely one plan). Each group gets one run of
-- windows (every window any of its accounts has, in the order of the account with the most, then any it lacks),
-- named for how many accounts it holds (`6 accounts`, `2 Max 20x accounts`; a group of one keeps the account's
-- name). A window's share is the average of the group's accounts that have numbers for it (`<1%` below one percent;
-- one whose window has reset since has none yet; `covers` says how many when not all do, and how many reset), its
-- reset the soonest of theirs, its saved resets all of theirs. `loose` (windows
-- without an account) go first. Grouped by windows, when one window sets the groups apart, the groups without it
-- say so in their name (`4 accounts, no 5H`), and each group's lead window carries `plan`, its heading in the card
-- (`6 accounts with a 5-hour window`); with more than one, the heading lists the group's windows (`4 accounts ·
-- 7D · FABLE 7D`). Also, for the panel: the chip's text and each account's group tag.
local function combined(
	on: { { Window } },
	loose: { Window },
	by_plan: boolean,
	reported: { [string]: string }
): ({ Window }, { chip: string, tags: { [string]: string } })
	local named = by_plan and #on > 0
	for _, list in on do
		named = named and reported[list[1].account :: string] ~= nil
	end
	local plans: { { key: string, lists: { { Window } } } } = {}
	for _, list in on do
		local labels: { string } = {}
		for _, window in list do
			table.insert(labels, string.lower(window.bare or window.label))
		end
		table.sort(labels)
		local key = if named then reported[list[1].account :: string] elseif by_plan then table.concat(labels, "|") else ""
		local plan = nil
		for _, candidate in plans do
			if candidate.key == key then
				plan = candidate
			end
		end
		if plan == nil then
			plan = { key = key, lists = {} }
			table.insert(plans, plan)
		end
		table.insert(plan.lists, list)
	end
	-- What sets the groups apart: the windows only some of them have. With one, each group says whether it has it;
	-- else each lists its windows.
	local counts: { [string]: number } = {}
	local shown: { [string]: string } = {}
	for _, plan in plans do
		for _, window in plan.lists[1] do
			local key = string.lower(window.bare or window.label)
			counts[key] = (counts[key] or 0) + 1
			shown[key] = window.bare or window.label
		end
	end
	local differs: { string } = {}
	for key, n in counts do
		if n < #plans then
			table.insert(differs, key)
		end
	end
	local info = { chip = "", tags = {} :: { [string]: string } }
	-- each group's name on the line and in one-row summaries (`6 accounts`, `4 accounts, no 5H`), and its heading in
	-- the card (`4 accounts without a 5-hour window`)
	local names: { string } = {}
	local heads: { string } = {}
	local accounts = 0
	for p, plan in plans do
		accounts += #plan.lists
		names[p] = if #plan.lists == 1 then plan.lists[1][1].account :: string else tostring(#plan.lists) .. " accounts"
		heads[p] = names[p]
	end
	if named then
		-- by the plans the provider reports: `2 Pro accounts`, a lone account `dev-bot (Plus)`
		local split: { string } = {}
		for p, plan in plans do
			local n = #plan.lists
			names[p] = if n == 1 then string.format("%s (%s)", names[p], plan.key) else string.format("%d %s accounts", n, plan.key)
			heads[p] = names[p]
			table.insert(split, string.format("%d %s", n, plan.key))
			for _, list in plan.lists do
				info.tags[list[1].account :: string] = plan.key
			end
		end
		info.chip = if #plans == 1
			then string.format("by plan · all %d %s", accounts, plans[1].key)
			else "by plan · " .. table.concat(split, ", ")
	elseif #plans == 1 then
		info.chip = if by_plan
			then string.format("by plan · all %d alike", accounts)
			else string.format("combined · %d accounts", accounts)
	elseif #differs == 1 then
		local name = window_name(shown[differs[1]])
		local nice = if string.sub(name, 1, 5) == "Fable" then name else string.lower(name)
		-- the rows' tags go by the window's short label, as the rows' windows do (`5H`, `no 5H`), to keep the rows short
		local short = window_short(shown[differs[1]])
		local with, without = 0, 0
		for p, plan in plans do
			local has = false
			for _, window in plan.lists[1] do
				has = has or string.lower(window.bare or window.label) == differs[1]
			end
			heads[p] = names[p] .. (if has then " with a " else " without a ") .. nice .. " window"
			if not has then
				names[p] ..= ", no " .. short
			end
			for _, list in plan.lists do
				info.tags[list[1].account :: string] = if has then short else "no " .. short
			end
			if has then
				with += #plan.lists
			else
				without += #plan.lists
			end
		end
		info.chip = string.format("by plan · %d with %s, %d without", with, short, without)
	else
		for p, plan in plans do
			local labels: { string } = {}
			for _, window in plan.lists[1] do
				table.insert(labels, window_short(window.bare or window.label))
			end
			local list = table.concat(labels, " · ")
			heads[p] = names[p] .. " · " .. list
			for _, member in plan.lists do
				info.tags[member[1].account :: string] = list
			end
		end
		info.chip = string.format("by plan · %d groups by their windows", #plans)
	end
	local out: { Window } = table.clone(loose)
	-- how soon a countdown (`2h 11m`, `soon`) runs out, in minutes; anything else last
	local function minutes(s: string?): number
		if s == "soon" then
			return 0
		end
		local m = if s then countdown_minutes(s :: string) else nil
		return m or math.huge
	end
	for p, plan in plans do
		local name = names[p]
		-- every window the group's accounts have: in the order of the account with the most (`5H`, `7D`, …), then
		-- any it lacks, in the order they first come
		local fullest = plan.lists[1]
		for _, list in plan.lists do
			if #list > #fullest then
				fullest = list
			end
		end
		local order: { Window } = {}
		local seen: { [string]: boolean } = {}
		for _, list in { fullest, table.unpack(plan.lists) } do
			for _, window in list do
				local key = string.lower(window.bare or window.label)
				if not seen[key] then
					seen[key] = true
					table.insert(order, window)
				end
			end
		end
		for w, window in order do
			local bare = string.lower(window.bare or window.label)
			local total, share, count, saved, passed = 0, 0, 0, 0, 0
			local reset, expires = window.reset, window.expires
			local resets_at: number?, exact: boolean? = nil, nil
			-- the one account that has the window, whose pace it then keeps (an average of several has none)
			local only: Window? = nil
			for _, list in plan.lists do
				for _, other in list do
					if string.lower(other.bare or other.label) == bare then
						count += 1
						only = if count == 1 then other else nil
						saved += other.saved or 0
						-- a window that has reset since it was measured has no numbers yet: its share is unknown, not full
						if other.passed then
							passed += 1
						else
							total += other.pct
							share += left_of(other)
						end
						if minutes(other.reset) < minutes(reset) then
							reset = other.reset
						end
						if other.resets_at and not other.passed and (resets_at == nil or (other.resets_at :: number) < (resets_at :: number)) then
							resets_at, exact = other.resets_at, other.exact
						end
						if other.expires and minutes(other.expires) < minutes(expires) then
							expires = other.expires
						end
					end
				end
			end
			-- the share of the accounts with numbers: all reset, the window reads `reset`
			local known = count - passed
			-- under 1% on average (every account `<1%`, say) reads `<1%`, not a rounded `0%`
			local under = known > 0 and share / known > 0 and share / known < 0.01
			local covers: string? = nil
			if known > 0 and known < #plan.lists then
				covers = string.format("%d of the %d accounts", known, #plan.lists)
				if passed > 0 then
					covers ..= string.format(" · %d %s reset, no new numbers yet", passed, if passed == 1 then "has" else "have")
				end
			end
			table.insert(out, {
				label = name .. " " .. (window.bare or window.label),
				pct = if known == 0 then 100 elseif under then 0 else math.floor(total / known + 0.5),
				under = if under then true else nil,
				reset = if passed == count then nil else reset,
				saved = if saved > 0 then saved else nil,
				expires = if saved > 0 then expires else nil,
				account = name,
				bare = window.bare or window.label,
				lead = if w == 1 then true else nil,
				plan = if w == 1 and heads[p] ~= name then heads[p] else nil,
				covers = covers,
				passed = if passed == count then true else nil,
				resets_at = resets_at,
				exact = exact,
				ends = window.ends,
				remaining = if only then only.remaining else nil,
				pace = if only then only.pace else nil,
				forecast = if only then only.forecast else nil,
				gone = if only then only.gone else nil,
				day = if only then only.day else nil,
			})
		end
	end
	return out, info
end

-- A provider's windows as the settings show its accounts: every account switched on, in the user's order (one
-- after another, each window in the extension's order), only the account picked for it, the other accounts'
-- windows then coming back as `rest` for the card, or the accounts combined (see `combined`). Accounts switched
-- off are left out of all of it. Each window knows its account, and the first of each leads it (see `Window`).
-- With fewer than two accounts the windows come back as they are. Combined, the chip's text and the accounts' group
-- tags come back third (see `combined`; `details`: the provider's, for the plan each account reports).
local function account_view(
	settings: Settings,
	id: string?,
	accounts: { string },
	windows: { Window },
	details: { Detail }?
): ({ Window }, { Window }?, { chip: string, tags: { [string]: string } }?)
	if id == nil or #accounts < 2 then
		return windows, nil
	end
	local by: { [string]: { Window } } = {}
	local shown: { Window } = {}
	local loose: { Window } = {}
	for _, window in windows do
		local name, bare = account_of(window.label, accounts)
		if name then
			local copy = table.clone(window)
			copy.account, copy.bare = name, bare
			by[name] = by[name] or {}
			table.insert(by[name], copy)
		else
			table.insert(shown, window) -- none should be without one; any that is goes first
			table.insert(loose, window)
		end
	end
	local one = chosen_account(settings, id :: string, accounts)
	local rest: { Window }? = if one then {} else nil
	local on: { { Window } } = {}
	for _, name in accounts_in_order(accounts, settings.account_order[id :: string]) do
		local list = by[name]
		if list and not account_off(settings, id :: string, name) then
			list[1].lead = true
			table.insert(on, list)
			for _, window in list do
				table.insert(if one == nil or name == one then shown else rest :: { Window }, window)
			end
		end
	end
	local mode = settings.account[id :: string]
	if one == nil and (mode == COMBINED or mode == COMBINED_PLANS) then
		local reported: { [string]: string } = {}
		for _, detail in (details or {}) :: { Detail } do
			if detail.kind == "plan" and detail.value and detail.account and detail.window == nil then
				reported[detail.account :: string] = detail.value
			end
		end
		local together, info = combined(on, loose, mode == COMBINED_PLANS, reported)
		return together, nil, info
	end
	return shown, rest
end

-- A provider's accounts switched on, in the user's order.
local function shown_accounts(settings: Settings, provider: Provider): { string }
	local list: { string } = {}
	for _, name in accounts_in_order(provider.accounts, settings.account_order[provider.id]) do
		if not account_off(settings, provider.id, name) then
			table.insert(list, name)
		end
	end
	return list
end

-- The accounts of provider `id` in the cache (empty with one, or without a cache).
local function accounts_of(cache: Cache?, id: string?): { string }
	-- (the last ones known while the cache is too old to use: an account switched off stays off)
	local list = if cache then cache.providers elseif providers_seen then providers_seen.list else nil
	if list and id then
		for _, provider in list :: { Provider } do
			if provider.id == id then
				return provider.accounts
			end
		end
	end
	return {}
end

-- `list` in the user's order: the providers `order` names first, as it has them, then the rest in the preset order.
local function ordered(list: { Provider }, order: { string }): { Provider }
	local rank: { [string]: number } = {}
	for i, id in order do
		rank[id] = i
	end
	local sorted = table.clone(list)
	table.sort(sorted, function(a, b)
		local ra, rb = rank[a.id], rank[b.id]
		if ra and rb then
			return ra < rb
		elseif ra or rb then
			return ra ~= nil
		end
		local pa, pb = provider_rank(a.id), provider_rank(b.id)
		if pa ~= pb then
			return pa < pb
		end
		return a.label < b.label
	end)
	return sorted
end

-- The order to store once `id` moves among `shown`, the ids on offer in their order: `how` is a picker's move (`up`,
-- `down`, `top`, `bottom`) or a slot of the panel's pick and place (`at`: before what is `at`th once `id` is
-- lifted out, or last past the end). It names every id on offer; ids it named that aren't now keep their places.
local function moved(order: { string }, shown: { string }, id: string, how: string | number): { string }
	local full = table.clone(order)
	for _, item in shown do
		if not table.find(full, item) then
			table.insert(full, item)
		end
	end
	local i = table.find(shown, id)
	if i == nil then
		return full
	end
	-- the neighbor it goes before (or after)
	local anchor: string? = nil
	local after = false
	if type(how) == "number" then
		local rest = table.clone(shown)
		table.remove(rest, i)
		anchor, after = rest[how] or rest[#rest], rest[how] == nil
	elseif how == "up" then
		anchor = shown[i - 1]
	elseif how == "down" then
		anchor, after = shown[i + 1], true
	elseif how == "top" and i > 1 then
		anchor = shown[1]
	elseif how == "bottom" and i < #shown then
		anchor, after = shown[#shown], true
	end
	if anchor == nil then
		return full
	end
	table.remove(full, table.find(full, id) :: number)
	local at = table.find(full, anchor :: string) :: number
	table.insert(full, if after then at + 1 else at, id)
	return full
end

local function named_palette(key: string): Palette?
	for _, item in NAMED do
		if item.key == key then
			return item.palette
		end
	end
	return nil
end

-- A custom color as the theme shows it: the presets are light/dark pairs, a typed hex is one color for both, so
-- one that is nearly white would vanish on the light theme's card and one nearly black on the dark one. Those get
-- a counterpart for that theme, the same hue taken dark (a light color in the light theme) or light (a dark color
-- in the dark theme); anything in between reads on both as it is.
local function themed(hex: string): string
	local channels: { number } = {}
	for i = 0, 2 do
		table.insert(channels, (tonumber(string.sub(hex, 2 + i * 2, 3 + i * 2), 16) :: number) / 255)
	end
	local function linear(c: number): number
		return if c <= 0.04045 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
	end
	local luminance = 0.2126 * linear(channels[1]) + 0.7152 * linear(channels[2]) + 0.0722 * linear(channels[3])
	local function mixed(toward: number, amount: number): string
		local out = "#"
		for _, c in channels do
			out ..= string.format("%02x", math.floor((c + (toward - c) * amount) * 255 + 0.5))
		end
		return out
	end
	if luminance > 0.6 then
		return string.format("light-dark(%s, %s)", mixed(0, 0.7), hex)
	elseif luminance < 0.03 then
		return string.format("light-dark(%s, %s)", hex, mixed(1, 0.75))
	end
	return hex
end

-- A stored color choice as a palette; nil when it isn't one (then the preset applies).
local function palette_of_spec(spec: string): Palette?
	local key = string.match(spec, "^named:(.+)$")
	if key then
		return named_palette(key)
	end
	local colors = parse_colors(spec)
	if colors then
		return { name = table.concat(colors, ", "), a = themed(colors[1]), b = if colors[2] then themed(colors[2]) else nil }
	end
	return nil
end

-- What a provider's colors are keyed by: its id, else its label's preset id, else its label.
local function color_key(id: string?, label: string): string
	return id or LABEL_IDS[label] or label
end

local function preset_for(id: string?, label: string): Palette
	-- an external source's provider takes the colors of the provider it reports (`keeper:dashboard:openai-codex`)
	id = if id then (string.match(id, "^[^:]+:[^:]+:(.+)$") or id) else nil
	return PRESETS[color_key(id, label)] or PRESETS[LABEL_IDS[label] or ""] or ACCENT
end

-- A provider's colors: the user's choice for it, else its preset (by id, then by label), else the theme accent.
local function palette_for(settings: Settings, id: string?, label: string): Palette
	local spec = settings.colors[color_key(id, label)]
	local chosen = if spec then palette_of_spec(spec) else nil
	return chosen or preset_for(id, label)
end

-- A provider's id for a label: from the cache, else the extension's own labels.
local function provider_id(label: string, cache: Cache?): string?
	if cache and cache.providers then
		for _, provider in cache.providers :: { Provider } do
			if provider.label == label then
				return provider.id
			end
		end
	end
	return LABEL_IDS[label]
end

-- Everything about a window that the line, the card or the details draw.
local function window_signature(window: Window): string
	local pace_row, ahead = pace_text(window.pace, window.remaining)
	local s = string.format(
		"%s:%s:%s:%s:%s:%s:%s:%s:%s%s",
		window.label,
		if window.past then tostring(window.past) .. "+" else pct_text(window),
		window.reset or "",
		tostring(window.saved or ""),
		window.expires or "",
		window.covers or "",
		window.plan or "",
		tostring(window.resets_at or ""),
		pace_row or "",
		if ahead then "!" else ""
	)
	-- (what its bars and meters draw of it: a pace row rounds to a tenth)
	if window.forecast then
		s ..= string.format("|%d", math.floor((window.forecast :: number) * 100 + 0.5))
	end
	if window.day then
		s ..= string.format("|%s/%s", window.day :: string, tostring(window.gone))
	end
	if window.account then
		s ..= "@" .. (window.account :: string) .. (if window.lead then "^" else "")
	end
	return s
end

local function signature_of(groups: { Group }, others: { string }, title: string): string
	local parts: { string } = { title }
	for _, group in groups do
		table.insert(parts, group.key .. "=" .. group.label .. ":" .. (group.as_of or ""))
		for _, window in group.windows do
			table.insert(parts, window_signature(window))
		end
		for _, window in (group.rest or {}) :: { Window } do
			table.insert(parts, "~" .. window_signature(window))
		end
		local names: { string } = {}
		local wallets = (group.wallets or {}) :: { [string]: credits.Wallet }
		for name in wallets do
			table.insert(names, name)
		end
		table.sort(names)
		for _, name in names do
			table.insert(parts, "$" .. name .. ":" .. credits.signature(wallets[name]))
		end
		for _, reset in (group.resets or {}) :: { Reset } do
			table.insert(parts, string.format("r%d*%d:%s", reset.at, reset.count, reset.window or ""))
		end
		for _, detail in (group.details or {}) :: { Detail } do
			table.insert(
				parts,
				"d:"
					.. (detail.account or "")
					.. ":"
					.. (detail.window or "")
					.. ":"
					.. (detail.kind or "")
					.. ":"
					.. (detail.value or "")
					.. ":"
					.. detail.text
			)
		end
	end
	for _, other in others do
		table.insert(parts, other)
	end
	return table.concat(parts, "\n")
end

-- Whether `details` hold anything to show on their own: a plan only labels its account's windows.
local function has_facts(details: { Detail }?): boolean
	for _, detail in (details or {}) :: { Detail } do
		if detail.kind ~= "plan" then
			return true
		end
	end
	return false
end

-- Quantities follow account visibility, but never average unlike units or estimates.
local function visible_details(settings: Settings, id: string?, accounts: { string }, details: { Detail }?): { Detail }
	local visible: { Detail } = {}
	local chosen = if id then chosen_account(settings, id, accounts) else nil
	for _, detail in (details or {}) :: { Detail } do
		if detail.kind == "plan" and id and plan_off(settings, id, detail.account or "") then
			continue
		end
		if detail.account and id and (account_off(settings, id, detail.account) or (chosen ~= nil and chosen ~= detail.account)) then
			continue
		end
		if detail.window and id then
			local hidden = settings.hidden[id] or {}
			local _, bare = account_of(detail.window, accounts)
			if table.find(hidden, string.lower(bare or detail.window)) or table.find(hidden, string.lower(detail.window)) then
				continue
			end
		end
		table.insert(visible, detail)
	end
	local mode = if id then settings.account[id] else nil
	if #accounts > 1 and (mode == COMBINED or mode == COMBINED_PLANS) then
		-- combined, the plans name the groups instead (see `combined`); what an account's source says about its
		-- own state (stale, failed) still shows, under that account's name
		local kept: { Detail } = {}
		local quantities = false
		for _, detail in visible do
			if detail.kind == "stale" or detail.kind == "error" then
				table.insert(kept, detail)
			elseif detail.kind ~= "plan" then
				quantities = true
			end
		end
		if quantities then
			table.insert(kept, { text = "Quantities: choose one or All accounts" })
		end
		return kept
	end
	return visible
end

-- Combined (see `combined`), when some accounts switched on have no windows (their source is stale, failed or
-- reports none): a note naming how many accounts the windows stand for, and the ones left out.
local function combined_note(settings: Settings, id: string?, accounts: { string }, windows: { Window }): Detail?
	local mode = if id then settings.account[id :: string] else nil
	if id == nil or #accounts < 2 or (mode ~= COMBINED and mode ~= COMBINED_PLANS) or chosen_account(settings, id :: string, accounts) then
		return nil
	end
	local with: { [string]: boolean } = {}
	for _, window in windows do
		local name = account_of(window.label, accounts)
		if name then
			with[name] = true
		end
	end
	local on, missing = 0, {}
	for _, name in accounts_in_order(accounts, settings.account_order[id :: string]) do
		if not account_off(settings, id :: string, name) then
			on += 1
			if not with[name] then
				table.insert(missing, name)
			end
		end
	end
	if #missing == 0 or on < 2 then
		return nil
	end
	return {
		text = string.format("%d of %d accounts · no current numbers for %s", on - #missing, on, table.concat(missing, ", ")),
		kind = "stale",
		whole = true,
	}
end

-- What `exact` states for a window, by its label without case (the first so labeled). Indexed once, so a pool of
-- many accounts isn't searched per window.
local function stated_by(exact: { CacheWindow }?): (string) -> CacheWindow?
	local by_label: { [string]: CacheWindow } = {}
	for _, item in (exact or {}) :: { CacheWindow } do
		local key = string.lower(item.label)
		if by_label[key] == nil then
			by_label[key] = item
		end
	end
	return function(label: string): CacheWindow?
		return by_label[string.lower(label)]
	end
end

-- `windows`, parsed from a line written at `base` (epoch ms), with what the cache states about each (`exact`, its
-- windows by label: share, reset time, length) and the time now: when each resets (the cache's time, else its
-- countdown from `base`), its countdown again from now, its pace when Show pace (`shown`, a PACES id) shows it, with
-- Pace on bars (`bars`) what that forecasts for its reset and with Time on bars (`time`) how much of its time is gone
-- (the one place that decides what a bar or a meter draws of either), and whether its reset has passed (then it reads
-- `reset`). Changes the windows in place, and returns them.
local function timed(windows: { Window }, exact: { CacheWindow }?, base: number, now: number, shown: string, bars: boolean, time: boolean?): { Window }
	local find = stated_by(exact)
	for _, window in windows do
		local stated = find(window.label)
		if stated then
			window.remaining = stated.remaining
			local used = math.floor((stated.used or 0) * 100 + 1e-9)
			window.past = if used > 100 then used else nil
			window.resets_at = stated.resets_at
			window.exact = if stated.resets_at then true else nil
			window.ends = stated.ends
			if shown ~= "off" and not window.passed then
				local found = pace(stated, now)
				window.pace = if found and (shown == "always" or found.ratio >= PACE_AHEAD) then found else nil
				-- (to the percent: what is drawn of it is in the window's signature, and a redraw for less would
				-- restyle the window on every poll)
				if bars and window.pace and stated.remaining > 0 then
					window.forecast = math.floor((window.pace :: Pace).ratio * 100 + 0.5) / 100
				end
			end
			if time and not window.passed then
				window.gone, window.day = time_gone(stated, now)
			end
		elseif window.reset == "soon" then
			window.resets_at, window.exact = base, true
		elseif window.reset then
			local minutes, exact_minutes = countdown_minutes(window.reset :: string)
			if minutes then
				window.resets_at = base + minutes * 60000 + (if exact_minutes then 0 else 1800000)
				window.exact = exact_minutes
			end
		end
		if window.passed or (window.resets_at and (window.resets_at :: number) <= now) then
			window.passed, window.pct, window.under, window.reset, window.remaining, window.pace, window.past = true, 100, nil, nil, nil, nil, nil
			window.forecast, window.gone, window.day = nil, nil, nil
		elseif window.resets_at and window.exact then
			window.reset = span_to(window.resets_at :: number, now)
		end
		if window.remaining == nil and not window.passed then
			window.remaining = left_of(window)
		end
	end
	return windows
end

-- How soon a saved reset's expiry is worth a warning (usage-remaining.js's RESET_EXPIRY_WARN_MS): the line's `!`.
local RESET_EXPIRY_WARN_MS = 5 * 24 * 3600 * 1000

-- `windows`' saved resets as they stand now, from their expiry times (`resets`, as the card dates them): the line
-- counted them when it was written at `base`, so those expired since don't count, and the expiry countdown is the
-- soonest still ahead, counted from now. A window whose resets carry no dates counts its line's countdown from
-- `base`; once that has run out, none of its count can be vouched for. Changes the windows in place.
local function saved_now(windows: { Window }, resets: { Reset }?, base: number, now: number)
	for _, window in windows do
		if window.saved == nil then
			continue
		end
		local dated, expired, soonest = false, 0, math.huge
		for _, reset in resets_for(resets, window.label) do
			dated = true
			if reset.at <= now then
				expired += reset.count
			else
				soonest = math.min(soonest, reset.at)
			end
		end
		local saved = window.saved :: number
		if dated then
			saved -= expired
		elseif window.expires then
			local minutes = countdown_minutes(window.expires :: string)
			soonest = if minutes then base + minutes * 60000 elseif window.expires == "soon" then base else math.huge
			if soonest <= now then
				saved = 0
			end
		end
		if saved <= 0 then
			window.saved, window.expires = nil, nil
		else
			window.saved = saved
			window.expires = if soonest - now <= RESET_EXPIRY_WARN_MS then span_to(soonest, now) else nil
		end
	end
end

-- `details` without the estimates of a window whose reset has passed (`windows`, timed): they were worked out from
-- the window before it started over.
local function current_details(details: { Detail }?, windows: { Window }): { Detail }?
	local passed: { [string]: boolean } = {}
	local any = false
	for _, window in windows do
		if window.passed then
			passed[string.lower(window.label)] = true
			any = true
		end
	end
	if details == nil or not any then
		return details
	end
	local kept: { Detail } = {}
	for _, detail in details :: { Detail } do
		local estimate = detail.kind == "tokens-estimate" or detail.kind == "cost-estimate"
		if not (estimate and detail.window and passed[string.lower(detail.window :: string)]) then
			table.insert(kept, detail)
		end
	end
	return kept
end

-- The cache entry for the text of omp's model chip. Since omp 19.4 the chip is the status line's model segment
-- with the user's options: `<provider>/` before it (showProvider), the model's id or `<id> (<name>)` for its name
-- (display), and its end cut to a length with `…` (maxLength). The cache keys models by name (two that share one
-- by `<provider>/<name>` too) and names their ids (`ids`), so each form reads back to a key; a cut one to the one
-- key, id or `<id> (<name>)` that starts with what's left. `provider`: the one the status names.
local function chip_entry(cache: Cache, chip: string, provider: string?): Entry?
	local ids = cache.ids or {}
	local function by_name(name: string): Entry?
		return (if provider then cache.models[provider .. "/" .. name] else nil) or cache.models[name]
	end
	local function named(text: string): Entry?
		local found = by_name(text) or (if ids[text] then by_name(ids[text]) else nil)
		if found then
			return found
		end
		local id, name = string.match(text, "^(%S+) %((.+)%)$")
		return if id then named(name :: string) or named(id :: string) else nil
	end
	local cut = string.match(chip, "^(.-)%s*…$")
	local forms = { cut or chip }
	-- `<provider>/` before the rest only where it names one (the status's, else one the cache has; a pool's
	-- `<proxy>:<pool>:<provider>` by its last part): an id can hold a `/` of its own (an OpenRouter model's), whose
	-- tail may be another model's id
	local head, rest = string.match(cut or chip, "^([^/]+)/(.+)$")
	local function names(id: string?): boolean
		return id ~= nil and (id == head or string.match(id :: string, "^[^:]+:[^:]+:(.+)$") == head)
	end
	local shown = head ~= nil and names(provider)
	if head ~= nil and not shown then
		for _, entry in cache.models do
			if type(entry) == "table" and names(entry.provider) then
				shown = true
				break
			end
		end
	end
	if shown then
		table.insert(forms, rest :: string)
	end
	if cut == nil then
		for _, form in forms do
			local found = named(form)
			if found then
				return found
			end
		end
		return nil
	end
	local labels: { [string]: string } = {}
	for name in cache.models do
		labels[name] = name
	end
	for id, name in ids do
		labels[id] = name
		labels[id .. " (" .. name .. ")"] = name
	end
	-- what's left must say something past a provider, and a form without a `/` never matches a `<provider>/<name>`
	-- key, which would be some other model of that provider
	local hit: string? = nil
	for label, name in labels do
		for _, form in forms do
			local usable = form ~= "" and string.sub(form, -1) ~= "/"
			local keyed = string.find(label, "/", 1, true) ~= nil and string.find(form, "/", 1, true) == nil
			if usable and not keyed and string.sub(label, 1, #form) == form then
				if hit ~= nil and hit ~= name then
					return nil
				end
				hit = name
			end
		end
	end
	return if hit then by_name(hit) else nil
end

-- With the Credits setting on, puts on `group` (of `provider`, as the cache has it) what each of its accounts can
-- spend, and its line with that (credits.luau's `on_line`). Amounts go stale as windows do: marked past FRESH_MS, left
-- out past FALLBACK_MS. Accounts shown combined have none: a sum would say nothing of any one of them.
local function spend(settings: Settings, group: Group, provider: Provider?, now: number)
	if settings.credits == "off" or provider == nil then
		return
	end
	local shown: { [string]: boolean } = {}
	if #provider.accounts == 0 then
		shown[""] = true
	end
	for _, window in group.windows do
		shown[window.account or ""] = true
	end
	local wallets: { [string]: credits.Wallet } = {}
	for _, wallet in (provider.wallets or {}) :: { credits.Wallet } do
		local name = wallet.account or ""
		local fate = freshness(wallet, now)
		if shown[name] and fate ~= "fallback" then
			local own = table.clone(wallet)
			own.as_of = if fate == "dim" and group.as_of == nil then as_of(age_ms(wallet, now) :: number) else nil
			wallets[name] = own
		end
	end
	if next(wallets) ~= nil then
		group.wallets = wallets
		group.line = credits.on_line(settings.credits, group.windows, wallets)
	end
end

-- What the line shows. By the mode: every provider in the cache, or the chosen ones; or (with neither) the
-- focused agent's: the line the cache holds for its model chip's name (an empty one: no usage line), so every
-- pane shows the same, newest numbers; else the status. The status's other parts follow either way, and saved resets
-- come from the cache entry the line came from (the status's model is the chip's). Windows hidden in the
-- settings are left out; a mode with providers to show shows them even when that leaves nothing. A provider with
-- several accounts shows them as the settings say (see `account_view`). Numbers observed more than FRESH_MS ago
-- show dimmed, with a note of how old they are; past FALLBACK_MS a provider is left out, and an agent's line
-- falls back to the status (an entry with only details, which say how old they are themselves, stays). A cache
-- file the plugin can't read says so among the other parts.
local function build_model(settings: Settings, dock: Dock, cache: Cache?): Model
	local now = now_ms()
	local label, windows, others = parse_line(if dock.status then usage_part(dock.status) else "")
	local groups: { Group } = {}
	local source = "status"
	local title: string? = nil
	local providers = if cache then cache.providers else nil
	local entry: Entry? = nil
	local old: Entry? = nil -- the pane's entry, past FALLBACK_MS, while the status says the same numbers
	if cache and dock.chip and not dock.remote then
		-- two models sharing a chip name are keyed by provider too; and an entry for another provider than the
		-- one the status names (two sessions that disagree on the model list) isn't this pane's
		local id = if label then provider_id(label, cache) else nil
		entry = chip_entry(cache, dock.chip :: string, id)
		local known = false
		for _, provider in (providers or {}) :: { Provider } do
			known = known or provider.id == id
		end
		-- (while a subagent is viewed the chip names its model, and the status is still the main session's)
		if entry and known and entry.provider and entry.provider ~= id and not dock.viewing then
			entry = nil
		end
		if entry then
			local _, entry_windows = parse_line(entry.line)
			if #entry_windows > 0 and freshness(entry, now) == "fallback" then
				-- The status that stands in says the same numbers while omp has no newer ones: then they keep their age.
				local same = false
				for i, window in windows do
					local was = entry_windows[i]
					if was == nil or was.label ~= window.label or not (was.passed or window.passed or was.pct == window.pct) then
						same = false
						break
					end
					same = true
				end
				old = if same then entry else nil
				entry = nil
			end
		end
	end
	local current = if entry and entry.provider then entry.provider elseif label then provider_id(label, cache) else nil
	local listed = false
	-- a remote or WSL pane's omp writes no cache here: this computer's numbers aren't its, in any mode
	if settings.mode ~= "current" and providers and not dock.remote then
		for _, provider in ordered(providers, settings.order) do
			if settings.mode == "all" or table.find(settings.selected, provider.id) then
				local provider_label = parse_line(provider.line)
				-- every window the provider's accounts report, those only some of its models have too (see
				-- `parse_cache`), as copies: `timed` changes them
				local provider_windows: { Window } = {}
				for _, window in provider.windows do
					table.insert(provider_windows, table.clone(window))
				end
				local fate = freshness(provider, now)
				if fate == "fallback" and #provider_windows > 0 then
					continue
				end
				timed(provider_windows, provider.exact, (cache :: Cache).at, now, settings.pace, settings.pace_bars, settings.time_bars)
				saved_now(provider_windows, provider.resets, (cache :: Cache).at, now)
				listed = listed or #provider_windows > 0 or has_facts(provider.details)
				local dim = fate == "dim" and #provider_windows > 0
				-- before hiding: an account whose windows are all hidden still has numbers
				local note = combined_note(settings, provider.id, provider.accounts, provider_windows)
				local provider_details = current_details(provider.details, provider_windows)
				provider_windows = shown_windows(settings, provider.id, provider_windows)
				local rest: { Window }? = nil
				provider_windows, rest = account_view(settings, provider.id, provider.accounts, provider_windows, provider_details)
				local details = visible_details(settings, provider.id, provider.accounts, provider_details)
				if note then
					table.insert(details, 1, note)
				end
				if #provider_windows > 0 or has_facts(details) then
					local group: Group = {
						key = provider.id,
						id = provider.id,
						label = provider_label or provider.label,
						windows = provider_windows,
						resets = provider.resets,
						rest = rest,
						details = details,
						as_of = if dim then as_of(age_ms(provider, now) :: number) else nil,
						age = if dim then age_ms(provider, now) else nil,
					}
					spend(settings, group, provider, now)
					table.insert(groups, group)
				end
			end
		end
		source = settings.mode
	end
	if not listed then
		local dim = false
		if entry then
			label, windows = parse_line(entry.line)
			source = "model:" .. (dock.chip :: string)
			timed(windows, entry.exact, (cache :: Cache).at, now, settings.pace, settings.pace_bars, settings.time_bars)
			saved_now(windows, entry.resets, (cache :: Cache).at, now)
			dim = #windows > 0 and freshness(entry, now) == "dim"
		else
			source = "status"
			timed(windows, nil, now, now, "off", false)
			dim = old ~= nil and #windows > 0
		end
		local id = if entry and entry.provider then entry.provider else if label then provider_id(label, cache) else nil
		if label == nil and id and providers then
			for _, provider in providers do
				if provider.id == id then
					label = provider.label
					break
				end
			end
		end
		-- a remote or WSL pane's accounts are its own computer's: this one's cache can't name them
		local accounts = if dock.remote then {} else accounts_of(cache, id)
		-- before hiding: an account whose windows are all hidden still has numbers
		local note = combined_note(settings, id, accounts, windows)
		local entry_details = current_details(if entry then entry.details else nil, windows)
		windows = shown_windows(settings, id, windows)
		local rest: { Window }? = nil
		windows, rest = account_view(settings, id, accounts, windows, entry_details)
		local details = visible_details(settings, id, accounts, entry_details)
		if has_facts(details) and #windows == 0 and entry then
			local kept: { string } = {}
			for _, other in others do
				if other ~= entry.line then table.insert(kept, other) end
			end
			others = kept
		end
		if note then
			table.insert(details, 1, note)
		end
		if #windows > 0 or has_facts(details) then
			local group: Group = {
				key = id or label or "usage",
				id = id,
				label = label or "",
				windows = windows,
				resets = if entry then entry.resets else nil,
				rest = rest,
				details = details,
				as_of = if dim then as_of(age_ms(entry or old, now) :: number) else nil,
				age = if dim then age_ms(entry or old, now) else nil,
			}
			-- (only with numbers from the cache: the status, or another computer's, isn't about these accounts)
			if entry then
				for _, provider in (providers or {}) :: { Provider } do
					if provider.id == id then
						spend(settings, group, provider, now)
						break
					end
				end
			end
			table.insert(groups, group)
			title = (label or "") .. (if label then " usage" else "Usage")
			if dock.viewing and entry then title = (title :: string) .. " · " .. (dock.chip :: string) end
		end
	end
	if title == nil then
		title = if #groups > 1 then "Usage" elseif #groups == 1 then groups[1].label .. " usage" else "Status"
	end
	local trouble = cache_trouble()
	if trouble then
		table.insert(others, trouble :: string)
	end
	local used = settings.metric == "used"
	return {
		groups = groups,
		others = others,
		source = source,
		title = title :: string,
		signature = signature_of(groups, others, title :: string)
			.. "\npace "
			.. settings.pace
			.. (if used then "\nused" else "")
			.. (if current then "\ncurrent " .. current else ""),
		used = used,
		trouble = trouble,
		current = current,
	}
end

-- A window's share as the model says it (Display's Shares): what's left, or what's gone. Used is 100 less the share
-- left as it reads (`pct_text`: whole percents rounded down, `<1%` below one), so the two always add up: `29%` used
-- for `71%` left, `>99%` where left reads `<1%`, `100%` at `0%`. A window whose reset has passed reads `reset` either
-- way. `share_of` is the number its bar fills to; warning colors go by what's left in both. A window past its limit
-- says how far it's used either way (`107% used`), as omp's /usage does: `0% left` would hide it.
local function share_of(model: Model, pct: number): number
	return if model.used then 100 - pct else pct
end

local function share_label(model: Model, window: Window): string
	if window.past then
		return tostring(window.past) .. "%"
	elseif not model.used or window.passed then
		return pct_text(window)
	end
	return if window.under then ">99%" else tostring(100 - window.pct) .. "%"
end

-- The word after a share: `left`, or `used`.
local function share_word(model: Model, window: Window?): string
	return if model.used or (window and window.past) then "used" else "left"
end

-- A window's share where it stands without its word: only one past its limit keeps it, among shares left.
local function share_said(model: Model, window: Window): string
	return share_label(model, window) .. (if window.past and not model.used then " used" else "")
end

-- Each window's share on the line, by provider and window (a window whose reset has passed has none yet, and one that
-- credits stand in for shows none).
local function shares(model: Model): { [string]: number }
	local values: { [string]: number } = {}
	for _, group in model.groups do
		for _, window in group.line or group.windows do
			if not window.passed and window.credit == nil then
				values[group.key .. "/" .. window.label] = window.pct
			end
		end
	end
	return values
end

-- The model's window running furthest ahead of its pace, for the widget bar's warning: its provider's label as the
-- line says it, the meter it's on when that isn't the plan's own (`Fable`, `Media`), and its pace. Only windows whose
-- pace the settings show count (see `timed`: none with Show pace off), at PACE_AHEAD or more, and not used up (as
-- `pace_text`). The highest ratio as it reads (to a tenth), then the soonest to run out (a projection already gone by
-- counts as now). Nil while none runs ahead.
export type Ahead = { provider_label: string, label: string, meter: string?, pace: Pace }
local function furthest_ahead(model: Model?): Ahead?
	if model == nil then
		return nil
	end
	local best: Ahead? = nil
	local best_tenths, best_empty = 0, 0
	for _, group in (model :: Model).groups do
		for _, window in group.windows do
			local _, ahead = pace_text(window.pace, window.remaining)
			if ahead then
				local found = window.pace :: Pace
				local tenths = math.floor(found.ratio * 10 + 0.5)
				local empty = found.empty_in_ms or 0
				if best == nil or tenths > best_tenths or (tenths == best_tenths and empty < best_empty) then
					local meter = string.match(window.bare or window.label, "^(.+) %S+$")
					best = { provider_label = group.label, label = window.label, meter = meter, pace = found }
					best_tenths, best_empty = tenths, empty
				end
			end
		end
	end
	return best
end

-- What alerts could be raised now, from every provider and account in the cache whose numbers aren't too old
-- (shown or not): each window that hasn't reset yet (`window`: its share left, alerts.luau decides how low is worth
-- a toast) and each saved reset expiring within 3 days. A window's `id` (`<provider>/<label>`, the label without case)
-- is the same in every period: its `resets_at` (`stated` when the cache says it, else a countdown's estimate) tells
-- periods apart, so a reset time stated a second off from one fetch to the next is still the same period. A saved
-- reset's id (`<provider>/<window>@<expiry>`) is its own, and `count` says how many resets it holds: grants of one
-- window that expire at the same time are one candidate (the extension lists each grant, and two can expire
-- together), so they are said, and claimed, together. Either way the caller can claim each once.
local SAVED_RESET_ALERT_MS = 3 * 24 * 3600 * 1000 -- alerts.luau's first saved-reset toast
export type AlertCandidate = {
	id: string,
	provider_label: string,
	label: string,
	remaining: number,
	resets_at: number?,
	stated: boolean?,
	ends: boolean?, -- see Window
	kind: string,
	expires_at: number?,
	count: number?,
}
local function alert_candidates(now: number): { AlertCandidate }
	local list: { AlertCandidate } = {}
	local cache = read_cache(now)
	if cache == nil or cache.providers == nil then
		return list
	end
	for _, provider in cache.providers :: { Provider } do
		if freshness(provider, now) == "fallback" then
			continue
		end
		-- every window, those only some models have too (Codex Spark's), as the panel and All providers list them
		local windows: { Window } = {}
		for _, window in provider.windows do
			table.insert(windows, table.clone(window))
		end
		timed(windows, provider.exact, cache.at, now, "off", false)
		local find = stated_by(provider.exact)
		for _, window in windows do
			if not window.passed then
				local stated = find(window.label)
				table.insert(list, {
					id = provider.id .. "/" .. string.lower(window.label),
					provider_label = provider.label,
					label = window.label,
					remaining = left_of(window),
					resets_at = window.resets_at,
					stated = if stated and stated.resets_at and window.resets_at then true else nil,
					ends = window.ends,
					kind = "window",
				})
			end
		end
		-- the window a saved reset counts on, as `resets_for` matches them (without case; the 7d one for a writer that
		-- named none): looked up, not searched for, with a reset on each of a pool's accounts
		local by_label: { [string]: Window } = {}
		for _, window in windows do
			by_label[string.lower(window.label)] = window
		end
		local grants: { [string]: AlertCandidate } = {}
		for _, reset in provider.resets do
			if reset.at > now and reset.at - now <= SAVED_RESET_ALERT_MS then
				local key = reset.window or "7d"
				local window = by_label[key]
				local id = provider.id .. "/" .. key .. "@" .. tostring(reset.at)
				local same = grants[id]
				if same then
					same.count = (same.count or 1) + reset.count
					continue
				end
				local remaining, resets_at = 1, nil
				if window then
					remaining, resets_at = left_of(window), window.resets_at
				end
				local candidate: AlertCandidate = {
					id = id,
					provider_label = provider.label,
					label = if window then window.label else key,
					remaining = remaining,
					resets_at = resets_at,
					kind = "saved_reset_expiring",
					expires_at = reset.at,
					count = reset.count,
				}
				grants[id] = candidate
				table.insert(list, candidate)
			end
		end
	end
	return list
end

-- The windows whose share moved, and which way (`down`, `up`); nil when none did. Windows on only one side (a
-- provider switched, appeared or went) don't count.
local function changes(before: { [string]: number }?, after: { [string]: number }): { [string]: string }?
	if before == nil then
		return nil
	end
	local moved: { [string]: string } = {}
	local any = false
	for key, share in after do
		local old = before[key]
		if old ~= nil and old ~= share then
			moved[key] = if share < old then "down" else "up"
			any = true
		end
	end
	return if any then moved else nil
end

-- The color choices as one string, in a fixed order.
local function colors_key(settings: Settings): string
	local ids: { string } = {}
	for id in settings.colors do
		table.insert(ids, id)
	end
	table.sort(ids)
	local parts: { string } = {}
	for _, id in ids do
		table.insert(parts, id .. "=" .. settings.colors[id])
	end
	return table.concat(parts, ";")
end

-- The hidden windows as one string, in a fixed order.
local function hidden_key(settings: Settings): string
	local parts: { string } = {}
	for id, labels in settings.hidden do
		table.insert(parts, id .. "=" .. table.concat(labels, ","))
	end
	table.sort(parts)
	return table.concat(parts, ";")
end

-- Display's settings and the card's fill as one string (the metric is in the model's signature).
local function display_key(settings: Settings): string
	local parts: { string } = {
		settings.credits,
		settings.style,
		settings.blocks,
		settings.place,
		settings.align,
		settings.motion,
		settings.card_fill,
		settings.card_color or "",
		tostring(settings.card_opacity),
	}
	for _, part in PARTS do
		table.insert(parts, part.id .. "=" .. tostring(settings.parts[part.id]))
	end
	return table.concat(parts, ";")
end

-- A dock with nothing read from it (no pane has shown the line since a reload).
local NO_DOCK: Dock = { status = nil, chip = nil, viewing = false, hide = {}, texts = {}, remote = false, seen = false }

-- Whether a status fact's text is this extension's usage line and nothing else (each ` · ` part one of its
-- windows, or `<Label> quota details`), so hiding it hides no other extension's status.
local function own_fact(text: string): boolean
	local pieces = string.split(text, SEPARATOR)
	for p, piece in pieces do
		if parse_window(piece, p == 1) == nil and not string.match(piece, "^%S+ quota details$") then
			return false
		end
	end
	return #pieces > 0
end

-- The status facts to hide in the focused pane's bar: those the line redraws. With Other statuses off (Display's On
-- the line) it redraws only this extension's own, so the others stay where omp draws them. omp's own usage segment
-- goes too while the line shows numbers (`model`'s groups): else it stays, the pane's only usage.
local function redrawn_facts(dock: Dock, settings: Settings, model: Model): { string }
	local ids: { string } = {}
	for _, id in dock.hide do
		if settings.parts.others or own_fact(dock.texts[id] or "") then
			table.insert(ids, id)
		end
	end
	if dock.omp_usage and #model.groups > 0 then
		table.insert(ids, dock.omp_usage :: string)
	end
	return ids
end

-- The status facts to hide in every agent pane's bar, not only the focused one's (whose facts the line redraws):
-- this extension's usage status, where each pane that has it draws its line from the cache. omp shows it in every
-- pane by default, and unfocused panes would show the raw text the line already shows better. Fact ids
-- (`…/hook-1`) depend on the order a session set its statuses in, and a pane can't be told apart in CSS, so an
-- id is hidden only when every agent pane that has it holds this extension's status there and reads its numbers
-- from the cache: where the status is the line's fallback (a remote or WSL pane, no usable cache entry), it stays.
-- omp's own usage segment likewise, where every pane that has it shows numbers on the line.
-- Reading a pane's dock takes up to about 10 ms, so with dozens of agent panes one pass takes longer than a timer's
-- 50 ms budget: a pass is read a few panes at a time
-- (`facts_step`), each call stopping once its time is up.
export type FactsPass = { panes: { number }, at: number, verdict: { [string]: boolean } }

-- A pass over the agent panes there are now; nil when they can't be listed.
local function facts_pass(cx: WindowCx): FactsPass?
	local ok, panes = pcall(function(): any
		return cx.session:panes()
	end)
	if not ok or type(panes) ~= "table" then
		return nil
	end
	local agents: { number } = {}
	for _, info in panes do
		if info.kind == "agent" then
			table.insert(agents, info.pane)
		end
	end
	return { panes = agents, at = 1, verdict = {} }
end

-- Reads `pass`'s next panes until `deadline` (`tern.now()`), at least one. Returns the ids to hide once every pane is
-- read, false when a pane's surface can't be read (then nothing is hidden beyond the focused pane), nil while panes
-- are left.
local function facts_step(cx: WindowCx, pass: FactsPass, settings: Settings, cache: Cache?, deadline: number): ({ string } | false)?
	local verdict = pass.verdict
	while pass.at <= #pass.panes do
		local dock = read_dock(cx, pass.panes[pass.at])
		if not dock.seen then
			return false
		end
		local model = build_model(settings, dock, cache)
		local cached = not dock.remote and model.source ~= "status"
		for id, text in dock.texts do
			verdict[id] = verdict[id] ~= false and cached and own_fact(text)
		end
		if dock.omp_usage then
			local id = dock.omp_usage :: string
			verdict[id] = verdict[id] ~= false and #model.groups > 0
		end
		pass.at += 1
		if pass.at <= #pass.panes and tern.now() >= deadline then
			return nil
		end
	end
	local ids: { string } = {}
	for id, hide in verdict do
		if hide then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return ids
end

-- The cache text last decoded: window.luau's `refresh` compares it around a read, to tell a read that decoded a
-- rewritten cache.
local function cache_seen(): string?
	return cache_raw
end

return {
	credits = credits,
	NAMED = NAMED,
	KV_MODE = KV_MODE,
	KV_SELECTED = KV_SELECTED,
	KV_COLORS = KV_COLORS,
	KV_ORDER = KV_ORDER,
	KV_HIDDEN = KV_HIDDEN,
	KV_ACCOUNT = KV_ACCOUNT,
	KV_ACCOUNT_ORDER = KV_ACCOUNT_ORDER,
	KV_ACCOUNT_HIDDEN = KV_ACCOUNT_HIDDEN,
	KV_PLAN_HIDDEN = KV_PLAN_HIDDEN,
	KV_CARD_ROWS = KV_CARD_ROWS,
	CARD_ROWS = CARD_ROWS,
	KV_BACKDROP = KV_BACKDROP,
	BACKDROPS = BACKDROPS,
	CARD_FILL = CARD_FILL,
	KV_USAGE_OPENS = KV_USAGE_OPENS,
	USAGE_OPENS = USAGE_OPENS,
	WIDGET = WIDGET,
	KV_PARTS = KV_PARTS,
	PARTS = PARTS,
	KV_METRIC = KV_METRIC,
	METRICS = METRICS,
	KV_STYLE = KV_STYLE,
	STYLES = STYLES,
	BLOCKS = BLOCKS,
	KV_PLACE = KV_PLACE,
	PLACES = PLACES,
	KV_ALIGN = KV_ALIGN,
	ALIGNS = ALIGNS,
	KV_MOTION = KV_MOTION,
	MOTIONS = MOTIONS,
	line_parts = line_parts,
	share_of = share_of,
	share_label = share_label,
	share_word = share_word,
	share_said = share_said,
	-- What Pace on bars draws with these settings, for the panel's note and the palette: with When ahead only the
	-- windows running ahead are marked, and with shares used what goes comes after the fill. (A bar is amber at 25%
	-- left or less too, whatever its pace.)
	pace_bars_says = function(settings: Settings): (string, string)
		if settings.pace == "ahead" then
			return "a window you're using up too fast gets an amber bar, even with plenty left",
				"With Show pace on Always, every bar also shows what you'll use up before its reset."
		elseif settings.metric == "used" then
			return "the paler part of a bar is what you'll still use before the window resets if you go on like this",
				"If that part is amber, the window runs out first."
		end
		return "the paler part of a bar is what you'll use up before the window resets if you go on like this",
			"An amber bar runs out first, or has 25% or less left."
	end,
	-- And what Time on bars does. (Its line is a mark here: next to it, the line is the one in the composer.)
	time_bars_says = function(settings: Settings): (string, string)
		local said = " The card says how far along it is too, like day 4 of 7."
		if settings.metric == "used" then
			return "a thin mark on every bar shows how much of the window's time is gone", "If what's used stops short of the mark, the window lasts until its reset." .. said
		end
		return "a thin mark on every bar shows how much of the window's time is left", "If what's left reaches past the mark, the window lasts until its reset." .. said
	end,
	-- Whether the cache last read, however old, is from an omp session started before 1.0.2 (see `Cache`).
	old_writer = function(): boolean
		return cache_parsed ~= nil and (cache_parsed :: Cache).writer == nil
	end,
	redrawn_facts = redrawn_facts,
	usage_opens = usage_opens,
	COMBINED = COMBINED,
	COMBINED_PLANS = COMBINED_PLANS,
	KV_PACE = KV_PACE,
	KV_PACE_BARS = KV_PACE_BARS,
	KV_TIME_BARS = KV_TIME_BARS,
	PACES = PACES,
	KV_ALERTS = KV_ALERTS,
	FRESH_MS = FRESH_MS,
	FALLBACK_MS = FALLBACK_MS,
	now_ms = now_ms,
	read_dock = read_dock,
	countdown_minutes = countdown_minutes,
	span_to = span_to,
	clock_of = clock_of,
	FAR_MS = FAR_MS,
	span = span,
	as_of = as_of,
	reset_text = reset_text,
	tone_of = tone_of,
	is_fable = is_fable,
	resets_for = resets_for,
	pct_text = pct_text,
	left_of = left_of,
	share_text = share_text,
	pace = pace,
	pace_text = pace_text,
	age_ms = age_ms,
	freshness = freshness,
	furthest_ahead = furthest_ahead,
	alert_candidates = alert_candidates,
	set_watching = set_watching,
	facts_pass = facts_pass,
	facts_step = facts_step,
	read_cache = read_cache,
	offered_providers = offered_providers,
	store = store,
	load_settings = load_settings,
	shown_windows = shown_windows,
	accounts_in_order = accounts_in_order,
	account_of = account_of,
	account_off = account_off,
	plan_off = plan_off,
	plan_in = plan_in,
	chosen_account = chosen_account,
	window_name = window_name,
	window_said = window_said,
	window_short = window_short,
	account_view = account_view,
	shown_accounts = shown_accounts,
	ordered = ordered,
	moved = moved,
	parse_colors = parse_colors,
	named_palette = named_palette,
	palette_of_spec = palette_of_spec,
	color_key = color_key,
	preset_for = preset_for,
	palette_for = palette_for,
	build_model = build_model,
	shares = shares,
	changes = changes,
	colors_key = colors_key,
	hidden_key = hidden_key,
	display_key = display_key,
	NO_DOCK = NO_DOCK,
	cache_seen = cache_seen,
}
