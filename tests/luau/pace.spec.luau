--!nonstrict
-- Pace on every surface at once (the line, the card, the details, the widget and its preview in the panel), and what
-- old or mixed numbers do to it. The line's own bars are in display.spec.luau.
local T = require("./t")
local H = require("./harness")
local F = require("./fixtures")
local describe, it, eq, ok = T.describe, T.it, T.eq, T.ok
local NOW = 1795400000000

local function has(s: string, part: string): boolean
	return string.find(s, part, 1, true) ~= nil
end

-- The model, the settings and the renderer for `kv` with the cache `doc`; `status`: what omp's bar says.
local function model_of(kv: { [string]: any }, doc: any, chip: string?, status: string?, extra: any?): (any, any, any)
	local w = H.world({ now = NOW, kv = H.kv_store(kv) })
	w.tern.runtime.os = "ios"
	local render, data = w:load("render"), w:load("data")
	w:write_cache(doc)
	local settings = data.load_settings()
	return data.build_model(settings, F.dock(chip or "Opus 5.5", status, extra), data.read_cache(data.now_ms())), settings, render
end

local function dock_tree(chip: string): any
	local chip_node = { id = "3.bar/model", k = "row", p = { role = "omp.composer.model" }, c = { { id = "3.bar/model/name", k = "text", p = { spans = { { t = chip } } } } } }
	return { dock = { id = "dock", c = { { id = "3.bar", c = { { id = "3.bar/extras", k = "row", c = {} }, chip_node } } } } }
end

-- A window with the widget in its bar and the quota details open: 7d is 80% left halfway through (0.4×, 60% left at its
-- reset). The second value reads one of its sheets, no-break spaces as spaces.
local function open_window(kv: { [string]: any }): (any, (string) -> string)
	local w = H.world({ now = NOW, kv = H.kv_store(kv) })
	w.tern.runtime.os = "ios"
	w.prefs = { widgets = { { id = "omp-usage/usage" } } }
	w.panes = { { pane = 1, kind = "agent", tab = 1, cwd = "C:\\work", title = "omp" } }
	w.focused = 1
	w.surfaces = { [1] = dock_tree("Opus 5.5") }
	w.cx.canvas.open = function(_self: any, spec: any): (number?, string?)
		w.panel = spec.view
		return (if spec.title == "omp Usage settings" then 7 else 8), nil
	end
	w.cx.canvas.set = function(_self: any, _pane: number, spec: any)
		w.panel = spec.view
	end
	w:load("window")
	w:write_cache(F.doc(NOW, { claude = F.claude(NOW, { r7 = 0.8, in7 = 3.5 * F.D }) }))
	w:advance(2000)
	return w, function(name: string): string
		return (string.gsub(w.sheets[name] or "", "\194\160", " "))
	end
end

