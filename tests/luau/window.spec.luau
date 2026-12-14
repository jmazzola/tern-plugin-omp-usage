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
		ok(string.find(sheet, "lasts past reset", 1, true) ~= nil, "Always: the card's row")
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
		ok(not has("lasts past reset"), "When ahead: no other")
		w.kv.set("omp-usage.pace", "always")
		ok(has("0.4× pace · lasts past reset"), "Always: the window that lasts too")
		ok(has("1.3× pace"), "Always: the window running ahead still")
		w.kv.set("omp-usage.pace", "off")
		ok(not has("× pace"), "Off: none")
		w.kv.set("omp-usage.pace", "ahead")
		ok(has("1.3× pace") and not has("lasts past reset"), "When ahead again")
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
		T.matches(line_text(w), "◑ 5H 62%% left", "Ring")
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
		eq(w.sheets["usage-facts"], ".tn-pane.agent [data-role='omp.composer.bar'] [data-id=\"3.bar/extras/hook-0\"] {\n\tdisplay: none !important;\n}\n", "usage hidden, the other status kept")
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
		eq(w.sheets["usage-facts"], ".tn-pane.agent [data-role='omp.composer.bar'] [data-id=\"3.bar/extras/hook-0\"] {\n\tdisplay: none !important;\n}\n", "every pane read: usage hidden")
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
		eq(w.sheets["usage-facts"], ".tn-pane.agent [data-role='omp.composer.bar'] [data-id=\"" .. HOOK_19 .. "2\"] {\n\tdisplay: none !important;\n}\n", "usage hidden, the others kept")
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
		ok(string.find(sheet, ".tn-pane.agent:not(.on) .sf-meter[data-role='omp.composer.context']::before", 1, true) ~= nil, "on every other omp pane's meter")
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
		local working = ".sf-dock:not(.sf-chat-spine):not(:has(> [data-role='omp.hud.jobs']:not(.sf-void):not(.sf-hidden))) > .sf-row[data-role='omp.hud.activity']"
		ok(string.find(theirs, ".tn-pane.agent:not(.on) " .. working, 1, true) ~= nil, "their working row's room, over their panes")
		ok(string.find(theirs, "\n" .. working, 1, true) == nil, "none over every pane")
		ok(string.find(mine, "@keyframes omp-usage-fill {", 1, true) ~= nil, "the focused card fills by its keyframes")
		ok(string.find(theirs, "@keyframes omp-usage-fill-other {", 1, true) ~= nil and string.find(theirs, "omp-usage-fill-other 0.7s", 1, true) ~= nil, "theirs by their own")
		ok(string.find(theirs, "@keyframes omp-usage-fill {", 1, true) == nil, "not the focused card's")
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
