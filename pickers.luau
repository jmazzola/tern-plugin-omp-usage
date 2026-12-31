--!strict
-- The settings as pickers (`omp Usage: Settings…`, opened from window.luau), and the changes both they and the
-- settings panel (panel.luau) make: each stores one setting in `tern.kv`, then redraws the line and the panel.
local data = require("./data")
local update = require("./update")
local alerts = require("./alerts")
local widget = require("./widget")

type Provider = data.Provider
type Settings = data.Settings

local NAMED = data.NAMED
local KV_MODE = data.KV_MODE
local KV_SELECTED = data.KV_SELECTED
local KV_COLORS = data.KV_COLORS
local KV_ORDER = data.KV_ORDER
local KV_HIDDEN = data.KV_HIDDEN
local KV_ACCOUNT = data.KV_ACCOUNT
local KV_ACCOUNT_ORDER = data.KV_ACCOUNT_ORDER
local KV_ACCOUNT_HIDDEN = data.KV_ACCOUNT_HIDDEN
local COMBINED = data.COMBINED
local COMBINED_PLANS = data.COMBINED_PLANS
local store = data.store
local load_settings = data.load_settings
local shown_windows = data.shown_windows
local accounts_in_order = data.accounts_in_order
local account_of = data.account_of
local account_off = data.account_off
local chosen_account = data.chosen_account
local window_name = data.window_name
local window_short = data.window_short
local shown_accounts = data.shown_accounts
local ordered = data.ordered
local moved = data.moved
local parse_colors = data.parse_colors
local palette_of_spec = data.palette_of_spec
local color_key = data.color_key
local preset_for = data.preset_for

-- What a change redraws through: window.luau's `refresh` and the panel's `flush_panel`. Both modules require this
-- one, so window.luau hands them over with `init`.
local refresh: (cx: WindowCx) -> ()
local flush_panel: (cx: WindowCx) -> ()

local function init(on_refresh: (cx: WindowCx) -> (), on_flush: (cx: WindowCx) -> ())
	refresh, flush_panel = on_refresh, on_flush
end

-- The providers on offer, in the user's order.
local function providers_in_order(settings: Settings): { Provider }
	return ordered(store.providers(), settings.order)
end

local function label_of(providers: { Provider }, id: string): string
	for _, provider in providers do
		if provider.id == id then
			return provider.label
		end
	end
	return id
end

-- The providers `selected` shows, by label in the user's order; nil when there are none.
local function chosen_labels(settings: Settings, providers: { Provider }): string?
	local chosen: { string } = {}
	for _, provider in providers do
		if table.find(settings.selected, provider.id) then
			table.insert(chosen, provider.label)
		end
	end
	for _, id in settings.selected do
		if label_of(providers, id) == id then -- not on offer now
			table.insert(chosen, id)
		end
	end
	return if #chosen > 0 then table.concat(chosen, ", ") else nil
end

local MODES: { { mode: string, label: string } } = {
	{ mode = "current", label = "Current model" },
	{ mode = "all", label = "All providers" },
	{ mode = "selected", label = "Selected providers" },
}

