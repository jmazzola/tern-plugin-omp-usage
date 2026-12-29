--!strict
-- omp Usage's settings panel (`omp Usage: Settings panel`, Ctrl+Alt+O, or Settings in the quota details), in tabs:
-- Line, Providers, Widget, and Alerts & updates.
local data = require("./data")
local render = require("./render")
local pickers = require("./pickers")
local update = require("./update")
local detail_view = require("./details")
local alerts = require("./alerts")
local widget = require("./widget")

type Cache = data.Cache
type Dock = data.Dock
type Model = data.Model
type Palette = data.Palette
type Provider = data.Provider
type Settings = data.Settings
type Window = data.Window

local NAMED = data.NAMED
local KV_MODE = data.KV_MODE
local KV_SELECTED = data.KV_SELECTED
local KV_CARD_ROWS = data.KV_CARD_ROWS
local CARD_ROWS = data.CARD_ROWS
local KV_BACKDROP = data.KV_BACKDROP
local BACKDROPS = data.BACKDROPS
local CARD_FILL = data.CARD_FILL
local KV_PACE = data.KV_PACE
local PACES = data.PACES
local KV_USAGE_OPENS = data.KV_USAGE_OPENS
local USAGE_OPENS = data.USAGE_OPENS
local SETUP = data.WIDGET
local PARTS = data.PARTS
local KV_METRIC = data.KV_METRIC
local METRICS = data.METRICS
local KV_STYLE = data.KV_STYLE
local STYLES = data.STYLES
local KV_PLACE = data.KV_PLACE
local PLACES = data.PLACES
local KV_ALIGN = data.KV_ALIGN
local ALIGNS = data.ALIGNS
local line_parts = data.line_parts
local display_key = data.display_key
local COMBINED = data.COMBINED
local COMBINED_PLANS = data.COMBINED_PLANS
local now_ms = data.now_ms
local span = data.span
local tone_of = data.tone_of
local read_cache = data.read_cache
local offered_providers = data.offered_providers
local store = data.store
local load_settings = data.load_settings
local shown_windows = data.shown_windows
local accounts_in_order = data.accounts_in_order
local account_of = data.account_of
local account_off = data.account_off
local chosen_account = data.chosen_account
local plan_off = data.plan_off
local plan_in = data.plan_in
local account_view = data.account_view
local shown_accounts = data.shown_accounts
local ordered = data.ordered
local named_palette = data.named_palette
local palette_of_spec = data.palette_of_spec
local color_key = data.color_key
local preset_for = data.preset_for
local palette_for = data.palette_for
local build_model = data.build_model
local colors_key = data.colors_key
local hidden_key = data.hidden_key
local NO_DOCK = data.NO_DOCK
local CARD_ROW = render.CARD_ROW
local card_memo = render.card_memo
local set_card_memo = render.set_card_memo
local last_card_runs = render.last_card_runs
local fill = render.fill
local line_of = render.line_of
local line_paint = render.line_paint
local line_height = render.line_height
local tips = render.tips
local palette_css = render.palette_css
local card = render.card
local card_css = render.card_css
local shortcut = render.shortcut
local settings_hint = render.settings_hint
local details_shortcut = render.details_shortcut
local label_of = pickers.label_of
local MODES = pickers.MODES
local mode_details = pickers.mode_details
local toggled = pickers.toggled
local color_name = pickers.color_name
local save_color = pickers.save_color
local toggle_window = pickers.toggle_window
local move_provider = pickers.move_provider
local choose_account = pickers.choose_account
local toggle_account = pickers.toggle_account
local toggle_plan = pickers.toggle_plan
local move_account = pickers.move_account
local after_change = pickers.after_change
local prompt_color = pickers.prompt_color
local prompt_card_color = pickers.prompt_card_color
local card_fill_summary = pickers.card_fill_summary
local ALERTS_DETAIL = pickers.ALERTS_DETAIL

-- The dock window.luau last read, which the preview of the line is drawn from, and how the quota details open.
-- window.luau requires this module, so it hands both over with `init`.
local last_dock: () -> Dock? = function(): Dock?
	return nil
end
local open_details: (cx: WindowCx) -> () = function(_cx: WindowCx) end

local function init(dock: () -> Dock?, details: (cx: WindowCx) -> ())
	last_dock, open_details = dock, details
end

-- The panel's pane while it is open, and what redraws it (below).
local panel_pane: number? = nil
local sync_panel: (cx: WindowCx, force: boolean, settings: Settings?, cache: Cache?) -> ()
local flush_panel: (cx: WindowCx) -> ()
-- The settings panel: a canvas of buttons beside the pane it was opened from, one per window (opening it again
-- shows the one there is). It redraws when a setting changes, from it or from the pickers, and as the line it
-- previews changes. Its clicks arrive as `canvas_action` events. Tern keeps canvases across reloads, so a
-- reload takes over the one it finds.
local PANEL_TITLE = "omp Usage settings"
local PANEL_ABOUT = "Settings for the omp Usage line by omp's composer, in four tabs: Line (how it looks and where it sits, "
	.. "and what it shows), Providers (their order, their windows and their colors), Widget (the omp Usage widget and "
	.. "the gauge in Tern's widget bar), and Alerts & updates. Each button changes one setting at once and runs nothing else."
local PANEL_SHEET = "panel"
local PANEL_ROLE = "omp-usage.panel"
local DOCK_ROLE = "omp-usage.panel-dock"
local PANEL = "[data-role='" .. PANEL_ROLE .. "']"
local PANEL_DOCK = "[data-role='" .. DOCK_ROLE .. "']"
local ui = tern.ui
-- The panel's tabs, each a few of its sections (see `panel_parts`), and the one it shows: the last one picked, kept
-- in `tern.kv` so a reload opens it again; Line until then.
local KV_TAB = "omp-usage.panel-tab"
local TABS: { { id: string, label: string } } = {
	{ id = "line", label = "Line" },
	{ id = "providers", label = "Providers" },
	{ id = "widget", label = "Widget" },
	{ id = "alerts", label = "Alerts & updates" },
}
-- `id` if it is a tab's.
local function tab_of(id: any): string?
	if type(id) == "string" then
		for _, tab in TABS do
			if tab.id == id then
				return id
			end
		end
	end
	return nil
end
local panel_tab: string = tab_of(store.get(KV_TAB)) or "line"