describe("Pace on every surface", function()
	it("is drawn in the widget's card and the quota details, and said in the card, by what the shares are", function()
		local w, left = open_window({ ["omp-usage.pace"] = "always" })
		w.commands.details.run(w.cx)
		ok(has(left("widget"), "r g b) 60.00%, rgb(from var(--ou-g1-b) r g b / 42%) 60.00%, rgb(from var(--ou-g1-b) r g b / 42%) 78.90%, rgb(from var(--ou-g1-b) r g b) 78.90%);"), "the widget's meter: strong to what stays, a lit end")
		ok(has(left("quota-details"), "r g b) 75.00%, rgb(from var(--ou-g1-b) r g b / 42%) 75.00%, rgb(from var(--ou-g1-b) r g b / 42%) calc(100% - 3px), rgb(from var(--ou-g1-b) r g b) calc(100% - 3px)); }"), "the details' fill: 60 of its 80%, a lit end")
		ok(has(left("usage"), "0.4× pace · ~60% left at reset"), "the card's words")
		local w2, used = open_window({ ["omp-usage.pace"] = "always", ["omp-usage.metric"] = "used" })
		w2.commands.details.run(w2.cx)
		ok(has(used("widget"), "left: 20.00%;\n\twidth: 20.00%;\n\tbackground-color: rgb(from var(--ou-g1-b) r g b / 42%);"), "used, the widget's meter: after the fill")
		ok(has(used("quota-details"), ".oud-reach { left: 20.00%; width: 20.00%; background-color: rgb(from var(--ou-g1-b) r g b / 42%); }"), "used, the details' meter")
		ok(has(used("usage"), "0.4× pace · ~40% used at reset"), "used, the card's words")
	end)

	it("is previewed in the panel's Widget tab as the widget draws it", function()
		for _, metric in { "left", "used" } do
			local w, sheet = open_window({ ["omp-usage.pace"] = "always", ["omp-usage.metric"] = metric, ["omp-usage.panel-tab"] = "widget" })
			w.commands.panel.run(w.cx)
			local panel = sheet("panel")
			-- (the fill is as wide as the share, and the widget's percentages are the meter's)
			ok(has(panel, if metric == "left" then "width: 80.0%;\n\tbackground-size: 125.00% 100%;" else "width: 20.0%;\n\tbackground-size: 500.00% 100%;"), metric .. ": the paint as wide as the meter")
			ok(not string.find(panel, "%.oup%-wc%-fill {[^}]*background%-color"), metric .. ": nothing under what is paler")
			if metric == "used" then
				ok(has(panel, ".oup-wc-meter)::before {\n\tcontent: \"\";"), "used: what goes, after the fill")
			end
		end
	end)

	it("follows Pace on bars and Time on bars, each on its own, switched in the panel and in the palette", function()
		local w = open_window({})
		w:write_cache(F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.55, in5 = 3.5 * F.H }) }))
		w:advance(2000)
		w.commands.panel.run(w.cx)
		local function on(act: string, value: string): any
			local found: any = nil
			local function walk(at: any)
				if type(at) == "table" then
					if at.ui == "el" and type(at.args[2]) == "table" and at.args[2].actions and at.args[2].actions.click == act .. "=" .. value then
						found = at.args[2].attrs["data-on"]
					end
					for _, child in (if at.ui then at.args else at) do
						walk(child)
					end
				end
			end
			walk(w.panel)
			return found
		end
		local function act(name: string, value: string): boolean
			for _, handler in w.handlers.canvas_action do
				if handler({ title = "omp Usage settings", pane = 7, act = name, value = value }, w.cx) then
					return true
				end
			end
			return false
		end
		local function drawn(): boolean
			return has(w.sheets.usage, " 68%, var(--ou-track))")
		end
		local function pick(label: string)
			local asked = w.picks[#w.picks]
			for _, item in asked.spec.items do
				if item.label == label then
					asked.answer(item)
					return
				end
			end
			error("no item " .. label)
		end
		-- (the hover card's line, at 70% of the 5 hours left)
		local function marked(): boolean
			return has(w.sheets.usage, "calc(70% + 0.4px)") and has((string.gsub(w.sheets.usage, "\194\160", " ")), "hour 2 of 5")
		end
		eq({ on("pace-bars", "on"), on("pace-bars", "off"), on("time-bars", "on"), on("time-bars", "off"), drawn(), marked() }, { true, nil, nil, true, true, false }, "the pace unless switched off, the time only switched on")
		ok(act("time-bars", "on"), "the time on in the panel")
		eq({ on("pace-bars", "on"), on("time-bars", "on"), w.kv.raw("omp-usage.time-bars"), drawn(), marked() }, { true, true, "true", true, true }, "both on the same bar")
		ok(act("pace-bars", "off"), "the pace off in the panel")
		eq({ on("pace-bars", "off"), on("time-bars", "on"), w.kv.raw("omp-usage.pace-bars"), drawn(), marked() }, { true, true, "false", false, true }, "the time alone")
		eq({ act("pace-bars", "time"), act("time-bars", "") }, { false, false }, "nothing but On and Off")
		w.commands.settings.run(w.cx)
		pick("Time on bars…")
		pick("Off")
		eq({ on("time-bars", "off"), w.kv.raw("omp-usage.time-bars"), drawn(), marked() }, { true, "false", false, false }, "the time off in the palette: neither")
		w.commands.settings.run(w.cx)
		pick("Pace on bars…")
		pick("On")
		eq({ on("pace-bars", "on"), w.kv.raw("omp-usage.pace-bars"), w.kv.raw("omp-usage.time-bars"), w.kv.raw("omp-usage.pace"), drawn(), marked() }, { true, "true", "false", nil, true, false }, "the pace on in the palette, and nothing else")
	end)

	it("with Time on bars says and marks how much of a window's time is left, whatever its pace", function()
		local function windows(kv: { [string]: any }, doc: any): any
			return (model_of(kv, doc)).groups[1].windows
		end
		-- 5h: 1h 25m gone (0.35×). 7d: 3 days and a bit gone at 40% left (1.3×)
		local doc = F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.9, in5 = 3 * F.H + 35 * F.M, r7 = 0.4, in7 = 3.8 * F.D, rf = 1, in7f = 6.99 * F.D }) })
		for name, kv in { ["Show pace on Always"] = { ["omp-usage.pace"] = "always" }, ["When ahead"] = {}, ["Show pace off"] = { ["omp-usage.pace"] = "off" }, ["Pace on bars off"] = { ["omp-usage.pace-bars"] = false } } do
			local plain = windows(kv, doc)
			eq({ plain[1].day, plain[1].gone, plain[2].day, plain[2].gone }, {}, name .. ": no time unless it's on")
			kv["omp-usage.time-bars"] = true
			local found = windows(kv, doc)
			eq({ found[1].day, found[1].gone }, { "hour 2 of 5", 0.285 }, name .. ": a 5-hour window, to the half percent")
			eq({ found[2].day, found[2].gone }, { "day 4 of 7", 0.455 }, name .. ": a week")
			for index in found do
				eq({ found[index].pace, found[index].forecast }, { plain[index].pace, plain[index].forecast }, name .. ": the pace as without it")
			end
		end
	end)

	it("with Time on bars counts in days, hours or minutes, by a window's length and never past it", function()
		local function day(length: number, left: number): string?
			local doc = F.doc(NOW, { claude = { F.win({ label = "7d", key = "7d", ms = length, r = 0.5, at = NOW + left }) } })
			return (model_of({ ["omp-usage.time-bars"] = true }, doc)).groups[1].windows[1].day
		end
		eq(day(30 * F.D + F.H, 10 * F.M), "day 30 of 30", "a month an hour longer than its days")
		eq(day(31 * F.D, 31 * F.D), "day 1 of 31", "one that has just reset")
		eq(day(2 * F.D, 1 * F.M), "day 2 of 2", "two days")
		eq(day(36 * F.H, 10 * F.H), "hour 27 of 36", "a day and a half")
		eq(day(24 * F.H, 10 * F.H), "hour 15 of 24", "a day")
		eq(day(5 * F.H, 5 * F.H), "hour 1 of 5", "its first minute")
		eq(day(5 * F.H, 4 * F.H + F.M), "hour 1 of 5", "the last minute of its first hour")
		eq(day(5 * F.H, 4 * F.H), "hour 2 of 5", "the first of its second")
		eq(day(5 * F.H, 1 * F.M), "hour 5 of 5", "its last minute")
		eq(day(90 * F.M, 30 * F.M), "minute 61 of 90", "an hour and a half")
		eq(day(1 * F.M, 1 * F.M), "minute 1 of 1", "a minute")
	end)

	it("with Time on bars marks where the time was when the numbers were read, as the pace goes by it", function()
		-- 83% left after 45 minutes (1.1×: it runs out first), read 9 minutes ago: by now 82% of its time is left
		for _, age in { 0, 9, 28 } do
			local doc = F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.83, in5 = 4 * F.H + (15 - age) * F.M }), observed = NOW - age * F.M })
			local window = (model_of({ ["omp-usage.time-bars"] = true }, doc)).groups[1].windows[1]
			eq({ window.gone, window.pace.ratio > 1.1 }, { 0.15, true }, age .. " minutes old: the bar ends before its mark, as its pace says")
			eq(window.day, if age == 28 then "hour 2 of 5" else "hour 1 of 5", age .. " minutes old: the words go by the clock")
		end
	end)

	it("with Time on bars leaves the line out in a window's first percent and says nothing of one that has reset", function()
		local TIME = { ["omp-usage.time-bars"] = true }
		local function first(in7: number, now: number?): any
			local doc = F.doc(NOW, { claude = F.claude(NOW, { r7 = 1, in7 = in7 }) })
			for _, window in (model_of(TIME, doc)).groups[1].windows do
				if window.label == "7d" then
					return window
				end
			end
			return nil
		end
		local fresh = first(7 * F.D - 60 * F.M)
		eq({ fresh.day, fresh.gone }, { "day 1 of 7", nil }, "an hour into the week")
		local over = first(-5 * F.M)
		eq({ over.passed, over.day, over.gone }, { true, nil, nil }, "its reset has passed")
	end)

	it("with Time on bars draws the line on the card, Instrument and Blocks, and with shares used where the time gone ends", function()
		local doc = F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.9, in5 = 3 * F.H, r7 = 0.8, in7 = 3.5 * F.D }) })
		for _, case in { { style = "instrument", mark = 4.8 }, { style = "blocks", mark = 4.8 }, { style = "blocks", metric = "used", mark = 3.2 }, { style = "arc" }, { style = "ring" } } do
			local model, settings, render = model_of({ ["omp-usage.time-bars"] = true, ["omp-usage.pace"] = "always", ["omp-usage.style"] = case.style, ["omp-usage.metric"] = case.metric }, doc)
			local line = render.line_of(model, settings)
			local name = case.style .. " " .. (case.metric or "left")
			if case.mark then
				T.near(line.bars[1].mark, case.mark, 1e-9, name .. ": 60% of its 5 hours left, in glyphs of 8")
				ok(line.bars[1].going ~= nil, name .. ": on a bar that draws its pace too")
			else
				eq(#line.bars, 0, name .. ": no bar to mark")
			end
			local rows = render.card(model, "", settings.card_rows)
			local meter, reset = nil, nil
			for _, row in rows do
				meter = meter or (if row.share then row else nil)
				reset = reset or (if row.day then row else nil)
			end
			T.near(meter.mark, if case.metric == "used" then 0.4 else 0.6, 1e-9, name .. ": the card's meter")
			eq(reset.day, "hour 3 of 5", name .. ": on the row with its reset")
		end
	end)

	it("defines every color a stacked line's bars take where they're drawn", function()
		-- (one that isn't there drops the whole layer: every bar and logo, not only what takes it)
		for _, style in { "instrument", "blocks" } do
			local w = open_window({ ["omp-usage.time-bars"] = true, ["omp-usage.style"] = style, ["omp-usage.place"] = "stack" })
			local layer = string.match(w.sheets.usage, "each bar's lit tip, where its window stands %*/\n(.-)\n}")
			ok(layer ~= nil and has(layer, "--ou-mark"), style .. ": the bars' layer, with the time line")
			for name in string.gmatch(layer, "var%((%-%-ou%-[%w%-]+)%)") do
				if not string.match(name, "^%-%-ou%-g%d") then
					ok(has(layer, "\t" .. name .. ": "), style .. ": " .. name .. " is defined there")
				end
			end
		end
	end)

	it("leaves the panel's controls under the pointer, whichever Show pace is clicked", function()
		local w, sheet = open_window({ ["omp-usage.pace"] = "off" })
		w.commands.panel.run(w.cx)
		local function height(): string?
			return string.match(sheet("panel"), "%.oup%-stage {\n\tmin%-height: (%d+)px;")
		end
		local before = height()
		ok(before ~= nil, "the preview has a height")
		for _, value in { "always", "ahead", "off" } do
			for _, handler in w.handlers.canvas_action do
				if handler({ title = "omp Usage settings", pane = 7, act = "pace", value = value }, w.cx) then
					break
				end
			end
			w:advance(1500)
			eq({ w.kv.raw("omp-usage.pace"), height() }, { '"' .. value .. '"', before }, value)
		end
	end)

	it("takes the warning color however much is left, and stays red when nearly nothing is", function()
		-- 5h: 55% left with 3.5h to go (1.5×); 7d: 5% left with a day to go (1.1×)
		local model, settings, render = model_of({}, F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.55, in5 = 3.5 * F.H, r7 = 0.05, in7 = 1 * F.D }) }))
		local line = render.line_of(model, settings)
		eq({ line.bars[1].b ~= "var(--warn)", line.bars[1].going.ink }, { true, "var(--warn)" }, "plenty left, out before its reset")
		eq({ line.bars[2].b, line.bars[2].going.ink }, { "var(--bad)", "var(--bad)" }, "nearly empty")
	end)

	it("never says 1.1× without warning, nor more at the reset than is left now", function()
		local function paces(r7: number, in7: number): { string }
			local model, settings, render = model_of({ ["omp-usage.pace"] = "always" }, F.doc(NOW, { claude = F.claude(NOW, { r7 = r7, in7 = in7 }) }))
			local out: { string } = {}
			for _, item in render.card(model, "hint", settings.card_rows) do
				if item.kind == "pace" then
					table.insert(out, (string.gsub(item.text, "^%s+", "")))
				end
			end
			return out
		end
		-- 53% used halfway: 1.06×, which rounds to 1.1
		T.matches(paces(0.47, 3.5 * F.D)[2], "^1%.0× pace · empty ~", "quiet: not the warning's number")
		T.matches(paces(0.44, 3.5 * F.D)[2], "^1%.1× pace · empty ~", "1.12×: the warning")
		eq(paces(0.619, 3 * F.M)[2], "0.4× pace · ~61% left at reset", "61.9% reads 61%, now and at the reset")
	end)
