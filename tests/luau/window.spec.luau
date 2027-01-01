--!strict
-- window.luau in a simulated window: a fake omp pane (its composer's dock as Tern's surface read gives it) and the
-- cache, through the 1 s poll, to the line's style sheet, the hidden status facts and the widget bar's segment.
local T = require("./t")
local H = require("./harness")
local F = require("./fixtures")

local describe, it, eq, ok = T.describe, T.it, T.eq, T.ok

local NOW = 1795400000000
local USAGE = "Claude 5h ███░░░░░ 33% left (1h 2m) · 7d ██████░░ 77% left (3d 4h)"
local OTHER = "demo: other extension"

-- An omp composer's dock: the model chip, and the bar's status facts (`hook-0`, `hook-1`, … in order).
local function dock_tree(chip: string, facts: { string }): any
	local extras = { id = "3.bar/extras", k = "row", c = {} :: { any } }
	for i, text in facts do
		table.insert(extras.c, { id = "3.bar/extras/hook-" .. tostring(i - 1), k = "text", p = { spans = { { t = text } } } })
	end
	local chip_node = { id = "3.bar/model", k = "row", p = { role = "omp.composer.model" }, c = { { id = "3.bar/model/name", k = "text", p = { spans = { { t = chip } } } } } }
	return { dock = { id = "dock", c = { { id = "3.bar", c = { extras, chip_node } } } } }
end

-- The same dock as omp 19.2 draws it (Tern 0.9.36's surface read): ids from the `dock` root, `~N` marks on some
-- segments, and the status line's own facts (hostname, session, time) before the statuses' `hook-N` ones.
-- `omp_usage`: the text of omp's own usage segment (omp 19.4.1's `full` and `nerd` presets), after them.
local function dock_tree_19(chip: string, facts: { string }, omp_usage: string?): any
	local base = "dock/composer/0/bar/extras~1"
	local extras = { id = base, k = "status", p = { role = "omp.composer.extras", grow = 1, transparent = true }, c = {} :: { any } }
	for _, seg in { { "hostname", "" }, { "session", "01a21aa0" }, { "time", "20:30:25" } } do
		table.insert(extras.c, { id = base .. "/" .. seg[1], k = "seg", p = { role = "omp.composer.fact", spans = { { t = seg[2] } } } })
	end
	for i, text in facts do
		table.insert(extras.c, { id = base .. "/hook-" .. tostring(i - 1), k = "seg", p = { role = "omp.composer.fact", spans = { { t = text } } } })
	end
	if omp_usage then
		table.insert(extras.c, { id = base .. "/usage", k = "seg", p = { role = "omp.composer.fact", actions = { click = "status.usage" }, spans = { { t = omp_usage } } } })
	end
	local chip_node = {
		id = "dock/composer/0/bar/model~1",
		k = "row",
		p = { role = "omp.composer.model" },
		c = { { id = "dock/composer/0/bar/model~1/name", k = "text", p = { spans = { { t = chip } } } } },
	}
	local bar = { id = "dock/composer/0/bar", k = "row", p = { role = "omp.composer.bar" }, c = { chip_node, extras } }
	return { main = { id = "dock", k = "col", c = { { id = "dock/composer", k = "col", c = { { id = "dock/composer/0", k = "col", c = { bar } } } } } }, surface = { id = "s:1" } }
end
local CONTEXT = "◫ ░░░░░░░░░░ 18.1K/1M (1.8%)"
local HOOK_19 = "dock/composer/0/bar/extras~1/hook-"

-- A window with one omp pane (or `opts.panes`), focused, showing `opts.chip` and `opts.facts`.
local function agent_window(opts: any?): any
	local o = opts or {}
	local w = H.world({ now = NOW, kv = H.kv_store(o.kv) })
	w.tern.runtime.os = "ios" -- keeps the updater's git timers off
	w.prefs = o.prefs
	w.panes = o.panes or { { pane = 1, kind = "agent", tab = 1, cwd = "C:\\work", title = "omp" } }
	w.focused = o.focused or 1
	w.surfaces = o.surfaces or { [1] = dock_tree(o.chip or "Opus 5.5", o.facts or {}) }
	w.hosts = o.hosts
	w:load("window")
	return w
end