local PANEL_CSS = fill(
	[==[
/* the settings panel, in the line's voice: mono micro-labels over hairlines, each provider in its own colors */
$P {
	display: flex;
	flex-direction: column;
	gap: 26px;
	padding: 20px 22px 30px;
	font: 400 12.5px/18px var(--sans);
	color: var(--t2);
}
/* Tern 0.9 draws every view button (`button:where(.sf-el)`) as a 28px chip: centered on a filled, ringed
   background, one nowrap line. The panel's buttons draw themselves, so they start from nothing; each class below
   sets what it needs */
$P button {
	align-items: stretch;
	justify-content: flex-start;
	gap: 0;
	height: auto;
	padding: 0;
	border-radius: 0;
	font: inherit;
	letter-spacing: normal;
	white-space: normal;
	color: inherit;
	background: none;
	box-shadow: none;
	transform: none;
}
/* the tabs over the sections, as Tern draws a segmented control (the one shown on a raised plate), on a bar that
   stays at the top of the pane as the panel scrolls; a tab with something waiting (an update) has a dot */
$P .oup-tabbar {
	position: sticky;
	top: 0;
	z-index: 3;
	display: flex;
	/* up into the panel's padding and Tern's 6px over it, so it sits where it sticks and doesn't move as the panel
	   starts to scroll */
	margin: -26px -22px 0;
	padding: 20px 22px 12px;
	background-color: var(--bg-3);
	box-shadow: 0 1px 0 var(--l1);
}
/* what scrolls under it fades out under its hairline */
$P .oup-tabbar::after {
	content: "";
	position: absolute;
	left: 0;
	right: 0;
	top: calc(100% + 1px);
	height: 14px;
	background: linear-gradient(var(--bg-3), transparent);
	pointer-events: none;
}
$P .oup-tabs {
	display: flex;
	flex-wrap: wrap;
	gap: 2px;
	padding: 2px;
	border-radius: 9px;
	background-color: var(--l1);
	box-shadow: 0 0 0 1px var(--l1);
}
$P .oup-tab {
	height: 24px;
	padding: 0 12px;
	border-radius: 7px;
	font: 500 12.5px/24px var(--sans);
	white-space: nowrap;
	color: var(--t3);
	cursor: pointer;
	transition:
		color 0.14s var(--ease),
		background-color 0.14s var(--ease),
		box-shadow 0.14s var(--ease);
}
$P .oup-tab:hover {
	color: var(--t1);
}
$P .oup-tab[data-on] {
	color: var(--t1);
	background-color: var(--sel-bg, var(--bg-5));
	box-shadow: var(--sel-shadow, 0 0 0 1px var(--l1));
}
$P .oup-tab[data-dot]::after {
	content: "";
	flex: none;
	align-self: center;
	width: 6px;
	height: 6px;
	margin-left: 6px;
	border-radius: 3px;
	background-color: var(--accent);
}
$P .oup-sec {
	display: flex;
	flex-direction: column;
	gap: 10px;
	max-width: 760px;
}
$P .oup-eyebrow {
	display: flex;
	flex-wrap: wrap;
	align-items: baseline;
	gap: 4px 12px;
	padding-bottom: 8px;
	border-bottom: 1px solid var(--l2);
}
$P .oup-title {
	font: 600 10px/14px var(--mono);
	letter-spacing: 0.16em;
	text-transform: uppercase;
	color: var(--t2);
}
$P .oup-note {
	font: 400 11.5px/14px var(--sans);
	color: var(--t3);
}
/* what the composer shows, drawn as the composer draws it: the card (open, as a hover opens it) over the line,
   8px apart as there, on a stage lit from its corner in the card's glow; a card wider than the panel is cut */
$P .oup-stage {
	display: flex;
	flex-direction: column;
	align-items: flex-start;
	gap: 8px;
	overflow: hidden;
	/* its height held (see `build.preview`) counts the padding; spare room goes over the card, which rises from
	   the line as on the composer. The scroll never anchors in here: a card that changes height would move the
	   panel with it */
	box-sizing: border-box;
	justify-content: flex-end;
	overflow-anchor: none;
	position: relative;
	padding: 14px 16px;
	border-radius: 12px;
	background-color: var(--bg-1, var(--code-bg));
	background-image: radial-gradient(120% 160% at 0% 0%, rgb(from var(--ou-glow) r g b / 16%), transparent 62%);
	box-shadow: 0 0 0 1px var(--l2), inset 0 1px 0 var(--glass-hi);
	--ou-glow: var(--accent);
}
$P .oup-card {
	display: flex;
	max-width: 100%;
}
/* the composer's line box, font and colors at rest (see LINE_CSS), its bars' lit tips over it as there (see
   TIPS_CSS; `build.preview` sets them) */
$P .oup-line {
	position: relative;
	align-self: stretch;
	height: 15px;
	overflow: hidden;
	white-space: pre-wrap;
	text-overflow: ellipsis;
	font: 500 10px/15px var(--mono);
	font-variant-numeric: tabular-nums;
	color: transparent;
	background-repeat: no-repeat;
	background-clip: text;
	--ou-lbl: var(--t3);
	--ou-sep: var(--t4);
	--ou-num-ok: var(--t2);
	--ou-num-warn: var(--warn);
	--ou-num-bad: var(--bad);
	--ou-dim: var(--t4);
	--ou-soft: var(--t3);
	--ou-track: color-mix(in srgb, var(--t1) 13%, transparent);
	--ou-mark: var(--t1);
}
/* what sits behind the line at rest (Line background): the composer's hover target, here a box of its own under
   the line, 6px wider at each end as there, from the stage's padding box (`build.preview` sizes it and fills it
   with render.luau's rules for the choice); never hovered, so it never turns into the capsule */
$P .oup-host {
	position: absolute;
	left: 10px;
	bottom: 14px;
	height: 15px;
	border-radius: 8px;
	pointer-events: none;
	background-color: transparent;
	box-shadow: 0 0 0 1px transparent, 0 8px 20px -12px transparent, inset 0 1px 0 transparent;
	transition:
		background-color 0.2s var(--ease),
		box-shadow 0.2s var(--ease);
}
$P .oup-empty {
	font: 400 12px/18px var(--sans);
	color: var(--t3);
}
/* the modes, side by side; the one in use is ringed in the accent and checked */
$P .oup-modes {
	display: flex;
	flex-wrap: wrap;
	gap: 8px;
}
$P .oup-opt {
	display: flex;
	flex: 1 1 130px;
	flex-direction: column;
	gap: 4px;
	min-width: 0;
	padding: 10px 12px 11px;
	border-radius: 10px;
	text-align: left;
	background-color: var(--bg-4, var(--well));
	box-shadow: 0 0 0 1px var(--l2);
	cursor: pointer;
	transition:
		background-color 0.16s var(--ease),
		box-shadow 0.16s var(--ease);
}
/* the five styles: in one row while they fit it (124px each), else three and two (four at 26% never fit one), and in
   a pane too narrow for three, two a row with the last one no wider than they are */
$P .oup-five .oup-opt {
	flex-basis: clamp(100px, (652px - 100%) * 999, 26%);
	max-width: calc(50% - 4px);
}
$P .oup-opt:hover {
	background-color: var(--l1);
	box-shadow: 0 0 0 1px var(--l3);
}
$P .oup-opt[data-on] {
	background-color: rgb(from var(--accent) r g b / 9%);
	box-shadow:
		0 0 0 1px rgb(from var(--accent) r g b / 60%),
		0 10px 24px -16px rgb(from var(--accent) r g b / 90%);
}
$P .oup-opt-head {
	display: flex;
	align-items: center;
	gap: 6px;
}
$P .oup-opt-t {
	flex: 1;
	font: 600 12.5px/16px var(--sans);
	color: var(--t1);
}
$P .oup-opt .sf-icon {
	color: var(--accent);
}
$P .oup-opt-d {
	font: 400 11.5px/15px var(--sans);
	color: var(--t3);
}
/* a style's sample, in the line's font and its 13px box (see `build.samples_css`) */
$P .oup-opt-s {
	--ou-track: color-mix(in srgb, var(--t1) 13%, transparent);
	margin: 1px 0;
	font: 500 10px/13px var(--mono);
	font-variant-numeric: tabular-nums;
	white-space: pre;
	color: var(--t2);
}
/* Display's sub-headings over its option rows */
$P .oup-sub {
	margin-top: 4px;
}
/* the providers, a row each in the line's order: grip, index, swatch and label, what is left, then the Selected
   switch, which drops under the rest when the pane is narrow */
$P .oup-rows {
	display: flex;
	flex-direction: column;
}
$P .oup-prow {
	display: flex;
	flex-wrap: wrap;
	align-items: center;
	gap: 4px 12px;
	min-height: 40px;
	padding: 4px 2px 4px 4px;
}
$P .oup-prow + .oup-prow {
	border-top: 1px solid var(--l1);
}
$P .oup-who {
	display: flex;
	align-items: center;
	gap: 9px;
	min-width: 0;
}
$P .oup-ctl {
	display: flex;
	flex: none;
	align-items: center;
	gap: 2px;
	margin-left: auto;
}
$P .oup-idx {
	flex: none;
	width: 16px;
	font: 500 10px/14px var(--mono);
	font-variant-numeric: tabular-nums;
	color: var(--t4);
}
$P .oup-swatch {
	flex: none;
	width: 20px;
	height: 6px;
	border-radius: 3px;
	background-image: linear-gradient(90deg, rgb(from var(--pa) r g b), rgb(from var(--pb) r g b));
	box-shadow: 0 0 10px -1px rgb(from var(--pb) r g b / 55%);
}
$P .oup-name {
	overflow: hidden;
	white-space: nowrap;
	text-overflow: ellipsis;
	font: 600 12.5px/16px var(--mono);
	color: rgb(from var(--pa) r g b);
}
/* takes the room the row has, but never less than its widest window: past that the controls drop to their own
   line instead of the shares running under the switch */
$P .oup-sum {
	display: flex;
	flex: 1 0 auto;
	flex-wrap: wrap;
	gap: 2px;
	white-space: nowrap;
	font: 500 10.5px/14px var(--mono);
	font-variant-numeric: tabular-nums;
}
/* each window a toggle: a click hides it from the line (faded, its share struck through) or shows it again */
$P .oup-wt {
	display: flex;
	flex: none;
	align-items: center;
	padding: 2px 6px;
	border-radius: 5px;
	white-space: nowrap;
	cursor: pointer;
	transition:
		opacity 0.18s var(--ease),
		background-color 0.18s var(--ease);
}
$P .oup-wt:hover {
	background-color: var(--l1);
}
$P .oup-wt[data-off] {
	opacity: 0.4;
}
$P .oup-wt[data-off] .oup-v {
	text-decoration-line: line-through;
}
$P .oup-w {
	margin-right: 5px;
	color: var(--t3);
}
$P .oup-v {
	color: var(--t1);
}
$P .oup-v[data-low='warn'] {
	color: var(--warn);
}
$P .oup-v[data-low='bad'] {
	color: var(--bad);
}
/* under Selected providers, the ones switched off fade: the line leaves them out */
$P .oup-prow[data-off] .oup-swatch,
$P .oup-prow[data-off] .oup-name,
$P .oup-prow[data-off] .oup-sum,
$P .oup-prow[data-off] .oup-aname {
	opacity: 0.4;
}
$P .oup-switch {
	position: relative;
	flex: none;
	margin-right: 4px;
	width: 30px;
	height: 18px;
	border-radius: 9px;
	background-color: var(--l3);
	cursor: pointer;
	transition: opacity 0.18s var(--ease);
}
/* the switch carries `aria-checked`, which Tern 0.9 draws as a ringed checkbox (`.sf-el[aria-checked]`, its
   `:checked` fill and its tick `::after`): as specific as those, and later, so the plain track stays */
$P .oup-switch[aria-checked] {
	background-color: var(--l3);
	box-shadow: none;
}
$P .oup-switch[aria-checked]::after {
	content: none;
}
$P .oup-knob {
	position: absolute;
	top: 3px;
	left: 3px;
	width: 12px;
	height: 12px;
	border-radius: 6px;
	background-color: var(--t2);
	box-shadow: 0 1px 2px rgba(0, 0, 0, 0.35);
	transition:
		transform 0.22s var(--out),
		background-color 0.18s var(--ease);
}
$P .oup-switch[data-on] {
	background-image: linear-gradient(90deg, rgb(from var(--pa) r g b), rgb(from var(--pb) r g b));
}
$P .oup-switch[data-on] .oup-knob {
	transform: translateX(12px);
	background-color: #fff;
}
/* the switches pick what Selected providers shows; under the other modes they wait, dimmed */
$P .oup-rows[data-idle] .oup-switch {
	opacity: 0.45;
}
$P .oup-rows[data-idle] .oup-switch:hover {
	opacity: 1;
}
/* reordering, by pick and place: a grip picks a row up; the row lifts, ringed (in the accent, an account in its
   provider's color) and its grip turns into a cross that puts it back; every gap it can go to opens as a slot, a
   line with its name, and a click on one puts it there */
$P .oup-grip {
	display: flex;
	flex: none;
	align-items: center;
	justify-content: center;
	width: 20px;
	height: 26px;
	border-radius: 6px;
	color: var(--t4);
	cursor: pointer;
	transition:
		color 0.14s var(--ease),
		background-color 0.14s var(--ease);
}
$P .oup-grip:hover {
	color: var(--t1);
	background-color: var(--l2);
}
$P .oup-prow[data-moving] {
	border-radius: 10px;
	background-color: rgb(from var(--accent) r g b / 7%);
	box-shadow:
		0 0 0 1px rgb(from var(--accent) r g b / 55%),
		0 14px 28px -18px rgb(from var(--accent) r g b / 90%);
}
$P .oup-arow[data-moving] {
	border-radius: 8px;
	background-color: rgb(from var(--pa) r g b / 9%);
	box-shadow:
		0 0 0 1px rgb(from var(--pa) r g b / 55%),
		0 12px 24px -16px rgb(from var(--pa) r g b / 90%);
}
$P .oup-prow[data-moving] > .oup-who > .oup-grip {
	color: var(--accent);
}
$P .oup-arow[data-moving] > .oup-grip {
	color: rgb(from var(--pa) r g b);
}
$P .oup-slot {
	display: flex;
	align-items: center;
	gap: 10px;
	height: 24px;
	padding: 0 8px;
	border-radius: 7px;
	font: 500 10px/14px var(--mono);
	color: rgb(from var(--slot) r g b);
	opacity: 0.7;
	cursor: pointer;
	transition:
		opacity 0.14s var(--ease),
		background-color 0.14s var(--ease);
	--slot: var(--accent);
}
$P .oup-accts .oup-slot {
	--slot: var(--pa);
}
$P .oup-slot:hover {
	opacity: 1;
	background-color: rgb(from var(--slot) r g b / 12%);
}
$P .oup-slot-line {
	flex: 1;
	height: 1px;
	background-color: rgb(from var(--slot) r g b / 60%);
}
/* a provider with several accounts: where its windows would be, one quiet chip saying what the line and card show
   (`all 8 accounts`), or, with one account picked, a button in the provider's color (`only dev.ops ✕`) that shows
   them all again; under it, on a guide from its swatch, a row per account in the line's order: grip, name (one
   column, so the windows line up; a click picks it), windows and its switch */
$P .oup-sum-pick {
	flex: 1 1 0;
	min-width: 0;
}
$P .oup-pick {
	display: flex;
	flex: 0 1 auto;
	align-items: center;
	gap: 5px;
	min-width: 0;
	max-width: 100%;
	height: 22px;
	padding: 0 9px;
	border-radius: 11px;
	white-space: nowrap;
	font: 500 10.5px/22px var(--mono);
	color: var(--t3);
	box-shadow: 0 0 0 1px var(--l2);
}
$P .oup-pick-t {
	min-width: 0;
	overflow: hidden;
	text-overflow: ellipsis;
}
$P button.oup-pick {
	color: rgb(from var(--pa) r g b);
	background-color: rgb(from var(--pa) r g b / 12%);
	box-shadow: 0 0 0 1px rgb(from var(--pa) r g b / 50%);
	cursor: pointer;
	transition: background-color 0.14s var(--ease);
}
$P button.oup-pick:hover {
	background-color: rgb(from var(--pa) r g b / 22%);
}
/* beside `all 8 accounts`, the button that combines them: quiet until pointed at */
$P .oup-picks {
	display: flex;
	align-items: center;
	gap: 6px;
	min-width: 0;
}
$P button.oup-combine {
	color: var(--t3);
	background-color: transparent;
	box-shadow: 0 0 0 1px var(--l2);
}
$P button.oup-combine:hover {
	color: rgb(from var(--pa) r g b);
	background-color: rgb(from var(--pa) r g b / 12%);
	box-shadow: 0 0 0 1px rgb(from var(--pa) r g b / 50%);
}
$P .oup-accts {
	display: flex;
	flex: 0 0 calc(100% - 64px);
	flex-direction: column;
	margin: 0 0 6px 64px;
	padding-left: 8px;
	border-left: 1px solid var(--l2);
}
$P .oup-arow {
	display: flex;
	align-items: center;
	gap: 2px 10px;
	min-height: 30px;
	padding: 0 2px 0 2px;
}
/* an account's name, plan and switch stay on one line, its name column lined up with the others': on a narrow
   panel its windows wrap instead */
$P .oup-arow > .oup-sum {
	flex: 1 1 0;
	min-width: 0;
}
$P .oup-arow .oup-wt {
	padding: 2px 4px;
}
$P .oup-aname {
	display: flex;
	flex: 0 1 172px;
	align-items: center;
	gap: 6px;
	min-width: 64px;
	margin-left: -6px;
	padding: 2px 6px;
	border-radius: 6px;
	font: 500 11.5px/16px var(--mono);
	color: rgb(from var(--pa) r g b);
	transition:
		opacity 0.18s var(--ease),
		background-color 0.14s var(--ease);
}
$P .oup-aname-t {
	min-width: 0;
	overflow: hidden;
	white-space: nowrap;
	text-overflow: ellipsis;
}
$P button.oup-aname {
	cursor: pointer;
}
$P button.oup-aname:hover {
	background-color: var(--l2);
}
/* the account picked to show alone: its row tinted, its name bold and tagged */
$P .oup-arow[data-picked] {
	border-radius: 8px;
	background-color: rgb(from var(--pa) r g b / 7%);
}
$P .oup-arow[data-picked] .oup-aname {
	font-weight: 600;
}
$P .oup-only {
	flex: none;
	padding: 0 5px;
	border-radius: 4px;
	font: 600 9px/14px var(--mono);
	letter-spacing: 0.08em;
	text-transform: uppercase;
	color: rgb(from var(--pa) r g b);
	background-color: rgb(from var(--pa) r g b / 16%);
	box-shadow: 0 0 0 1px rgb(from var(--pa) r g b / 45%);
}
/* an account's plan, as the card's gold pill: a click shows it in the card and the quota details or leaves it out
   (faded and struck through); beside the row's switch, so the plans line up in a column */
$P .oup-plan {
	flex: none;
	margin-right: 8px;
	padding: 0 7px;
	border-radius: 999px;
	font: 500 10px/16px var(--mono);
	white-space: nowrap;
	color: var(--t1);
	background-color: light-dark(rgb(183 121 31 / 16%), rgb(246 196 83 / 16%));
	box-shadow: 0 0 0 1px light-dark(rgb(183 121 31 / 70%), rgb(246 196 83 / 70%));
	cursor: pointer;
	transition:
		opacity 0.18s var(--ease),
		background-color 0.18s var(--ease);
}
$P .oup-plan:hover {
	background-color: light-dark(rgb(183 121 31 / 26%), rgb(246 196 83 / 26%));
}
$P .oup-plan[data-off] {
	opacity: 0.4;
	text-decoration-line: line-through;
}
/* combined: which group an account went into (`5H`, `no 5H`), at the end of its windows, so the tags
   line up in a column */
$P .oup-group {
	flex: none;
	margin-left: auto;
	padding: 0 6px;
	border-radius: 4px;
	font: 500 10px/16px var(--mono);
	color: var(--t3);
	box-shadow: 0 0 0 1px var(--l2);
}
$P .oup-arow[data-off] .oup-aname,
$P .oup-arow[data-off] .oup-sum,
$P .oup-arow[data-hidden] .oup-aname,
$P .oup-arow[data-hidden] .oup-sum {
	opacity: 0.4;
}
/* switched off: out of the line and the card */
$P .oup-arow[data-hidden] .oup-aname-t {
	text-decoration-line: line-through;
}
/* picked up, a row shows in full, whatever else it is */
$P .oup-arow[data-moving] .oup-aname,
$P .oup-arow[data-moving] .oup-sum {
	opacity: 1;
}
/* an account's switch is always live, whatever the mode */
$P .oup-rows[data-idle] .oup-aswitch {
	opacity: 1;
}
/* ten accounts of one provider make a column of switches: on, they take its color at half strength, so a row
   picked up or a share running low still stands out */
$P .oup-aswitch[data-on] {
	background-image: none;
	background-color: rgb(from var(--pa) r g b / 45%);
}
/* each provider's colors: its preset, the alternatives and its own, the one in use ringed; the swatches drop
   under the label when the pane is narrow */
$P .oup-crow {
	display: flex;
	flex-wrap: wrap;
	align-items: center;
	gap: 10px 16px;
	padding: 10px 4px;
}
$P .oup-crow + .oup-crow {
	border-top: 1px solid var(--l1);
}
$P .oup-chead {
	display: flex;
	flex: 0 0 150px;
	flex-direction: column;
	gap: 2px;
	min-width: 0;
}
$P .oup-dots {
	display: flex;
	flex: 1 1 250px;
	flex-wrap: wrap;
	align-items: center;
	gap: 7px;
	min-width: 0;
}
$P .oup-dot {
	position: relative;
	width: 18px;
	height: 18px;
	border-radius: 9px;
	background-image: linear-gradient(135deg, rgb(from var(--pa) r g b), rgb(from var(--pb) r g b));
	box-shadow:
		0 0 0 1px var(--l2),
		inset 0 1px 0 rgba(255, 255, 255, 0.22);
	outline: 1.5px solid transparent;
	outline-offset: 2px;
	cursor: pointer;
	transition:
		outline-color 0.14s var(--ease),
		box-shadow 0.14s var(--ease);
}
$P .oup-dot:hover {
	outline-color: var(--l4);
}
$P .oup-dot[data-on] {
	outline-color: rgb(from var(--pb) r g b);
	box-shadow:
		0 0 0 1px var(--l2),
		0 0 14px -2px rgb(from var(--pb) r g b / 70%);
}
/* a swatch's name, under it while it is pointed at */
$P .oup-dot:hover::after {
	content: attr(data-name);
	position: absolute;
	left: 50%;
	top: calc(100% + 7px);
	transform: translateX(-50%);
	padding: 1px 7px;
	border-radius: 6px;
	white-space: nowrap;
	font: 500 10.5px/16px var(--sans);
	color: var(--t1);
	background-color: rgb(from var(--bg-6, var(--pop-face, var(--pop-bg))) r g b / 1);
	box-shadow:
		0 0 0 1px var(--l2),
		0 8px 18px -10px rgba(0, 0, 0, 0.6);
	pointer-events: none;
	z-index: 4;
}
$P .oup-acts {
	display: flex;
	gap: 6px;
}
$P .oup-btn {
	height: 24px;
	padding: 0 10px;
	border-radius: 7px;
	font: 500 11.5px/24px var(--sans);
	color: var(--t2);
	background-color: var(--bg-5, var(--raise));
	box-shadow: 0 0 0 1px var(--l2);
	cursor: pointer;
	transition:
		color 0.14s var(--ease),
		box-shadow 0.14s var(--ease);
}
$P .oup-btn:hover {
	color: var(--t1);
	box-shadow: 0 0 0 1px var(--l4);
}
$P .oup-ustat {
	display: flex;
	flex-wrap: wrap;
	align-items: center;
	justify-content: space-between;
	gap: 10px 16px;
	padding: 12px 14px;
	border-radius: 10px;
	box-shadow: 0 0 0 1px var(--l2);
}
$P .oup-ustat[data-ready] {
	background-color: rgb(from var(--accent) r g b / 8%);
	box-shadow: 0 0 0 1px rgb(from var(--accent) r g b / 40%);
}
$P .oup-say {
	display: flex;
	flex-direction: column;
	gap: 2px;
	min-width: 0;
}
$P .oup-utitle {
	font: 600 13px/18px var(--sans);
	color: var(--t1);
}
$P .oup-usub {
	font: 400 11.5px/15px var(--sans);
	color: var(--t3);
}
/* the one call to action (Download Update): the accent as a tint and a ring, under the theme's strongest text, which
   stays readable on any accent, light or dark, bright or deep (white on a bright accent doesn't). Over the ready
   box's 8%, the tint (dark themes 24%, 28% on hover; light themes, whose text is lighter, 16% and 20%) keeps the
   text at 4.8:1 or more on every accent, white and black included */
$P .oup-btn.oup-primary {
	font-weight: 600;
	color: var(--t1);
	background-color: light-dark(rgb(from var(--accent) r g b / 16%), rgb(from var(--accent) r g b / 24%));
	box-shadow:
		0 0 0 1px rgb(from var(--accent) r g b / 75%),
		0 8px 18px -12px rgb(from var(--accent) r g b / 90%);
}
$P .oup-btn.oup-primary:hover {
	color: var(--t1);
	background-color: light-dark(rgb(from var(--accent) r g b / 20%), rgb(from var(--accent) r g b / 28%));
	box-shadow:
		0 0 0 1px var(--accent),
		0 8px 18px -12px rgb(from var(--accent) r g b / 90%);
}
/* an update check that failed, or a clone it can't update */
$P .oup-ustat[data-warn] {
	box-shadow: 0 0 0 1px rgb(from var(--warn) r g b / 45%);
}
$P .oup-ustat[data-warn] .oup-usub {
	color: var(--t2);
}
$P .oup-urow {
	display: flex;
	flex-wrap: wrap;
	align-items: center;
	gap: 10px 14px;
}
$P .oup-ulabel {
	font: 400 11.5px/14px var(--sans);
	color: var(--t3);
}
$P .oup-pills {
	display: flex;
	flex-wrap: wrap;
	gap: 6px;
}
$P .oup-pill {
	height: 24px;
	padding: 0 10px;
	border-radius: 12px;
	font: 500 11.5px/24px var(--sans);
	color: var(--t2);
	box-shadow: 0 0 0 1px var(--l2);
	cursor: pointer;
	transition:
		color 0.14s var(--ease),
		box-shadow 0.14s var(--ease),
		background-color 0.14s var(--ease);
}
$P .oup-pill:hover {
	color: var(--t1);
	box-shadow: 0 0 0 1px var(--l4);
}
$P .oup-pill[data-on] {
	color: var(--t1);
	background-color: rgb(from var(--accent) r g b / 16%);
	box-shadow: 0 0 0 1px rgb(from var(--accent) r g b / 55%);
}
/* a part the style has none of, or the last of a window's bar and share: shown, but not switchable */
$P .oup-pill[aria-disabled] {
	opacity: 0.55;
	cursor: default;
}
/* the Widget tab: its settings as a form (a column of labels, each setting's choices and its note under them) beside
   the widget as Tern draws it, or over it where the pane is too narrow for both */
$P .oup-wlay {
	display: flex;
	flex-wrap: wrap;
	align-items: flex-start;
	gap: 20px 24px;
}
$P .oup-form {
	flex: 1 1 320px;
	min-width: 0;
	display: grid;
	grid-template-columns: 92px minmax(0, 1fr);
	column-gap: 14px;
	row-gap: 12px;
	align-items: start;
}
$P .oup-flabel {
	padding-top: 5px;
	font: 400 11.5px/14px var(--sans);
	color: var(--t3);
}
$P .oup-fbody {
	display: flex;
	flex-direction: column;
	gap: 6px;
	min-width: 0;
}
$P .oup-fsep {
	grid-column: 1 / -1;
	height: 1px;
	background-color: var(--l1);
}
/* the widget's preview: its card open over the widget bar, as a hover opens it, drawn as Tern draws them (a 296px
   card of glass, 12px rows, a section from each heading on, a 4px meter under a window's share; the widget's icon,
   its ring or bar, and its text), on a stage as the line's preview has */
$P .oup-wstage {
	flex: none;
	display: flex;
	flex-direction: column;
	width: 328px;
	overflow: hidden;
	border-radius: 12px;
	background-color: var(--bg-1, var(--code-bg));
	background-image: radial-gradient(120% 160% at 0% 0%, rgb(from var(--accent) r g b / 10%), transparent 62%);
	box-shadow: 0 0 0 1px var(--l2), inset 0 1px 0 var(--glass-hi);
}
$P .oup-wcard {
	display: flex;
	flex-direction: column;
	width: 296px;
	margin: 16px 16px 0;
	border-radius: 14px;
	background-color: var(--pop-fill, transparent);
	backdrop-filter: var(--pop-filter, none);
	box-shadow:
		0 0 0 1px var(--l2),
		0 16px 36px -16px rgba(0, 0, 0, 0.6);
	font: 400 12px/22px var(--sans);
	color: var(--t2);
}
$P .oup-wc-head {
	display: flex;
	align-items: center;
	gap: 8px;
	height: 34px;
	padding: 0 12px;
	box-shadow: inset 0 -1px 0 var(--l1);
	font: 600 13px/16px var(--sans);
	color: var(--t1);
}
$P .oup-wc-head .sf-icon {
	flex: none;
	color: var(--t3);
}
$P .oup-wc-sec {
	display: flex;
	flex-direction: column;
	padding: 9px 12px 8px;
}
$P .oup-wc-sec + .oup-wc-sec {
	box-shadow: inset 0 1px 0 var(--l1);
}
$P .oup-wc-row {
	--wgc-fill: linear-gradient(90deg, rgb(from var(--t2) r g b), rgb(from var(--t2) r g b));
	display: flex;
	flex-wrap: wrap;
	align-items: baseline;
	column-gap: 8px;
	min-height: 22px;
}
$P .oup-wc-row > .wgc-plugin-v {
	flex: 1 1 auto;
	min-width: 0;
	overflow: hidden;
	white-space: nowrap;
	text-overflow: ellipsis;
}
$P .oup-wc-k {
	flex: none;
	white-space: nowrap;
	color: var(--t2);
}
$P .oup-wc-row > .oup-wc-v {
	text-align: right;
	color: var(--t1);
}
/* a row's tone, as Tern tints the text (and the meter) of a row in its card (`data-tone` is Tern's own: a view node
   gets it from its `tone` prop alone, which would tint the whole row) */
$P .oup-wc-row[data-wtone='muted'] > .wgc-plugin-v {
	color: var(--t4);
}
$P .oup-wc-row[data-wtone='warn'] > .wgc-plugin-v {
	color: var(--warn-ink, var(--warn));
}
$P .oup-wc-row[data-wtone='error'] > .wgc-plugin-v {
	color: var(--bad-ink, var(--bad));
}
$P .oup-wc-sh {
	min-height: 16px;
	margin-bottom: 4px;
	line-height: 16px;
}
$P .oup-wc-sh > .wgc-plugin-v {
	font-weight: 600;
	color: var(--t2);
}
$P .oup-wc-meta {
	flex: none;
	color: var(--t3);
}
$P .oup-wc-meter {
	position: relative;
	flex: 0 0 100%;
	height: 4px;
	margin: 4px 0 6px;
	overflow: hidden;
	border-radius: 2px;
	background-color: var(--l2);
}
$P .oup-wc-fill {
	height: 100%;
	border-radius: 2px;
	background-image: var(--wgc-fill);
}
$P .oup-wc-row[data-wtone='warn'] {
	--wgc-fill: linear-gradient(90deg, rgb(from var(--warn) r g b), rgb(from var(--warn) r g b));
}
$P .oup-wc-row[data-wtone='error'] {
	--wgc-fill: linear-gradient(90deg, rgb(from var(--bad) r g b), rgb(from var(--bad) r g b));
}
$P .oup-wc-acts {
	display: flex;
	gap: 14px;
	margin-left: auto;
}
$P .oup-wc-act {
	font-weight: 500;
	color: var(--t2);
}
$P .oup-wc-tabs {
	flex: 0 0 100%;
	display: flex;
	height: 24px;
	border-radius: 7px;
	background-color: var(--l1);
	box-shadow: 0 0 0 1px var(--l1);
}
$P .oup-wc-tab {
	flex: 1 1 0;
	min-width: 0;
	overflow: hidden;
	border-radius: 6px;
	text-align: center;
	white-space: nowrap;
	font: 500 12px/24px var(--sans);
	color: var(--t3);
}
$P .oup-wc-tab[data-on] {
	color: var(--t1);
	background-color: var(--sel-bg, var(--bg-5));
	box-shadow: var(--sel-shadow, 0 0 0 1px var(--l2));
}
$P .oup-wbar {
	display: flex;
	align-items: center;
	gap: 10px;
	height: 27px;
	margin-top: 1px;
	padding: 0 10px;
	background-color: var(--bg-2);
	box-shadow: inset 0 1px 0 var(--l1);
}
/* the widget at rest, as Tern draws a plugin's: its icon and text in its tone (quiet without one), its ring's arc or
   bar's fill always in Tern's plain fill (a plugin's widget can't tint those) */
$P .oup-wi {
	display: flex;
	align-items: center;
	gap: 6px;
	height: 20px;
	white-space: nowrap;
	font: 400 12px/16px var(--sans);
	color: var(--t3);
	--oup-wi-arc: var(--t2);
}
$P .oup-wi .sf-icon {
	flex: none;
}
$P .oup-wi .sf-icon,
$P .oup-wi .sf-icon .ico {
	width: 12px;
	height: 12px;
}
$P .oup-wi[data-wtone='warn'] {
	color: var(--warn-ink, var(--warn));
}
$P .oup-wi[data-wtone='error'] {
	color: var(--bad-ink, var(--bad));
}
/* the ring: its track, and its arc (`build.widget_preview` sets how far it goes), cut to a 1.6px band */
$P .oup-wi-ring {
	flex: none;
	width: 13px;
	height: 13px;
	border-radius: 50%;
	background-color: var(--l2);
	mask-image: radial-gradient(circle, transparent 4.8px, #000 5.2px);
}
$P .oup-wi-bar {
	flex: none;
	width: 40px;
	height: 5px;
	overflow: hidden;
	border-radius: 999px;
	background-color: var(--fill-3, var(--l2));
}
$P .oup-wi-fill {
	display: block;
	height: 100%;
	border-radius: 999px;
	background-color: var(--oup-wi-arc);
}
$P .oup-wbar-note {
	margin-left: auto;
	font: 400 11px/14px var(--sans);
	color: var(--t3);
}
/* out of the widget bar: shown as it would be, faded */
$P .oup-wstage[data-off] .oup-wcard,
$P .oup-wstage[data-off] .oup-wi {
	opacity: 0.5;
}
/* a setting whose note sits on a line of its own, under its pills (the card's height limit under the Preview, the
   line background, Show pace, the widget bar, alerts), and the warning while the card outgrows the limit */
$P .oup-limit {
	margin-top: 12px;
}
$P .oup-limit .oup-note {
	flex-basis: 100%;
}
$P .oup-over {
	margin-top: 10px;
	font: 400 11.5px/15px var(--sans);
	color: var(--warn);
}
$P .oup-cname {
	overflow: hidden;
	white-space: nowrap;
	text-overflow: ellipsis;
	font: 500 10px/14px var(--mono);
	color: var(--t3);
}
$P button:focus-visible {
	outline: 2px solid var(--accent);
	outline-offset: 2px;
}
/* the bottom bar: changes need no saving, and the shortcut */
$D {
	display: flex;
	flex-wrap: wrap;
	align-items: center;
	gap: 4px 8px;
	padding: 9px 22px;
	font: 400 11.5px/16px var(--sans);
	white-space: nowrap;
	color: var(--t3);
}
$D > .sf-icon {
	color: var(--ok);
}
$D .oup-sep {
	width: 1px;
	height: 12px;
	margin: 0 6px;
	background-color: var(--l3);
}
/* Quota details and Close, at the bar's far end */
$D .oup-grow {
	flex: 1;
}
$D .oup-hint {
	display: flex;
	align-items: center;
	gap: 8px;
}
$D .oup-keys {
	display: flex;
	gap: 3px;
}
$D .oup-key {
	min-width: 18px;
	height: 18px;
	padding: 0 5px;
	border-radius: 5px;
	font: 500 10.5px/18px var(--mono);
	text-align: center;
	color: var(--t2);
	background-color: var(--l1);
	box-shadow:
		0 0 0 1px var(--l2),
		inset 0 -1px 0 var(--l2);
}
/* Reduce Motion, either way: switches and rings change at once */
.sf-still $P *,
.sf-still $D * {
	transition: none;
}
@media (prefers-reduced-motion: reduce) {
	$P *,
	$D * {
		transition: none;
	}
}
]==],
	{ P = PANEL, D = PANEL_DOCK }
)

-- A value for a `[data-ou-pal='…']` selector.
local function pal_key(s: string): string
	return (string.gsub(s, "[^%w%-_]", "_"))
end

-- The colors of whatever carries `data-ou-pal` = `pal`, as `--pa` and `--pb`.
local function palette_rule(pal: string, palette: Palette): string
	return string.format("%s [data-ou-pal='%s'] {\n\t--pa: %s;\n\t--pb: %s;\n}", PANEL, pal, palette.a, palette.b or palette.a)
end

local NAMED_CSS = (function(): string
	local rules: { string } = {}
	for _, item in NAMED do
		table.insert(rules, palette_rule("n-" .. item.key, item.palette))
	end
	return table.concat(rules, "\n")
end)()

-- A section: a mono title over a hairline, a note beside it, then `body`.
local function section(key: string, title: string, note: string?, body: { Node }): Node
	local head: { Node } = { ui.el("span", { class = "oup-title", text = title }) }
	if note then
		table.insert(head, ui.el("span", { class = "oup-note", text = note }))
	end
	local children: { Node } = { ui.el("div", { class = "oup-eyebrow" }, head) }
	for _, node in body do
		table.insert(children, node)
	end
	return ui.el("section", { key = key, class = "oup-sec" }, children)
end

-- The panel's sections and the account chip, as fields of one table.
local build = {}
-- `build.most_rows`' last result and what it was for
build.most_for = ""
build.most = 0
-- The styles whose sample no glyph shows (a bar filled to its percent, Ring's ring): its text with blanks there, which
-- the line's own code draws them over, at the sample's 54%.
build.samples = {
	instrument = "7D" .. string.rep("\194\160", 8) .. "54%",
	blocks = "7D" .. string.rep("\194\160", 8) .. "54%",
	arc = "\194\160\194\160 7D 54%",
}
build.samples_css = (function(): string
	local color = "var(--t2)"
	local function drawn(id: string, bars: { any }, arcs: { any }): string
		local layers = tips({ text = "", glyphs = 0, paints = {}, bars = bars, pills = {}, arcs = arcs } :: any, 55)
		return string.format(
			"%s .oup-opt-%s {\n\tbackground-image: %s;\n\tbackground-position: %s;\n\tbackground-size: %s;\n\tbackground-repeat: no-repeat;%s\n}",
			PANEL, id, table.concat(layers.images, ", "), table.concat(layers.positions, ", "), table.concat(layers.sizes, ", "), render.mask_css(layers)
		)
	end
	local function bar(blocks: boolean?, upright: boolean?): { any }
		return { { at = 3, glyphs = 6, fill = 0.54 * 6, ends = 0, key = "", a = color, b = color, row = 0, boxed = not blocks, blocks = blocks, upright = upright } }
	end
	return drawn("instrument", bar(), {})
		.. "\n" .. drawn("blocks", bar(true), {})
		.. "\n" .. drawn("blocks-vertical", bar(true, true), {})
		.. "\n" .. drawn("arc", {}, { { at = 0, ends = 0, row = 0, now = 0.54, b = color } })
end)()

-- The most rows the card can get with the usage last fetched, whatever is clicked in the panel. The card's
-- height doesn't only grow with what it shows (hiding a window can make room for another account in full), so
-- with nothing hidden and every account on, a card counts as tall as it would be without the limit, up to the
-- limit, or as it is with everything summed up and folded, if that still outgrows it: picked accounts stay in
-- full, so the most is with each provider's account picked that takes the most rows, all at once. That for the
-- focused agent's provider and for every provider, with no account picked, each picked alone, and those picks
-- together (combined accounts only ever take fewer rows), and with every window's pace said, as Show pace on Always
-- does. The order of providers and accounts changes neither.
-- It is worked out again only when the limit or the shape of the cards with no account picked changes (their
-- providers, accounts, windows and the rows under them; not what is left, which the extension rewrites every
-- minute), and the card's memo is put back after, so the composer's and the preview's rows stay the same rows
-- (their clock times included).
function build.most_rows(settings: Settings, providers: { Provider }, cache: Cache?, hint: string): number
	local limit = settings.card_rows
	local function model_for(mode: string, picks: { [string]: string }): Model
		local trial = table.clone(settings)
		trial.mode, trial.hidden, trial.account_hidden, trial.account, trial.pace = mode, {}, {}, picks, "always"
		return build_model(trial, last_dock() or NO_DOCK, cache)
	end
	local bases: { [string]: Model } = { current = model_for("current", {}), all = model_for("all", {}) }
	local shape: { string } = { hint, tostring(limit) }
	for _, base in { bases.current, bases.all } do
		table.insert(shape, base.title .. "#" .. tostring(#base.others))
		for _, group in base.groups do
			table.insert(shape, string.format("%s=%s r%d", group.key, group.label, #(group.resets or {})))
			for name, wallet in (group.wallets or {}) :: { [string]: any } do
				table.insert(shape, string.format("%s spends %d", name, #data.credits.rows(wallet, base.used, nil)))
			end
			for _, window in group.windows do
				table.insert(
					shape,
					string.format("%s|%s|%s|%s|%s", window.label, tostring(window.saved), tostring(window.expires ~= nil), tostring(window.reset ~= nil), tostring((data.pace_text(window.pace, window.remaining)) ~= nil))
				)
			end
		end
	end
	local key = table.concat(shape, "\n")
	if key == build.most_for then
		return build.most
	end
	local most = 0
	local memo_for, memo_rows = card_memo()
	-- the card's rows with every account in full, after counting the state toward `most`: as many, up to the
	-- limit; past it, the card sums accounts and providers up, which only leaves it over the limit if summing up all
	-- of them does. Also how many rows each account in full takes (see `card_runs`).
	local function measure(model: Model): (number, { [string]: number })
		if #model.groups == 0 and #model.others == 0 then
			return 0, {}
		end
		local unlimited = #card(model, hint, limit, "all")
		local runs = last_card_runs()
		most = math.max(most, math.min(unlimited, limit))
		if unlimited > limit then
			most = math.max(most, #card(model, hint, limit, "least"))
		end
		return unlimited, runs
	end
	for mode, base in bases do
		-- a pick swaps an account's windows (two rows or more each) for a row per other account, so picks only
		-- matter when the card already outgrows the limit; then the tallest card picks, for each provider it
		-- shows with several accounts, the account that takes the most rows, all at once
		local unlimited, runs = measure(base)
		if unlimited <= limit then
			continue
		end
		local tallest: { [string]: string } = {}
		for _, provider in providers do
			local best = -1
			for _, name in provider.accounts do
				local rows = runs[provider.id .. "/" .. name]
				if rows and rows > best then
					best, tallest[provider.id] = rows, name
				end
			end
		end
		if next(tallest) ~= nil then
			measure(model_for(mode, tallest))
		end
	end
	set_card_memo(memo_for, memo_rows)
	build.most_for, build.most = key, most
	return most
end

-- What the composer shows, drawn by the composer's own code: its card open over the line, as a hover opens it,
-- with the same rows, text, paint and fonts. The line keeps the composer's one-line box (`.oup-line`), so a
-- window that doesn't fit wraps onto the line that is cut off here as it is there; the panel is seldom as wide
-- as the composer, so the line can end a window sooner or later. The stage is as tall as the card can get with
-- the usage last fetched (`most_rows`), so a click that changes the card leaves the rest of the panel, and the
-- pointer over it, where they were. Under it, a warning while the card outgrows its height limit, and with
-- `controls` (the Line tab), the settings of the card and what is behind the line: its height limit, the line's and
-- the card's backgrounds, and pace.
function build.preview(settings: Settings, preview: Model, rules: { string }, hint: string, providers: { Provider }, cache: Cache?, controls: boolean): Node
	local below: { Node } = {}
	if controls then
		below = build.preview_controls(settings)
	end
	-- the stage's padding, the card (its rows and padding), the gap and the line's box: see `.oup-stage`, CARD_CSS
	-- (the line as a pane with room draws it: the preview has no narrow copy to switch to)
	local line = line_of(preview, settings, true)
	local stacked = settings.place == "stack"
	local line_box = if stacked then line_height(line) + 2 else 15
	local most = build.most_rows(settings, providers, cache, hint)
	if most > 0 then
		table.insert(rules, string.format("%s .oup-stage {\n\tmin-height: %dpx;\n}", PANEL, 28 + most * CARD_ROW + 14 + 8 + line_box))
	end
	if #preview.groups == 0 and #preview.others == 0 then
		local children: { Node } = {
			ui.el("div", { class = "oup-stage" }, {
				ui.el("div", { class = "oup-empty", text = "Nothing to show. Focus an omp pane, or show a window under Providers." }),
			}),
		}
		for _, node in below do
			table.insert(children, node)
		end
		return section("preview", "Preview", "what the composer shows, its card open as on a hover", children)
	end
	return build.preview_stage(settings, preview, rules, hint, line, stacked, line_box, below)
end

-- The Line tab's rows under the preview: the card's height limit, the line's and the card's backgrounds, pace, and
-- whether the bars draw it.
function build.preview_controls(settings: Settings): { Node }
	local limit = settings.card_rows
	local pills: { Node } = {}
	for _, rows in CARD_ROWS do
		local on = rows == limit
		table.insert(pills, ui.el("button", {
			class = "oup-pill",
			text = tostring(rows),
			actions = { click = "card-rows=" .. tostring(rows) },
			attrs = { ["data-on"] = if on then true else nil, ["aria-pressed"] = if on then "true" else "false" },
		}))
	end
	local height = ui.el("div", { class = "oup-urow oup-limit" }, {
		ui.el("span", { class = "oup-ulabel", text = "Card height, in rows" }),
		ui.el("div", { class = "oup-pills", attrs = { role = "group", ["aria-label"] = "How many rows the card may take" } }, pills),
		ui.el("span", {
			class = "oup-note",
			text = "Past it, accounts sum up to a row each, then fold into one. A row is 18px: pick what your omp pane holds above the composer.",
		}),
	})
	-- what sits behind the line at rest (see data.luau's BACKDROPS)
	local backdrop_pills: { Node } = {}
	local backdrop_note = ""
	for _, choice in BACKDROPS do
		local on = choice.id == settings.backdrop
		if on then
			backdrop_note = choice.label .. ": " .. choice.detail .. "."
		end
		table.insert(backdrop_pills, ui.el("button", {
			class = "oup-pill",
			text = choice.label,
			actions = { click = "backdrop=" .. choice.id },
			attrs = { ["data-on"] = if on then true else nil, ["aria-pressed"] = if on then "true" else "false" },
		}))
	end
	local backdrop = ui.el("div", { class = "oup-urow oup-limit" }, {
		ui.el("span", { class = "oup-ulabel", text = "Line background" }),
		ui.el("div", { class = "oup-pills", attrs = { role = "group", ["aria-label"] = "What sits behind the line" } }, backdrop_pills),
		ui.el("span", { class = "oup-note", text = backdrop_note .. " Chats scroll under the composer; the background keeps the line readable over them." }),
	})
	-- what fills the card and the hovered capsule (see data.luau's CARD_FILL); Custom adds its color and opacity
	local fill_pills: { Node } = {}
	for _, choice in CARD_FILL.CHOICES do
		local on = choice.id == settings.card_fill
		table.insert(fill_pills, ui.el("button", {
			class = "oup-pill",
			text = choice.label,
			actions = { click = "card-fill=" .. choice.id },
			attrs = { ["data-on"] = if on then true else nil, ["aria-pressed"] = if on then "true" else "false" },
		}))
	end
	local fill_rows: { Node } = {
		ui.el("span", { class = "oup-ulabel", text = "Card background" }),
		ui.el("div", { class = "oup-pills", attrs = { role = "group", ["aria-label"] = "What fills the card" } }, fill_pills),
	}
	if settings.card_fill == "custom" then
		local opacity_pills: { Node } = {}
		for _, opacity in CARD_FILL.OPACITIES do
			local on = opacity == settings.card_opacity
			table.insert(opacity_pills, ui.el("button", {
				class = "oup-pill",
				text = string.format("%d%%", opacity),
				actions = { click = "card-opacity=" .. tostring(opacity) },
				attrs = { ["data-on"] = if on then true else nil, ["aria-pressed"] = if on then "true" else "false" },
			}))
		end
		table.insert(fill_rows, ui.el("div", { class = "oup-acts" }, {
			ui.el("button", { class = "oup-btn", text = "Color…", actions = { click = "card-color=" } }),
		}))
		table.insert(fill_rows, ui.el("div", { class = "oup-pills", attrs = { role = "group", ["aria-label"] = "How opaque the card is" } }, opacity_pills))
	end
	table.insert(fill_rows, ui.el("span", {
		class = "oup-note",
		text = card_fill_summary(settings) .. ". The hovered line's capsule takes it too, always solid.",
	}))
	local fill = ui.el("div", { class = "oup-urow oup-limit" }, fill_rows)
	-- which windows say their pace (see data.luau's PACES)
	local pace_pills: { Node } = {}
	local pace_note = ""
	for _, choice in PACES do
		local on = choice.id == settings.pace
		if on then
			pace_note = choice.label .. ": " .. choice.detail .. "." .. (if choice.id == "off" then "" else " Above 1× it runs out before its reset. The card and the quota details say it.")
		end
		table.insert(pace_pills, ui.el("button", {
			class = "oup-pill",
			text = choice.label,
			actions = { click = "pace=" .. choice.id },
			attrs = { ["data-on"] = if on then true else nil, ["aria-pressed"] = if on then "true" else "false" },
		}))
	end
	local pace = ui.el("div", { class = "oup-urow oup-limit" }, {
		ui.el("span", { class = "oup-ulabel", text = "Show pace" }),
		ui.el("div", { class = "oup-pills", attrs = { role = "group", ["aria-label"] = "Which windows say their pace" } }, pace_pills),
		ui.el("span", { class = "oup-note", text = pace_note }),
	})
	-- what bars and meters draw besides the share, each switched on its own: a window's forecast (data.luau's
	-- KV_PACE_BARS), and its time (KV_TIME_BARS)
	local function on_bars(label: string, aria: string, act: string, on: boolean, note: string): Node
		local pills = build.choices({ { id = "on", label = "On", detail = "" }, { id = "off", label = "Off", detail = "" } }, if on then "on" else "off", act)
		return ui.el("div", { class = "oup-urow oup-limit" }, {
			ui.el("span", { class = "oup-ulabel", text = label }),
			ui.el("div", { class = "oup-pills", attrs = { role = "group", ["aria-label"] = aria } }, pills),
			ui.el("span", { class = "oup-note", text = note }),
		})
	end
	-- (Dial's glyphs and Compact's text can't draw either; the card's, the details' and the widget's meters always do.
	-- The same length in every style: the styles are right under them, and would move under the pointer)
	local bars = on_bars("Pace on bars", "Whether bars and meters draw pace", "pace-bars", settings.pace_bars,
		if settings.pace == "off" then "Show pace is off, so there is no pace to draw."
			elseif not settings.pace_bars then "Off: bars and meters look as they do without pace. The card still says it."
			else string.format("On: %s. %s On the line it needs the Instrument, Blocks or Ring style.", data.pace_bars_says(settings)))
	local time = on_bars("Time on bars", "Whether bars and meters mark how far along a window is", "time-bars", settings.time_bars,
		if settings.time_bars then string.format("On: %s. %s On the line it needs the Instrument or Blocks style.", data.time_bars_says(settings))
			else "Off: bars and meters don't show how far along a window is.")
	return { height, backdrop, fill, pace, bars, time }
end

-- The preview's stage, drawn from `line` (`line_box` px tall, `stacked` or not), the card over it, then a warning
-- while the card outgrows its height limit, then `below`.
function build.preview_stage(settings: Settings, preview: Model, rules: { string }, hint: string, line: render.Line, stacked: boolean, line_box: number, below: { Node }): Node
	local limit = settings.card_rows
	table.insert(rules, palette_css(preview, settings, PANEL .. " .oup-stage"))
	-- the line's background, as wide as the line and its 6px at each end, or the stage where that is narrower; at
	-- the side Display's Align puts the line, as on the composer
	local host_w = line.glyphs * 6 + 12
	local host_side = if settings.align == "right"
		then "\n\tleft: auto;\n\tright: 10px;"
		elseif settings.align == "center" then string.format("\n\tleft: max(10px, calc(50%% - %dpx));", host_w // 2)
		else ""
	table.insert(
		rules,
		string.format(
			"%s .oup-host {\n\twidth: min(%dpx, calc(100%% - 20px));%s%s\n}",
			PANEL,
			host_w,
			if stacked then string.format("\n\theight: %dpx;", line_box) else "",
			host_side
		)
	)
	table.insert(rules, render.backdrop_css(settings, PANEL .. " .oup-host", false))
	local rest = tips(line, 55)
	table.insert(
		rules,
		string.format(
			"%s .oup-line {\n\tbackground-image: %s;%s\n}",
			PANEL,
			line_paint(line),
			-- a line longer than the stage keeps room for its dots, as on the composer
			if stacked then "" else "\n\tpadding-right: " .. render.reserve(line, "100%") .. ";"
		)
	)
	-- Stacked: the block of rows as wide as its longest; a single line centered or at the right as wide as it is
	-- (or the stage); either at its side, its card rising from that end
	local side = if settings.align == "right" then "flex-end" elseif settings.align == "center" then "center" else "flex-start"
	if stacked then
		table.insert(
			rules,
			string.format(
				"%s .oup-line {\n\talign-self: %s;\n\twidth: %dpx;\n\theight: %dpx;\n\twhite-space: pre;\n}\n%s .oup-card {\n\talign-self: %s;\n}",
				PANEL, side, line.glyphs * 6, line_box, PANEL, side
			)
		)
	elseif settings.align ~= "left" then
		table.insert(
			rules,
			string.format(
				"%s .oup-line {\n\talign-self: %s;\n\twidth: %dpx;\n\tmax-width: 100%%;\n\tbox-sizing: border-box;\n}\n%s .oup-card {\n\talign-self: %s;\n}",
				PANEL, side, line.glyphs * 6, PANEL, side
			)
		)
	end
	-- the tips' layer, and a stacked line's faint repeats (its text), as the composer's has them
	if #rest.images > 0 or line.ghosts ~= nil then
		local some = #rest.images > 0
		table.insert(
			rules,
			string.format(
				"%s .oup-line::after {\n\tcontent: %s;\n\tposition: absolute;\n\tleft: 0;\n\tright: 0;\n\ttop: 0;\n\theight: %dpx;\n\toverflow: hidden;\n\twhite-space: pre;\n\tcolor: transparent;\n\tbackground-image: %s;\n\tbackground-position: %s;\n\tbackground-size: %s;\n\tbackground-repeat: no-repeat;%s\n\tpointer-events: none;\n}",
				PANEL,
				render.ghost_content(line),
				line_height(line),
				if some then table.concat(rest.images, ", ") else "none",
				if some then table.concat(rest.positions, ", ") else "0 0",
				if some then table.concat(rest.sizes, ", ") else "auto",
				-- (the repeats take the first layer's paint, see render.luau's `tips`; Ring's rings are cut out of it)
				(if line.ghosts then "\n\tbackground-clip: text" .. string.rep(", border-box", #rest.images - 1) .. ";" else "") .. render.mask_css(rest)
			)
		)
	end
	local rows = render.card_logos(card(preview, hint, limit), preview, settings)
	table.insert(rules, card_css(rows, PANEL .. " .oup-card::before"))
	local children: { Node } = {
		ui.el("div", { class = "oup-stage" }, {
			ui.el("div", { class = "oup-card" }),
			ui.el("div", { class = "oup-host" }),
			ui.el("div", { class = "oup-line", text = line.text }),
		}),
	}
	-- the card's height limit first, then the warning that it outgrows it, then the rest
	if below[1] then
		table.insert(children, below[1])
	end
	if #rows > limit then
		table.insert(
			children,
			ui.el("div", {
				class = "oup-over",
				text = string.format(
					"This card takes %d rows, more than %d: a picked account, or a provider alone on the card, doesn't fold. A short pane cuts its top off; raise the limit, or show less.",
					#rows,
					limit
				),
			})
		)
	end
	for i = 2, #below do
		table.insert(children, below[i])
	end
	return section("preview", "Preview", "what the composer shows, its card open as on a hover", children)
end

function build.show(settings: Settings, providers: { Provider }): Node
	local details = mode_details(settings, providers)
	local options: { Node } = {}
	for _, mode in MODES do
		local on = settings.mode == mode.mode
		local head: { Node } = { ui.el("span", { class = "oup-opt-t", text = mode.label }) }
		if on then
			table.insert(head, ui.node("icon", { name = "check" }))
		end
		table.insert(
			options,
			ui.el("button", {
				key = "mode-" .. mode.mode,
				class = "oup-opt",
				actions = { click = "mode=" .. mode.mode },
				attrs = { ["data-on"] = if on then true else nil, ["aria-pressed"] = if on then "true" else "false" },
			}, {
				ui.el("span", { class = "oup-opt-head" }, head),
				ui.el("span", { class = "oup-opt-d", text = details[mode.mode] }),
			})
		)
	end
	return section("show", "Show", nil, { ui.el("div", { class = "oup-modes" }, options) })
end

-- A row of pills, one per choice of `list`, the one `current` names on; a click sends `<act>=<id>`. `more`: what the
-- note under them says after the current choice's detail.
function build.pills(label: string, aria: string, list: { { id: string, label: string, detail: string } }, current: string, act: string, more: string?): Node
	local pills: { Node } = {}
	local note = ""
	for _, choice in list do
		local on = choice.id == current
		if on then
			note = choice.label .. ": " .. choice.detail .. "."
		end
		table.insert(pills, ui.el("button", {
			class = "oup-pill",
			text = choice.label,
			actions = { click = act .. "=" .. choice.id },
			attrs = { ["data-on"] = if on then true else nil, ["aria-pressed"] = if on then "true" else "false" },
		}))
	end
	return ui.el("div", { class = "oup-urow" }, {
		ui.el("span", { class = "oup-ulabel", text = label }),
		ui.el("div", { class = "oup-pills", attrs = { role = "group", ["aria-label"] = aria } }, pills),
		ui.el("span", { class = "oup-note", text = note .. (if more then " " .. more else "") }),
	})
end

-- How the line looks (see data.luau's PARTS, STYLES, PLACES, ALIGNS, MOTIONS): its style and its place as options
-- with a sample (under the styles, while Blocks is picked, how its blocks stand), where it sits across the composer,
-- which parts show, whether shares are what's left or what's used, and whether it moves. A part the style has none
-- of (Compact's bar) can't be switched, nor the last of a window's bar and share.
function build.display(settings: Settings): Node
	local function options(list: { any }, current: string, act: string): Node
		local nodes: { Node } = {}
		for _, choice in list do
			local on = choice.id == current
			local head: { Node } = { ui.el("span", { class = "oup-opt-t", text = choice.label }) }
			if on then
				table.insert(head, ui.node("icon", { name = "check" }))
			end
			local body: { Node } = { ui.el("span", { class = "oup-opt-head" }, head) }
			if choice.sample then
				local drawn = (build.samples :: any)[choice.id]
				local look = if choice.id == "blocks" and settings.blocks == "vertical" then "blocks-vertical" else choice.id
				table.insert(body, ui.el("span", { class = "oup-opt-s" .. (if drawn then " oup-opt-" .. look else ""), text = drawn or choice.sample }))
			end
			table.insert(body, ui.el("span", { class = "oup-opt-d", text = choice.detail }))
			table.insert(nodes, ui.el("button", {
				key = act .. "-" .. choice.id,
				class = "oup-opt",
				actions = { click = act .. "=" .. choice.id },
				attrs = { ["data-on"] = if on then true else nil, ["aria-pressed"] = if on then "true" else "false" },
			}, body))
		end
		return ui.el("div", { class = if #list > 4 then "oup-modes oup-five" else "oup-modes" }, nodes)
	end
	local shown = line_parts(settings)
	local parts: { Node } = {}
	local locked_note: string? = nil
	for _, part in PARTS do
		local on = shown[part.id]
		-- Compact has no bar; and the last of a window's bar and share stays
		local locked = (part.id == "bar" and settings.style == "compact")
			or (on and (part.id == "bar" or part.id == "share") and not (shown.bar and shown.share))
		if locked and on and settings.style ~= "compact" then
			locked_note = "A window keeps its bar or its share: switch the other on to take this one off."
		end
		table.insert(parts, ui.el("button", {
			class = "oup-pill",
			text = part.label,
			actions = if locked then nil else { click = "display-part=" .. part.id },
			attrs = {
				["data-on"] = if on then true else nil,
				["aria-pressed"] = if on then "true" else "false",
				["aria-disabled"] = if locked then "true" else nil,
				title = part.detail,
			},
		}))
	end
	local body: { Node } = {
		ui.el("span", { class = "oup-ulabel oup-sub", text = "Style" }),
		options(STYLES, settings.style, "display-style"),
	}
	if settings.style == "blocks" then
		table.insert(body, build.pills("Blocks", "Whether the blocks lean or stand upright", data.BLOCKS.CHOICES, settings.blocks, "display-blocks"))
	end
	table.insert(body, ui.el("span", { class = "oup-ulabel oup-sub", text = "Position" }))
	table.insert(body, options(PLACES, settings.place, "display-place"))
	table.insert(body, build.pills("Align", "Where the line sits across the composer", ALIGNS, settings.align, "display-align"))
	table.insert(body, ui.el("div", { class = "oup-urow" }, {
		ui.el("span", { class = "oup-ulabel", text = "On the line" }),
		ui.el("div", { class = "oup-pills", attrs = { role = "group", ["aria-label"] = "What the line shows of each window" } }, parts),
		ui.el("span", {
			class = "oup-note",
			text = locked_note
				or (if settings.style == "compact" then "Compact draws no bar. " else "")
					.. "The card and the quota details still show everything.",
		}),
	}))
	table.insert(body, build.pills("Shares", "Whether a share is what's left or what's used", METRICS, settings.metric, "display-metric"))
	table.insert(body, build.pills(
		"Credits",
		"Whether credits and pay-per-use money take a window's place",
		data.credits.CHOICES,
		settings.credits,
		"display-credits",
		if settings.credits == "off"
			then nil
			else "The card keeps every window and adds the amount under them. While this is on, your Codex balance is read every 5 minutes with omp's login."
	))
	table.insert(body, build.pills("Motion", "Whether the line moves when its numbers change", data.MOTIONS, settings.motion, "display-motion"))
	return section("display", "Display", "how the line looks and where it sits", body)
end

-- The plan an account names (`account` nil: a provider's single account), as a pill at the end of its row that
-- shows it in the card and the quota details or leaves it out; nil when its provider names no plan.
local function plan_pill(settings: Settings, provider: Provider, account: string?): Node?
	local plan = plan_in(provider.details, account)
	if plan == nil then
		return nil
	end
	local key = account or ""
	local off = plan_off(settings, provider.id, key)
	local who = provider.label .. (if account then " " .. account else "")
	return ui.el("button", {
		class = "oup-plan",
		text = plan,
		actions = { click = "plan=" .. provider.id .. "/" .. key },
		attrs = {
			["aria-pressed"] = if off then "false" else "true",
			["aria-label"] = who .. "'s plan, " .. plan .. (if off then ": show it in the card" else ": leave it out of the card"),
			["data-off"] = if off then true else nil,
		},
	})
end

-- A row's controls at its right end: its plan pill, when it has one, then its switch.
local function controls(pill: Node?, switch: Node): Node
	local children: { Node } = {}
	if pill then
		table.insert(children, pill)
	end
	table.insert(children, switch)
	return ui.el("span", { class = "oup-ctl" }, children)
end

-- What a provider has left, by window (`windows`: its own, or one account's): each a toggle that hides it from
-- the line or shows it again. An account's windows go by their labels without it, as its row names it.
local function left_now(settings: Settings, provider: Provider, windows: { Window }): { Node }
	local hidden = settings.hidden[provider.id] or {}
	local nodes: { Node } = {}
	-- each row's own key, even for two windows a cache labels alike
	local keys: { [string]: boolean } = {}
	for i, window in windows do
		local tone = tone_of(window.pct)
		local key = string.lower(window.label)
		local off = table.find(hidden, key) ~= nil
		local node_key = "w-" .. key
		if keys[node_key] then
			node_key ..= "#" .. tostring(i)
		end
		keys[node_key] = true
		table.insert(
			nodes,
			ui.el("button", {
				key = node_key,
				class = "oup-wt",
				actions = { click = "window=" .. provider.id .. "/" .. key },
				attrs = {
					["aria-pressed"] = if off then "false" else "true",
					["aria-label"] = (if off then "Show " else "Hide ") .. provider.label .. " " .. window.label .. " on the line",
					["data-off"] = if off then true else nil,
				},
			}, {
				ui.el("span", { class = "oup-w", text = string.upper(window.bare or window.label) }),
				ui.el("span", { class = "oup-v", text = data.pct_text(window), attrs = { ["data-low"] = if tone ~= "ok" and not window.passed then tone else nil } }),
			})
		)
	end
	if #nodes == 0 then
		table.insert(nodes, ui.el("span", { class = "oup-w", text = if provider.line == "" then "no data yet" else "no limits" }))
	end
	return nodes
end

-- Reordering in the panel is pick and place (Tern's views have no drag): a row's grip picks it up, every gap it
-- can go to opens as a slot, and a click on one puts it there. `moving` is what is picked up (a provider by id, or
-- an account of provider `id` by name) until it is placed, put back with its grip, or another setting changes.
type Moving = { kind: string, id: string, name: string? }
local moving: Moving? = nil

-- A row's grip (`grab=<what>`): picks it up, or, picked up, puts it back.
local function grip(what: string, label: string, lifted: boolean): Node
	return ui.el("button", {
		class = "oup-grip",
		actions = { click = "grab=" .. what },
		attrs = {
			["aria-label"] = if lifted then "Put " .. label .. " back" else "Pick up " .. label .. " to move it",
			["aria-pressed"] = if lifted then "true" else "false",
		},
	}, { ui.node("icon", { name = if lifted then "x" else "grip" }) })
end

-- `rows` (one per item of `items`, ids or names in order) and, while `lifted` (one of them, called `label`) is picked
-- up, a slot in every gap it can go to but its own: `place=<prefix><at>`, `at` as `moved` counts it.
local function with_slots(items: { string }, rows: { Node }, lifted: string?, label: string, prefix: string): { Node }
	if lifted == nil or not table.find(items, lifted :: string) then
		return rows
	end
	local function slot(key: string, at: number): Node
		return ui.el("button", {
			key = key,
			class = "oup-slot",
			actions = { click = "place=" .. prefix .. tostring(at) },
			attrs = { ["aria-label"] = "Move " .. label .. " here" },
		}, {
			ui.el("span", { class = "oup-slot-t", text = label .. " here" }),
			ui.el("span", { class = "oup-slot-line" }),
		})
	end
	local out: { Node } = {}
	local passed = 0 -- items before this one, the lifted one aside
	for i, item in items do
		if item ~= lifted and items[i - 1] ~= lifted then
			table.insert(out, slot("s-" .. tostring(i), passed + 1))
		end
		table.insert(out, rows[i])
		if item ~= lifted then
			passed += 1
		end
	end
	if items[#items] ~= lifted then
		table.insert(out, slot("s-end", passed + 1))
	end
	return out
end

-- Where a provider with several accounts would list its windows: one quiet chip saying what the line and card show
-- (`shown`: the accounts switched on, in order), and a button for the next way to show them: `all 8 accounts` with
-- `combine`; combined, `combined · 8 accounts ✕` with `by plan`; by plan, `by plan · 2 Max 20x, 1 Pro ✕` (or, when
-- not every account names its plan, `by plan · 6 with 5H, 4 without ✕`) with `all in one` (see `combined`); with
-- one picked, `only dev.ops ✕`. The ✕ chips are buttons that show every account again. The accounts are picked on
-- their rows (see `account_rows`).
function build.account_chip(settings: Settings, provider: Provider, shown: { string }): Node
	local chosen = chosen_account(settings, provider.id, provider.accounts)
	local function clear(text: string, label: string): Node
		return ui.el("button", {
			class = "oup-pick",
			actions = { click = "account=" .. provider.id .. "/" },
			attrs = { ["aria-label"] = label },
		}, {
			ui.el("span", { class = "oup-pick-t", text = text }),
			ui.node("icon", { name = "x" }),
		})
	end
	local function with_button(chip: Node, text: string, act: string, label: string): Node
		return ui.el("span", { class = "oup-picks" }, {
			chip,
			ui.el("button", {
				class = "oup-pick oup-combine",
				text = text,
				actions = { click = act .. "=" .. provider.id },
				attrs = { ["aria-label"] = label },
			}),
		})
	end
	if chosen then
		return clear("only " .. (chosen :: string), "Only " .. (chosen :: string) .. " shows: show every " .. provider.label .. " account again")
	end
	local mode = settings.account[provider.id]
	if #shown > 1 and (mode == COMBINED or mode == COMBINED_PLANS) then
		-- the groups as the line and card have them (hidden windows left out)
		local _, _, info = account_view(settings, provider.id, provider.accounts, shown_windows(settings, provider.id, provider.windows), provider.details)
		local chip = clear(if info then info.chip else "combined", provider.label .. "'s accounts show combined: show each account again")
		if mode == COMBINED then
			return with_button(chip, "by plan", "combine-plans", "Combine " .. provider.label .. "'s accounts by plan: as each account names it, else the accounts with the same windows together")
		end
		return with_button(chip, "all in one", "combine", "Combine all of " .. provider.label .. "'s accounts in one set of windows")
	end
	local text = if #shown > 1
		then string.format("all %d accounts", #shown)
		elseif #shown == 1 then "only " .. shown[1] .. " is on"
		else "every account is off"
	local chip = ui.el("span", { class = "oup-pick" }, { ui.el("span", { class = "oup-pick-t", text = text }) })
	if #shown < 2 then
		return chip
	end
	return with_button(chip, "combine", "combine", "Combine " .. provider.label .. "'s accounts: one set of windows, each window's share their average")
end

-- Under a provider with several accounts, a row per account in the line's order: its grip, name, windows (each a
-- toggle, as a provider's are) and a switch that takes it off the line and out of the card, or back. A click on
-- an account's name shows only that account; on the picked one's, every account again. The picked row's name is
-- lit and tagged `only`; the others fade (the card sums them up). Combined by plan, each row is tagged with its
-- group (`Max 20x`, or by windows `5H`, `no 5H`; see `combined`). Switched off, a row fades, its name is struck
-- through and can't be picked.
local function account_rows(settings: Settings, provider: Provider, names: { string }): Node
	local chosen = chosen_account(settings, provider.id, provider.accounts)
	local lifted = if moving and moving.kind == "account" and moving.id == provider.id then moving.name else nil
	local rows: { Node } = {}
	local tags: { [string]: string } = {}
	if chosen == nil and settings.account[provider.id] == COMBINED_PLANS then
		local _, _, info = account_view(settings, provider.id, provider.accounts, shown_windows(settings, provider.id, provider.windows), provider.details)
		tags = if info then info.tags else {}
	end
	-- an account's name: a button that picks it (or, picked, shows all again), plain text while it is off
	local function account_name(name: string, off: boolean): Node
		local text = ui.el("span", { class = "oup-aname-t", text = name })
		if off then
			return ui.el("span", { class = "oup-aname" }, { text })
		end
		local picked = chosen == name
		local children: { Node } = { text }
		if picked then
			table.insert(children, ui.el("span", { class = "oup-only", text = "only" }))
		end
		return ui.el("button", {
			class = "oup-aname",
			actions = { click = "account=" .. provider.id .. "/" .. (if picked then "" else name) },
			attrs = {
				["aria-pressed"] = if picked then "true" else "false",
				["aria-label"] = if picked then "Show every " .. provider.label .. " account again" else "Show only " .. provider.label .. " " .. name,
			},
		}, children)
	end
	-- each account's windows, in one pass over the provider's
	local by: { [string]: { Window } } = {}
	for _, window in provider.windows do
		local owner, bare = account_of(window.label, provider.accounts)
		if owner then
			local copy = table.clone(window)
			copy.account, copy.bare = owner, bare
			by[owner] = by[owner] or {}
			table.insert(by[owner], copy)
		end
	end
	for _, name in names do
		local windows = by[name] or {}
		local off = account_off(settings, provider.id, name)
		local value = provider.id .. "/" .. name
		table.insert(
			rows,
			ui.el("div", {
				key = "a-" .. name,
				class = "oup-arow",
				attrs = {
					["data-hidden"] = if off then true else nil,
					["data-off"] = if chosen and chosen ~= name then true else nil,
					["data-picked"] = if chosen == name then true else nil,
					["data-moving"] = if lifted == name then true else nil,
				},
			}, {
				grip("account/" .. value, name, lifted == name),
				account_name(name, off),
				ui.el("span", { class = "oup-sum" }, (function(): { Node }
					local nodes = left_now(settings, provider, windows)
					-- by plan, an account showing its plan pill is already tagged with its group
					local pill_says = not off and not plan_off(settings, provider.id, name) and plan_in(provider.details, name) == tags[name]
					if tags[name] and not off and not pill_says then
						table.insert(nodes, ui.el("span", { class = "oup-group", text = tags[name] }))
					end
					return nodes
				end)()),
				controls(if off then nil else plan_pill(settings, provider, name),
					ui.el("button", {
						class = "oup-switch oup-aswitch",
						actions = { click = "account-show=" .. value },
						attrs = {
							role = "switch",
							["aria-checked"] = if off then "false" else "true",
							["aria-label"] = provider.label .. " " .. name .. " on the line and in the card",
							["data-on"] = if off then nil else true,
						},
					}, { ui.el("span", { class = "oup-knob" }) })),
			})
		)
	end
	return ui.el("div", { class = "oup-accts" }, with_slots(names, rows, lifted, lifted or "", "account/" .. provider.id .. "/"))
end

local function provider_row(settings: Settings, provider: Provider, i: number): Node
	local on = table.find(settings.selected, provider.id) ~= nil
	local lifted = moving ~= nil and moving.kind == "provider" and moving.id == provider.id
	local names = accounts_in_order(provider.accounts, settings.account_order[provider.id])
	local several = #names > 1
	local children: { Node } = {
		ui.el("span", { class = "oup-who" }, {
			grip("provider/" .. provider.id, provider.label, lifted),
			ui.el("span", { class = "oup-idx", text = string.format("%02d", i) }),
			ui.el("span", { class = "oup-swatch" }),
			ui.el("span", { class = "oup-name", text = provider.label }),
		}),
		ui.el(
			"span",
			{ class = if several then "oup-sum oup-sum-pick" else "oup-sum" },
			if several then { build.account_chip(settings, provider, shown_accounts(settings, provider)) } else left_now(settings, provider, provider.windows)
		),
		controls(if several then nil else plan_pill(settings, provider, nil),
			ui.el("button", {
				class = "oup-switch",
				actions = { click = "toggle=" .. provider.id },
				attrs = {
					role = "switch",
					["aria-checked"] = if on then "true" else "false",
					["aria-label"] = provider.label .. " under Selected providers",
					["data-on"] = if on then true else nil,
				},
			}, { ui.el("span", { class = "oup-knob" }) })),
	}
	if several then
		table.insert(children, account_rows(settings, provider, names))
	end
	return ui.el("div", {
		key = "p-" .. provider.id,
		class = "oup-prow",
		attrs = {
			["data-ou-pal"] = "p-" .. pal_key(color_key(provider.id, provider.label)),
			["data-off"] = if settings.mode == "selected" and not on then true else nil,
			["data-moving"] = if lifted then true else nil,
		},
	}, children)
end

function build.providers(settings: Settings, providers: { Provider }): Node
	local rows: { Node } = {}
	local ids: { string } = {}
	local accounts = false
	for i, provider in providers do
		table.insert(rows, provider_row(settings, provider, i))
		table.insert(ids, provider.id)
		accounts = accounts or #provider.accounts > 1
	end
	local note = "Top to bottom is the line's left to right: pick a row up by its grip, then click where it goes. "
		.. "Click a window to hide or show it; the switches pick what Selected providers shows."
	if accounts then
		note ..= " With several accounts, click an account's name to show only it (again for all); its switch takes it off the line and card."
	end
	local lifted = if moving and moving.kind == "provider" then moving.id else nil
	local label = if lifted then label_of(providers, lifted :: string) else ""
	return section("providers", "Providers", note, {
		ui.el(
			"div",
			{ class = "oup-rows", attrs = { ["data-idle"] = if settings.mode ~= "selected" then true else nil } },
			with_slots(ids, rows, lifted, label, "provider/")
		),
	})
end

local function color_row(settings: Settings, provider: Provider, rules: { string }): Node
	local key = color_key(provider.id, provider.label)
	local pk = pal_key(key)
	local spec = settings.colors[key]
	local preset = preset_for(provider.id, provider.label)
	local dots: { Node } = {}
	local function dot(pal: string, name: string, act: string, on: boolean)
		table.insert(
			dots,
			ui.el("button", {
				class = "oup-dot",
				actions = { click = act },
				attrs = {
					["data-ou-pal"] = pal,
					["aria-label"] = name,
					["data-name"] = name,
					["aria-pressed"] = if on then "true" else "false",
					["data-on"] = if on then true else nil,
				},
			})
		)
	end
	table.insert(rules, palette_rule("s-" .. pk, preset))
	dot("s-" .. pk, preset.name .. " (preset)", "preset=" .. key, spec == nil)
	for _, item in NAMED do
		dot("n-" .. item.key, item.palette.name, "named=" .. key .. "/" .. item.key, spec == "named:" .. item.key)
	end
	local custom = if spec and string.sub(spec, 1, 1) == "#" then palette_of_spec(spec) else nil
	if custom then
		table.insert(rules, palette_rule("c-" .. pk, custom))
		dot("c-" .. pk, "Your " .. custom.name, "custom=" .. key, true)
	end
	-- your own colors, and back to the preset, side by side wherever the swatches wrap
	local acts: { Node } = { ui.el("button", { class = "oup-btn", text = "Custom…", actions = { click = "custom=" .. key } }) }
	if spec then
		table.insert(acts, ui.el("button", { class = "oup-btn", text = "Reset", actions = { click = "reset=" .. key } }))
	end
	table.insert(dots, ui.el("span", { class = "oup-acts" }, acts))
	return ui.el("div", { key = "c-" .. provider.id, class = "oup-crow", attrs = { ["data-ou-pal"] = "p-" .. pk } }, {
		ui.el("span", { class = "oup-chead" }, {
			ui.el("span", { class = "oup-name", text = provider.label }),
			ui.el("span", { class = "oup-cname", text = color_name(settings, provider) }),
		}),
		ui.el("div", { class = "oup-dots" }, dots),
	})
end

function build.colors(settings: Settings, providers: { Provider }, rules: { string }): Node
	local rows: { Node } = {}
	for _, provider in providers do
		table.insert(rows, color_row(settings, provider, rules))
	end
	return section("colors", "Colors", "A label's color and its bars'. Point at a swatch for its name.", rows)
end

-- Updates (update.luau), in Tern's words: what's installed and what the last check found, with Download Update
-- (and What's New, the update card) or Check for Updates, then how often the automatic check runs. "Up to date"
-- only when the last check succeeded and found nothing waiting; `warn` when it failed or can't update this copy.
local function update_status(): (string, string?, boolean)
	local version = update.version()
	local name = "omp Usage" .. (if version then " " .. version else "")
	local landing = update.landing()
	if landing then
		return "Finishing the update to " .. landing, "omp Usage reloads as soon as its files are in place", false
	end
	local pending = update.pending()
	if pending then
		local next = if pending.version and pending.version ~= version then pending.version else pending.short
		return "omp Usage " .. next .. " is available", "You have " .. (version or "an earlier version"), false
	end
	local last = update.last_checked()
	local ago = if last then span(math.max(0, os.time() - last) * 1000) .. " ago" else nil
	local outcome = update.last_outcome()
	local reason = if outcome then outcome.reason else nil
	if outcome and reason == "failed" then
		return "Couldn't check for updates", outcome.detail or "The check failed. Try again in a moment.", true
	elseif outcome and reason == "diverged" then
		return "This clone has commits of its own", outcome.detail or "Merge the upstream by hand with git pull", true
	elseif outcome and reason == "skipped" then
		return "Skipped " .. (outcome.version or "this version"), "You have " .. name .. (if ago then " · checked " .. ago else ""), false
	elseif outcome and outcome.ok and (reason == "up_to_date" or reason == "updated" or reason == "available") then
		return name .. " is up to date", if ago then "Checked " .. ago else nil, false
	end
	-- no outcome yet (or one this copy doesn't know): what's installed, and when it last checked
	return name, if ago then "Last checked " .. ago else nil, false
end

-- Alerts (alerts.luau): opt-in toasts as a window runs low, and as a saved reset's expiry comes near.
function build.alerts(): Node
	local on = alerts.enabled()
	local pills: { Node } = {}
	for _, choice in { { id = "on", label = "On" }, { id = "off", label = "Off" } } do
		local picked = (choice.id == "on") == on
		table.insert(pills, ui.el("button", {
			class = "oup-pill",
			text = choice.label,
			actions = { click = "alerts=" .. choice.id },
			attrs = { ["data-on"] = if picked then true else nil, ["aria-pressed"] = if picked then "true" else "false" },
		}))
	end
	local note = if on
		then "On: " .. ALERTS_DETAIL .. ". Each one toasts once until the window resets, in only one Tern window."
		else "Off: no toasts. The line and card still turn to warning colors at 25% and 10%."
	return section("alerts", "Alerts", nil, {
		ui.el("div", { class = "oup-urow oup-limit" }, {
			ui.el("span", { class = "oup-ulabel", text = "Toast when a window runs low" }),
			ui.el("div", { class = "oup-pills", attrs = { role = "group", ["aria-label"] = "Toast when a window runs low" } }, pills),
			ui.el("span", { class = "oup-note", text = note }),
		}),
	})
end

-- `text` as a sentence: its first letter up, a period after it.
local function sentence(text: string): string
	return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2) .. "."
end

-- One pill per choice of `list`, the one `current` names on, each sending `<act>=<id>`; and that one's detail.
function build.choices(list: { { id: string, label: string, detail: string } }, current: string, act: string): ({ Node }, string)
	local pills: { Node } = {}
	local detail = ""
	for _, choice in list do
		local on = choice.id == current
		if on then
			detail = choice.detail
		end
		table.insert(pills, ui.el("button", {
			class = "oup-pill",
			text = choice.label,
			actions = { click = act .. "=" .. choice.id },
			attrs = { ["data-on"] = if on then true else nil, ["aria-pressed"] = if on then "true" else "false" },
		}))
	end
	return pills, detail
end

-- A setting in a form (`.oup-form`): its label, then its pills (a group read out as `aria`), its note under them.
function build.field(form: { Node }, label: string, aria: string, pills: { Node }, note: string?)
	local body: { Node } = { ui.el("div", { class = "oup-pills", attrs = { role = "group", ["aria-label"] = aria } }, pills) }
	if note then
		table.insert(body, ui.el("span", { class = "oup-note", text = note }))
	end
	table.insert(form, ui.el("span", { class = "oup-flabel", text = label }))
	table.insert(form, ui.el("div", { class = "oup-fbody" }, body))
end

-- The widget as Tern draws it, from `view` (widget.luau's `preview`): its card open over the widget bar, as a hover
-- opens it, with Tern's sections (one from each heading on), rows, tabs and meters, and the widget in the bar under it
-- in `style`, its ring or bar as full as its share; faded, and saying so, while it isn't in the bar. The rows keep
-- the ids and classes widget.luau's rules paint (logos, swatches, meters in a provider's colors).
function build.widget_preview(view: WidgetView, style: string, placed: boolean, rules: { string }): Node
	local card = PANEL .. " .oup-wcard"
	local sections: { Node } = {}
	local rows: { Node } = {}
	local function close()
		if #rows > 0 then
			table.insert(sections, ui.el("div", { class = "oup-wc-sec" }, rows))
			rows = {}
		end
	end
	for _, row in view.card or {} do
		local id = row.id or ""
		local attrs = { ["data-row"] = id, ["data-wtone"] = row.tone }
		if row.tabs then
			local tabs: { Node } = {}
			for _, action in row.actions or {} do
				table.insert(tabs, ui.el("span", { class = "oup-wc-tab", text = action.label, attrs = { ["data-on"] = if action.selected then true else nil } }))
			end
			table.insert(rows, ui.el("div", { class = "oup-wc-tabs" }, tabs))
		elseif row.heading then
			close()
			local parts: { Node } = { ui.el("span", { class = "wgc-plugin-v", text = row.text or "" }) }
			if row.label then
				table.insert(parts, ui.el("span", { class = "oup-wc-meta wgc-plugin-meta", text = row.label }))
			end
			table.insert(rows, ui.el("div", { class = "wgc-plugin-row oup-wc-row oup-wc-sh", attrs = attrs }, parts))
		else
			local parts: { Node } = {}
			if row.label then
				table.insert(parts, ui.el("span", { class = "oup-wc-k", text = row.label }))
				table.insert(parts, ui.el("span", { class = "wgc-plugin-v oup-wc-v", text = row.text or "" }))
			else
				table.insert(parts, ui.el("span", { class = "wgc-plugin-v", text = row.text or "" }))
			end
			if row.actions then
				local acts: { Node } = {}
				for _, action in row.actions do
					table.insert(acts, ui.el("span", { class = "oup-wc-act", text = action.label }))
				end
				table.insert(parts, ui.el("span", { class = "oup-wc-acts" }, acts))
			end
			if row.meter then
				table.insert(parts, ui.el("div", { class = "oup-wc-meter" }, { ui.el("div", { class = "oup-wc-fill" }) }))
				-- (its paint as wide as the meter, as Tern draws it: widget.luau's percentages are the meter's)
				local share = math.clamp(row.meter :: number, 0, 1)
				table.insert(rules, string.format("%s .wgc-plugin-row[data-row='%s'] .oup-wc-fill {\n\twidth: %.1f%%;\n\tbackground-size: %.2f%% 100%%;\n}", card, id, share * 100, 100 / math.max(share, 0.01)))
			end
			table.insert(rows, ui.el("div", { class = "wgc-plugin-row oup-wc-row", attrs = attrs }, parts))
		end
	end
	close()
	local children: { Node } = {
		ui.el("div", { class = "oup-wc-head" }, {
			ui.node("icon", { name = "gauge" }),
			ui.el("span", { text = "omp Usage" }),
		}),
	}
	for _, node in sections do
		table.insert(children, node)
	end
	-- the widget in the bar: its icon, its ring or bar (empty without a share), its text
	local item: { Node } = { ui.node("icon", { name = "gauge" }) }
	local share = if view.value then math.clamp(view.value :: number, 0, 1) else 0
	if style == "ring" then
		table.insert(item, ui.el("span", { class = "oup-wi-ring" }))
		table.insert(rules, string.format("%s .oup-wi-ring {\n\tbackground-image: conic-gradient(rgb(from var(--oup-wi-arc) r g b) %.1fdeg, transparent 0deg);\n}", PANEL, share * 360))
	elseif style == "bar" then
		table.insert(item, ui.el("span", { class = "oup-wi-bar" }, { ui.el("span", { class = "oup-wi-fill" }) }))
		table.insert(rules, string.format("%s .oup-wi-fill {\n\twidth: %.1f%%;\n}", PANEL, share * 100))
	end
	if view.text ~= "" then
		table.insert(item, ui.el("span", { class = "oup-wi-text", text = view.text }))
	end
	local bar: { Node } = { ui.el("span", { class = "oup-wi", attrs = { ["data-style"] = style, ["data-wtone"] = view.tone } }, item) }
	if not placed then
		table.insert(bar, ui.el("span", { class = "oup-wbar-note", text = "Not in the widget bar" }))
	end
	return ui.el("div", { class = "oup-wstage", attrs = { ["data-off"] = if placed then nil else true } }, {
		ui.el("div", { class = "oup-wcard" }, children),
		ui.el("div", { class = "oup-wbar" }, bar),
	})
end

-- The widget bar's omp Usage widget (widget.luau, data.luau's WIDGET): its settings as a form, beside the widget as
-- they draw it (`view` from widget.luau's `preview`, in the widget bar's `style`): whether it is in the bar, what it
-- shows, which window it names and what its text says of it, its card and tabs, and what a click on it does.
function build.widget(settings: Settings, placed: boolean, view: WidgetView, style: string, rules: { string }): Node
	local form: { Node } = {}
	local function rule()
		table.insert(form, ui.el("div", { class = "oup-fsep" }))
	end
	local places = build.choices({
		{ id = "on", label = "On", detail = "" },
		{ id = "off", label = "Off", detail = "" },
	}, if placed then "on" else "off", "widget-place")
	build.field(form, "In the widget bar", "Whether the omp Usage widget is in the widget bar", places, if placed
		then "Its ring, bar or text, and its place: the bar's editor (palette › Edit widgets…)."
		else "On puts it beside the Plugin segments.")
	rule()
	local shows, shown = build.choices(SETUP.MODES, settings.widget_mode, "widget-mode")
	build.field(form, "Shows", "What the omp Usage widget shows", shows, sentence(shown))
	local names, named = build.choices(SETUP.LEADS, settings.widget_lead, "widget-lead")
	build.field(form, "Names", "Which window the omp Usage widget names", names, sentence(named))
	local parts: { Node } = {}
	for _, part in SETUP.PARTS do
		local on = settings.widget_parts[part.id]
		table.insert(parts, ui.el("button", {
			class = "oup-pill",
			text = part.label,
			actions = { click = "widget-part=" .. part.id },
			attrs = { ["data-on"] = if on then true else nil, ["aria-pressed"] = if on then "true" else "false", title = part.detail },
		}))
	end
	build.field(form, "Its text", "What the omp Usage widget's text says", parts, nil)
	rule()
	build.field(form, "Card", "How the omp Usage widget's card lists the windows", (build.choices(SETUP.CARDS, settings.widget_card, "widget-card")), nil)
	local tabs, tabbed = build.choices(SETUP.TABS, if settings.widget_tabs then "on" else "off", "widget-tabs")
	build.field(form, "Tabs", "Whether the omp Usage widget's card has a tab per provider", tabs, if settings.widget_tabs then sentence(tabbed) else nil)
	rule()
	local clicks, clicked = build.choices(SETUP.CLICKS, settings.widget_click, "widget-click")
	build.field(form, "A click", "What a click on the omp Usage widget does", clicks, sentence(clicked))
	return section("widget", "Widget", "a window of your limits in Tern's widget bar, and a card of every window", {
		ui.el("div", { class = "oup-wlay" }, {
			ui.el("div", { class = "oup-form" }, form),
			build.widget_preview(view, style, placed, rules),
		}),
	})
end

-- What a click on the widget bar's gauge opens (see data.luau's USAGE_OPENS), and what the gauge shows.
function build.widget_bar(settings: Settings): Node
	local pills, detail = build.choices(USAGE_OPENS, settings.usage_opens, "usage-opens")
	local form: { Node } = {}
	build.field(form, "A click opens", "What a click on the widget bar's gauge opens", pills, sentence(detail))
	return section("widget-bar", "Gauge", "in the widget bar's Plugin segments (palette › Edit widgets…): a warning like Claude 1.4× pace while a window runs ahead, unless Show pace is Off", {
		ui.el("div", { class = "oup-form" }, form),
	})
end

function build.updates(): Node
	local current = update.interval()
	local pills: { Node } = {}
	for _, interval in update.INTERVALS do
		local on = interval.id == current.id
		table.insert(pills, ui.el("button", {
			class = "oup-pill",
			text = interval.label,
			actions = { click = "update-every=" .. interval.id },
			attrs = { ["data-on"] = if on then true else nil, ["aria-pressed"] = if on then "true" else "false" },
		}))
	end
	local title, sub, warn = update_status()
	local say: { Node } = { ui.el("span", { class = "oup-utitle", text = title }) }
	if sub then
		table.insert(say, ui.el("span", { class = "oup-usub", text = sub }))
	end
	local buttons: { Node }
	if update.pending() then
		buttons = {
			ui.el("button", { class = "oup-btn oup-primary", text = "Download Update", actions = { click = "update-download" } }),
			ui.el("button", { class = "oup-btn", text = "What's New", actions = { click = "update-check" } }),
		}
	else
		buttons = { ui.el("button", { class = "oup-btn", text = "Check for Updates", actions = { click = "update-check" } }) }
	end
	return section("updates", "Updates", nil, {
		ui.el("div", { class = "oup-ustat", attrs = { ["data-ready"] = if update.pending() then true else nil, ["data-warn"] = if warn then true else nil } }, {
			ui.el("span", { class = "oup-say" }, say),
			ui.el("span", { class = "oup-acts" }, buttons),
		}),
		ui.el("div", { class = "oup-urow" }, {
			ui.el("span", { class = "oup-ulabel", text = "Check automatically" }),
			ui.el("div", { class = "oup-pills", attrs = { role = "group", ["aria-label"] = "How often omp Usage checks for updates" } }, pills),
		}),
	})
end

-- The tabs over the sections (see TABS), `current` pressed; Alerts & updates with a dot while an update waits.
function build.tabs(current: string): Node
	local tabs: { Node } = {}
	for _, tab in TABS do
		local on = tab.id == current
		table.insert(tabs, ui.el("button", {
			key = "tab-" .. tab.id,
			class = "oup-tab",
			text = tab.label,
			actions = { click = "tab=" .. tab.id },
			attrs = {
				role = "tab",
				["data-on"] = if on then true else nil,
				["aria-selected"] = if on then "true" else "false",
				["data-dot"] = if tab.id == "alerts" and update.pending() then true else nil,
			},
		}))
	end
	return ui.el("div", { key = "tabs", class = "oup-tabbar" }, {
		ui.el("div", { class = "oup-tabs", attrs = { role = "tablist", ["aria-label"] = "omp Usage settings" } }, tabs),
	})
end

local function panel_dock(keys: string?): Node
	local children: { Node } = {
		ui.node("icon", { name = "check" }),
		ui.el("span", { text = "Changes apply at once" }),
	}
	if keys then
		local caps: { Node } = {}
		for key in string.gmatch(keys :: string, "[^+ ]+") do
			table.insert(caps, ui.el("span", { class = "oup-key", text = key }))
		end
		table.insert(children, ui.el("span", { class = "oup-sep" }))
		table.insert(children, ui.el("span", { class = "oup-hint" }, {
			ui.el("span", { class = "oup-keys" }, caps),
			ui.el("span", { text = "opens this panel" }),
		}))
	end
	local keys_of_details = details_shortcut()
	table.insert(children, ui.el("span", { class = "oup-grow" }))
	table.insert(children, ui.button("Quota details", {
		icon = "gauge",
		variant = "quiet",
		title = if keys_of_details then "Open the quota details (" .. keys_of_details .. ")" else "Open the quota details",
		actions = { click = "details" },
	}))
	-- (as the quota details' own Close: a canvas has no close button of its own)
	table.insert(children, ui.button("Close", { variant = "quiet", title = "Close the settings", actions = { click = "close" } }))
	return ui.el("div", { role = DOCK_ROLE }, children)
end

-- What the panel shows now: the settings, the providers in order, the line it previews (the last pane's, drawn
-- with these settings), the cache it came from and the shortcut; `sig` changes whenever any of it does.
-- `tab`: the tab shown; `placed`: whether the omp Usage widget is in the widget bar; on the Widget tab, the model the
-- widget follows (`widget_model`), the style the bar draws it in (`widget_style`) and whether an omp pane fed that
-- model (`widget_followed`).
type PanelState = {
	tab: string,
	settings: Settings,
	providers: { Provider },
	preview: Model,
	cache: Cache?,
	keys: string?,
	placed: boolean,
	widget_model: Model?,
	widget_style: string,
	widget_followed: boolean,
	sig: string,
}

local function panel_state(cx: WindowCx, settings: Settings, cache: Cache?): PanelState
	local providers = ordered(offered_providers(cache), settings.order)
	local dock = last_dock() or NO_DOCK
	local preview = build_model(settings, dock, cache)
	local keys = shortcut(cx)
	local placed = widget.placed(cx)
	local widget_model: Model? = nil
	local widget_style = "ring"
	if panel_tab == "widget" then
		widget_model = widget.model_for(settings, dock, cache, preview)
		widget_style = widget.style(cx)
	end
	local parts: { string } = {
		panel_tab,
		settings.mode,
		table.concat(settings.selected, ","),
		table.concat(settings.order, ","),
		colors_key(settings),
		hidden_key(settings),
		keys or "",
		details_shortcut() or "",
		tostring(settings.card_rows),
		settings.backdrop,
		settings.usage_opens,
		settings.pace,
		tostring(settings.pace_bars),
		tostring(settings.time_bars),
		tostring(alerts.enabled()),
		settings.metric,
		display_key(settings),
		settings.widget_mode,
		settings.widget_lead,
		tostring(settings.widget_parts.provider) .. tostring(settings.widget_parts.window) .. tostring(settings.widget_parts.share),
		settings.widget_card,
		tostring(settings.widget_tabs),
		settings.widget_click,
		tostring(placed),
		if widget_model then (widget_model :: Model).signature .. "\n" .. widget_style .. "\n" .. tostring(dock.seen) else "\0",
		update.interval().id,
		(function(): string
			local title, sub = update_status()
			return title .. "|" .. (sub or "")
		end)(),
	}
	for _, provider in providers do
		local windows: { string } = {}
		for _, window in provider.windows do
			table.insert(windows, window.label .. ":" .. data.pct_text(window))
		end
		local accounts = table.concat(accounts_in_order(provider.accounts, settings.account_order[provider.id]), ",")
		local off = table.concat(settings.account_hidden[provider.id] or {}, ",")
		local plans: { string } = {}
		for _, detail in (provider.details or {}) :: { data.Detail } do
			if detail.kind == "plan" then
				table.insert(plans, (detail.account or "") .. "=" .. (detail.value or ""))
			end
		end
		local plans_off = table.concat(settings.plan_hidden[provider.id] or {}, ",")
		table.insert(
			parts,
			table.concat({ provider.id, provider.label, provider.line, table.concat(windows, ","), accounts, settings.account[provider.id] or "", off, table.concat(plans, ","), plans_off }, "|")
		)
	end
	table.insert(parts, if moving then moving.kind .. ":" .. moving.id .. ":" .. (moving.name or "") else "")
	table.insert(parts, preview.signature)
	return {
		tab = panel_tab,
		settings = settings,
		providers = providers,
		preview = preview,
		cache = cache,
		keys = keys,
		placed = placed,
		widget_model = widget_model,
		widget_style = widget_style,
		widget_followed = dock.seen,
		sig = table.concat(parts, "\n"),
	}
end

-- The panel's view, its bottom bar and its sheet.
local function panel_parts(state: PanelState): (Node, Node, string)
	local rules: { string } = { PANEL_CSS, NAMED_CSS, build.samples_css }
	-- Motion Reduced: switches and rings change at once here too
	if state.settings.motion == "reduced" then
		table.insert(rules, PANEL .. " *,\n" .. PANEL_DOCK .. " * {\n\ttransition: none !important;\n}")
	end
	-- every provider's name as wide as the longest, so their windows start in one column (12.5px mono: 7.5px a glyph)
	local longest, longest_account = 0, 0
	for _, provider in state.providers do
		local pal = "p-" .. pal_key(color_key(provider.id, provider.label))
		table.insert(rules, palette_rule(pal, palette_for(state.settings, provider.id, provider.label)))
		longest = math.max(longest, utf8.len(provider.label) or #provider.label)
		for _, name in provider.accounts do
			longest_account = math.max(longest_account, utf8.len(name) or #name)
		end
	end
	table.insert(rules, string.format("%s .oup-prow > .oup-who > .oup-name {\n\tflex: none;\n\tmin-width: %spx;\n}", PANEL, tostring(longest * 7.5)))
	-- every account's name column as wide as the longest name (11.5px mono: 6.9px a glyph, and its 12px padding), up
	-- to 172px, so the windows start in one column and leave the plan and switch room on one line
	if longest_account > 0 then
		table.insert(rules, string.format("%s .oup-arow > .oup-aname {\n\tflex-basis: %spx;\n}", PANEL, tostring(math.min(172, math.ceil(longest_account * 6.9 + 12)))))
	end
	-- the tab's sections: the line's (its preview with the card's and the line's settings under it), the providers'
	-- (under the same preview, so a change shows at once), the widget bar's, and the rest
	local sections: { Node } = { build.tabs(state.tab) }
	local hint = settings_hint(state.keys)
	if state.tab == "line" then
		table.insert(sections, build.preview(state.settings, state.preview, rules, hint, state.providers, state.cache, true))
		table.insert(sections, build.display(state.settings))
		table.insert(sections, build.show(state.settings, state.providers))
	elseif state.tab == "providers" then
		table.insert(sections, build.preview(state.settings, state.preview, rules, hint, state.providers, state.cache, false))
		table.insert(sections, build.providers(state.settings, state.providers))
		table.insert(sections, build.colors(state.settings, state.providers, rules))
	elseif state.tab == "widget" then
		local view, css = widget.preview(state.widget_model or state.preview, state.settings, PANEL .. " .oup-wcard", state.widget_style, state.widget_followed)
		table.insert(rules, css)
		table.insert(sections, build.widget(state.settings, state.placed, view, state.widget_style, rules))
		table.insert(sections, build.widget_bar(state.settings))
	else
		table.insert(sections, build.alerts())
		table.insert(sections, build.updates())
	end
	return ui.el("div", { role = PANEL_ROLE }, sections), panel_dock(state.keys), table.concat(rules, "\n")
end

local panel_sig: string? = nil
-- While an update lands (update.luau), the panel shows an Updating… view instead and isn't redrawn.
local panel_paused = false
local panel_css: string? = nil

local function install_panel(css: string)
	if css ~= panel_css then
		panel_css = css
		tern.css(PANEL_SHEET, css)
	end
end

-- A drawing `sync_panel` scheduled and hasn't run yet; `flush_panel` runs it at once.
local pending_draw: ((cx: WindowCx) -> ())? = nil

-- Redraws the panel if what it shows changed (or `force`), from the poll's settings and cache when it has them.
-- The drawing (the view, its sheet and the update, ~10 ms) runs in a call of its own, so a poll that also drew
-- the line stays well inside its budget.
sync_panel = function(cx: WindowCx, force: boolean, settings: Settings?, cache: Cache?)
	local pane = panel_pane
	if pane == nil or panel_paused then
		return
	end
	local state = if settings then panel_state(cx, settings, cache) else panel_state(cx, load_settings(), read_cache(now_ms()))
	if state.sig == panel_sig and not force then
		return
	end
	panel_sig = state.sig
	local function draw(later: WindowCx)
		if pending_draw ~= draw then
			return -- drawn already, or a newer drawing replaced this one
		end
		pending_draw = nil
		if panel_pane ~= pane then
			return -- closed or replaced
		end
		local view, dock, css = panel_parts(state)
		install_panel(css)
		local ok = pcall(function()
			later.canvas:set(pane :: number, { view = view, dock = dock })
		end)
		if not ok then
			-- The next poll draws it again (`pane_closed` forgets a panel closed meanwhile): a drawing scheduled as it
			-- opens, by the focus it takes, can run before Tern has made its pane a canvas.
			panel_sig = nil
		end
	end
	pending_draw = draw
	tern.timer(0, function(later: WindowCx?)
		if later then
			draw(later)
		end
	end)
end

-- Draws a scheduled panel drawing now. Tern runs a timer set in an event handler (a click in the panel, a picker's
-- answer) only at the plugin's next poll, up to a second later, so a choice made there draws at once instead.
flush_panel = function(cx: WindowCx)
	local draw = pending_draw
	if draw then
		draw(cx)
	end
end

-- An update about to land, announced by any window: the plugin's sheets go away while Tern reloads it, so the
-- panel shows only Tern-styled nodes until then. The reloaded plugin draws the panel afresh (the reload timer
-- below); an update that failed brings the panel back here.
local function watch_update(cx: WindowCx?)
	tern.timer(1000, watch_update)
	local pane = panel_pane
	-- no panel to pause or bring back: nothing to ask
	if cx == nil or (pane == nil and not panel_paused) then
		return
	end
	local name = update.applying()
	if name and pane and not panel_paused then
		panel_paused = true
		panel_sig = nil
		pcall(function()
			cx.canvas:set(pane :: number, {
				view = ui.col({
					ui.card({ ui.span("Updating omp Usage to " .. name, "strong") }, {
						ui.progress(nil, "Downloading the update and reloading the plugin"),
					}, { icon = "download" }),
				}),
				dock = ui.text(ui.span("The settings come back as soon as it reloads", "muted")),
			})
		end)
	elseif name == nil and panel_paused then
		panel_paused = false
		sync_panel(cx, true)
	end
end
tern.timer(1000, watch_update)

-- This plugin's panel in this window, if one is open.
local function find_panel(cx: WindowCx): number?
	local ok, list = pcall(function(): any
		return cx.canvas:list()
	end)
	if ok and type(list) == "table" then
		for _, info in list do
			if info.owner == tern.plugin.id and info.title == PANEL_TITLE then
				return info.pane
			end
		end
	end
	return nil
end

-- Opens the panel, or shows the one open, on tab `tab` (a tab's id: the Widget tab from the widget's card), else on
-- the tab it showed last; a new one, on the tab last picked in any window.
local function open_panel(cx: WindowCx, tab: string?)
	local picked = tab_of(tab)
	if picked and picked ~= panel_tab then
		panel_tab = picked :: string
		store.set(KV_TAB, panel_tab)
	end
	local pane = find_panel(cx)
	if pane then
		panel_pane = pane
		sync_panel(cx, true)
		cx.layout:focus(pane :: number)
		return
	end
	if picked == nil then
		panel_tab = tab_of(store.get(KV_TAB)) or panel_tab
	end
	local state = panel_state(cx, load_settings(), read_cache(now_ms()))
	local view, dock, css = panel_parts(state)
	install_panel(css)
	local opened, err = cx.canvas:open({ title = PANEL_TITLE, about = PANEL_ABOUT, view = view, dock = dock, how = "beside" })
	if opened == nil then
		cx:toast("error", "The omp Usage settings didn't open", err)
		return
	end
	panel_pane = opened
	panel_sig = state.sig
end

tern.on("canvas_action", function(ev: CanvasAction, cx: WindowCx): boolean
	if ev.title == detail_view.title and ev.act == "settings" then
		detail_view.close(cx, ev.pane)
		open_panel(cx)
		return true
	end
	if ev.title == PANEL_TITLE and ev.act == "close" then
		cx.layout:close(ev.pane)
		panel_pane, panel_sig, moving = nil, nil, nil
		return true
	end
	-- Quota details in the bottom bar: the details take the panel's place, as their Settings button gives it back.
	if ev.title == PANEL_TITLE and ev.act == "details" then
		cx.layout:close(ev.pane)
		panel_pane, panel_sig, moving = nil, nil, nil
		open_details(cx)
		return true
	end
	if ev.title ~= nil and ev.title ~= PANEL_TITLE then
		return false
	end
	panel_pane = ev.pane
	local act, value = ev.act, ev.value or ""
	-- What was picked up to move: a grab picks up (or puts back), a place puts it there, anything else puts it back.
	local lifted = moving
	moving = nil
	if act == "grab" then
		local id, name = string.match(value, "^account/([^/]+)/(.+)$")
		local picked: Moving? = if id and name then { kind = "account", id = id, name = name } else nil
		local provider = string.match(value, "^provider/(.+)$")
		if picked == nil and provider then
			picked = { kind = "provider", id = provider }
		end
		if picked == nil then
			moving = lifted
			return false
		end
		local again = lifted ~= nil and lifted.kind == picked.kind and lifted.id == picked.id and lifted.name == picked.name
		moving = if again then nil else picked
	elseif act == "place" then
		local kind, at = string.match(value, "^(%a+)/.-(%d+)$")
		local slot = tonumber(at)
		if lifted == nil or kind ~= lifted.kind or slot == nil then
			return false
		end
		if lifted.kind == "provider" then
			move_provider(lifted.id, slot :: number)
		elseif lifted.name then
			move_account(lifted.id, lifted.name :: string, slot :: number)
		end
	elseif act == "mode" then
		if value ~= "current" and value ~= "all" and value ~= "selected" then
			return false
		end
		store.set(KV_MODE, value)
	elseif act == "toggle" then
		store.set(KV_SELECTED, toggled(load_settings().selected, value))
		store.set(KV_MODE, "selected") -- switching a provider is choosing which to show
	elseif act == "window" then
		local id, label = string.match(value, "^([^/]+)/(.+)$")
		if id == nil or label == nil then
			return false
		end
		toggle_window(id, label)
	elseif act == "account" then
		local id, name = string.match(value, "^([^/]+)/(.*)$")
		if id == nil or name == nil then
			return false
		end
		choose_account(id, name)
	elseif act == "combine" then
		choose_account(value, COMBINED)
	elseif act == "combine-plans" then
		choose_account(value, COMBINED_PLANS)
	elseif act == "plan" then
		local id, name = string.match(value, "^([^/]+)/(.*)$")
		if id == nil or name == nil then
			return false
		end
		toggle_plan(id, name)
	elseif act == "display-part" then
		if not pickers.toggle_part(value) then
			return false
		end
	elseif act == "display-style" or act == "display-blocks" or act == "display-metric" or act == "display-credits" or act == "display-place" or act == "display-align" or act == "display-motion" then
		-- not `place`: that one drops a provider or account picked up to move
		local lists: { [string]: { list: { any }, key: string } } = {
			["display-style"] = { list = STYLES, key = KV_STYLE },
			["display-blocks"] = { list = data.BLOCKS.CHOICES, key = data.BLOCKS.KV },
			["display-metric"] = { list = METRICS, key = KV_METRIC },
			["display-credits"] = { list = data.credits.CHOICES, key = data.credits.KV },
			["display-place"] = { list = PLACES, key = KV_PLACE },
			["display-align"] = { list = ALIGNS, key = KV_ALIGN },
			["display-motion"] = { list = data.MOTIONS, key = data.KV_MOTION },
		}
		local list, key = lists[act].list, lists[act].key
		local known = false
		for _, choice in list do
			known = known or choice.id == value
		end
		if not known then
			return false
		end
		store.set(key, value)
	elseif act == "usage-opens" then
		local known = false
		for _, choice in USAGE_OPENS do
			known = known or choice.id == value
		end
		if not known then
			return false
		end
		store.set(KV_USAGE_OPENS, value)
	elseif act == "tab" then
		local picked = tab_of(value)
		if picked == nil then
			return false
		end
		panel_tab = picked :: string
		store.set(KV_TAB, panel_tab)
	elseif act == "widget-place" then
		if value ~= "on" and value ~= "off" then
			return false
		end
		local ok, err = widget.place(cx, value == "on")
		if not ok then
			cx:toast("error", "The widget bar didn't change", err)
		end
	elseif act == "widget-part" then
		if not pickers.toggle_widget_part(value) then
			return false
		end
	elseif act == "widget-mode" or act == "widget-lead" or act == "widget-card" or act == "widget-tabs" or act == "widget-click" then
		local lists: { [string]: { list: { any }, key: string } } = {
			["widget-mode"] = { list = SETUP.MODES, key = SETUP.KV_MODE },
			["widget-lead"] = { list = SETUP.LEADS, key = SETUP.KV_LEAD },
			["widget-card"] = { list = SETUP.CARDS, key = SETUP.KV_CARD },
			["widget-tabs"] = { list = SETUP.TABS, key = SETUP.KV_TABS },
			["widget-click"] = { list = SETUP.CLICKS, key = SETUP.KV_CLICK },
		}
		local list, key = lists[act].list, lists[act].key
		local known = false
		for _, choice in list do
			known = known or choice.id == value
		end
		if not known then
			return false
		end
		-- the tabs are stored as a switch
		store.set(key, if act == "widget-tabs" then value == "on" else value)
	elseif act == "pace" then
		local known = false
		for _, choice in PACES do
			known = known or choice.id == value
		end
		if not known then
			return false
		end
		store.set(KV_PACE, value)
	elseif act == "pace-bars" or act == "time-bars" then
		if value ~= "on" and value ~= "off" then
			return false
		end
		store.set(if act == "time-bars" then data.KV_TIME_BARS else data.KV_PACE_BARS, value == "on")
	elseif act == "alerts" then
		if value ~= "on" and value ~= "off" then
			return false
		end
		alerts.set_enabled(value == "on")
	elseif act == "backdrop" then
		local known = false
		for _, choice in BACKDROPS do
			known = known or choice.id == value
		end
		if not known then
			return false
		end
		store.set(KV_BACKDROP, value)
	elseif act == "card-fill" then
		local known = false
		for _, choice in CARD_FILL.CHOICES do
			known = known or choice.id == value
		end
		if not known then
			return false
		end
		store.set(CARD_FILL.KV, value)
		if value == "custom" and load_settings().card_color == nil then
			after_change(cx)
			prompt_card_color(cx)
			return true
		end
	elseif act == "card-color" then
		prompt_card_color(cx)
		return true
	elseif act == "card-opacity" then
		local opacity = tonumber(value)
		if opacity == nil or not table.find(CARD_FILL.OPACITIES, opacity) then
			return false
		end
		store.set(CARD_FILL.KV_OPACITY, opacity)
	elseif act == "card-rows" then
		local rows = tonumber(value)
		if rows == nil or not table.find(CARD_ROWS, rows) then
			return false
		end
		store.set(KV_CARD_ROWS, rows)
	elseif act == "account-show" then
		local id, name = string.match(value, "^([^/]+)/(.+)$")
		if id == nil or name == nil then
			return false
		end
		toggle_account(id, name)
	elseif act == "named" then
		local key, name = string.match(value, "^(.*)/([^/]+)$")
		if key == nil or name == nil or named_palette(name) == nil then
			return false
		end
		save_color(key, "named:" .. name)
	elseif act == "preset" or act == "reset" then
		save_color(value, nil)
	elseif act == "custom" then
		prompt_color(cx, value, label_of(store.providers(), value))
		return true
	elseif act == "update-check" then
		update.check(cx, true)
		return true
	elseif act == "update-every" then
		update.set_interval(cx, value)
	elseif act == "update-download" then
		update.download(cx)
		return true
	else
		moving = lifted
		return false
	end
	after_change(cx)
	return true
end)

tern.on("pane_closed", function(ev: { pane: number }, _cx: WindowCx)
	if ev.pane == panel_pane then
		panel_pane = nil
		panel_sig = nil
		moving = nil
	end
end)

-- A reload finds the panel Tern kept, and draws it (its sheet went with the reload), once the first poll is done.
tern.timer(600, function(cx: WindowCx?)
	if cx then
		panel_pane = find_panel(cx)
		if panel_pane then
			sync_panel(cx, true)
		end
	end
end)

-- The panel's pane while it is open, for window.luau's `refresh`.
local function pane(): number?
	return panel_pane
end

return {
	init = init,
	pane = pane,
	sync_panel = sync_panel,
	flush_panel = flush_panel,
	open_panel = open_panel,
}