end)

describe("Pace of old and mixed numbers", function()
	it("is measured from each account's own report", function()
		-- bob, seen now, is right on pace; the entry is as old as its oldest account, alice, seen 25 minutes ago
		local function win(account: string, r: number, at: number): any
			return F.win({ label = account .. " 5h", key = "5h", ms = 5 * F.H, r = r, at = NOW + at, account = account })
		end
		local doc = F.doc(NOW, { claude = { win("alice", 0.6, 3 * F.H), win("bob", 0.6, 3 * F.H) }, observed = NOW - 25 * F.M })
		doc.providers.anthropic.accounts = { "alice", "bob" }
		local before = model_of({ ["omp-usage.pace"] = "always", ["omp-usage.mode"] = "all" }, doc)
		ok(before.groups[1].windows[2].pace.ratio > 1.2, "measured from alice's report he'd be 1.3×")
		doc.providers.anthropic.windows[2].observedAt = NOW
		local model = model_of({ ["omp-usage.pace"] = "always", ["omp-usage.mode"] = "all" }, doc)
		T.near(model.groups[1].windows[2].pace.ratio, 1, 1e-6, "bob's own")
	end)

	it("leaves the paler stretch off old numbers, and keeps the amber", function()
		-- 5h: 20% left with 3h to go; 7d: 80% left halfway
		local doc = F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.4, in5 = 3.5 * F.H, r7 = 0.8, in7 = 3.5 * F.D }), observed = NOW - 15 * F.M })
		for _, style in { "instrument", "blocks", "arc" } do
			local model, settings, render = model_of({ ["omp-usage.pace"] = "always", ["omp-usage.style"] = style }, doc)
			local line = render.line_of(model, settings)
			local drawn = if style == "arc" then line.arcs else line.bars
			eq({ drawn[1].dim, drawn[1].going.ink, drawn[2].dim, drawn[2].going }, { true, "var(--warn)", true, nil }, style)
		end
	end)

	it("keeps one account's pace in a plan of its own, and has none for an average", function()
		local function win(account: string, r: number): any
			return F.win({ label = account .. " 5h", key = "5h", ms = 5 * F.H, r = r, at = NOW + 3.5 * F.H, account = account })
		end
		local function plan(account: string, name: string): any
			return { text = "Plan: " .. name, account = account, kind = "plan", valueText = name }
		end
		local doc = F.doc(NOW, { claude = { win("alice", 0.38), win("bob", 0.74), win("carol", 0.6) } })
		local claude = doc.providers.anthropic
		claude.accounts, claude.details = { "alice", "bob", "carol" }, { plan("alice", "Max"), plan("bob", "Pro"), plan("carol", "Pro") }
		local model = model_of({ ["omp-usage.pace"] = "always", ["omp-usage.mode"] = "all", ["omp-usage.account"] = { anthropic = "\1plans" } }, doc)
		local seen: { any } = {}
		for _, window in model.groups[1].windows do
			table.insert(seen, { window.pct, window.pace ~= nil })
		end
		eq(seen, { { 38, true }, { 67, false } }, "alice alone on Max; bob and carol averaged")
	end)
