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

	it("follows Pace on bars, switched in the panel and in the palette", function()
		local w = open_window({})
		w:write_cache(F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.55, in5 = 3.5 * F.H }) }))
		w:advance(2000)
		w.commands.panel.run(w.cx)
		local function on(value: string): any
			local found: any = nil
			local function walk(at: any)
				if type(at) == "table" then
					if at.ui == "el" and type(at.args[2]) == "table" and at.args[2].actions and at.args[2].actions.click == "pace-bars=" .. value then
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
		local function act(value: string): boolean
			for _, handler in w.handlers.canvas_action do
				if handler({ title = "omp Usage settings", pane = 7, act = "pace-bars", value = value }, w.cx) then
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
		eq({ on("on"), on("off"), drawn() }, { true, nil, true }, "on unless switched off")
		ok(act("off"), "Off in the panel")
		eq({ on("on"), on("off"), w.kv.raw("omp-usage.pace-bars"), drawn() }, { nil, true, "false", false }, "off: stored, shown and drawn")
		w.commands.settings.run(w.cx)
		pick("Pace on bars…")
		pick("On")
		eq({ on("on"), w.kv.raw("omp-usage.pace-bars"), w.kv.raw("omp-usage.pace"), drawn() }, { true, "true", nil, true }, "On in the palette")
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