-- What each mode shows, for the menu and the panel.
local function mode_details(settings: Settings, providers: { Provider }): { [string]: string }
	-- the cache's providers carry their lines; the known ones offered without a cache don't
	local cached = providers[1] ~= nil and providers[1].line ~= ""
	return {
		current = "the focused agent's provider",
		all = if cached then string.format("%d with limits", #providers) else "waiting for omp's usage cache",
		selected = chosen_labels(settings, providers) or "none chosen yet",
	}
end

-- The first few providers, in order.
local function order_summary(providers: { Provider }): string
	local labels: { string } = {}
	for i, provider in providers do
		if i > 3 then
			table.insert(labels, "…")
			break
		end
		table.insert(labels, provider.label)
	end
	return table.concat(labels, ", ")
end

-- The providers with several accounts, in order.
local function with_accounts(providers: { Provider }): { Provider }
	local list: { Provider } = {}
	for _, provider in providers do
		if #provider.accounts > 1 then
			table.insert(list, provider)
		end
	end
	return list
end

-- What a provider's accounts show, for the menus: `only alice`, `all: bob, alice` in their order, or how many
-- are on when there are many or some are switched off.
local function accounts_summary(settings: Settings, provider: Provider): string
	local chosen = chosen_account(settings, provider.id, provider.accounts)
	if chosen then
		return "only " .. chosen
	elseif settings.account[provider.id] == COMBINED then
		return "combined"
	elseif settings.account[provider.id] == COMBINED_PLANS then
		return "combined by plan"
	end
	local shown = shown_accounts(settings, provider)
	if #shown < #provider.accounts then
		return string.format("%d of %d on", #shown, #provider.accounts)
	elseif #shown > 3 then
		return string.format("all %d", #shown)
	end
	return "all: " .. table.concat(shown, ", ")
end

-- Every account whose provider names its plan, as the Plans picker lists them.
local function plan_items(settings: Settings, providers: { Provider }): { PickItem }
	local items: { PickItem } = {}
	for _, provider in providers do
		local several = #provider.accounts > 1
		local keys: { string } = if several then accounts_in_order(provider.accounts, settings.account_order[provider.id]) else { "" }
		for _, key in keys do
			local account = if several then key else nil
			local plan = data.plan_in(provider.details, account)
			if plan then
				table.insert(items, {
					label = provider.label .. (if account then " " .. account else ""),
					detail = plan,
					current = not data.plan_off(settings, provider.id, key),
					id = provider.id,
					name = key,
				})
			end
		end
	end
	return items
end

-- What Alerts do, for the panel, and the same in short for the pickers, whose rows are a fixed width: Tern cuts a
-- detail past about 400 px (`a toast … before a sav…`).
local ALERTS_DETAIL = "a toast at 25%, 10% and 0% left, and 3 days, 1 day and 2 hours before a saved reset expires"
local ALERTS_SHORT = "toasts at 25%, 10%, 0% left, and 3d, 1d, 2h before a saved reset expires"

-- Card background as the settings list and the panel say it: the fill's name, and Custom's color and opacity.
local function card_fill_summary(settings: Settings): string
	for _, choice in data.CARD_FILL.CHOICES do
		if choice.id == settings.card_fill then
			if choice.id ~= "custom" then
				return choice.label .. ": " .. choice.detail
			end
			return string.format("Custom: %s at %d%%", settings.card_color or "the popover face", settings.card_opacity)
		end
	end
	return data.CARD_FILL.CHOICES[1].label
end

local function menu_items(settings: Settings, providers: { Provider }, keys: string?): { PickItem }
	local details = mode_details(settings, providers)
	local items: { PickItem } = {
		{
			label = "Open settings panel…",
			detail = "every setting in one place" .. (if keys then " · " .. keys else ""),
			icon = "sliders",
			pick = "panel",
		},
	}
	for _, mode in MODES do
		table.insert(items, {
			label = mode.label,
			detail = details[mode.mode],
			group = "Show",
			current = settings.mode == mode.mode,
			pick = "mode",
			mode = mode.mode,
		})
	end
	-- Display: the line's style, place, side, its parts, its shares and its motion
	local function label_in(list: { any }, id: string): string
		for _, choice in list do
			if choice.id == id then
				return choice.label
			end
		end
		return id
	end
	table.insert(items, { label = "Line style…", detail = label_in(data.STYLES, settings.style), group = "Display", pick = "display", kind = "style" })
	if settings.style == "blocks" then
		table.insert(items, { label = "Blocks…", detail = label_in(data.BLOCKS.CHOICES, settings.blocks), group = "Display", pick = "display", kind = "blocks" })
	end
	table.insert(items, { label = "Line position…", detail = label_in(data.PLACES, settings.place), group = "Display", pick = "display", kind = "place" })
	table.insert(items, { label = "Line alignment…", detail = label_in(data.ALIGNS, settings.align), group = "Display", pick = "display", kind = "align" })
	table.insert(items, { label = "What the line shows…", detail = "logo, provider, window, bar, share, countdown, resets, plan", group = "Display", pick = "parts" })
	table.insert(items, { label = "Shares…", detail = label_in(data.METRICS, settings.metric), group = "Display", pick = "display", kind = "metric" })
	table.insert(items, { label = "Credits…", detail = label_in(data.credits.CHOICES, settings.credits), group = "Display", pick = "display", kind = "credits" })
	table.insert(items, { label = "Motion…", detail = label_in(data.MOTIONS, settings.motion), group = "Display", pick = "display", kind = "motion" })
	table.insert(items, { label = "Choose providers…", detail = details.selected, group = "Providers", pick = "choose" })
	-- only with something to reorder
	if #providers > 1 then
		table.insert(items, { label = "Reorder providers…", detail = order_summary(providers), group = "Providers", pick = "reorder" })
	end
	table.insert(items, { label = "Provider colors…", detail = "presets, alternatives or your own", group = "Providers", pick = "colors" })
	table.insert(items, { label = "Provider windows…", detail = "which of each provider's windows show", group = "Providers", pick = "windows" })
	-- only with a provider signed in more than once
	local several = with_accounts(providers)
	if #several > 0 then
		table.insert(items, {
			label = "Provider accounts…",
			detail = if #several == 1 then several[1].label .. ", " .. accounts_summary(settings, several[1]) else "all of a provider's accounts, combined, or one",
			group = "Providers",
			pick = "accounts",
		})
	end
	-- only with a plan to show or hide
	if #plan_items(settings, providers) > 0 then
		table.insert(items, { label = "Plans…", detail = "which accounts' plans show in the card", group = "Providers", pick = "plans" })
	end
	table.insert(items, { label = "Card height…", detail = string.format("%d rows; past it, accounts sum up, then fold", settings.card_rows), group = "Card", pick = "card-rows" })
	local pace = data.PACES[1]
	for _, choice in data.PACES do
		if choice.id == settings.pace then
			pace = choice
		end
	end
	table.insert(items, { label = "Show pace…", detail = pace.label .. ": " .. pace.detail, group = "Card", pick = "pace" })
	table.insert(items, {
		label = "Pace on bars…",
		detail = if settings.pace == "off" then "nothing to draw while Show pace is off"
			elseif settings.pace_bars then "on: " .. (data.pace_bars_says(settings))
			else "off: bars and meters look as they do without pace",
		group = "Card",
		pick = "pace-bars",
	})
	table.insert(items, {
		label = "Time on bars…",
		detail = if settings.time_bars then "on: " .. (data.time_bars_says(settings)) else "off: bars and meters don't show how far along a window is",
		group = "Card",
		pick = "time-bars",
	})
	local backdrop = data.BACKDROPS[1].label
	for _, choice in data.BACKDROPS do
		if choice.id == settings.backdrop then
			backdrop = choice.label
		end
	end
	table.insert(items, { label = "Line background…", detail = backdrop .. "; keeps the line readable over the chat", group = "Card", pick = "backdrop" })
	table.insert(items, { label = "Card background…", detail = card_fill_summary(settings), group = "Card", pick = "card-fill" })
	local opens = data.USAGE_OPENS[1].label
	for _, choice in data.USAGE_OPENS do
		if choice.id == settings.usage_opens then
			opens = choice.label
		end
	end
	table.insert(items, {
		label = "omp Usage widget…",
		detail = label_in(data.WIDGET.MODES, settings.widget_mode) .. " · " .. label_in(data.WIDGET.LEADS, settings.widget_lead) .. " · " .. label_in(data.WIDGET.CARDS, settings.widget_card) .. " card",
		group = "Widget bar",
		pick = "widget",
	})
	table.insert(items, { label = "Widget bar gauge…", detail = "a click opens the " .. string.lower(opens) .. "; it warns while a window runs ahead of its pace", group = "Widget bar", pick = "usage-opens" })
	table.insert(items, { label = "Alerts…", detail = if alerts.enabled() then "on: " .. ALERTS_SHORT else "off", group = "Alerts", pick = "alerts" })
	table.insert(items, { label = "Check for updates…", detail = "fetch the plugin's repository and offer what's new", group = "Updates", icon = "download", pick = "update" })
	local every = update.interval()
	table.insert(items, {
		label = "Check automatically…",
		detail = every.label,
		group = "Updates",
		pick = "update-every",
	})
	return items
end

-- The selection with `id` added or taken out.
local function toggled(selected: { string }, id: string): { string }
	local list = table.clone(selected)
	local at = table.find(list, id)
	if at then
		table.remove(list, at)
	else
		table.insert(list, id)
	end
	return list
end

local function chooser_items(settings: Settings, providers: { Provider }): { PickItem }
	local items: { PickItem } = {}
	for _, provider in providers do
		table.insert(items, {
			label = provider.label,
			detail = provider.id,
			current = table.find(settings.selected, provider.id) ~= nil,
			pick = "toggle",
			id = provider.id,
		})
	end
	return items
end

local function reorder_items(providers: { Provider }): { PickItem }
	local items: { PickItem } = {}
	for i, provider in providers do
		table.insert(items, { label = provider.label, detail = string.format("%d of %d", i, #providers), pick = "provider", id = provider.id })
	end
	return items
end

-- The moves open to the `i`th of `n` providers.
local function move_items(i: number, n: number): { PickItem }
	local items: { PickItem } = {}
	if i > 1 then
		table.insert(items, { label = "Move up", icon = "arrow-up", pick = "up" })
	end
	if i < n then
		table.insert(items, { label = "Move down", icon = "arrow-down", pick = "down" })
	end
	if i > 1 then
		table.insert(items, { label = "Move to top", icon = "chev-up", pick = "top" })
	end
	if i < n then
		table.insert(items, { label = "Move to bottom", icon = "chev", pick = "bottom" })
	end
	return items
end

-- A color choice's name: the user's, else the preset's.
local function color_name(settings: Settings, provider: Provider): string
	local spec = settings.colors[color_key(provider.id, provider.label)]
	local chosen = if spec then palette_of_spec(spec) else nil
	return if chosen then chosen.name else preset_for(provider.id, provider.label).name .. " (preset)"
end

local function color_provider_items(settings: Settings, providers: { Provider }): { PickItem }
	local items: { PickItem } = {}
	for _, provider in providers do
		table.insert(items, {
			label = provider.label,
			detail = color_name(settings, provider),
			pick = "provider",
			id = provider.id,
			name = provider.label,
		})
	end
	return items
end

local function color_items(settings: Settings, provider: Provider): { PickItem }
	local spec = settings.colors[color_key(provider.id, provider.label)]
	local custom = spec ~= nil and string.sub(spec :: string, 1, 1) == "#"
	local items: { PickItem } = {
		{
			label = preset_for(provider.id, provider.label).name,
			detail = "preset",
			group = "Preset",
			current = spec == nil,
			pick = "set",
		},
	}
	for _, item in NAMED do
		table.insert(items, {
			label = item.palette.name,
			group = "Alternatives",
			current = spec == "named:" .. item.key,
			pick = "set",
			spec = "named:" .. item.key,
		})
	end
	table.insert(items, {
		label = "Custom…",
		detail = if custom then spec else "one or two hex colors",
		group = "Custom",
		current = custom,
		pick = "custom",
	})
	table.insert(items, { label = "Reset to preset", group = "Custom", pick = "set" })
	return items
end

local function save_color(id: string, spec: string?)
	local colors = load_settings().colors
	if spec then
		colors[id] = spec
	else
		colors[id] = nil
	end
	store.set(KV_COLORS, colors)
end

-- Hides provider `id`'s window `label` from the line, or shows it again.
local function toggle_window(id: string, label: string)
	local hidden = load_settings().hidden
	local list = toggled(hidden[id] or {}, string.lower(label))
	if #list > 0 then
		hidden[id] = list
	else
		hidden[id] = nil
	end
	store.set(KV_HIDDEN, hidden)
end

-- Moves provider `id` (`how`: see `moved`).
local function move_provider(id: string, how: string | number)
	local settings = load_settings()
	local shown: { string } = {}
	for _, provider in providers_in_order(settings) do
		table.insert(shown, provider.id)
	end
	store.set(KV_ORDER, moved(settings.order, shown, id, how))
end

-- The provider on offer as `id`.
local function offered(id: string): Provider?
	for _, provider in store.providers() do
		if provider.id == id then
			return provider
		end
	end
	return nil
end

-- Shows only account `name` of provider `id` on the line and in the card, its accounts combined (COMBINED, or by plan,
-- COMBINED_PLANS), or ("") every account again.
local function choose_account(id: string, name: string)
	local chosen = load_settings().account
	if name == "" then
		chosen[id] = nil
	else
		chosen[id] = name
	end
	store.set(KV_ACCOUNT, chosen)
end

-- Switches account `name` of provider `id` off (out of the line and the card) or on again. The account picked to
-- show alone can't stay picked while it is off, so switching it off shows the others again.
local function toggle_account(id: string, name: string)
	local settings = load_settings()
	local list = toggled(settings.account_hidden[id] or {}, name)
	if #list > 0 then
		settings.account_hidden[id] = list
	else
		settings.account_hidden[id] = nil
	end
	store.set(KV_ACCOUNT_HIDDEN, settings.account_hidden)
	if settings.account[id] == name and table.find(list, name) then
		choose_account(id, "")
	end
end

-- Shows the plan of provider `id`'s account `name` ("" for a provider's single account) in the card and the quota
-- details, or leaves it out.
local function toggle_plan(id: string, name: string)
	local settings = load_settings()
	local list = toggled(settings.plan_hidden[id] or {}, name)
	if #list > 0 then
		settings.plan_hidden[id] = list
	else
		settings.plan_hidden[id] = nil
	end
	store.set(data.KV_PLAN_HIDDEN, settings.plan_hidden)
end

-- Moves account `name` of provider `id` among its accounts (`how`: see `moved`).
local function move_account(id: string, name: string, how: string | number)
	local provider = offered(id)
	if provider == nil then
		return
	end
	local orders = load_settings().account_order
	local order = orders[id] or {}
	orders[id] = moved(order, accounts_in_order((provider :: Provider).accounts, order), name, how)
	store.set(KV_ACCOUNT_ORDER, orders)
end

-- After the user changed a setting: redraws the line and the panel at once.
local function after_change(cx: WindowCx?)
	if cx then
		refresh(cx)
		flush_panel(cx)
	end
end

-- Every account whose provider names its plan, to show each plan in the card or leave it out. Picking one
-- toggles it and opens the list again; Esc is done.
local function open_plans(cx: WindowCx)
	local settings = load_settings()
	local items = plan_items(settings, providers_in_order(settings))
	if #items == 0 then
		cx:toast("info", "No plans to choose from yet", "They come from omp's usage cache, for providers that name a plan")
		return
	end
	cx:pick({ items = items, placeholder = "Which plans show in the card? Esc when done", action = "toggle" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item == nil then
				return
			end
			toggle_plan((item :: any).id, (item :: any).name)
			local cx2 = next_cx or cx
			after_change(cx2)
			open_plans(cx2)
		end)
end

-- Alerts on or off (alerts.luau).
local function open_alerts(cx: WindowCx)
	local on = alerts.enabled()
	local items: { PickItem } = {
		{ label = "On", detail = ALERTS_SHORT, current = on, on = true },
		{ label = "Off", detail = "no toasts; the line and card still turn warning colors", current = not on, on = false },
	}
	cx:pick({ items = items, placeholder = "Toast when a window runs low?", icon = "gauge" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item then
				alerts.set_enabled((item :: any).on)
				after_change(next_cx or cx)
			end
		end)
end

-- What a click on the widget bar's gauge opens.
local function open_usage_opens(cx: WindowCx)
	local current = load_settings().usage_opens
	local items: { PickItem } = {}
	for _, choice in data.USAGE_OPENS do
		table.insert(items, { label = choice.label, detail = choice.detail, current = choice.id == current, opens = choice.id })
	end
	cx:pick({ items = items, placeholder = "What does a click on the gauge in the widget bar open?", icon = "gauge" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item then
				store.set(data.KV_USAGE_OPENS, (item :: any).opens)
				after_change(next_cx or cx)
			end
		end)
end

-- Show pace: which windows say their pace in the card and the quota details.
local function open_pace(cx: WindowCx)
	local settings = load_settings()
	local items: { PickItem } = {}
	for _, choice in data.PACES do
		table.insert(items, { label = choice.label, detail = choice.detail, current = choice.id == settings.pace, pace = choice.id })
	end
	cx:pick({ items = items, placeholder = "Which windows say their pace in the card?", icon = "gauge" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item then
				store.set(data.KV_PACE, (item :: any).pace)
				after_change(next_cx or cx)
			end
		end)
end

-- Pace on bars, whether bars and meters draw a window's forecast; or with `time` Time on bars, whether they mark how
-- much of its time is left.
local function open_bars(cx: WindowCx, time: boolean)
	local settings = load_settings()
	local on = if time then settings.time_bars else settings.pace_bars
	local items: { PickItem } = {
		{ label = "On", detail = (if time then data.time_bars_says(settings) else data.pace_bars_says(settings)), current = on, on = true },
		{ label = "Off", detail = if time then "bars and meters don't show how far along a window is" else "bars and meters look as they do without pace", current = not on, on = false },
	}
	cx:pick({ items = items, placeholder = if time then "Mark each window's time on its bar?" else "Draw pace on the bars and meters?", icon = "gauge" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item then
				store.set(if time then data.KV_TIME_BARS else data.KV_PACE_BARS, (item :: any).on)
				after_change(next_cx or cx)
			end
		end)
end

-- Card background's opacity steps, for Custom.
local function open_card_opacity(cx: WindowCx)
	local current = load_settings().card_opacity
	local items: { PickItem } = {}
	for _, opacity in data.CARD_FILL.OPACITIES do
		table.insert(items, {
			label = string.format("%d%%", opacity),
			detail = if opacity == 100 then "solid" else "the chat behind shows through, dimmed",
			current = opacity == current,
			opacity = opacity,
		})
	end
	cx:pick({ items = items, placeholder = "How opaque is your card color?", icon = "palette" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item then
				store.set(data.CARD_FILL.KV_OPACITY, (item :: any).opacity)
				after_change(next_cx or cx)
			end
		end)
end

-- Asks for Custom's color (one hex, or the light theme's and the dark one's) and picks Custom; a bad answer toasts
-- and changes nothing. An empty one keeps the color there is (none: the popover face). `after` runs once it's set.
local function prompt_card_color(cx: WindowCx, after: ((WindowCx) -> ())?)
	cx:prompt({
		value = load_settings().card_color or "",
		placeholder = "Card: #1e1e24, or the light theme's and the dark one's: #f4f1ea, #1e1e24",
		icon = "palette",
	}):next(function(text: string?, _err: string?, next_cx: WindowCx?)
		if text == nil then
			return
		end
		local cx2 = next_cx or cx
		if string.find(text :: string, "%S") then
			local colors, bad = parse_colors(text :: string)
			if colors == nil then
				cx2:toast("error", "Not a color: " .. tostring(bad), "Use #rrggbb, or two of them separated by a comma")
				return
			end
			store.set(data.CARD_FILL.KV_COLOR, table.concat(colors, ", "))
		end
		store.set(data.CARD_FILL.KV, "custom")
		after_change(cx2)
		if after then
			after(cx2)
		end
	end)
end

-- Card background: the fills; Custom goes on to its color, then its opacity.
local function open_card_fill(cx: WindowCx)
	local current = load_settings().card_fill
	local items: { PickItem } = {}
	for _, choice in data.CARD_FILL.CHOICES do
		table.insert(items, { label = choice.label, detail = choice.detail, current = choice.id == current, fill = choice.id })
	end
	cx:pick({ items = items, placeholder = "What fills the card and the hovered line's capsule?", icon = "palette" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item == nil then
				return
			end
			local cx2 = next_cx or cx
			local fill = (item :: any).fill :: string
			if fill == "custom" then
				prompt_card_color(cx2, open_card_opacity)
				return
			end
			store.set(data.CARD_FILL.KV, fill)
			after_change(cx2)
		end)
end

-- Switches part `id` of the omp Usage widget's text (data.luau's WIDGET.PARTS); whether it is one. Only the parts
-- switched off are stored.
local function toggle_widget_part(id: string): boolean
	local settings = load_settings()
	if settings.widget_parts[id] == nil then
		return false
	end
	local off: { [string]: boolean } = {}
	for _, part in data.WIDGET.PARTS do
		local on = settings.widget_parts[part.id]
		if part.id == id then
			on = not on
		end
		if not on then
			off[part.id] = false
		end
	end
	store.set(data.WIDGET.KV_PARTS, off)
	return true
end

-- The omp Usage widget's settings in the palette, as the panel's Widget section has them: in the widget bar or not,
-- each choice a list that closes on a pick, its text's parts switched one at a time until Esc. Back here after each.
local WIDGET_CHOICES: { [string]: { list: { any }, key: string, field: string, placeholder: string } } = {
	mode = { list = data.WIDGET.MODES, key = data.WIDGET.KV_MODE, field = "widget_mode", placeholder = "What does the omp Usage widget show?" },
	lead = { list = data.WIDGET.LEADS, key = data.WIDGET.KV_LEAD, field = "widget_lead", placeholder = "Which window does the widget name?" },
	card = { list = data.WIDGET.CARDS, key = data.WIDGET.KV_CARD, field = "widget_card", placeholder = "How does the widget's card list the windows?" },
	tabs = { list = data.WIDGET.TABS, key = data.WIDGET.KV_TABS, field = "widget_tabs", placeholder = "A tab per provider in the widget's card?" },
	click = { list = data.WIDGET.CLICKS, key = data.WIDGET.KV_CLICK, field = "widget_click", placeholder = "What does a click on the widget do?" },
}
local open_widget: (cx: WindowCx) -> ()

local function open_widget_choice(cx: WindowCx, kind: string)
	local choice = WIDGET_CHOICES[kind]
	local current = (load_settings() :: any)[choice.field]
	-- the tabs are stored as a switch
	if kind == "tabs" then
		current = if current then "on" else "off"
	end
	local items: { PickItem } = {}
	for _, option in choice.list do
		table.insert(items, { label = option.label, detail = option.detail, current = option.id == current, value = option.id })
	end
	cx:pick({ items = items, placeholder = choice.placeholder, icon = "gauge" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			local cx2 = next_cx or cx
			if item then
				local value = (item :: any).value
				store.set(choice.key, if kind == "tabs" then value == "on" else value)
				after_change(cx2)
			end
			open_widget(cx2)
		end)
end

local function open_widget_parts(cx: WindowCx)
	local on = load_settings().widget_parts
	local items: { PickItem } = {}
	for _, part in data.WIDGET.PARTS do
		table.insert(items, { label = part.label, detail = part.detail, current = on[part.id], part = part.id })
	end
	cx:pick({ items = items, placeholder = "What does the widget's text say? Esc when done", action = "toggle" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			local cx2 = next_cx or cx
			if item == nil then
				open_widget(cx2)
				return
			end
			toggle_widget_part((item :: any).part)
			after_change(cx2)
			open_widget_parts(cx2)
		end)
end

open_widget = function(cx: WindowCx)
	local settings = load_settings()
	local placed = widget.placed(cx)
	local function label_in(list: { { id: string, label: string, detail: string } }, id: string): string
		for _, option in list do
			if option.id == id then
				return option.label
			end
		end
		return list[1].label
	end
	local said: { string } = {}
	for _, part in data.WIDGET.PARTS do
		if settings.widget_parts[part.id] then
			table.insert(said, string.lower(part.label))
		end
	end
	local items: { PickItem } = {
		{ label = "In the widget bar", detail = if placed then "on" else "off", current = placed, pick = "place" },
		{ label = "Shows…", detail = label_in(data.WIDGET.MODES, settings.widget_mode), pick = "mode" },
		{ label = "Names…", detail = label_in(data.WIDGET.LEADS, settings.widget_lead), pick = "lead" },
		{ label = "Its text…", detail = if #said > 0 then table.concat(said, ", ") else "none: its ring or bar alone", pick = "parts" },
		{ label = "Card…", detail = label_in(data.WIDGET.CARDS, settings.widget_card), pick = "card" },
		{ label = "Tabs…", detail = if settings.widget_tabs then "on" else "off", pick = "tabs" },
		{ label = "A click…", detail = label_in(data.WIDGET.CLICKS, settings.widget_click), pick = "click" },
	}
	cx:pick({ items = items, placeholder = "omp Usage widget", icon = "gauge" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item == nil then
				return
			end
			local cx2 = next_cx or cx
			local pick = (item :: any).pick :: string
			if pick == "place" then
				local ok, err = widget.place(cx2, not placed)
				if not ok then
					cx2:toast("error", "The widget bar didn't change", err)
				end
				after_change(cx2)
				open_widget(cx2)
			elseif pick == "parts" then
				open_widget_parts(cx2)
			else
				open_widget_choice(cx2, pick)
			end
		end)
end

-- Switches part `id` of the line (Display's On the line), unless the style has none of it or it is the last of a
-- window's bar and share; whether it switched. Only the parts switched from their default are stored.
local function toggle_part(id: string): boolean
	local settings = load_settings()
	if settings.parts[id] == nil or (id == "bar" and settings.style == "compact") then
		return false
	end
	local after = table.clone(settings)
	after.parts = table.clone(settings.parts)
	after.parts[id] = not settings.parts[id]
	if data.line_parts(after)[id] ~= after.parts[id] then
		return false
	end
	local parts: { [string]: boolean } = {}
	for _, part in data.PARTS do
		if after.parts[part.id] ~= part.default then
			parts[part.id] = after.parts[part.id]
		end
	end
	store.set(data.KV_PARTS, parts)
	return true
end

-- Display's choices in the palette: the style, how Blocks' blocks stand, the position, the alignment, the shares and
-- the motion, each a list that closes on a pick; the parts, switched one at a time until Esc.
local DISPLAY_CHOICES: { [string]: { list: { any }, key: string, field: string, placeholder: string } } = {
	style = { list = data.STYLES, key = data.KV_STYLE, field = "style", placeholder = "Draw the line's windows how?" },
	blocks = { list = data.BLOCKS.CHOICES, key = data.BLOCKS.KV, field = "blocks", placeholder = "Do the blocks lean or stand upright?" },
	place = { list = data.PLACES, key = data.KV_PLACE, field = "place", placeholder = "Where does the line sit?" },
	align = { list = data.ALIGNS, key = data.KV_ALIGN, field = "align", placeholder = "Where across the composer does the line sit?" },
	metric = { list = data.METRICS, key = data.KV_METRIC, field = "metric", placeholder = "Show what's left of each window, or what's used?" },
	credits = { list = data.credits.CHOICES, key = data.credits.KV, field = "credits", placeholder = "Show credits and pay-per-use money instead of windows?" },
	motion = { list = data.MOTIONS, key = data.KV_MOTION, field = "motion", placeholder = "Does the line move when its numbers change?" },
}

local function open_display(cx: WindowCx, kind: string)
	local choice = DISPLAY_CHOICES[kind]
	local current = (load_settings() :: any)[choice.field]
	local items: { PickItem } = {}
	for _, option in choice.list do
		local detail = if option.sample then option.sample .. " · " .. option.detail else option.detail
		table.insert(items, { label = option.label, detail = detail, current = option.id == current, value = option.id })
	end
	cx:pick({ items = items, placeholder = choice.placeholder, icon = "gauge" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item then
				store.set(choice.key, (item :: any).value)
				after_change(next_cx or cx)
			end
		end)
end

local function open_parts(cx: WindowCx)
	local shown = data.line_parts(load_settings())
	local items: { PickItem } = {}
	for _, part in data.PARTS do
		table.insert(items, { label = part.label, detail = part.detail, current = shown[part.id], part = part.id })
	end
	cx:pick({ items = items, placeholder = "What does the line show of each window? Esc when done", action = "toggle" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item == nil then
				return
			end
			local cx2 = next_cx or cx
			if not toggle_part((item :: any).part) then
				cx2:toast("info", "That one stays", "Compact draws no bar, and a window keeps its bar or its share")
			end
			after_change(cx2)
			open_parts(cx2)
		end)
end

-- Asks for a provider's own colors; a bad answer toasts and changes nothing, an empty one nothing at all.
local function prompt_color(cx: WindowCx, key: string, label: string)
	local spec = load_settings().colors[key]
	cx:prompt({
		value = if spec and string.sub(spec, 1, 1) == "#" then spec else "",
		placeholder = label .. ": #d97757, or two: #9aa7b4, #5b8def",
		icon = "palette",
	}):next(function(text: string?, _err: string?, next_cx: WindowCx?)
		if text == nil or not string.find(text :: string, "%S") then
			return
		end
		local cx2 = next_cx or cx
		local colors, bad = parse_colors(text :: string)
		if colors == nil then
			cx2:toast("error", "Not a color: " .. tostring(bad), "Use #rrggbb, or two of them separated by a comma")
			return
		end
		save_color(key, table.concat(colors, ", "))
		after_change(cx2)
	end)
end

local open_chooser: (WindowCx) -> ()
local open_reorder: (WindowCx) -> ()
local open_color_choices: (WindowCx, Provider) -> ()

open_chooser = function(cx: WindowCx)
	local settings = load_settings()
	cx:pick({ items = chooser_items(settings, providers_in_order(settings)), placeholder = "Show which providers? Esc when done", action = "toggle" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item == nil then
				return
			end
			local id = (item :: any).id :: string
			store.set(KV_SELECTED, toggled(load_settings().selected, id))
			store.set(KV_MODE, "selected") -- choosing providers is choosing to show them
			local cx2 = next_cx or cx
			after_change(cx2)
			open_chooser(cx2)
		end)
end

open_reorder = function(cx: WindowCx)
	local providers = providers_in_order(load_settings())
	if #providers < 2 then
		cx:toast("info", "Nothing to reorder yet", "The order matters once omp's usage cache lists more than one provider")
		return
	end
	cx:pick({ items = reorder_items(providers), placeholder = "Move which provider? Esc when done", icon = "list" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item == nil then
				return
			end
			local id = (item :: any).id :: string
			local at = 1
			for i, provider in providers do
				if provider.id == id then
					at = i
				end
			end
			local moves = move_items(at, #providers)
			if #moves == 0 then
				return
			end
			local cx2 = next_cx or cx
			cx2:pick({ items = moves, placeholder = "Move " .. (item :: PickItem).label, icon = "list" })
				:next(function(choice: PickItem?, _err2: string?, last_cx: WindowCx?)
					if choice == nil then
						return
					end
					move_provider(id, (choice :: any).pick)
					local cx3 = last_cx or cx2
					after_change(cx3)
					open_reorder(cx3)
				end)
		end)
end

open_color_choices = function(cx: WindowCx, provider: Provider)
	local settings = load_settings()
	local key = color_key(provider.id, provider.label)
	cx:pick({ items = color_items(settings, provider), placeholder = provider.label .. " colors", icon = "palette" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item == nil then
				return
			end
			local cx2 = next_cx or cx
			if (item :: any).pick == "custom" then
				prompt_color(cx2, key, provider.label)
				return
			end
			save_color(key, (item :: any).spec)
			after_change(cx2)
		end)
end

local function open_colors(cx: WindowCx)
	local settings = load_settings()
	cx:pick({ items = color_provider_items(settings, providers_in_order(settings)), placeholder = "Color which provider?", icon = "palette" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item == nil then
				return
			end
			local chosen = item :: any
			open_color_choices(next_cx or cx, { id = chosen.id, label = chosen.name, line = "", resets = {}, windows = {}, accounts = {} })
		end)
end

-- The windows a provider shows, by label: `5H, FABLE 7D`.
local function windows_summary(settings: Settings, provider: Provider): string
	local labels: { string } = {}
	for _, window in shown_windows(settings, provider.id, provider.windows) do
		table.insert(labels, window_short(window.label))
	end
	return if #labels > 0 then table.concat(labels, ", ") else "all hidden"
end

-- A provider's windows, each checked while the line shows it.
local function window_items(settings: Settings, provider: Provider): { PickItem }
	local hidden = settings.hidden[provider.id] or {}
	local items: { PickItem } = {}
	for _, window in provider.windows do
		table.insert(items, {
			label = window_name(window.label) .. " window",
			detail = window_short(window.label) .. " · " .. data.pct_text(window) .. (if window.passed then "" else " left"),
			current = table.find(hidden, string.lower(window.label)) == nil,
			pick = "window",
			window = string.lower(window.label),
		})
	end
	return items
end

-- Toggles provider `id`'s windows one at a time; the list stays open until Esc.
local function open_window_choices(cx: WindowCx, id: string)
	local provider: Provider? = nil
	for _, item in store.providers() do
		if item.id == id then
			provider = item
		end
	end
	if provider == nil or #(provider :: Provider).windows == 0 then
		return
	end
	local chosen = provider :: Provider
	cx:pick({
		items = window_items(load_settings(), chosen),
		placeholder = chosen.label .. ": show which windows? Esc when done",
		action = "toggle",
	}):next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
		if item == nil then
			return
		end
		toggle_window(id, (item :: any).window)
		local cx2 = next_cx or cx
		after_change(cx2)
		open_window_choices(cx2, id)
	end)
end

local function open_windows(cx: WindowCx)
	local settings = load_settings()
	local items: { PickItem } = {}
	for _, provider in providers_in_order(settings) do
		if #provider.windows > 0 then
			table.insert(items, { label = provider.label, detail = windows_summary(settings, provider), id = provider.id })
		end
	end
	if #items == 0 then
		cx:toast("info", "No windows to choose from yet", "They come from omp's usage cache: focus an omp pane")
		return
	end
	cx:pick({ items = items, placeholder = "Choose windows for which provider?", icon = "gauge" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item == nil then
				return
			end
			open_window_choices(next_cx or cx, (item :: any).id)
		end)
end

-- A provider's accounts in the pickers: every account switched on or one on the line and in the card (the list
-- closes on a pick), or their order, a move at a time until Esc. With `switches`, which accounts are on instead,
-- toggled one at a time until Esc.
local open_account_order: (WindowCx, string) -> ()

local function open_account_choices(cx: WindowCx, id: string, switches: boolean?)
	local found = offered(id)
	if found == nil or #(found :: Provider).accounts < 2 then
		return
	end
	local provider = found :: Provider
	local settings = load_settings()
	local names = accounts_in_order(provider.accounts, settings.account_order[id])
	-- an account's windows: `7D 68% · FABLE 7D 45%`
	local function left(name: string): string
		local parts: { string } = {}
		for _, window in provider.windows do
			local owner, bare = account_of(window.label, provider.accounts)
			if owner == name then
				table.insert(parts, window_short(bare :: string) .. " " .. data.pct_text(window))
			end
		end
		return table.concat(parts, " · ")
	end
	if switches then
		local items: { PickItem } = {}
		for _, name in names do
			table.insert(items, { label = name, detail = left(name), current = not account_off(settings, id, name), name = name })
		end
		cx:pick({ items = items, placeholder = provider.label .. ": which accounts show? Esc when done", action = "toggle" })
			:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
				if item == nil then
					return
				end
				toggle_account(id, (item :: any).name)
				local cx2 = next_cx or cx
				after_change(cx2)
				open_account_choices(cx2, id, true)
			end)
		return
	end
	local shown = shown_accounts(settings, provider)
	local chosen = chosen_account(settings, id, provider.accounts)
	local together = if chosen == nil then settings.account[id] else nil
	local items: { PickItem } = {
		{ label = "All accounts", detail = string.format("%d accounts, one after another", #shown), group = "Show", current = chosen == nil and together ~= COMBINED and together ~= COMBINED_PLANS, pick = "show", name = "" },
		{ label = "Combined", detail = "one set of windows, shares averaged", group = "Show", current = together == COMBINED, pick = "show", name = COMBINED },
		{ label = "Combined by plan", detail = "same plan together, shares averaged", group = "Show", current = together == COMBINED_PLANS, pick = "show", name = COMBINED_PLANS },
	}
	for _, name in shown do
		table.insert(items, { label = name, detail = left(name), group = "Show", current = chosen == name, pick = "show", name = name })
	end
	table.insert(items, {
		label = "Switch accounts on or off…",
		detail = string.format("%d of %d on", #shown, #names),
		group = "Accounts",
		icon = "check",
		pick = "switches",
	})
	table.insert(items, { label = "Reorder accounts…", detail = table.concat(names, ", "), group = "Accounts", icon = "list", pick = "order" })
	cx:pick({ items = items, placeholder = provider.label .. ": show which accounts?", icon = "gauge" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item == nil then
				return
			end
			local choice = item :: any
			local cx2 = next_cx or cx
			if choice.pick == "order" then
				open_account_order(cx2, id)
				return
			elseif choice.pick == "switches" then
				open_account_choices(cx2, id, true)
				return
			end
			choose_account(id, choice.name)
			after_change(cx2)
		end)
end

open_account_order = function(cx: WindowCx, id: string)
	local found = offered(id)
	if found == nil then
		return
	end
	local provider = found :: Provider
	local names = accounts_in_order(provider.accounts, load_settings().account_order[id])
	local items: { PickItem } = {}
	for i, name in names do
		table.insert(items, { label = name, detail = string.format("%d of %d", i, #names), pick = "account", name = name })
	end
	cx:pick({ items = items, placeholder = provider.label .. ": move which account? Esc when done", icon = "list" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item == nil then
				return
			end
			local name = (item :: any).name :: string
			local moves = move_items(table.find(names, name) or 1, #names)
			if #moves == 0 then
				return
			end
			local cx2 = next_cx or cx
			cx2:pick({ items = moves, placeholder = "Move " .. name, icon = "list" })
				:next(function(choice: PickItem?, _err2: string?, last_cx: WindowCx?)
					if choice == nil then
						return
					end
					move_account(id, name, (choice :: any).pick)
					local cx3 = last_cx or cx2
					after_change(cx3)
					open_account_order(cx3, id)
				end)
		end)
end

local function open_accounts(cx: WindowCx)
	local settings = load_settings()
	local several = with_accounts(providers_in_order(settings))
	if #several == 0 then
		cx:toast("info", "No provider has several accounts", "They come from omp's usage cache: focus an omp pane")
		return
	elseif #several == 1 then
		open_account_choices(cx, several[1].id)
		return
	end
	local items: { PickItem } = {}
	for _, provider in several do
		table.insert(items, { label = provider.label, detail = accounts_summary(settings, provider), id = provider.id })
	end
	cx:pick({ items = items, placeholder = "Accounts of which provider?", icon = "gauge" })
		:next(function(item: PickItem?, _err: string?, next_cx: WindowCx?)
			if item == nil then
				return
			end
			open_account_choices(next_cx or cx, (item :: any).id)
		end)
end

return {
	init = init,
	providers_in_order = providers_in_order,
	label_of = label_of,
	MODES = MODES,
	mode_details = mode_details,
	menu_items = menu_items,
	toggled = toggled,
	color_name = color_name,
	save_color = save_color,
	toggle_window = toggle_window,
	move_provider = move_provider,
	choose_account = choose_account,
	toggle_account = toggle_account,
	toggle_plan = toggle_plan,
	open_plans = open_plans,
	open_alerts = open_alerts,
	open_pace = open_pace,
	open_bars = open_bars,
	open_card_fill = open_card_fill,
	prompt_card_color = prompt_card_color,
	card_fill_summary = card_fill_summary,
	ALERTS_DETAIL = ALERTS_DETAIL,
	open_usage_opens = open_usage_opens,
	toggle_widget_part = toggle_widget_part,
	open_widget = open_widget,
	toggle_part = toggle_part,
	open_display = open_display,
	open_parts = open_parts,
	move_account = move_account,
	after_change = after_change,
	prompt_color = prompt_color,
	open_chooser = open_chooser,
	open_reorder = open_reorder,
	open_colors = open_colors,
	open_windows = open_windows,
	open_accounts = open_accounts,
}