end)

describe("Numbers past 30 minutes", function()
	local STATUS = "Claude 5h █████░░░ 62% left (2h) · 7d ███░░░░░ 41% left (3d 4h) (+1) · Fable 7d ███████░ 83% left (3d 4h)"
	it("keep their age when omp's status says the same ones", function()
		local model = model_of({}, F.doc(NOW, { observed = NOW - 45 * F.M }), nil, STATUS)
		eq({ model.source, model.groups[1].as_of }, { "status", "as of 45m ago" }, "the same numbers, as old")
		local newer = model_of({}, F.doc(NOW, { observed = NOW - 45 * F.M }), nil, (string.gsub(STATUS, "41%%", "12%%")))
		eq({ newer.source, newer.groups[1].as_of }, { "status", nil }, "newer ones than the cache has")
	end)
end)

describe("A custom card color", function()
	it("gives the hovered line's text the card's own tones: it lies on that color", function()
		local model, settings, render = model_of({ ["omp-usage.card-fill"] = "custom", ["omp-usage.card-color"] = "#f4f1ea" }, F.doc(NOW))
		local sheet = render.sheet(model, settings, nil, "")
		ok(has(sheet, "\t--ou-t1: #1b1c20;"), "dark text for a light card")
		ok(has(sheet, "\n\t--ou-num-ok: var(--ou-t1, var(--t1));\n"), "and for the copy over it")
	end)
end)

describe("A viewed subagent", function()
	it("gets its own model's provider, whatever the main session's status says", function()
		local doc = F.doc(NOW, {
			extra_providers = { ["openai-codex"] = F.provider("openai-codex", "Codex", { F.win({ label = "7d", ms = 7 * F.D, r = 0.58, at = NOW + 5 * F.D, provider = "openai-codex" }) }, NOW) },
		})
		doc.models["GPT-6 Luna"] = F.model("openai-codex", "Codex", { F.win({ label = "7d", ms = 7 * F.D, r = 0.58, at = NOW + 5 * F.D, provider = "openai-codex" }) }, NOW)
		local status = "Claude 5h █████░░░ 62% left (2h)"
		eq(model_of({}, doc, "GPT-6 Luna", status, { viewing = true }).groups[1].label, "Codex", "viewed: the chip's model")
		eq(model_of({}, doc, "GPT-6 Luna", status).groups[1].label, "Claude", "not viewed: the pane's own session")
	end)
end)

return true
