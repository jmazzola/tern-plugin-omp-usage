--!strict
-- omp Usage's widget for Tern's widget bar, `omp-usage/usage`, beside the Plugin segments gauge (window.luau's
-- STATUS). The user places it from the bar's editor (palette › Edit widgets…) or the panel's Widget section, and sets
-- it up there (data.luau's WIDGET). Tern draws its card from rows, and Tern 0.9.61 gave those headings, tabs and
-- meters, so the card can say what the line's hover card says.
--
-- The widget names a window of what it shows (the line's Show, or one of its own): the line's lead (the focused
-- agent's provider, else the first shown, and its first window that hasn't reset), or the one with the least left.
-- Its text is that window's provider, label and share, each of which can be off; Tern draws a ring or a bar filled to
-- its share as Display's Shares says it, amber at 25% left and red at 10% as on the line. Its card is the hover card's
-- rows (render.luau's `card`, in its "widget" form, or "widget-compact": a row per window) in Tern's grammar: the title
-- (a provider alone on the card), each provider or account a heading with its logo and plan, each window its name and
-- share over a meter in its provider's colors, and in full what the hover card says under a window (its reset, pace,
-- saved resets, notes) as rows of text. While it shows two to five providers whose names fit across the card, tabs can
-- show them one at a time. The last row says what it shows and opens the quota details or the settings panel's
-- Widget tab. Card height limits the card as it does the hover card, short of the 32 rows Tern keeps. A click shows
-- the card, or opens the panel or the details.
--
-- `render` is a chrome formatter (pure, 4 ms): it returns what `show` last built, from the model the window's poll
-- gives it. That builds only while the widget is placed (Tern's `widgets` setting), and only when what it shows
-- changed. The card's colors and logos are a sheet of the widget's own (`SHEET`), each by its row's id.
local data = require("./data")
local render = require("./render")
local detail_view = require("./details")

type Cache = data.Cache
type Dock = data.Dock
type Model = data.Model
type Group = data.Group
type Settings = data.Settings
type Window = data.Window
type Row = detail_view.Row

local ID = "usage"
local WIDGET = tern.plugin.id .. "/" .. ID
local SCOPE = ".wgc[data-widget='" .. WIDGET .. "']"
local SHEET = "widget"
local SETUP = data.WIDGET
-- The style the widget had when the settings took it out of the bar, for when they put it back.
local KV_STYLE = "omp-usage.widget-style"
-- Tern keeps a card's first 32 rows: the tabs and the last row leave 30 for the hover card's.
local MOST_ROWS = 30
-- Tabs for two to five providers: a tabs row holds six buttons, All and five. Tern sizes each tab to its label and
-- lets the row run past the card's 272px, cutting the last ones off, so they show only while they fit: about 7px a
-- character and 18px a tab.
local MOST_TABS = 5
local TABS_PX = 272
local TAB_PX = 18
local TAB_CHAR_PX = 7
-- A row's text and label, and a button's, as long as Tern takes them.
local MOST_TEXT = 200
local MOST_BUTTON = 64

-- A heading's logo before its name, as the quota details head an account; without a logo, a swatch of its
-- provider's colors. A window's meter in its provider's colors while its share is fine (Tern tints a low one
-- itself). A row in a provider's color, as the hover card has it (a saved reset). Colors go through relative colors:
-- Tern drops a gradient stop whose `var()` holds `light-dark()`. Each rule takes the card, the attribute that holds
-- a row's id there (Tern's card: `data-id`; the settings panel's preview: `data-row`) and the id.
local LOGO = [[%s .wgc-plugin-row[%s='%s'] .wgc-plugin-v::before {
	content: "";
	display: inline-block;
	width: 12px;
	height: 12px;
	margin-right: 6px;
	vertical-align: -2px;
	background-image: %s;
	background-size: 12px 12px;
	background-repeat: no-repeat;
}]]
local SWATCH = [[%s .wgc-plugin-row[%s='%s'] .wgc-plugin-v::before {
	content: "";
	display: inline-block;
	width: 10px;
	height: 6px;
	margin-right: 6px;
	vertical-align: 1px;
	border-radius: 3px;
	background-image: linear-gradient(90deg, rgb(from var(--ou-g%d-a) r g b), rgb(from var(--ou-g%d-b) r g b));
}]]
local FILL = [[%s .wgc-plugin-row[%s='%s'] {
	--wgc-fill: linear-gradient(90deg, rgb(from %s r g b), rgb(from %s r g b));
}]]
local INK = [[%s .wgc-plugin-row[%s='%s'] .wgc-plugin-v {
	color: rgb(from %s r g b);
}]]
-- A window's forecast on its meter (details.luau's Going), as the hover card draws it. Tern draws the fill as wide
-- as the meter and cuts it to the share, so with shares left the fill's own paint is strong up to what stays at
-- the reset and paler after it, up to its end in full color, where the window stands now (KEPT: its two colors, where
-- what stays ends, what goes, where the end starts); a low window's too, whose tint is Tern's otherwise. With shares
-- used, what goes is paler over the track after the fill (REACH).
local KEPT = [[%s .wgc-plugin-row[%s='%s'], %s .wgc-plugin-row[%s='%s'] .wgc-plugin-meter {
	--wgc-fill: linear-gradient(90deg, %s, %s %.2f%%, %s %.2f%%, %s %.2f%%, %s %.2f%%);
}]]
local REACH = [[%s .wgc-plugin-row[%s='%s'] :is(.wgc-plugin-meter, .oup-wc-meter)::before {
	content: "";
	position: absolute;
	top: 0;
	bottom: 0;
	left: %.2f%%;
	width: %.2f%%;
	background-color: %s;
}]]
-- Where a window's time stands on its meter (Time on bars), as the hover card draws it: a line across it.
local MARK = [[%s .wgc-plugin-row[%s='%s'] :is(.wgc-plugin-meter, .oup-wc-meter) {
	overflow: visible;
}
%s .wgc-plugin-row[%s='%s'] :is(.wgc-plugin-meter, .oup-wc-meter)::after {
	content: "";
	position: absolute;
	top: -3px;
	bottom: -3px;
	left: calc(%.2f%% - 1px);
	width: 2px;
	border-radius: 1px;
	background-color: var(--t1);
}]]
-- A reset with its window's time in words at the row's right end: all of it as quiet as a row of text.
local DAY = [[%s .wgc-plugin-row[%s='%s'] > :is(.wgc-k, .oup-wc-k) {
	flex: none;
	max-width: none;
	color: var(--t4);
}]]
-- A heading's label (at its right) in a color of its own: a provider summed up on its heading, its windows there.
local META = [[%s .wgc-plugin-row[%s='%s'] .wgc-plugin-meta {
	color: %s;
}]]

local M = {}

-- What the poll last gave `show`, and what was built from it: the model the widget shows (the line's, or its own,
-- built from `own_input`), the tab the card shows (a provider's key; nil: All), the provider each tab's button stands
-- for, what the view was built from, the view `render` returns and the sheet.
local shown_model: Model? = nil
local shown_settings: Settings? = nil
local own_model: Model? = nil
local own_input: string? = nil
local tab: string? = nil
local tab_keys: { [string]: string } = {}
local built: string? = nil
local view: WidgetView? = nil
local installed: string? = nil
-- The style the bar draws it in (the text style has no ring or bar to stand alone: see `headline`), and whether an
-- omp pane fed what it shows (without one, Current model has no model to follow, and the card says so).
local shown_style = "ring"
local shown_followed = true
-- What the card's last row opens, and the settings as one string (window.luau's), which `init` hands over.
local open: { details: (WindowCx) -> (), settings: (WindowCx) -> () }? = nil
local stamp: (Settings) -> string = function(_settings: Settings): string
	return ""
end
-- When a failed build was last said in Tern's log: at most once a minute.
local warned = -math.huge

-- `text` cut to `most` characters, its last one an ellipsis, as Tern takes no longer.
local function clip(text: string, most: number): string
	local length = utf8.len(text)
	if length == nil or (length :: number) <= most then
		return text
	end
	return string.sub(text, 1, (utf8.offset(text, most) :: number) - 1) .. "…"
end

-- The label of choice `id` in `list` (data.luau's WIDGET lists), else the list's first.
local function label_in(list: { { id: string, label: string, detail: string } }, id: string): string
	for _, choice in list do
		if choice.id == id then
			return choice.label
		end
	end
	return list[1].label
end

-- The Show the widget follows: the line's, or its own.
local function mode_of(settings: Settings): string
	return if settings.widget_mode == "line" then settings.mode else settings.widget_mode
end

-- A row's tone in Tern's card, from the color the hover card gives it: the line's warning colors and its muted
-- ones; nil for its ink and for a provider's colors (the sheet paints those).
local function tone_of(color: string?): string?
	if color == "var(--oc-win-warn)" or color == "var(--oc-warn)" then
		return "warn"
	elseif color == "var(--oc-win-bad)" or color == "var(--bad)" then
		return "error"
	elseif color == "var(--oc-mute)" or color == "var(--oc-hint)" then
		return "muted"
	end
	return nil
end

-- The provider whose colors `color` is (its place among the card's providers, `--ou-g<N>-a|b`), if it is one's.
local function group_of(color: string?): number?
	local place = if color then string.match(color, "^var%(%-%-ou%-g(%d+)%-[ab]%)$") else nil
	return if place then tonumber(place) else nil
end

-- Tern's rows for the hover card's `rows` (`groups`: how many providers they show; `logos`: each one's logo, by its
-- place), and the rules that paint them in the card at `scope`, whose rows hold their ids in `attr`; a row's id is
-- its place among `rows`.
local function rows_of(rows: { Row }, groups: number, logos: { [number]: string }, scope: string, attr: string): ({ WidgetCardRow }, { string })
	local out: { WidgetCardRow } = {}
	local rules: { string } = {}
	local function heading(id: string, place: number?)
		if place == nil then
			return
		end
		local image = logos[place :: number]
		if image then
			table.insert(rules, string.format(LOGO, scope, attr, id, image))
		else
			table.insert(rules, string.format(SWATCH, scope, attr, id, place :: number, place :: number))
		end
	end
	local function ink(id: string, color: string)
		if group_of(color) then
			table.insert(rules, string.format(INK, scope, attr, id, color))
		end
	end
	for i, row in rows do
		local id = "r" .. tostring(i)
		local text = clip((string.gsub(row.text, "^%s+", "")), MOST_TEXT)
		local tone = tone_of(row.color)
		if i == 1 then
			-- The title heads a provider alone on the card, its plan beside it. Over several providers, which have
			-- headings of their own, it says something only when it says how old all their numbers are.
			if groups == 1 then
				table.insert(out, { id = id, heading = true, text = text, label = row.badge, tone = tone })
				heading(id, 1)
			elseif tone == "warn" then
				table.insert(out, { id = id, text = text, tone = tone })
			end
		elseif row.sum then
			-- a provider summed up on one row (`Gemini · 5H 74% · 7D 66%`): its heading, its windows at its right, in
			-- its colors or a low one's tone (Tern's tone would tint the provider's name)
			local name, rest = string.match(text, "^(.-) · (.+)$")
			table.insert(out, { id = id, heading = true, text = name or text, label = rest })
			heading(id, row.sum)
			local paint = if tone == "warn" then "var(--warn-ink, var(--warn))"
				elseif tone == "error" then "var(--bad-ink, var(--bad))"
				elseif group_of(row.color) then "rgb(from " .. row.color .. " r g b)"
				else nil
			if paint then
				table.insert(rules, string.format(META, scope, attr, id, paint :: string))
			end
		elseif row.heading and row.a then
			table.insert(out, { id = id, heading = true, text = text, label = row.badge })
			heading(id, group_of(row.a))
		elseif row.heading then
			-- an account summed up on one row: `Claude bob · 5H 40% · 7D 17%`
			local name, rest = string.match(text, "^(.-) · (.+)$")
			table.insert(out, { id = id, label = name, text = rest or text, tone = tone })
			ink(id, row.color)
		elseif row.right then
			table.insert(out, { id = id, label = text, text = row.right, meter = row.share, tone = tone })
			local going = row.going
			local pale = if going then string.format("rgb(from %s r g b / %d%%)", going.ink, going.pale) else ""
			if going and not going.over and row.a then
				-- (a low window's fill in the tint Tern gives it)
				local a = string.format("rgb(from %s r g b)", if tone == "warn" then "var(--warn-mark, var(--warn))" elseif tone == "error" then "var(--bad)" else row.a :: string)
				local b = if tone then a else string.format("rgb(from %s r g b)", row.b or row.a :: string)
				local tip = going.to * 100 - 1.1
				table.insert(rules, string.format(KEPT, scope, attr, id, scope, attr, id, a, b, going.from * 100, pale, going.from * 100, pale, tip, b, tip))
			elseif row.share and tone == nil and row.a then
				table.insert(rules, string.format(FILL, scope, attr, id, row.a :: string, row.b or row.a :: string))
			end
			if going and going.over then
				table.insert(rules, string.format(REACH, scope, attr, id, going.from * 100, (going.to - going.from) * 100, pale))
			end
			if row.mark then
				table.insert(rules, string.format(MARK, scope, attr, id, scope, attr, id, (row.mark :: number) * 100))
			end
		elseif row.day then
			table.insert(out, { id = id, label = text, text = row.day, tone = tone })
			table.insert(rules, string.format(DAY, scope, attr, id))
		elseif row.kind == "estimate" then
			table.insert(out, { id = id, label = "Estimated remaining", text = text })
		elseif text ~= "" then
			table.insert(out, { id = id, text = text, tone = tone })
			ink(id, row.color)
		end
	end
	return out, rules
end

-- The window the widget names, and its provider: the lead (the focused agent's provider, else the first with
-- windows, and its first window that hasn't reset), or of every window shown that hasn't reset, the one with the
-- least left, by the cache's own share where it has one (so `<1%` is more than `0%`; the first of those that tie).
local function named(model: Model, settings: Settings): (Group?, Window?)
	if settings.widget_lead == "lowest" then
		local group: Group?, window: Window? = nil, nil
		for _, candidate in model.groups do
			for _, item in candidate.windows do
				if not item.passed and (window == nil or data.left_of(item) < data.left_of(window :: Window)) then
					group, window = candidate, item
				end
			end
		end
		if window then
			return group, window
		end
	end
	local lead: Group? = nil
	for _, group in model.groups do
		if #group.windows > 0 then
			if model.current ~= nil and group.id == model.current then
				lead = group
				break
			end
			lead = lead or group
		end
	end
	if lead == nil then
		return nil, nil
	end
	local group = lead :: Group
	for _, window in group.windows do
		if not window.passed then
			return group, window
		end
	end
	return group, group.windows[1]
end

-- The widget's text, its share (0–1, as Display's Shares says it) and its tone: the window it names, said with the
-- parts its settings leave on, the window after its account where the provider has several (`bob 7D`). With none
-- on, "": the ring or bar alone, while the text style, which has neither, keeps the share.
local function headline(model: Model, settings: Settings, style: string): (string, number?, string?)
	local group, window = named(model, settings)
	if group == nil or window == nil then
		return "", nil, nil
	end
	local on = settings.widget_parts
	local said: { string } = {}
	if on.provider and group.label ~= "" then
		table.insert(said, group.label)
	end
	if on.window then
		local name = data.window_short(window.bare or window.label)
		table.insert(said, if window.account then (window.account :: string) .. " " .. name else name)
	end
	if on.share or (style == "text" and not on.provider and not on.window) then
		table.insert(said, data.share_said(model, window))
	end
	local text = table.concat(said, " ")
	if window.passed then
		return text, nil, nil
	end
	local low = data.tone_of(window.pct)
	local tone = if low == "bad" then "error" elseif low == "warn" then "warn" elseif group.as_of then "muted" else nil
	return text, math.clamp(data.share_of(model, window.pct), 0, 100) / 100, tone
end

-- Everything the view is built from, as one string.
local function key_of(model: Model, settings: Settings): string
	return table.concat({
		model.signature,
		data.colors_key(settings),
		tostring(settings.card_rows),
		mode_of(settings),
		settings.widget_lead,
		tostring(settings.widget_parts.provider) .. tostring(settings.widget_parts.window) .. tostring(settings.widget_parts.share),
		settings.widget_card,
		tostring(settings.widget_tabs),
		settings.widget_click,
		tostring(tab),
		shown_style,
		tostring(shown_followed),
		-- a saved reset's countdown is counted at the card's build
		tostring(data.now_ms() // 60000),
	}, "\n")
end

-- What the widget shows of `full` (the model it follows) with `current`'s settings, drawn in `style`, its card on
-- the tab of provider `picked` (nil: All): its view, the rules that paint its card's rows in the card at `scope`
-- (Tern's, or the settings panel's preview of it), whose rows hold their ids in `attr`, the provider each tab's
-- button stands for, and the tab it shows (nil once `picked` has gone, or its tabs have). `followed`: whether an omp
-- pane fed `full` (without one, Current model has nothing to show, and the card says why).
local function compose(
	full: Model,
	current: Settings,
	picked: string?,
	scope: string,
	attr: string,
	style: string,
	followed: boolean
): (WidgetView, string, { [string]: string }, string?)
	local labels: { string } = { "All" }
	local width = 0
	for _, group in full.groups do
		table.insert(labels, clip(if group.label ~= "" then group.label else group.key, MOST_BUTTON))
	end
	for _, label in labels do
		width += (utf8.len(label) or #label) * TAB_CHAR_PX + TAB_PX
	end
	local tabbed = current.widget_tabs and #full.groups >= 2 and #full.groups <= MOST_TABS and width <= TABS_PX
	local shown = full
	local alone: Group? = nil
	if picked ~= nil and tabbed then
		for _, group in full.groups do
			if group.key == picked then
				alone = group
				break
			end
		end
	end
	if alone then
		local group = alone :: Group
		shown = {
			groups = { group },
			others = {},
			source = full.source,
			title = group.label .. " usage",
			signature = full.signature .. "\ntab " .. group.key,
			used = full.used,
			trouble = nil,
			current = full.current,
		}
	end
	local kept = if alone then picked else nil
	local keys: { [string]: string } = {}
	local rows: { WidgetCardRow } = {}
	if tabbed then
		local actions: { { id: string, label: string, selected: boolean? } } = { { id = "all", label = "All", selected = kept == nil } }
		for place, group in full.groups do
			local action = "p" .. tostring(place)
			keys[action] = group.key
			table.insert(actions, { id = action, label = labels[place + 1], selected = kept == group.key })
		end
		table.insert(rows, { id = "tab", tabs = true, actions = actions })
	end
	local _, _, logos = render.logo_rules(shown, current, scope)
	local form = if current.widget_card == "compact" then "widget-compact" else "widget"
	local card, rules = rows_of(render.card(shown, "", math.min(current.card_rows, MOST_ROWS), form), #shown.groups, logos, scope, attr)
	-- Accounts and providers sum up to fit; what still outgrows what Tern keeps (a provider alone, or a picked
	-- account, in full) goes on in the quota details.
	if #card > MOST_ROWS then
		for i = #card, MOST_ROWS, -1 do
			table.remove(card, i)
		end
		table.insert(card, { id = "more", text = "More in the quota details", tone = "muted" })
	end
	for _, row in card do
		table.insert(rows, row)
	end
	if #card == 0 then
		local none = if not followed and mode_of(current) == "current"
			then "No omp pane here, so no model to follow"
			else "No usage numbers for this view"
		table.insert(rows, { id = "none", text = none, tone = "muted" })
	end
	table.insert(rows, {
		id = "open",
		text = label_in(SETUP.MODES, mode_of(current)),
		tone = "muted",
		actions = { { id = "details", label = "Details" }, { id = "settings", label = "Settings" } },
	})
	local text, value, tone = headline(full, current, style)
	local command = if current.widget_click == "panel" then render.PANEL_ACTION
		elseif current.widget_click == "details" then render.DETAILS_ACTION
		else nil
	local css = render.palette_css(shown, current, scope) .. "\n" .. table.concat(rules, "\n")
	return { text = text, value = value, tone = tone, command = command, card = rows }, css, keys, kept
end

-- Builds the view and its sheet from what `show` last gave, for the tab the card shows.
local function build()
	local model, settings = shown_model, shown_settings
	if model == nil or settings == nil then
		return
	end
	local css: string
	view, css, tab_keys, tab = compose(model :: Model, settings :: Settings, tab, SCOPE, "data-id", shown_style, shown_followed)
	if css ~= installed then
		installed = css
		tern.css(SHEET, css)
	end
	pcall(tern.chrome.refresh)
end

-- `build`, its failure kept from the line's poll that called it (the line draws on), and said at most once a minute.
local function rebuild()
	local ok, err: any = pcall(build)
	if not ok and tern.now() - warned >= 60000 then
		warned = tern.now()
		tern.log.warn("omp Usage: the widget bar's widget failed:", err)
	end
end

-- The widget bar's widgets as Tern's `widgets` setting lists them (every window's), or nil where that can't be read.
local function placed_list(cx: WindowCx): { any }?
	local ok, list = pcall(function(): any
		return cx.settings:get("widgets")
	end)
	return if ok and type(list) == "table" then list else nil
end

-- The widget's own item in that list (its `id`, and the `style` the bar's editor picked), false while it isn't
-- there, nil where the list can't be read.
local function item_of(cx: WindowCx): any
	local list = placed_list(cx)
	if list == nil then
		return nil
	end
	for _, item in ipairs(list :: { any }) do
		if type(item) == "table" and item.id == WIDGET then
			return item
		end
	end
	return false
end

-- The style an item of the list draws the widget in: `ring`, `bar` or `text`; Tern's first of its styles, `ring`,
-- unless one was picked.
local function style_of(item: any): string
	return if type(item) == "table" and (item.style == "bar" or item.style == "text") then item.style else "ring"
end

-- Whether the widget is in the widget bar: as if it were where that can't be read. Out of the bar, nothing is built,
-- and once back it is built afresh.
function M.placed(cx: WindowCx): boolean
	if item_of(cx) == false then
		built = nil
		return false
	end
	return true
end

-- Puts the widget in the widget bar (just before the Plugin segments, where the gauge is, else at its end) or takes it
-- off, through Tern's own settings; whether that took, and why not. Taken off, its style is kept (`KV_STYLE`) for
-- when it's put back.
function M.place(cx: WindowCx, on: boolean): (boolean, string?)
	local list = placed_list(cx)
	if list == nil then
		return false, "Tern didn't say which widgets its bar has"
	end
	local out: { any } = {}
	local segments: number? = nil
	for _, item in ipairs(list :: { any }) do
		if type(item) == "table" and item.id == WIDGET then
			if on then
				return true, nil
			end
			data.store.set(KV_STYLE, style_of(item))
		else
			local copy: { [any]: any } = {}
			if type(item) == "table" then
				for key, value in pairs(item) do
					copy[key] = value
				end
			end
			table.insert(out, copy)
			if segments == nil and copy.id == "status" then
				segments = #out
			end
		end
	end
	if on then
		local style = style_of({ style = data.store.get(KV_STYLE) })
		table.insert(out, segments or #out + 1, if style == "ring" then { id = WIDGET } else { id = WIDGET, style = style })
	end
	local ok, err = pcall(function()
		cx.settings:set("widgets", out)
	end)
	built = nil
	return ok, if ok then nil else tostring(err)
end

-- The style the widget bar draws the widget in, as the bar's editor picked it (`ring` while it isn't in the bar).
function M.style(cx: WindowCx): string
	return style_of(item_of(cx))
end

-- What a model of Show `mode` is built from, besides the settings: the dock as far as a model goes (see
-- window.luau's `show_unfocused`), the cache, the settings and the minute.
local function input_of(mode: string, settings: Settings, dock: Dock, cache: Cache?): string
	return table.concat({
		mode,
		tostring(dock.seen),
		dock.chip or "",
		dock.status or "",
		tostring(dock.remote),
		tostring(dock.viewing),
		tostring(cache),
		stamp(settings),
		-- (countdowns turn just past the half minute: data.luau's `span`)
		tostring((data.now_ms() + 29999) // 60000),
	}, "\0")
end

-- The model of the panel's preview, and what it was built from (see `model_for`).
local preview_input: string? = nil
local preview_model: Model? = nil

-- The model the widget follows with `settings`: `line_model` (the line's, built from `dock` and `cache`) while it
-- shows what the line does, else one of its own, built again only when what it is built from changed. For the
-- settings panel's preview.
function M.model_for(settings: Settings, dock: Dock, cache: Cache?, line_model: Model): Model
	local mode = mode_of(settings)
	if mode == settings.mode then
		return line_model
	end
	local input = input_of(mode, settings, dock, cache)
	if input ~= preview_input or preview_model == nil then
		preview_input = input
		local own = table.clone(settings)
		own.mode = mode
		preview_model = data.build_model(own, dock, cache)
	end
	return preview_model :: Model
end

-- The widget as `settings` draw it from `model` (see `model_for`) in `style`, its card on All, and the rules that
-- paint that card's rows in a card at `scope` whose rows hold their ids in `data-row`: the settings panel's preview of
-- it (Tern keeps a view node's `data-id` for its own). `followed`: whether an omp pane fed `model` (see `compose`).
-- The widget itself doesn't change.
function M.preview(model: Model, settings: Settings, scope: string, style: string, followed: boolean): (WidgetView, string)
	local made, css = compose(model, settings, nil, scope, "data-row", style, followed)
	return made, css
end

-- Takes what the line shows now (`model`; nil: none, as without an omp pane) and what it was built from, and builds
-- the widget's own when it shows something else, then rebuilds the view if what it shows changed.
function M.show(cx: WindowCx, model: Model?, settings: Settings, dock: Dock, cache: Cache?)
	local item = item_of(cx)
	if item == false then
		built = nil
		return
	end
	shown_style, shown_followed = style_of(item), dock.seen
	local mode = mode_of(settings)
	local showing: Model
	if model ~= nil and mode == settings.mode then
		showing = model :: Model
	else
		local input = input_of(mode, settings, dock, cache)
		if input ~= own_input or own_model == nil then
			own_input = input
			local own = table.clone(settings)
			own.mode = mode
			own_model = data.build_model(own, dock, cache)
		end
		showing = own_model :: Model
	end
	shown_model, shown_settings = showing, settings
	local key = key_of(showing, settings)
	if key ~= built then
		built = key
		rebuild()
	end
end

-- What the card's last row opens, and how window.luau says the settings as one string.
function M.init(details: (WindowCx) -> (), settings: (WindowCx) -> (), settings_stamp: (Settings) -> string)
	open = { details = details, settings = settings }
	stamp = settings_stamp
end

-- Before Tern 0.9.61 a widget's card has no headings, tabs or meters: those rows show their label and text only.
pcall(tern.chrome.widget, ID, {
	name = "omp Usage",
	description = "A window of your omp limits, and a card of every window",
	icon = "gauge",
	styles = { "ring", "bar", "text" },
	render = function(_pane: StatusPaneInfo?): WidgetView?
		return view
	end,
})

-- A tab shows its provider (All: every one), in place; the last row's buttons open the quota details or the panel.
pcall(tern.on, "widget_action", function(ev: WidgetActionEvent, cx: WindowCx): boolean?
	if ev.widget ~= ID then
		return nil
	end
	if ev.row == "tab" then
		tab = if ev.act == "all" then nil else tab_keys[ev.act]
		if shown_model and shown_settings then
			built = key_of(shown_model :: Model, shown_settings :: Settings)
			rebuild()
		end
		return true
	elseif ev.row == "open" and open then
		if ev.act == "details" then
			(open :: any).details(cx)
		elseif ev.act == "settings" then
			(open :: any).settings(cx)
		end
		return true
	end
	return nil
end)

return M