-- The widget bar's omp Usage segment for an agent pane.
local function widget(w: any): any
	local segments = w.status_formatter({ pane = 1, kind = "agent", program = "omp", busy = false, title = "omp" })
	return segments[#segments]
end

-- The line as the sheet draws it, its no-break spaces (which keep a window's parts together) read as spaces.
local function line_text(w: any): string?
	local content = string.match(w.sheets.usage or "", 'content: "([^"]*)"')
	return if content then (string.gsub(content, "\194\160", " ")) else nil
end

describe("the widget bar's segment", function()
	-- 5h: 80% used with 3h of 5h gone (1.3×); 7d: 80% used with half of it gone (1.6×)
	local function ahead(now: number): any
		return F.claude(now, { r5 = 0.2, in5 = 2 * F.H, r7 = 0.2, in7 = 3.5 * F.D })
	end

	it("is the gauge alone while every window keeps pace, however little is left", function()
		local w = agent_window()
		w:write_cache(F.doc(NOW))
		w:advance(2000)
		eq({ widget(w).text, widget(w).icon, widget(w).tone }, { "", "gauge", nil }, "7d at 1.08×")
		-- 92% used with 4h 50m of 5h gone: 0.95×
		w:write_cache(F.doc(w.epoch_ms, { claude = F.claude(w.epoch_ms, { r5 = 0.08, in5 = 10 * F.M }) }))
		w:advance(2000)
		T.matches(line_text(w), "5H ━━━━━━━━ 8%% left", "the line")
		eq({ widget(w).text, widget(w).tone }, { "", nil }, "8% left, on pace")
	end)

	it("warns with the window running furthest ahead, also while the numbers are old", function()
		local w = agent_window()
		w:write_cache(F.doc(NOW, { claude = ahead(NOW) }))
		w:advance(2000)
		eq({ widget(w).text, widget(w).icon, widget(w).tone }, { "Claude 1.6× pace", "gauge", "warn" })
		w:write_cache(F.doc(w.epoch_ms, { claude = ahead(w.epoch_ms), observed = w.epoch_ms - 11 * F.M }))
		w:advance(2000)
		eq({ widget(w).text, widget(w).tone }, { "Claude 1.6× pace", "warn" }, "11 minutes old")
	end)

	it("names the meter when it isn't one of the plan's own windows", function()
		local w = agent_window()
		w:write_cache(F.doc(NOW, { claude = F.claude(NOW, { rf = 0.2, inf = 3.5 * F.D }) }))
		w:advance(2000)
		eq({ widget(w).text, widget(w).tone }, { "Claude Fable 1.6× pace", "warn" })
	end)

	it("follows Show pace: never with Off, and with Always only for a window running ahead", function()
		local w = agent_window()
		w:write_cache(F.doc(NOW, { claude = ahead(NOW) }))
		w.kv.set("omp-usage.pace", "off")
		w:advance(2000)
		eq({ widget(w).text, widget(w).tone }, { "", nil }, "Off")
		w.kv.set("omp-usage.pace", "always")
		w:advance(2000)
		eq({ widget(w).text, widget(w).tone }, { "Claude 1.6× pace", "warn" }, "Always, ahead")
		-- every window lasts past its reset: Always says so in the card, never in the widget bar
		w:write_cache(F.doc(w.epoch_ms, { claude = F.claude(w.epoch_ms, { r5 = 0.9, r7 = 0.8, in7 = 3.5 * F.D }) }))
		w:advance(2000)
		local sheet = string.gsub(w.sheets.usage or "", "\194\160", " ")
		ok(string.find(sheet, "left at reset", 1, true) ~= nil, "Always: the card's row")
		eq({ widget(w).text, widget(w).tone }, { "", nil }, "Always, nothing ahead")
	end)

	it("is the gauge alone without data, and again once the line's pane closes", function()
		local w = agent_window()
		w:advance(2000)
		eq(widget(w).text, "", "no cache")
		w:write_cache(F.doc(w.epoch_ms, { claude = ahead(w.epoch_ms) }))
		w:advance(2000)
		eq(widget(w).text, "Claude 1.6× pace", "data")
		for _, handler in w.handlers.pane_closed do
			handler({ pane = 1 }, w.cx)
		end
		eq({ widget(w).text, widget(w).tone }, { "", nil }, "closed")
	end)

	it("opens what A click opens is set to", function()
		local w = agent_window()
		w:advance(2000)
		eq(widget(w).command, "plugin.omp-usage.panel", "the settings panel unless set")
		w.kv.set("omp-usage.usage-opens", "details")
		w:advance(2000)
		eq(widget(w).command, "plugin.omp-usage.details", "the quota details")
	end)
end)

describe("the widget bar's omp Usage widget", function()
	local PLACED = { widgets = { { id = "cwd" }, { id = "omp-usage/usage", style = "ring" } } }
	local ALL = { ["omp-usage.mode"] = "all", ["omp-usage.order"] = { "anthropic", "openai-codex" } }

	-- What the widget draws for the focused pane (nil: nothing).
	local function usage(w: any): any
		local spec = w.widgets.usage
		return if spec then spec.render({ pane = 1, kind = "agent", program = "omp", busy = false, title = "omp" }) else nil
	end
	local function row_labeled(rows: { any }, label: string): any
		for _, row in rows do
			if row.label == label then
				return row
			end
		end
		return nil
	end
	local function heading_with(rows: { any }, text: string): boolean
		for _, row in rows do
			if row.heading and row.text == text then
				return true
			end
		end
		return false
	end
	local function selected_of(actions: { any }): string?
		for _, action in actions do
			if action.selected then
				return action.label
			end
		end
		return nil
	end
	-- A click on one of the card's buttons, as Tern delivers it: whether a handler took it.
	local function click(w: any, row: string, act: string): boolean
		for _, handler in w.handlers.widget_action or {} do
			if handler({ widget = "usage", row = row, act = act }, w.cx) then
				return true
			end
		end
		return false
	end
	local function has(s: string?, part: string): boolean
		return s ~= nil and string.find(s :: string, part, 1, true) ~= nil
	end
	-- Claude and Codex, for All providers.
	local function two_providers(now: number): any
		local codex = {
			F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 0.91, at = now + 3 * F.H, provider = "openai-codex" }),
			F.win({ label = "7d", key = "7d", ms = 7 * F.D, r = 0.58, at = now + 5 * F.D, provider = "openai-codex" }),
		}
		return F.doc(now, { extra_providers = { ["openai-codex"] = F.provider("openai-codex", "Codex", codex, now) } })
	end

	it("names the line's lead window and draws the hover card's rows as Tern's card rows", function()
		local w = agent_window({ prefs = PLACED })
		w:write_cache(F.doc(NOW))
		w:advance(2000)
		local view = usage(w)
		eq({ view.text, view.value, view.tone }, { "Claude 5H 62%", 0.62, nil }, "the lead window, filled to its share")
		local rows = view.card
		eq({ rows[1].heading, rows[1].text }, { true, "Claude usage" }, "the title heads a provider alone on the card")
		local five = row_labeled(rows, "5-hour window")
		eq({ five.text, five.meter, five.tone }, { "62% left", 0.62, nil }, "a window: its share over its meter")
		T.matches(rows[3].text, "^resets in 2h · ", "what the hover card says under it")
		eq(rows[3].tone, "muted", "quiet, as there")
		local last = rows[#rows]
		eq({ last.id, last.text, last.actions[1].id, last.actions[2].id }, { "open", "Current model", "details", "settings" }, "the last row")
		for _, row in rows do
			ok(not has(row.text, "settings") and not has(row.text, "palette"), "no hint row: the buttons say it")
		end
		local sheet = w.sheets.widget
		ok(has(sheet, ".wgc[data-widget='omp-usage/usage'] {\n\t--ou-g1-a: light-dark("), "Claude's colors on the card")
		ok(has(sheet, "[data-id='r1'] .wgc-plugin-v::before {\n\tcontent: \"\";"), "its logo before the title")
		ok(has(sheet, "[data-id='r2'] {\n\t--wgc-fill: linear-gradient(90deg, rgb(from var(--ou-g1-a) r g b), rgb(from var(--ou-g1-b) r g b));"), "a meter in Claude's colors")
		local saved: string? = nil
		for _, row in rows do
			if string.match(row.text or "", "^saved reset · in 10d") then
				saved = row.id
			end
		end
		ok(saved ~= nil, "the saved reset's row")
		ok(has(sheet, "[data-id='" .. tostring(saved) .. "'] .wgc-plugin-v {\n\tcolor: rgb(from var(--ou-g1-a) r g b);"), "in Claude's color, as the hover card has it")
	end)

	it("turns amber and red with its window, and says a used share as the line does", function()
		local w = agent_window({ prefs = PLACED })
		w:write_cache(F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.2 }) }))
		w:advance(2000)
		eq({ usage(w).text, usage(w).tone }, { "Claude 5H 20%", "warn" }, "25% left or less")
		eq(row_labeled(usage(w).card, "5-hour window").tone, "warn", "the window's row: Tern tints its meter")
		ok(not has(w.sheets.widget, "[data-id='r2'] {"), "no provider colors over Tern's tint")
		w:write_cache(F.doc(w.epoch_ms, { claude = F.claude(w.epoch_ms, { r5 = 0.08 }) }))
		w:advance(2000)
		eq({ usage(w).text, usage(w).tone }, { "Claude 5H 8%", "error" }, "10% left or less")
		w.kv.set("omp-usage.metric", "used")
		w:advance(2000)
		eq({ usage(w).text, usage(w).value, usage(w).tone }, { "Claude 5H 92%", 0.92, "error" }, "Shares: Used, toned by what's left")
		eq(row_labeled(usage(w).card, "5-hour window").text, "92% used", "the card says it the same")
	end)

	it("shows one provider at a time in tabs, while the line shows two to five", function()
		local w = agent_window({ prefs = PLACED, kv = ALL })
		w:write_cache(two_providers(NOW))
		w:advance(2000)
		local view = usage(w)
		eq(view.text, "Claude 5H 62%", "the focused agent's provider leads")
		local tabs = view.card[1]
		eq({ tabs.id, tabs.tabs, #tabs.actions, selected_of(tabs.actions) }, { "tab", true, 3, "All" }, "All, then each provider")
		eq({ tabs.actions[2].label, tabs.actions[3].label }, { "Claude", "Codex" }, "in the line's order")
		ok(heading_with(view.card, "Claude") and heading_with(view.card, "Codex"), "All: a heading each")
		ok(click(w, "tab", tabs.actions[3].id), "the tab's click is taken")
		view = usage(w)
		eq(selected_of(view.card[1].actions), "Codex", "the tab shows")
		eq({ view.card[2].heading, view.card[2].text }, { true, "Codex usage" }, "Codex alone, titled")
		ok(not heading_with(view.card, "Claude"), "without Claude")
		eq(view.text, "Claude 5H 62%", "the widget still names the lead window")
		w:advance(2000)
		eq(selected_of(usage(w).card[1].actions), "Codex", "kept across polls")
		ok(click(w, "tab", "all"), "All")
		eq(selected_of(usage(w).card[1].actions), "All", "every provider again")
		ok(click(w, "tab", tabs.actions[3].id), "Codex again")
		w.kv.set("omp-usage.mode", "current")
		w:advance(2000)
		ok(not usage(w).card[1].tabs, "one provider: no tabs")
		w.kv.set("omp-usage.mode", "all")
		w:advance(2000)
		eq(selected_of(usage(w).card[1].actions), "All", "back on All once the tab's provider had gone")
	end)

	it("shows tabs only while their names fit across the card", function()
		local function provider(id: string, label: string): any
			return F.provider(id, label, {
				F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 0.5, at = NOW + 2 * F.H, provider = id }),
				F.win({ label = "7d", key = "7d", ms = 7 * F.D, r = 0.5, at = NOW + 3 * F.D, provider = id }),
			}, NOW)
		end
		local doc = two_providers(NOW)
		doc.providers["kimi-code"] = provider("kimi-code", "Kimi")
		doc.providers["google-gemini-cli"] = provider("google-gemini-cli", "Gemini")
		local w = agent_window({ prefs = PLACED, kv = ALL })
		w:write_cache(doc)
		w:advance(2000)
		local tabs = usage(w).card[1]
		eq({ tabs.tabs, #tabs.actions }, { true, 5 }, "All and four short names")
		doc.providers["google-antigravity"] = provider("google-antigravity", "Antigravity")
		w:write_cache(doc)
		w:advance(2000)
		local rows = usage(w).card
		ok(not rows[1].tabs, "five, one of them long: past the card's width")
		ok(heading_with(rows, "Antigravity") or #rows >= 30, "every provider on the card instead")
	end)

	it("opens the quota details and the settings panel from its last row", function()
		local w = agent_window({ prefs = PLACED })
		w:write_cache(F.doc(NOW))
		w:advance(2000)
		local opened: { string } = {}
		w.cx.canvas.open = function(_self: any, spec: any): (number?, string?)
			table.insert(opened, spec.title)
			return nil, "no canvases in the Luau tests"
		end
		ok(click(w, "open", "details"), "Details")
		ok(click(w, "open", "settings"), "Settings")
		eq(opened, { "omp Usage details", "omp Usage settings" }, "what each opened")
	end)

	it("builds nothing while it isn't in the widget bar, and draws within a poll once it is", function()
		local w = agent_window({ prefs = { widgets = { { id = "cwd" } } } })
		w:write_cache(F.doc(NOW))
		w:advance(2000)
		ok(usage(w) == nil and w.sheets.widget == nil, "out of the bar: no view, no sheet")
		T.matches(line_text(w), "62%% left", "the line draws as ever")
		w.prefs = PLACED
		w:advance(1000)
		eq(usage(w).text, "Claude 5H 62%", "placed")
	end)

	it("keeps its card to Card height, and to the 32 rows Tern keeps", function()
		local windows: { any } = {}
		local names: { string } = {}
		for i = 1, 12 do
			local name = "team" .. i
			table.insert(names, name)
			table.insert(windows, F.win({ label = name .. " 5h", key = "5h", ms = 5 * F.H, r = 0.75, at = NOW + F.H, account = name }))
			table.insert(windows, F.win({ label = name .. " 7d", key = "7d", ms = 7 * F.D, r = 0.75, at = NOW + F.D, account = name }))
		end
		local doc = F.doc(NOW, { claude = windows, resets = {} })
		doc.providers.anthropic.accounts = H.json.array(names)
		local w = agent_window({ prefs = PLACED, kv = { ["omp-usage.card-rows"] = 50 } })
		w:write_cache(doc)
		w:advance(2000)
		local rows = usage(w).card
		ok(#rows <= 32, string.format("Card height 50: %d rows", #rows))
		eq(rows[#rows].id, "open", "the last row kept")
		w.kv.set("omp-usage.card-rows", 16)
		w:advance(2000)
		rows = usage(w).card
		ok(#rows <= 17, string.format("Card height 16: %d rows", #rows))
		local summed = 0
		for _, row in rows do
			if row.label and string.match(row.label, "^team%d+$") or string.match(row.text or "", "more account") then
				summed += 1
			end
		end
		ok(summed > 0, "accounts sum up as in the hover card")
	end)

	it("sums up the providers past what fits, and ends with its last row however many the line shows", function()
		local doc = two_providers(NOW)
		for _, id in { "kimi-code", "google-gemini-cli", "google-antigravity", "minimax-code", "opencode-go", "alibaba-token-plan", "synthetic" } do
			doc.providers[id] = F.provider(id, id, {
				F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 0.5, at = NOW + 2 * F.H, provider = id }),
				F.win({ label = "7d", key = "7d", ms = 7 * F.D, r = 0.5, at = NOW + 3 * F.D, provider = id }),
			}, NOW)
		end
		local w = agent_window({ prefs = PLACED, kv = { ["omp-usage.mode"] = "all", ["omp-usage.card-rows"] = 50 } })
		w:write_cache(doc)
		w:advance(2000)
		local rows = usage(w).card
		ok(#rows <= 32, string.format("nine providers: %d rows", #rows))
		eq(rows[#rows].id, "open", "its last row kept")
		local headings, summed = 0, 0
		for _, row in rows do
			if row.heading then
				headings += 1
				if row.label == "5H 50% · 7D 50%" then
					summed += 1
				end
			end
			ok(row.text ~= "More in the quota details", "none left for the details")
		end
		eq(headings, 9, "a heading for every provider")
		ok(summed >= 1, "the last ones summed up on theirs, their windows at its right")
	end)

	it("says an estimate's units in words", function()
		local doc = F.doc(NOW)
		local details = H.json.array({
			{ text = "2.15M tokens left", kind = "tokens-estimate", valueText = "2.15M tokens", window = "5h" },
			{ text = "USD 32.71 left", kind = "cost-estimate", valueText = "USD 32.71", window = "5h" },
		})
		doc.providers.anthropic.details = details
		doc.models["Opus 5.5"].details = details
		local w = agent_window({ prefs = PLACED })
		w:write_cache(doc)
		w:advance(2000)
		eq(row_labeled(usage(w).card, "Estimated remaining").text, "2.15M tokens · $32.71")
	end)

	it("shows All providers without an omp pane, and Current model's lack of one", function()
		local w = H.world({ now = NOW, kv = H.kv_store(ALL) })
		w.tern.runtime.os = "ios"
		w.prefs = PLACED
		w.panes = { { pane = 1, kind = "terminal", tab = 1, cwd = "C:\\work", title = "pwsh" } }
		w.focused = 1
		w:load("window")
		w:write_cache(two_providers(NOW))
		w:advance(2000)
		eq(usage(w).text, "Claude 5H 62%", "All providers, from the cache")
		w.kv.set("omp-usage.mode", "current")
		w:advance(2000)
		local view = usage(w)
		eq({ view.text, view.card[1].text, view.card[2].text }, { "", "No omp pane here, so no model to follow", "Current model" }, "no agent to follow")
	end)

	it("shows what it's set to show, whatever the line shows", function()
		local w = agent_window({ prefs = PLACED, kv = { ["omp-usage.order"] = { "anthropic", "openai-codex" }, ["omp-usage.widget-mode"] = "all" } })
		w:write_cache(two_providers(NOW))
		w:advance(2000)
		local rows = usage(w).card
		ok(heading_with(rows, "Claude") and heading_with(rows, "Codex"), "All providers on its card")
		eq(rows[#rows].text, "All providers", "its last row says so")
		ok(has(line_text(w), "Claude") and not has(line_text(w), "Codex"), "the line shows the current model's provider")
		w.kv.set("omp-usage.widget-mode", "line")
		w:advance(2000)
		rows = usage(w).card
		eq({ rows[1].heading, rows[1].text, rows[#rows].text }, { true, "Claude usage", "Current model" }, "Same as the line")
	end)

	it("names the window with the least left of all it shows, set to", function()
		local function doc(codex_7d: number): any
			local codex = {
				F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 0.91, at = NOW + 3 * F.H, provider = "openai-codex" }),
				F.win({ label = "7d", key = "7d", ms = 7 * F.D, r = codex_7d, at = NOW + 5 * F.D, provider = "openai-codex" }),
			}
			return F.doc(NOW, { extra_providers = { ["openai-codex"] = F.provider("openai-codex", "Codex", codex, NOW) } })
		end
		local w = agent_window({ prefs = PLACED, kv = ALL })
		w:write_cache(doc(0.58))
		w:advance(2000)
		eq(usage(w).text, "Claude 5H 62%", "the lead window unless set")
		w.kv.set("omp-usage.widget-lead", "lowest")
		w:advance(2000)
		eq({ usage(w).text, usage(w).value }, { "Claude 7D 41%", 0.41 }, "Claude's 7d, under Codex's 58%")
		w:write_cache(doc(0.3))
		w:advance(2000)
		eq({ usage(w).text, usage(w).value }, { "Codex 7D 30%", 0.3 }, "another provider's")
		-- `<1%` and `0%` both read as no whole percent: the cache's own share tells them apart
		w:write_cache(F.doc(NOW, {
			claude = {
				F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 0.004, at = NOW + 2 * F.H }),
				F.win({ label = "7d", key = "7d", ms = 7 * F.D, r = 0, at = NOW + 3 * F.D }),
			},
			resets = {},
		}))
		w:advance(2000)
		eq(usage(w).text, "Claude 7D 0%", "0% under <1%")
	end)

	it("says which account the window it names is of", function()
		local doc = F.doc(NOW, {
			claude = {
				F.win({ label = "alice 5h", key = "5h", ms = 5 * F.H, r = 0.55, at = NOW + 2 * F.H, account = "alice" }),
				F.win({ label = "alice 7d", key = "7d", ms = 7 * F.D, r = 0.38, at = NOW + 3 * F.D, account = "alice" }),
				F.win({ label = "bob 5h", key = "5h", ms = 5 * F.H, r = 0.2, at = NOW + 2 * F.H, account = "bob" }),
				F.win({ label = "bob 7d", key = "7d", ms = 7 * F.D, r = 0.09, at = NOW + 3 * F.D, account = "bob" }),
			},
			resets = {},
		})
		doc.providers.anthropic.accounts = H.json.array({ "alice", "bob" })
		local w = agent_window({ prefs = PLACED })
		w:write_cache(doc)
		w:advance(2000)
		eq(usage(w).text, "Claude alice 5H 55%", "the lead window, the first account's")
		w.kv.set("omp-usage.widget-lead", "lowest")
		w:advance(2000)
		eq(usage(w).text, "Claude bob 7D 9%", "the one with the least left, another account's")
		w.kv.set("omp-usage.widget-parts", { window = false })
		w:advance(2000)
		eq(usage(w).text, "Claude 9%", "the account goes with the window")
	end)

	it("says only the parts of its text that are on, and is its ring or bar alone with none", function()
		local w = agent_window({ prefs = PLACED, kv = { ["omp-usage.widget-parts"] = { provider = false } } })
		w:write_cache(F.doc(NOW))
		w:advance(2000)
		eq(usage(w).text, "5H 62%", "Provider off")
		w.kv.set("omp-usage.widget-parts", { provider = false, window = false, share = false })
		w:advance(2000)
		eq({ usage(w).text, usage(w).value }, { "", 0.62 }, "none: filled to its share as before")
		w.prefs = { widgets = { { id = "omp-usage/usage", style = "text" } } }
		w:advance(2000)
		eq(usage(w).text, "62%", "as text, which has no ring or bar: its share")
	end)

	it("lists a row per window in its Compact card, each with its countdown", function()
		local w = agent_window({ prefs = PLACED, kv = { ["omp-usage.widget-card"] = "compact" } })
		w:write_cache(F.doc(NOW))
		w:advance(2000)
		local rows = usage(w).card
		local five = row_labeled(rows, "5-hour window")
		eq({ five.text, five.meter }, { "62% left · 2h", 0.62 }, "its share and countdown over its meter")
		for _, row in rows do
			ok(not has(row.text, "resets in") and not has(row.text, "saved reset"), "nothing under a window: " .. tostring(row.text))
		end
		eq(#rows, 5, "the title, three windows and the last row")
	end)

	it("shows every provider on one card while Tabs is off", function()
		local w = agent_window({ prefs = PLACED, kv = { ["omp-usage.mode"] = "all", ["omp-usage.order"] = { "anthropic", "openai-codex" }, ["omp-usage.widget-tabs"] = false } })
		w:write_cache(two_providers(NOW))
		w:advance(2000)
		local rows = usage(w).card
		ok(not rows[1].tabs, "no tabs")
		ok(heading_with(rows, "Claude") and heading_with(rows, "Codex"), "a heading each")
	end)

	it("shows its card on a click, or opens the settings panel or the quota details, as set", function()
		local w = agent_window({ prefs = PLACED })
		w:write_cache(F.doc(NOW))
		w:advance(2000)
		eq(usage(w).command, nil, "Its card: Tern shows it")
		w.kv.set("omp-usage.widget-click", "panel")
		w:advance(2000)
		eq(usage(w).command, "plugin.omp-usage.panel", "Settings panel")
		w.kv.set("omp-usage.widget-click", "details")
		w:advance(2000)
		eq(usage(w).command, "plugin.omp-usage.details", "Quota details")
	end)

	it("is put in the widget bar and set up from the settings panel's Widget tab", function()
		local BAR = { { id = "cwd" }, { id = "status", style = "full" }, { id = "clock" } }
		local w = agent_window({ prefs = { widgets = table.clone(BAR) } })
		w:write_cache(F.doc(NOW))
		w:advance(2000)
		local view: any = nil
		w.cx.canvas.open = function(_self: any, spec: any): (number?, string?)
			view = spec.view
			return 7, nil
		end
		w.cx.canvas.set = function(_self: any, _pane: number, spec: any)
			view = spec.view
		end
		w.commands.panel.run(w.cx)
		-- the props of the panel's first node that `test` takes
		local function node(test: (any) -> boolean): any
			local found: any = nil
			local function walk(at: any)
				if found ~= nil or type(at) ~= "table" then
					return
				end
				if at.ui == "el" and type(at.args[2]) == "table" and test(at.args[2]) then
					found = at.args[2]
					return
				end
				for _, child in (if at.ui then at.args else at) do
					walk(child)
				end
			end
			walk(view)
			return found
		end
		local function pressed(click: string): boolean
			local pill = node(function(props: any): boolean
				return props.actions ~= nil and props.actions.click == click
			end)
			return pill ~= nil and pill.attrs["data-on"] == true
		end
		local function says(text: string): boolean
			return node(function(props: any): boolean
				return props.text == text
			end) ~= nil
		end
		local function act(name: string, value: string): boolean
			for _, handler in w.handlers.canvas_action do
				if handler({ title = "omp Usage settings", pane = 7, act = name, value = value }, w.cx) then
					return true
				end
			end
			return false
		end
		ok(act("tab", "widget"), "the Widget tab")
		ok(pressed("widget-place=off") and not pressed("widget-place=on"), "out of the bar")
		ok(act("widget-place", "on"), "On")
		eq(w.prefs.widgets, { { id = "cwd" }, { id = "omp-usage/usage" }, { id = "status", style = "full" }, { id = "clock" } }, "just before the Plugin segments")
		eq(usage(w).text, "Claude 5H 62%", "drawn at once")
		ok(pressed("widget-place=on") and says("Claude 5H 62%"), "the panel says it's there, and shows what it reads")
		ok(act("widget-part", "provider"), "Provider off")
		eq(w.kv.raw("omp-usage.widget-parts"), '{"provider":false}', "only what's off is stored")
		ok(says("5H 62%") and not pressed("widget-part=provider") and pressed("widget-part=share"), "its text without the provider")
		eq(act("widget-part", "plan"), false, "not a part of its text")
		ok(act("widget-tabs", "off"), "Tabs Off")
		eq(w.kv.raw("omp-usage.widget-tabs"), "false", "stored as a switch")
		ok(pressed("widget-tabs=off"), "the panel says so")
		eq(act("widget-mode", "everything"), false, "not a Show")
		ok(act("widget-place", "off"), "Off")
		eq(w.prefs.widgets, BAR, "the bar as it was, the gauge's style kept")
		ok(pressed("widget-place=off"), "the panel says so")
		ok(act("widget-place", "on"), "On again")
		w.prefs.widgets[2].style = "text" -- picked in the bar's editor
		ok(act("widget-place", "off") and act("widget-place", "on"), "Off, then On")
		eq(w.prefs.widgets[2], { id = "omp-usage/usage", style = "text" }, "back in the style it had")
		ok(act("widget-place", "off"), "Off for good")
		w.prefs = nil
		ok(act("widget-place", "on"), "with a Tern that can't say which widgets its bar has")
		eq(w.toasts[#w.toasts].text, "The widget bar didn't change", "said")
	end)

	it("is previewed on the panel's Widget tab as Tern draws it, following each setting", function()
		local codex = {
			F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 0.91, at = NOW + 3 * F.H, provider = "openai-codex" }),
			F.win({ label = "7d", key = "7d", ms = 7 * F.D, r = 0.58, at = NOW + 5 * F.D, provider = "openai-codex" }),
		}
		local doc = F.doc(NOW, { extra_providers = { ["openai-codex"] = F.provider("openai-codex", "Codex", codex, NOW) } })
		local w = agent_window({ prefs = { widgets = { { id = "status" } } }, kv = { ["omp-usage.order"] = { "anthropic", "openai-codex" } } })
		w:write_cache(doc)
		w:advance(2000)
		local view: any = nil
		w.cx.canvas.open = function(_self: any, spec: any): (number?, string?)
			view = spec.view
			return 7, nil
		end
		w.cx.canvas.set = function(_self: any, _pane: number, spec: any)
			view = spec.view
		end
		-- the props of every node of the panel's that `test` takes
		local function all(test: (any) -> boolean): { any }
			local found: { any } = {}
			local function walk(at: any)
				if type(at) ~= "table" then
					return
				end
				if at.ui == "el" and type(at.args[2]) == "table" and test(at.args[2]) then
					table.insert(found, at.args[2])
				end
				for _, child in (if at.ui then at.args else at) do
					walk(child)
				end
			end
			walk(view)
			return found
		end
		local function of(class: string): { any }
			return all(function(props: any): boolean
				return props.class == class
			end)
		end
		local function texts(class: string): { string }
			local out: { string } = {}
			for _, props in of(class) do
				table.insert(out, props.text)
			end
			return out
		end
		local function act(name: string, value: string)
			for _, handler in w.handlers.canvas_action do
				if handler({ title = "omp Usage settings", pane = 7, act = name, value = value }, w.cx) then
					return
				end
			end
			error("no handler took " .. name)
		end
		w.commands.panel.run(w.cx)
		act("tab", "widget")
		eq({ of("oup-wstage")[1].attrs["data-off"], of("oup-wi")[1].attrs["data-style"] }, { true, "ring" }, "out of the bar: its default style, faded")
		eq(texts("oup-wi-text"), { "Claude 5H 62%" }, "the widget's text")
		eq(texts("wgc-plugin-v")[1], "Claude usage", "its card: the title, as Tern heads one provider")
		eq({ texts("oup-wc-k")[1], texts("wgc-plugin-v oup-wc-v")[1] }, { "5-hour window", "62% left" }, "a window and its share")
		local sheet = string.gsub(w.sheets.panel or "", "\n", " ")
		ok(string.find(sheet, "%.oup%-wcard {%s+%-%-ou%-g1%-a:") ~= nil, "Claude's colors on the card")
		ok(string.find(sheet, "%[data%-row='r2'%] %.oup%-wc%-fill {%s+width: 62%.0%%;") ~= nil, "its meter as full as its share")
		ok(string.find(sheet, "%[data%-row='r2'%] {%s+%-%-wgc%-fill: linear%-gradient") ~= nil, "in Claude's colors")
		ok(string.find(sheet, "conic%-gradient%(rgb%(from var%(%-%-oup%-wi%-arc%) r g b%) 223%.2deg") ~= nil, "the ring as full as the share")
		act("widget-card", "compact")
		eq(texts("wgc-plugin-v oup-wc-v")[1], "62% left · 2h", "Compact")
		act("widget-mode", "all")
		local tabs = of("oup-wc-tab")
		eq({ #tabs, tabs[1].text, tabs[1].attrs["data-on"], tabs[3].text }, { 3, "All", true, "Codex" }, "All providers: their tabs, All on")
		act("widget-place", "on")
		w.prefs.widgets[1].style = "bar"
		w:advance(2000)
		eq({ of("oup-wstage")[1].attrs["data-off"], of("oup-wi")[1].attrs["data-style"], #of("oup-wi-fill") }, { nil, "bar", 1 }, "in the bar, as a bar")
		w.kv.set("omp-usage.widget-parts", { provider = false, window = false, share = false })
		w:advance(2000)
		eq(#of("oup-wi-text"), 0, "no text: the bar alone")
	end)

	it("is set up from the palette as from the panel", function()
		local w = agent_window({ prefs = { widgets = { { id = "status" } } } })
		w:write_cache(F.doc(NOW))
		w:advance(2000)
		-- picks the item labeled `label` in the picker last opened (nil: Esc)
		local function answer(label: string?)
			local asked = w.picks[#w.picks]
			if label == nil then
				asked.answer(nil)
				return
			end
			for _, item in asked.spec.items do
				if item.label == label then
					asked.answer(item)
					return
				end
			end
			error("no item labeled " .. tostring(label))
		end
		w.commands.settings.run(w.cx)
		answer("omp Usage widget…")
		answer("In the widget bar")
		eq(w.prefs.widgets, { { id = "omp-usage/usage" }, { id = "status" } }, "placed")
		answer("Shows…")
		answer("All providers")
		eq(w.kv.raw("omp-usage.widget-mode"), '"all"', "Shows")
		answer("Its text…")
		answer("Window")
		answer(nil)
		eq(w.kv.raw("omp-usage.widget-parts"), '{"window":false}', "Its text")
		answer("Tabs…")
		answer("Off")
		eq(w.kv.raw("omp-usage.widget-tabs"), "false", "Tabs")
		local menu = w.picks[#w.picks].spec.items
		eq({ menu[1].detail, menu[2].detail, menu[4].detail, menu[6].detail }, { "on", "All providers", "provider, share", "off" }, "the menu says what's set")
		eq(usage(w).text, "Claude 62%", "the widget follows")
		answer(nil)
		eq(#w.picks, 10, "Esc closes the menu")
	end)
end)

describe("the settings panel's tabs", function()
	-- The panel as it opens, and as each change draws it again (`w.panel`: its view).
	local function panel_window(opts: any?): any
		local w = agent_window(opts)
		w:write_cache(F.doc(NOW))
		w:advance(2000)
		w.cx.canvas.open = function(_self: any, spec: any): (number?, string?)
			w.panel = spec.view
			return 7, nil
		end
		w.cx.canvas.set = function(_self: any, _pane: number, spec: any)
			w.panel = spec.view
		end
		return w
	end
	-- What the panel's view holds: its sections' keys in order, and its buttons' props by what a click sends.
	local function drawn(w: any): ({ string }, { [string]: any })
		local keys: { string } = {}
		local buttons: { [string]: any } = {}
		local function walk(at: any)
			if type(at) ~= "table" then
				return
			end
			if at.ui == "el" and type(at.args[2]) == "table" then
				local props = at.args[2]
				if props.class == "oup-sec" then
					table.insert(keys, props.key)
				end
				if props.actions and props.actions.click then
					buttons[props.actions.click] = props
				end
			end
			for _, child in (if at.ui then at.args else at) do
				walk(child)
			end
		end
		walk(w.panel)
		return keys, buttons
	end
	local function act(w: any, name: string, value: string): boolean
		for _, handler in w.handlers.canvas_action do
			if handler({ title = "omp Usage settings", pane = 7, act = name, value = value }, w.cx) then
				return true
			end
		end
		return false
	end

	it("show one tab's sections at a time, Line first, and keep the one picked", function()
		local w = panel_window()
		w.commands.panel.run(w.cx)
		local keys, buttons = drawn(w)
		eq(keys, { "preview", "display", "show" }, "Line: the preview, Display and Show")
		eq(buttons["tab=line"].attrs["aria-selected"], "true", "Line shown")
		ok(buttons["card-rows=26"] ~= nil and buttons["pace=ahead"] ~= nil, "the card's settings under the preview")
		ok(act(w, "tab", "providers"), "Providers")
		keys, buttons = drawn(w)
		eq(keys, { "preview", "providers", "colors" }, "Providers: the same preview over Providers and Colors")
		ok(buttons["card-rows=26"] == nil, "without the card's settings")
		eq({ buttons["tab=providers"].attrs["aria-selected"], buttons["tab=line"].attrs["aria-selected"] }, { "true", "false" }, "Providers shown")
		ok(act(w, "tab", "widget"), "Widget")
		eq((drawn(w)), { "widget", "widget-bar" }, "Widget: the widget and the gauge")
		ok(act(w, "tab", "alerts"), "Alerts & updates")
		eq((drawn(w)), { "alerts", "updates" }, "Alerts & updates")
		eq(act(w, "tab", "everything"), false, "not a tab")
		eq((drawn(w)), { "alerts", "updates" }, "still Alerts & updates")
		eq(w.kv.raw("omp-usage.panel-tab"), '"alerts"', "kept")
		ok(act(w, "close", ""), "closed")
		w.commands.panel.run(w.cx)
		eq((drawn(w)), { "alerts", "updates" }, "it opens again where it was")
		ok(act(w, "close", ""), "closed again")
		w.kv.set("omp-usage.panel-tab", "widget") -- picked in another window
		w.commands.panel.run(w.cx)
		eq((drawn(w)), { "widget", "widget-bar" }, "it opens on the tab picked last in any window")
	end)

	it("open on the tab picked before a reload, and on the Widget tab from the widget's card", function()
		local w = panel_window({ prefs = { widgets = { { id = "omp-usage/usage" } } }, kv = { ["omp-usage.panel-tab"] = "providers" } })
		w.commands.panel.run(w.cx)
		eq((drawn(w)), { "preview", "providers", "colors" }, "the tab kept across the reload")
		for _, handler in w.handlers.widget_action do
			if handler({ widget = "usage", row = "open", act = "settings" }, w.cx) then
				break
			end
		end
		eq((drawn(w)), { "widget", "widget-bar" }, "Settings on the widget's card")
		eq(w.kv.raw("omp-usage.panel-tab"), '"widget"', "kept as the last tab")
	end)

	it("offer Slanted and Vertical while the style is Blocks, in the panel and the palette", function()
		local w = panel_window()
		local function in_palette(): boolean
			w.commands.settings.run(w.cx)
			local menu = w.picks[#w.picks]
			local found = false
			for _, item in menu.spec.items do
				found = found or item.label == "Blocks…"
			end
			menu.answer(nil)
			return found
		end
		w.commands.panel.run(w.cx)
		local _, buttons = drawn(w)
		eq({ buttons["display-blocks=vertical"] == nil, in_palette() }, { true, false }, "Instrument has no blocks")
		ok(act(w, "display-style", "blocks"), "Blocks")
		_, buttons = drawn(w)
		eq({ buttons["display-blocks=slanted"].attrs["data-on"], buttons["display-blocks=vertical"].attrs["data-on"], in_palette() }, { true, nil, true }, "Slanted until one is picked")
		ok(act(w, "display-blocks", "vertical"), "Vertical")
		_, buttons = drawn(w)
		eq({ buttons["display-blocks=vertical"].attrs["data-on"], w.kv.raw("omp-usage.blocks") }, { true, '"vertical"' }, "picked and kept")
		eq(act(w, "display-blocks", "round"), false, "not a choice")
		ok(act(w, "display-style", "ring"), "Dial")
		_, buttons = drawn(w)
		eq({ buttons["display-blocks=vertical"] == nil, w.kv.raw("omp-usage.blocks") }, { true, '"vertical"' }, "gone with the style, kept for its return")
	end)

	it("mark Alerts & updates while an update waits", function()
		local w = panel_window({ kv = { ["omp-usage.update-pending"] = { sha = string.rep("c2", 20), short = "c2c2c2c", version = "9.1.0", latest = string.rep("c2", 20) } } })
		w.commands.panel.run(w.cx)
		local _, buttons = drawn(w)
		eq({ buttons["tab=alerts"].attrs["data-dot"], buttons["tab=line"].attrs["data-dot"] }, { true, nil }, "a dot on Alerts & updates alone")
	end)
end)

describe("the line", function()
	it("follows a model switch within a poll", function()
		local doc = F.doc(NOW, { chips = { "Opus 5.5" } })
		local fable = F.claude(NOW, { r5 = 0.11, r7 = 0.12, rf = 0.13 })
		doc.models["Fable 5"] = F.model("anthropic", "Claude", fable, NOW)
		local w = agent_window()
		w:write_cache(doc)
		w:advance(1000)
		T.matches(line_text(w), "5H ━━━━━━━━ 62%% left", "Opus 5.5")
		w.surfaces[1] = dock_tree("Fable 5", {})
		w:advance(1000)
		T.matches(line_text(w), "5H ━━━━━━━━ 11%% left", "Fable 5, a second later")
	end)

	it("draws old numbers faint", function()
		local w = agent_window()
		w:write_cache(F.doc(NOW, { observed = NOW - 11 * F.M }))
		w:advance(1000)
		ok(string.find(w.sheets.usage or "", "r g b / 45%)", 1, true) ~= nil, "faded paint in the sheet")
	end)

	it("keeps polling after an error in a refresh, warning at most once a minute", function()
		local w = agent_window()
		w:write_cache(F.doc(NOW))
		local focused = w.cx.session.focused
		w.cx.session.focused = function(_self: any): number?
			error("surface gone")
		end
		w:advance(125000)
		local warnings = w:warnings()
		eq(#warnings, 3, "warnings in 125 s")
		T.matches(warnings[1], "the line's poll failed", "what they say")
		w.cx.session.focused = focused
		w:advance(1000)
		T.matches(line_text(w), "^Claude", "the line draws again")
	end)

	it("redraws when only the card's height changes", function()
		local now = NOW
		local accounts: { string } = {}
		local windows: { any } = {}
		for i = 1, 10 do
			local name = "acct" .. tostring(i)
			table.insert(accounts, name)
			table.insert(windows, F.win({ label = name .. " 5h", key = "5h", ms = 5 * F.H, r = 0.5 + i / 100, at = now + 2 * F.H, account = name }))
			table.insert(windows, F.win({ label = name .. " 7d", key = "7d", ms = 7 * F.D, r = 0.3 + i / 100, at = now + 3 * F.D, account = name }))
		end
		local doc = F.doc(now)
		doc.providers.anthropic = F.provider("anthropic", "Claude", windows, now, { accounts = accounts })
		doc.models["Opus 5.5"] = F.model("anthropic", "Claude", windows, now)
		local w = agent_window()
		w:write_cache(doc)
		w:advance(1000)
		local before = w.sheets.usage
		w.kv.set("omp-usage.card-rows", 16)
		w:advance(1000)
		ok(w.sheets.usage ~= before, "the sheet was rebuilt")
	end)

	it("redraws when Show pace changes", function()
		local w = agent_window()
		-- 5h runs ahead (1.3×), 7d lasts past its reset (0.4×)
		w:write_cache(F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.2, in5 = 2 * F.H, r7 = 0.8, in7 = 3.5 * F.D }) }))
		local function has(text: string): boolean
			w:advance(1000)
			local sheet = string.gsub(w.sheets.usage or "", "\194\160", " ")
			return string.find(sheet, text, 1, true) ~= nil
		end
		ok(has("1.3× pace · empty ~45m"), "When ahead: the window running ahead")
		ok(not has("left at reset"), "When ahead: no other")
		w.kv.set("omp-usage.pace", "always")
		ok(has("0.4× pace · ~60% left at reset"), "Always: the window that lasts too")
		ok(has("1.3× pace"), "Always: the window running ahead still")
		w.kv.set("omp-usage.pace", "off")
		ok(not has("× pace"), "Off: none")
		w.kv.set("omp-usage.pace", "ahead")
		ok(has("1.3× pace") and not has("left at reset"), "When ahead again")
	end)

	it("says which accounts a combined view lacks on a note of its own, not as the provider's", function()
		local alice = {
			F.win({ label = "alice 5h", key = "5h", ms = 5 * F.H, r = 0.55, at = NOW + 2 * F.H, account = "alice" }),
			F.win({ label = "alice 7d", key = "7d", ms = 7 * F.D, r = 0.38, at = NOW + 3 * F.D, account = "alice" }),
		}
		local doc = F.doc(NOW)
		doc.providers.anthropic = F.provider("anthropic", "Claude", alice, NOW, { accounts = { "alice", "bob" } })
		local w = agent_window({ kv = { ["omp-usage.mode"] = "all", ["omp-usage.account"] = { anthropic = "\1combined" } } })
		w:write_cache(doc)
		w:advance(1000)
		local sheet = string.gsub(w.sheets.usage or "", "\194\160", " ")
		ok(string.find(sheet, "1 of 2 accounts · no current numbers for bob", 1, true) ~= nil, "the note in the card")
		ok(string.find(sheet, "Provider · 1 of 2 accounts", 1, true) == nil, "not labelled `Provider ·`")
	end)
end)

describe("status facts in omp's bar", function()
	it("hides the facts the line redraws in the focused pane, and draws other statuses on the line", function()
		local w = agent_window({ facts = { USAGE, OTHER } })
		w:write_cache(F.doc(NOW))
		w:advance(1000)
		local sheet = w.sheets.usage or ""
		ok(string.find(sheet, '.tn-pane.on [data-role=\'omp.composer.bar\'] [data-id="3.bar/extras/hook-0"]', 1, true) ~= nil, "usage fact hidden")
		T.matches(line_text(w), "demo: other extension$", "the other status ends the line")
	end)

	it("leaves other extensions' statuses in omp's bar while Other statuses is off, and takes them back with it on", function()
		local w = agent_window({ facts = { USAGE, OTHER }, kv = { ["omp-usage.line-parts"] = { others = false } } })
		w:write_cache(F.doc(NOW))
		w:advance(1000)
		local sheet = w.sheets.usage or ""
		ok(string.find(sheet, '[data-id="3.bar/extras/hook-0"]', 1, true) ~= nil, "the usage fact is hidden: the line redraws it")
		ok(string.find(sheet, '[data-id="3.bar/extras/hook-1"]', 1, true) == nil, "the other status stays in the bar")
		T.matches(line_text(w), "83%% left  3d 4h$", "and off the line")
		w.kv.set("omp-usage.line-parts", {})
		w:advance(1000)
		ok(string.find(w.sheets.usage or "", '[data-id="3.bar/extras/hook-1"]', 1, true) ~= nil, "on again: hidden in the bar")
		T.matches(line_text(w), "demo: other extension$", "and drawn on the line")
	end)

	it("redraws within a poll when a Display setting changes", function()
		local w = agent_window()
		w:write_cache(F.doc(NOW))
		w:advance(1000)
		T.matches(line_text(w), "5H ━━━━━━━━ 62%% left", "Instrument")
		w.kv.set("omp-usage.style", "ring")
		w:advance(1000)
		T.matches(line_text(w), "◑ 5H 62%% left", "Dial")
		w.kv.set("omp-usage.metric", "used")
		w:advance(1000)
		T.matches(line_text(w), "5H 38%% used", "used")
		w.kv.set("omp-usage.place", "stack")
		w:advance(1000)
		ok(string.find(w.sheets.usage or "", "white-space: pre;", 1, true) ~= nil, "Stacked")
	end)

	it("hides the extension's usage status in every agent pane while their lines come from the cache", function()
		local panes = { { pane = 1, kind = "agent", tab = 1, cwd = "C:\\work" }, { pane = 2, kind = "agent", tab = 1, cwd = "C:\\work" } }
		local surfaces = { [1] = dock_tree("Opus 5.5", { USAGE, OTHER }), [2] = dock_tree("Opus 5.5", { USAGE, OTHER }) }
		local w = agent_window({ panes = panes, surfaces = surfaces })
		w:write_cache(F.doc(NOW))
		w:advance(6000)
		eq(w.sheets["usage-facts"], ".tn-pane.agent [data-role='omp.composer.bar'] [data-id=\"3.bar/extras/hook-0\"]:not(:where(.sf-compact *)) {\n\tdisplay: none !important;\n}\n", "usage hidden (but in Tern's compact composer, which has no line), the other status kept")
		w:write_cache(F.doc(w.epoch_ms, { observed = w.epoch_ms - 31 * F.M }))
		w:advance(6000)
		eq(w.sheets["usage-facts"], "", "the status is the line's fallback again: shown")
	end)

	it("reads dozens of agent panes a few at a time, inside Tern's 50 ms for a timer", function()
		-- each in a tab of its own, so only the facts read the panes beside the focused one
		local panes, trees = {}, {}
		for i = 1, 12 do
			table.insert(panes, { pane = i, kind = "agent", tab = i, cwd = "C:\\work" })
			trees[i] = dock_tree("Opus 5.5", { USAGE, OTHER })
		end
		local w = agent_window({ panes = panes, surfaces = trees })
		-- a busy composer: each read takes 8 ms of the call it is in
		local spent = 0
		local reads: { [number]: number } = {}
		local mono = w.tern.now
		w.tern.now = function(): number
			return mono() + spent
		end
		w.surfaces = setmetatable({}, {
			__index = function(_, pane: number): any
				spent += 8
				if pane ~= 1 then
					reads[w.mono] = (reads[w.mono] or 0) + 1
				end
				return trees[pane]
			end,
		})
		w:write_cache(F.doc(NOW))
		w:advance(6000)
		eq(w.sheets["usage-facts"], ".tn-pane.agent [data-role='omp.composer.bar'] [data-id=\"3.bar/extras/hook-0\"]:not(:where(.sf-compact *)) {\n\tdisplay: none !important;\n}\n", "every pane read: usage hidden")
		local calls, most = 0, 0
		for _, n in reads do
			calls += 1
			most = math.max(most, n)
		end
		ok(calls > 1 and most <= 3, "over several calls, 20 ms of reads each (" .. tostring(calls) .. " calls, at most " .. tostring(most) .. " panes)")
	end)

	it("keeps a remote pane's usage status, and its line on the status", function()
		local panes = { { pane = 1, kind = "agent", tab = 1, cwd = "C:\\work" }, { pane = 2, kind = "agent", tab = 1, cwd = "C:\\work" } }
		local surfaces = { [1] = dock_tree("Opus 5.5", { USAGE }), [2] = dock_tree("Opus 5.5", { USAGE }) }
		local hosts = {
			{ id = 0, name = "local", kind = "local", panes = { 1 }, sessions = {}, current = true, state = "connected" },
			{ id = 1, name = "box", kind = "remote", panes = { 2 }, sessions = {}, current = false, state = "connected" },
		}
		local w = agent_window({ panes = panes, surfaces = surfaces, hosts = hosts, focused = 2 })
		w:write_cache(F.doc(NOW))
		w:advance(6000)
		eq(w.sheets["usage-facts"], "", "nothing hidden across panes")
		T.matches(line_text(w), "5H ━━━━━━━━ 33%% left", "the remote pane's line is its status")
	end)

	it("reads omp 19.2's bar: hides the usage fact the line redraws, and falls back to it once the cache is old", function()
		local w = agent_window({ surfaces = { [1] = dock_tree_19("Opus 5.5", { CONTEXT, OTHER, USAGE }) } })
		w:write_cache(F.doc(NOW))
		w:advance(1000)
		local sheet = w.sheets.usage or ""
		ok(string.find(sheet, "[data-id=\"" .. HOOK_19 .. "2\"]", 1, true) ~= nil, "usage fact hidden, by its full id")
		ok(string.find(sheet, "[data-id=\"" .. HOOK_19 .. "0\"]", 1, true) == nil, "the context gauge stays")
		T.matches(line_text(w), "demo: other extension$", "the other status ends the line")
		w:write_cache(F.doc(w.epoch_ms, { observed = w.epoch_ms - 31 * F.M }))
		w:advance(1000)
		T.matches(line_text(w), "5H ━━━━━━━━ 33%% left", "31 min: the line is the status")
	end)

	it("reads the composer of a pane whose agents tray fills a whole read of the dock", function()
		local composer = dock_tree_19("Opus 5.5", {}).main.c[1]
		-- Tern's 500 nodes end in the tray, before the composer (`more`: what the read left out)
		local tray = { id = "dock/3~1", k = "col", p = { role = "omp.tray" }, c = {} }
		local dock = { main = { id = "dock", k = "col", more = 30, c = { tray } }, surface = { id = "s:1" } }
		local w = agent_window({
			surfaces = {
				[1] = function(opts: any): any
					return if opts.root == "dock/composer" then { main = composer, surface = { id = "s:1" } } else dock
				end,
			},
		})
		w:write_cache(F.doc(NOW))
		w:advance(1000)
		T.matches(line_text(w), "5H ━━━━━━━━ 62%% left", "the line for the chip's model")
	end)

	it("reads the whole dock of an omp whose composer isn't `dock/composer`", function()
		local tree = dock_tree("Opus 5.5", { USAGE })
		local w = agent_window({
			surfaces = {
				-- (Tern answers nil for a root no node has)
				[1] = function(opts: any): any
					return if opts.root == "dock" then tree else nil
				end,
			},
		})
		w:write_cache(F.doc(NOW))
		w:advance(1000)
		T.matches(line_text(w), "5H ━━━━━━━━ 62%% left", "the line for the chip's model")
		ok(string.find(w.sheets.usage or "", '[data-id="3.bar/extras/hook-0"]', 1, true) ~= nil, "and its usage fact hidden in the bar")
	end)

	it("reads omp 19.2's bar: hides the usage status in every agent pane while their lines come from the cache", function()
		local panes = { { pane = 1, kind = "agent", tab = 1, cwd = "C:\\work" }, { pane = 2, kind = "agent", tab = 1, cwd = "C:\\work" } }
		local facts = { CONTEXT, OTHER, USAGE }
		local surfaces = { [1] = dock_tree_19("Opus 5.5", facts), [2] = dock_tree_19("Opus 5.5", facts) }
		local w = agent_window({ panes = panes, surfaces = surfaces })
		w:write_cache(F.doc(NOW))
		w:advance(6000)
		eq(w.sheets["usage-facts"], ".tn-pane.agent [data-role='omp.composer.bar'] [data-id=\"" .. HOOK_19 .. "2\"]:not(:where(.sf-compact *)) {\n\tdisplay: none !important;\n}\n", "usage hidden, the others kept")
		w:write_cache(F.doc(w.epoch_ms, { observed = w.epoch_ms - 31 * F.M }))
		w:advance(6000)
		eq(w.sheets["usage-facts"], "", "the status is the line's fallback again: shown")
	end)

	it("hides omp's own usage segment while the line shows numbers, and keeps it when the line has none", function()
		local OMP_USAGE = "Max 20x · 7d 16% (1d 15h) · ✦ 1 exp 5d 3h"
		local SEG = "[data-id=\"dock/composer/0/bar/extras~1/usage\"]"
		local panes = { { pane = 1, kind = "agent", tab = 1, cwd = "C:\\work" }, { pane = 2, kind = "agent", tab = 1, cwd = "C:\\work" } }
		local surfaces = { [1] = dock_tree_19("Opus 5.5", { CONTEXT, OTHER }, OMP_USAGE), [2] = dock_tree_19("Opus 5.5", { CONTEXT }, OMP_USAGE) }
		local w = agent_window({ panes = panes, surfaces = surfaces })
		w:write_cache(F.doc(NOW))
		w:advance(6000)
		ok(string.find(w.sheets.usage or "", SEG, 1, true) ~= nil, "hidden in the focused pane's bar")
		ok(string.find(w.sheets["usage-facts"] or "", SEG, 1, true) ~= nil, "and in every agent pane's")
		T.matches(line_text(w), "demo: other extension$", "its text is never read as another status")
		-- 31 minutes on, with no usage status to fall back to, the line shows no numbers: omp's segment is the usage
		w:write_cache(F.doc(w.epoch_ms, { observed = w.epoch_ms - 31 * F.M }))
		w:advance(6000)
		ok(string.find(w.sheets.usage or "", SEG, 1, true) == nil, "shown again in the focused pane")
		ok(string.find(w.sheets["usage-facts"] or "", SEG, 1, true) == nil, "and in the others")
	end)
end)

describe("omp panes beside the focused one", function()
	local function unfocused_text(w: any): string?
		local content = string.match(w.sheets["usage-unfocused"] or "", 'content: "([^"]*)"')
		return if content then (string.gsub(content, "\194\160", " ")) else nil
	end

	it("draw the line over their composers when they all show the same one", function()
		local panes = {
			{ pane = 1, kind = "agent", tab = 1, cwd = "C:\\work" },
			{ pane = 2, kind = "agent", tab = 1, cwd = "C:\\work" },
			{ pane = 3, kind = "agent", tab = 1, cwd = "C:\\work" },
		}
		local surfaces = { [1] = dock_tree("Opus 5.5", {}), [2] = dock_tree("Opus 5.5", {}), [3] = dock_tree("Opus 5.5", {}) }
		local w = agent_window({ panes = panes, surfaces = surfaces })
		w:write_cache(F.doc(NOW))
		w:advance(1000)
		local sheet = w.sheets["usage-unfocused"] or ""
		ok(string.find(sheet, ".tn-pane.agent:not(.on) .sf-meter[data-role='omp.composer.context']" .. w:load("render").ON_METER .. "::before", 1, true) ~= nil, "on every other omp pane's meter")
		T.matches(unfocused_text(w), "^Claude  5H ━━━━━━━━ 62%% left", "the line the focused pane shows")
		ok(string.find(w.sheets.usage or "", ":not(.on)", 1, true) == nil, "the focused pane's sheet stays its own")
	end)

	it("draw none while they'd show different lines: a pane can't be told apart in CSS", function()
		local panes = {
			{ pane = 1, kind = "agent", tab = 1, cwd = "C:\\work" },
			{ pane = 2, kind = "agent", tab = 1, cwd = "C:\\work" },
			{ pane = 3, kind = "agent", tab = 1, cwd = "C:\\work" },
		}
		local surfaces = { [1] = dock_tree("Opus 5.5", {}), [2] = dock_tree("Opus 5.5", {}), [3] = dock_tree("Unknown 1", { USAGE }) }
		local w = agent_window({ panes = panes, surfaces = surfaces })
		w:write_cache(F.doc(NOW))
		w:advance(1000)
		eq(w.sheets["usage-unfocused"], nil, "no sheet")
		surfaces[3] = dock_tree("Opus 5.5", {})
		w:advance(5000)
		ok(unfocused_text(w) ~= nil, "the same again: drawn (they're looked at again every 5s)")
		surfaces[3] = dock_tree("Unknown 1", { USAGE })
		w:advance(5000)
		eq(w.sheets["usage-unfocused"], "", "and taken off when they part")
	end)

	it("draw it with several providers shown, whichever provider each pane's session is on", function()
		local codex = { F.win({ label = "7d", ms = 7 * F.D, r = 0.3, at = NOW + 3 * F.D, provider = "openai-codex" }) }
		local doc = F.doc(NOW, { extra_providers = { ["openai-codex"] = F.provider("openai-codex", "Codex", codex, NOW) } })
		doc.models["GPT-6 Luna"] = F.model("openai-codex", "Codex", codex, NOW)
		for mode, drawn in { selected = true, all = true, current = false } do
			local panes, surfaces = {}, {}
			for i, chip in { "Opus 5.5", "Opus 5.5", "GPT-6 Luna" } do
				panes[i] = { pane = i, kind = "agent", tab = 1, cwd = "C:\\work" }
				surfaces[i] = dock_tree(chip, {})
			end
			local w = agent_window({ panes = panes, surfaces = surfaces, kv = { ["omp-usage.mode"] = mode, ["omp-usage.selected"] = { "anthropic", "openai-codex" } } })
			w:write_cache(doc)
			w:advance(1000)
			eq((unfocused_text(w) ~= nil), drawn, mode)
		end
	end)

	it("show the line while another block beside them has focus, and only the focused tab's count", function()
		local panes = {
			{ pane = 1, kind = "agent", tab = 1, cwd = "C:\\work" },
			{ pane = 5, kind = "file", tab = 1, cwd = "C:\\work" },
			{ pane = 7, kind = "agent", tab = 2, cwd = "C:\\work" },
		}
		local surfaces = { [1] = dock_tree("Opus 5.5", {}), [7] = dock_tree("Unknown 1", { USAGE }) }
		local w = agent_window({ panes = panes, surfaces = surfaces, focused = 5 })
		w:write_cache(F.doc(NOW))
		w:advance(1000)
		T.matches(unfocused_text(w), "^Claude  5H ━━━━━━━━ 62%% left", "the omp pane beside the file")
		eq(w.sheets.usage, nil, "no line for the focused file")
		w.focused = 1
		w:advance(1000)
		eq(w.sheets["usage-unfocused"], "", "the omp pane focused: it has the line, and nothing is beside it")
		ok(line_text(w) ~= nil, "on the focused pane")
	end)

	it("follow a change of the account a provider shows, within the minute", function()
		local panes = { { pane = 1, kind = "agent", tab = 1, cwd = "C:\\work" }, { pane = 2, kind = "agent", tab = 1, cwd = "C:\\work" } }
		local surfaces = { [1] = dock_tree("Opus 5.5", {}), [2] = dock_tree("Opus 5.5", {}) }
		local w = agent_window({ panes = panes, surfaces = surfaces })
		local seats = {
			F.win({ label = "alice 5h", key = "5h", ms = 5 * F.H, r = 0.55, at = NOW + 2 * F.H, account = "alice" }),
			F.win({ label = "bob 5h", key = "5h", ms = 5 * F.H, r = 0.2, at = NOW + 2 * F.H, account = "bob" }),
		}
		local doc = F.doc(NOW)
		doc.providers.anthropic = F.provider("anthropic", "Claude", seats, NOW, { accounts = { "alice", "bob" } })
		doc.models["Opus 5.5"] = F.model("anthropic", "Claude", seats, NOW)
		w:write_cache(doc)
		w:advance(1000)
		T.matches(unfocused_text(w), "alice", "both accounts")
		-- each account setting the line follows: which account it shows, their order, which are on
		for _, change in {
			{ "omp-usage.account", { anthropic = "bob" }, function(text: string): boolean return not string.find(text, "alice", 1, true) end },
			{ "omp-usage.account", {}, function(text: string): boolean return string.find(text, "alice", 1, true) ~= nil end },
			{ "omp-usage.account-order", { anthropic = { "bob", "alice" } }, function(text: string): boolean return (string.find(text, "bob", 1, true) or math.huge) < (string.find(text, "alice", 1, true) or 0) end },
			{ "omp-usage.account-hidden", { anthropic = { "bob" } }, function(text: string): boolean return not string.find(text, "bob", 1, true) end },
		} do
			w.kv.set(change[1], change[2])
			w:advance(1000)
			ok((change[3] :: any)(unfocused_text(w) or ""), change[1] .. " followed: " .. tostring(unfocused_text(w)))
		end
	end)

	it("hold still with Motion Reduced, as the focused pane's line does", function()
		local panes = { { pane = 1, kind = "agent", tab = 1, cwd = "C:\\work" }, { pane = 2, kind = "agent", tab = 1, cwd = "C:\\work" } }
		local surfaces = { [1] = dock_tree("Opus 5.5", {}), [2] = dock_tree("Opus 5.5", {}) }
		local w = agent_window({ panes = panes, surfaces = surfaces, kv = { ["omp-usage.motion"] = "reduced" } })
		w:write_cache(F.doc(NOW))
		w:advance(1000)
		w:write_cache(F.doc(w.epoch_ms, { claude = F.claude(w.epoch_ms, { r5 = 0.4 }) }))
		w:advance(1000)
		T.matches(line_text(w), "5H ━━━━━━━━ 40%% left", "the change shows")
		ok(string.find(w.sheets.usage or "", "omp-usage-reveal-", 1, true) == nil, "without its sweep")
		ok(string.find(w.sheets["usage-unfocused"] or "", "omp-usage-card-still 0s 0.35s both !important;\n}", 1, true) ~= nil, "the other pane's card shows at once")
	end)

	it("keep their room and their card's fill to themselves", function()
		local panes = { { pane = 1, kind = "agent", tab = 1, cwd = "C:\\work" }, { pane = 2, kind = "agent", tab = 1, cwd = "C:\\work" } }
		local surfaces = { [1] = dock_tree("Opus 5.5", {}), [2] = dock_tree("Opus 5.5", {}) }
		local w = agent_window({ panes = panes, surfaces = surfaces, kv = { ["omp-usage.place"] = "stack" } })
		w:write_cache(F.doc(NOW))
		w:advance(1000)
		local mine, theirs = w.sheets.usage or "", w.sheets["usage-unfocused"] or ""
		local working = w:load("render").BARE_DOCK .. ":not(.sf-chat-spine):not(:has(> [data-role='omp.hud.jobs']:not(.sf-void):not(.sf-hidden))) > .sf-row[data-role='omp.hud.activity']"
		ok(string.find(theirs, ".tn-pane.agent:not(.on) " .. working, 1, true) ~= nil, "their working row's room, over their panes")
		ok(string.find(theirs, "\n" .. working, 1, true) == nil, "none over every pane")
		ok(string.find(mine, "@keyframes omp-usage-fill {", 1, true) ~= nil, "the focused card fills by its keyframes")
		ok(string.find(theirs, "@keyframes omp-usage-fill-other {", 1, true) ~= nil and string.find(theirs, "omp-usage-fill-other 0.7s", 1, true) ~= nil, "theirs by their own")
		ok(string.find(theirs, "@keyframes omp-usage-fill {", 1, true) == nil, "not the focused card's")
	end)
end)

describe("omp sessions from before 1.0.2", function()
	local TEXT = "Restart your omp sessions"
	local function said(w: any): number
		local n = 0
		for _, toast in w.toasts do
			if toast.text == TEXT then
				n += 1
			end
		end
		return n
	end
	-- `minutes` with a cache written every one of them, as `opts` says
	local function run(w: any, minutes: number, opts: any)
		for i = 0, minutes - 1 do
			w:write_cache(F.doc(NOW + i * F.M, opts))
			w:advance(F.M)
		end
	end

	it("get a toast to restart them every 15 minutes, until an updated one writes", function()
		local w = agent_window()
		w:write_cache(F.doc(NOW, { unsigned = true }))
		w:advance(F.M)
		eq(said(w), 0, "not at once: a restored session may be about to write")
		w:advance(2 * F.M)
		eq(said(w), 1, "after two minutes with nothing newer writing")
		w:advance(12 * F.M)
		eq(said(w), 1, "not again yet")
		w:advance(33 * F.M)
		eq(said(w), 4, "then every 15 minutes, though the numbers are long gone")
		w:write_cache(F.doc(NOW + 48 * F.M))
		w:advance(60 * F.M)
		eq(said(w), 4, "restarted: no more")
		local again = agent_window({ kv = { ["omp-usage.restart-told"] = { claim = "x", at = NOW // 1000 - 60 } } })
		again:write_cache(F.doc(NOW, { unsigned = true }))
		again:advance(5 * F.M)
		eq(said(again), 0, "a reload, or another window, doesn't bring it sooner")
	end)

	it("get none once an updated session writes, nor without a local omp pane", function()
		local w = agent_window()
		run(w, 1, { unsigned = true })
		run(w, 5, {})
		eq(said(w), 0, "restarted in time")
		local wsl = agent_window({ panes = { { pane = 1, kind = "agent", tab = 1, cwd = "/home/me" } } })
		run(wsl, 5, { unsigned = true })
		eq(said(wsl), 0, "a WSL pane's omp writes no cache here")
		local shell = agent_window({ panes = { { pane = 1, kind = "terminal", tab = 1, cwd = "C:\\work" } }, surfaces = {} })
		run(shell, 5, { unsigned = true })
		eq(said(shell), 0, "no omp pane")
	end)
end)

describe("WSL panes", function()
	local function line_for(cwd: string): string?
		local w = agent_window({ panes = { { pane = 1, kind = "agent", tab = 1, cwd = cwd } }, facts = { USAGE } })
		w:write_cache(F.doc(NOW))
		w:advance(1000)
		return line_text(w)
	end

	it("read a Linux or \\\\wsl working directory as WSL and use the status", function()
		T.matches(line_for("/home/me/project"), "33%% left", "Linux path")
		T.matches(line_for("\\\\wsl.localhost\\Ubuntu\\home\\me"), "33%% left", "\\\\wsl.localhost")
		T.matches(line_for("\\\\wsl$\\Ubuntu\\home\\me"), "33%% left", "\\\\wsl$")
	end)

	it("read a Windows working directory as this machine and use the cache", function()
		T.matches(line_for("C:\\Users\\me\\project"), "62%% left", "drive path")
		T.matches(line_for(""), "62%% left", "unknown")
	end)
end)

return true -- run.mjs checks it: the Luau CLI's `require` returns a file's compile error instead of raising it
