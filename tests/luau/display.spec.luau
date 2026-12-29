--!strict
-- Display (the settings panel's section): the line's styles, where it sits, which parts show and whether shares are
-- said as left or used, from the settings in `tern.kv` through `build_model` to the line's text, its card and the
-- sheet that places it.
local T = require("./t")
local H = require("./harness")
local F = require("./fixtures")
local json = require("./json")

local describe, it, eq, ok = T.describe, T.it, T.eq, T.ok

local NOW = 1795400000000
-- The line 0.8.0 drew for the usual three windows (the no-break spaces that keep a window together read as spaces).
local LINE = "Claude  5H ━━━━━━━━ 62% left  2h · 7D ━━━━━━━━ 41% left  3d 4h  +1 · FABLE 7D ━━━━━━━━ 83% left  3d 4h"
local OTHER = "demo: other extension"

local function plain(s: string): string
	return (string.gsub(s, "\194\160", " "))
end
-- U+2060, the word joiner that keeps a part of the line from breaking where it stands.
local WJ = "\226\129\160"

-- A world with render.luau (and so data.luau) loaded, `kv` stored and `doc` read by the poll.
local function setup(kv: { [string]: any }?, doc: any?): (any, any, any)
	local w = H.world({ now = NOW, kv = H.kv_store(kv) })
	w.tern.runtime.os = "ios" -- keeps the updater's git timers off, for the tests that load pickers.luau
	local render = w:load("render")
	local data = w:load("data")
	w:write_cache(doc or F.doc(NOW))
	return w, data, render
end

-- The line (and its model and settings) for the model chip's pane, with `status` as the pane's status facts.
local function drawn(data: any, render: any, status: string?): (any, any, any)
	local settings = data.load_settings()
	local model = data.build_model(settings, F.dock("Opus 5.5", status), data.read_cache(data.now_ms()))
	return render.line_of(model, settings), model, settings
end

local function text_of(kv: { [string]: any }?, doc: any?, status: string?): string
	local _, data, render = setup(kv, doc)
	return plain(drawn(data, render, status).text)
end

local function has(s: string, part: string): boolean
	return string.find(s, part, 1, true) ~= nil
end

-- How wide the sheet's first capsule gets with room for the whole line, px: what shows at its narrowest, each wrap
-- step's px on top, and its 12px pad (see `visible_width`).
local function full_width(sheet: string): number
	local value = string.match(sheet, "%-%-ou%-hw: ([^\n]*);") or ""
	local first, steps = string.match(value, ", calc%(([%d%.]+)px(.-)%)%) %+ 12px%)")
	local px = assert(tonumber(first), "a capsule that wraps") + 12
	for sign, step in string.gmatch(steps :: string, " ([%+%-]) clamp%(0px, calc%(.-%* 1000%), ([%d%.]+)px%)") do
		px += (if sign == "+" then 1 else -1) * (tonumber(step) :: number)
	end
	return px
end

-- How far up and in from the sides Tern puts the context bar over its agents tray: its own word where it gives one to
-- the whole dock (up to 1.0.1), else what the sheet works out.
local TRAY_LIFT = "var(--sf-tray-lift, var(--ou-tray-lift, 0px))"
local TRAY_L = "var(--sf-tray-ctx-l, var(--ou-tray-side, 24px))"
local TRAY_R = "var(--sf-tray-ctx-r, var(--ou-tray-end, 24px))"

-- Claude and Codex, for All providers: five windows.
local function two_providers(now: number, claude: any?): any
	local codex = {
		F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 0.91, at = now + 3 * F.H, provider = "openai-codex" }),
		F.win({ label = "7d", key = "7d", ms = 7 * F.D, r = 0.58, at = now + 5 * F.D, provider = "openai-codex" }),
	}
	return F.doc(now, { claude = claude, extra_providers = { ["openai-codex"] = F.provider("openai-codex", "Codex", codex, now) } })
end
local ALL = { ["omp-usage.mode"] = "all", ["omp-usage.order"] = { "anthropic", "openai-codex" } }

local function with(base: { [string]: any }, more: { [string]: any }): { [string]: any }
	local out = table.clone(base)
	for key, value in more do
		out[key] = value
	end
	return out
end

describe("Display, settings kept from before it", function()
	it("draws the line as before for settings that never had Display's", function()
		local w, data, render = setup()
		local settings = data.load_settings()
		eq({ settings.style, settings.place, settings.align, settings.metric, settings.motion }, { "instrument", "above", "left", "left", "full" }, "the defaults")
		eq(
			settings.parts,
			{ logo = false, provider = true, window = true, bar = true, share = true, reset = true, saved = true, plan = false, others = true },
			"every part but the logo and the plan"
		)
		local line, model = drawn(data, render, nil)
		eq(plain(line.text), LINE, "the line")
		eq({ model.used, line.rows, #line.pills }, { false, nil, 0 }, "shares left, one row, no plan pill")
		eq(#w.kv.writes, 0, "reading the settings stores nothing")
	end)

	it("takes a stored value it doesn't know as the default", function()
		local _, data, render = setup({
			["omp-usage.style"] = "neon",
			["omp-usage.blocks"] = "round",
			["omp-usage.place"] = 7,
			["omp-usage.line-align"] = "middle",
			["omp-usage.motion"] = "slow",
			["omp-usage.metric"] = true,
			["omp-usage.line-parts"] = { bar = "no", plan = 1, nonsense = false },
		})
		local settings = data.load_settings()
		eq({ settings.style, settings.blocks, settings.place, settings.align, settings.metric, settings.motion }, { "instrument", "slanted", "above", "left", "left", "full" })
		eq({ settings.parts.bar, settings.parts.plan, settings.parts.nonsense }, { true, false, nil }, "parts")
		eq(plain(drawn(data, render, nil).text), LINE, "the line")
	end)
end)

describe("Display, styles", function()
	-- how many of a line's resting layers are the light behind a block (the only round ones Blocks draws)
	local function lights(render: any, line: any): number
		local n = 0
		for _, image in render.tips(line, 55).images do
			n += if string.find(image, "^radial%-gradient") then 1 else 0
		end
		return n
	end

	it("Blocks draws its bars over blank glyphs, a block filled part way to the share", function()
		local _, data, render = setup({ ["omp-usage.style"] = "blocks" })
		local line = drawn(data, render, nil)
		eq(plain(line.text), "Claude  5H          62% left  2h · 7D          41% left  3d 4h  +1 · FABLE 7D          83% left  3d 4h")
		for i, share in { 0.62, 0.41, 0.83 } do
			T.near(line.bars[i].fill, share * 8, 1e-9, "filled to the share, not to a whole block")
			eq(line.bars[i].blocks, true, "drawn by the tips' layer")
		end
		eq(render.line_paint(line), render.line_paint((drawn(data, render, "Claude 5h 1% left"))), "no bar in the text's paint: a share that changes leaves it")
		eq(lights(render, line), 3, "each bar's light is its own: one behind the block its fill ends in, and no tip")
	end)

	it("Blocks keeps a sliver while anything is left, and nothing at 0%", function()
		local _, data, render = setup({ ["omp-usage.style"] = "blocks" }, F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.004, r7 = 0, rf = 1 }) }))
		local line = drawn(data, render, nil)
		T.matches(plain(line.text), "5H          <1%% left.* 7D          0%% left", "the shares")
		T.near(line.bars[1].fill, 2.5 / 6, 1e-9, "<1%: two px of its first block")
		eq({ line.bars[2].fill, line.bars[3].fill }, { 0, 8 }, "0% and 100%")
		eq(lights(render, line), 2, "an empty bar has no light: nothing to smudge its label")
	end)

	it("Blocks draws the same bars with Show pace off, without a forecast", function()
		-- 5h: 20% left with 2h to go (1.3×); 7d: 80% left halfway (0.4×)
		local doc = F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.2, in5 = 2 * F.H, r7 = 0.8, in7 = 3.5 * F.D }) })
		local _, data, render = setup({ ["omp-usage.style"] = "blocks", ["omp-usage.pace"] = "always" }, doc)
		local paced = drawn(data, render, nil)
		-- 60% of 48px is 28.8px
		T.near(paced.bars[2].going.from, 29 / 6, 1e-9, "what stays, to the px")
		T.near(paced.bars[2].going.to, 0.8 * 8, 1e-9, "up to the fill's end")
		eq({ paced.bars[1].going.from, paced.bars[1].going.ink }, { 0, "var(--warn)" }, "out before its reset: all of it goes")
		for _, kv in { { ["omp-usage.pace"] = "off" }, { ["omp-usage.pace"] = "always", ["omp-usage.pace-bars"] = false } } do
			kv["omp-usage.style"] = "blocks"
			local _, data2, render2 = setup(kv, doc)
			local plain_line = drawn(data2, render2, nil)
			for i, bar in plain_line.bars do
				eq({ bar.going, bar.blocks, bar.fill }, { nil, true, paced.bars[i].fill }, "the same bar, no forecast")
			end
			eq(#render2.tips(plain_line, 55).images, #render.tips(paced, 55).images, "as many layers")
		end
	end)

	it("Blocks on Vertical stands the same blocks upright, with every edge on a whole px", function()
		-- 5h: 20% left with 2h to go (1.3×); 7d: 80% left halfway (0.4×)
		local doc = F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.2, in5 = 2 * F.H, r7 = 0.8, in7 = 3.5 * F.D }) })
		local function blocks(how: string?): (any, { string })
			local _, data, render = setup({ ["omp-usage.style"] = "blocks", ["omp-usage.blocks"] = how, ["omp-usage.pace"] = "always" }, doc)
			local line = drawn(data, render, nil)
			eq(lights(render, line), 3, "a light a bar, in the block its fill ends in")
			local images: { string } = {}
			for _, image in render.tips(line, 55).images do
				if has(image, "var(--ou-track)") then
					table.insert(images, image)
				end
			end
			return line, images
		end
		local slanted, leaning = blocks(nil)
		local upright, standing = blocks("vertical")
		eq(plain(upright.text), plain(slanted.text), "the same line")
		for i, bar in upright.bars do
			eq({ bar.fill, bar.going }, { slanted.bars[i].fill, slanted.bars[i].going }, "the same fill and forecast")
			T.matches(leaning[i], "^linear%-gradient%(116%.565deg, ", "leaning")
			T.matches(standing[i], "^linear%-gradient%(90deg, ", "upright")
			for edge in string.gmatch(standing[i], "(%-?[%d%.]+)px") do
				-- (a quarter px of softness either side: at 100% scaling each px is all one color)
				local off = (tonumber(edge) :: number) % 1
				ok(edge == "0" or off == 0.25 or off == 0.75, "an edge off the px: " .. edge)
			end
		end
	end)

	it("Dial, saved as `ring`, puts a glyph in quarter steps before each window, and has no bars", function()
		local _, data, render = setup({ ["omp-usage.style"] = "ring" })
		local line = drawn(data, render, nil)
		eq(plain(line.text), "Claude  ◑ 5H 62% left  2h · ◑ 7D 41% left  3d 4h  +1 · ◕ FABLE 7D 83% left  3d 4h")
		eq(#line.bars, 0, "no bars, so no tips or comets")
		eq({ line.arcs, render.mask_css(render.tips(line, 55)) }, { nil, "" }, "glyphs: nothing drawn for it")
		local doc = F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.04, r7 = 0.13, rf = 0.97 }) })
		T.matches(text_of({ ["omp-usage.style"] = "ring" }, doc), "○ 5H 4%% left.*◔ 7D 13%% left.*● FABLE 7D 97%% left", "empty, a quarter, full")
	end)

	it("Ring draws a ring to the share before each window, with its forecast", function()
		-- 5h: 20% left with 2h to go (1.3×); 7d: 80% left halfway (0.4×: 60% left at its reset)
		local doc = F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.2, in5 = 2 * F.H, r7 = 0.8, in7 = 3.5 * F.D, rf = 0.004 }) })
		local _, data, render = setup({ ["omp-usage.style"] = "arc", ["omp-usage.pace"] = "always" }, doc)
		local line = drawn(data, render, nil)
		eq(plain(line.text), "Claude     5H 20% left  2h ·    7D 80% left  3d 12h  +1 ·    FABLE 7D <1% left  3d 4h")
		eq(#line.bars, 0, "no bars, so no comets")
		local fast, slow, least = line.arcs[1], line.arcs[2], line.arcs[3]
		eq({ fast.at, slow.at, slow.ends }, { 8, 29, 55 }, "over two blank glyphs, with its window")
		T.near(fast.now, 0.2, 1e-9, "to the share")
		eq({ fast.going.from, fast.going.ink, fast.going.pale }, { 0, "var(--warn)", 68 }, "out before its reset: all of it goes")
		T.near(slow.going.from, 0.6, 1e-9, "what stays")
		T.near(slow.going.to, 0.8, 1e-9, "up to where it stands")
		eq(least.now, 0.06, "<1%: a sliver")
		-- cut to its band by the layer's mask, a hole a ring, each where its ring is
		local tips = render.tips(line, 55)
		eq({ #tips.holes.images, tips.holes.positions[2] }, { 3, "173px 1px" }, "a hole a ring, a px past its square all around")
		ok(has(render.mask_css(tips), "mask-composite: subtract, add, add, add;"), "the box less its holes")

		local _, data2, render2 = setup({ ["omp-usage.style"] = "arc", ["omp-usage.metric"] = "used", ["omp-usage.pace"] = "always" }, doc)
		local used = drawn(data2, render2, nil).arcs[2]
		T.near(used.now, 0.2, 1e-9, "used: to what is used")
		eq({ used.going.over, used.going.to }, { true, 0.4 }, "used: what is still to go, after it")
		local _, data3, render3 = setup({ ["omp-usage.style"] = "arc", ["omp-usage.pace"] = "off" }, doc)
		eq(drawn(data3, render3, nil).arcs[2].going, nil, "Show pace off: the ring alone")
	end)

	it("Compact is text only, without the word after a share", function()
		local _, data, render = setup({ ["omp-usage.style"] = "compact" })
		local line = drawn(data, render, nil)
		eq(plain(line.text), "Claude  5H 62%  2h · 7D 41%  3d 4h  +1 · FABLE 7D 83%  3d 4h")
		eq(#line.bars, 0, "no bars")
	end)

	it("keeps each style with several providers on the line, shortening bars to four glyphs with three or more", function()
		local function line(style: string): string
			return text_of(with(ALL, { ["omp-usage.style"] = style }), two_providers(NOW))
		end
		eq(line("instrument"), "Claude  5H ━━━━━━ 62%  7D ━━━━━━ 41% +1  FABLE 7D ━━━━━━ 83% · Codex  5H ━━━━━━ 91%  7D ━━━━━━ 58%", "two providers: six-glyph bars")
		eq(line("blocks"), "Claude  5H        62%  7D        41% +1  FABLE 7D        83% · Codex  5H        91%  7D        58%", "six blank glyphs under each bar")
		eq(line("arc"), "Claude     5H 62%     7D 41% +1     FABLE 7D 83% · Codex     5H 91%     7D 58%")
		eq(line("ring"), "Claude  ◑ 5H 62%  ◑ 7D 41% +1  ◕ FABLE 7D 83% · Codex  ● 5H 91%  ◑ 7D 58%")
		eq(line("compact"), "Claude  5H 62%  7D 41% +1  FABLE 7D 83% · Codex  5H 91%  7D 58%")
		local three = two_providers(NOW)
		three.providers.stencil = F.provider("stencil", "Stencil", {
			F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 1, at = NOW + 5 * F.H, provider = "stencil" }),
		}, NOW)
		local order3 = { ["omp-usage.mode"] = "all", ["omp-usage.order"] = { "anthropic", "openai-codex", "stencil" } }
		eq(
			text_of(with(order3, { ["omp-usage.style"] = "instrument" }), three),
			"Claude  5H ━━━━ 62%  7D ━━━━ 41% +1  FABLE 7D ━━━━ 83% · Codex  5H ━━━━ 91%  7D ━━━━ 58% · Stencil  5H ━━━━ 100%",
			"three providers: four-glyph Instrument bars"
		)
		eq(
			text_of(with(order3, { ["omp-usage.style"] = "blocks" }), three),
			"Claude  5H      62%  7D      41% +1  FABLE 7D      83% · Codex  5H      91%  7D      58% · Stencil  5H      100%",
			"three providers: four-glyph Blocks bars"
		)
	end)

	it("reads `reset` for a window whose reset has passed, in every style", function()
		local doc = F.doc(NOW, { claude = F.claude(NOW, { in5 = -F.M }) })
		for _, style in { "instrument", "blocks", "ring", "arc", "compact" } do
			T.matches(text_of({ ["omp-usage.style"] = style }, doc), "^Claude  5H reset · ", style)
		end
		T.matches(text_of({ ["omp-usage.place"] = "stack" }, doc), "^Claude  5H       reset\n", "stacked: where the bars start")
	end)

	it("draws old numbers faint in every style", function()
		local doc = F.doc(NOW, { observed = NOW - 11 * F.M })
		for _, style in { "instrument", "blocks", "ring", "arc", "compact" } do
			local _, data, render = setup({ ["omp-usage.style"] = style }, doc)
			local line = drawn(data, render, nil)
			ok(line.paints[1].dim == true, style .. ": faint text")
			ok(has(render.line_paint(line), "r g b / 45%)"), style .. ": faint paint")
		end
	end)
end)

describe("Display, shares left or used", function()
	it("says what's used on the line, 100 less what's left as it reads", function()
		local _, data, render = setup({ ["omp-usage.metric"] = "used" })
		local line, model = drawn(data, render, nil)
		eq(plain(line.text), "Claude  5H ━━━━━━━━ 38% used  2h · 7D ━━━━━━━━ 59% used  3d 4h  +1 · FABLE 7D ━━━━━━━━ 17% used  3d 4h")
		eq(model.used, true)
		T.near(line.bars[1].fill, 0.38 * 8, 1e-9, "the bar fills to what's used")
		T.near(line.bars[3].fill, 0.17 * 8, 1e-9, "the bar fills to what's used")
	end)

	it("reads `>99%` used where left reads `<1%`, and `100%` at nothing left", function()
		local doc = F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.004, r7 = 0, rf = 0.714 }) })
		eq(
			text_of(nil, doc),
			"Claude  5H ━━━━━━━━ <1% left  2h · 7D ━━━━━━━━ 0% left  3d 4h  +1 · FABLE 7D ━━━━━━━━ 71% left  3d 4h",
			"left: rounded down, as the extension writes it"
		)
		eq(
			text_of({ ["omp-usage.metric"] = "used" }, doc),
			"Claude  5H ━━━━━━━━ >99% used  2h · 7D ━━━━━━━━ 100% used  3d 4h  +1 · FABLE 7D ━━━━━━━━ 29% used  3d 4h",
			"used: the two always add up to 100"
		)
		eq(
			text_of({ ["omp-usage.metric"] = "used", ["omp-usage.style"] = "compact" }, doc),
			"Claude  5H >99% used  2h · 7D 100% used  3d 4h  +1 · FABLE 7D 29% used  3d 4h",
			"Compact keeps `used`: a bare share reads as what's left"
		)
		eq(text_of({ ["omp-usage.style"] = "compact" }, doc), "Claude  5H <1%  2h · 7D 0%  3d 4h  +1 · FABLE 7D 71%  3d 4h", "Compact, left: as it was")
	end)

	it("keeps `used` where several providers drop `left`, in every style", function()
		local doc = two_providers(NOW, F.claude(NOW, { r7 = 0 }))
		eq(
			text_of(with(ALL, { ["omp-usage.metric"] = "used", ["omp-usage.style"] = "compact" }), doc),
			"Claude  5H 38% used  7D 100% used +1  FABLE 7D 17% used · Codex  5H 9% used  7D 42% used",
			"Compact: no share without its word"
		)
		T.matches(text_of(with(ALL, { ["omp-usage.metric"] = "used" }), doc), "^Claude  5H ━━━━━━ 38%% used  7D ━━━━━━ 100%% used", "Instrument")
		eq(text_of(with(ALL, { ["omp-usage.style"] = "compact" }), doc), "Claude  5H 62%  7D 0% +1  FABLE 7D 83% · Codex  5H 91%  7D 58%", "left: bare, as before")
	end)

	it("names an account that has no windows by what its source says about it, not a bare heading", function()
		local alice = {
			F.win({ label = "alice 5h", key = "5h", ms = 5 * F.H, r = 0.64, at = NOW + 2 * F.H, account = "alice" }),
			F.win({ label = "alice 7d", key = "7d", ms = 7 * F.D, r = 0.41, at = NOW + 3 * F.D, account = "alice" }),
		}
		local function card_for(bob: { any }): { string }
			local doc = F.doc(NOW)
			local details = { { text = "Plan: Max", kind = "plan", valueText = "Max", account = "alice" }, { text = "Plan: Pro", kind = "plan", valueText = "Pro", account = "bob" } }
			for _, detail in bob do
				table.insert(details, detail)
			end
			doc.providers.anthropic = F.provider("anthropic", "Claude", alice, NOW, { accounts = { "alice", "bob" }, details = details })
			local _, data, render = setup({ ["omp-usage.mode"] = "all" }, doc)
			local _, model, settings = drawn(data, render, nil)
			local texts: { string } = {}
			for _, row in render.card(model, "hint", settings.card_rows) do
				table.insert(texts, row.text)
			end
			return texts
		end
		local observed = { text = "Observed 2026-11-27 01:34 UTC", kind = "observed", valueText = "2026-11-27 01:34 UTC", account = "bob" }
		local seen = card_for({ observed })
		local at = table.find(seen, "bob")
		ok(at ~= nil, "bob's heading")
		eq(seen[(at :: number) + 1], "  Observed 2026-11-27 01:34 UTC", "when nothing else is said: when it was observed")
		local stale = card_for({ observed, { text = "Stale Keeper snapshot: Keeper hasn't refreshed this quota recently", kind = "stale", account = "bob" } })
		at = table.find(stale, "bob")
		eq(
			{ stale[(at :: number) + 1], stale[(at :: number) + 2] },
			{ "  Stale Keeper snapshot: Keeper hasn't", "  refreshed this quota recently" },
			"its stale note first, on as many rows as it takes"
		)
		ok(table.find(stale, "  Observed 2026-11-27 01:34 UTC") == nil, "and once")
	end)

	it("marks where a line too wide for its pane wraps, and lets only its first window break, between parts", function()
		local _, data, render = setup()
		local line, model, settings = drawn(data, render, nil)
		-- `Claude  5H ━━━━━━━━ 62% left  2h · 7D …`: the first window's parts, then a break before each `·`
		local ats = {}
		for _, mark in line.marks do
			table.insert(ats, mark.at)
		end
		eq(ats, { 6, 10, 19, 28, 32, 66 }, "after Claude, 5H, its bar, its share, its countdown, and the 7D window")
		eq({ line.marks[1].ends, line.marks[5].ends, line.marks[6].ends }, { 10, 66, line.glyphs }, "each with where what follows ends")
		ok(has(line.text, "Claude  5H ━━━━━━━━ 62%\194\160left  2h ·\194\1607D\194\160━"), "plain spaces in the first window, no-break ones in the rest")
		eq(line.bars[1].ends, 19, "the first bar's tip goes with its bar")
		local sheet = render.sheet(model, settings, nil, "hint")
		ok(
			has(sheet, "194px 9px") and has(sheet, "min(clamp(0px, calc((100% - 203.75px) * 1000), 8px), clamp(0px, calc((407.75px - 100%) * 1000), 8px)) 2px"),
			"three dots after the first window, while it fits (with their room) and the second, ending at glyph 66, doesn't"
		)
		ok(has(sheet, "::before {\n\tpadding-right: clamp(0px, calc((611.5px - 100%) * 1000), 12px);\n}"), "in room the line keeps free at its end while it doesn't fit whole")
		ok(has(sheet, "\n\tpadding-right: clamp(0px, calc((611.5px - calc(100% - 12px)) * 1000), 10px);"), "the hover's copy too, sized to what visibly fits")
	end)

	it("gives a pane too narrow for the first window's share a narrow copy, so the share is the last thing lost", function()
		local _, data, render = setup()
		local line, model, settings = drawn(data, render, nil)
		eq(line.need, 28, "`Claude  5H ━━━━━━━━ 62% left`: the first window has its share by glyph 28")
		local short = line.short
		eq(plain(short.text), "5H 62% · 7D 41% +1", "the shares alone, unnamed, up to the last window that could show")
		eq({ line.from, short.to }, { 180, 180 }, "the line from the width its share needs (with the dots' room), the copy under it")
		eq(short.marks, { { at = 6, bytes = 7, ends = 18 }, { at = 18, bytes = 23, ends = 33 } }, "its windows wrap away whole, and dots follow the last")
		ok(has(short.text, "5H\194\16062% ·\194\1607D"), "its first window stays whole")
		local sheet = render.sheet(model, settings, nil, "hint")
		ok(has(sheet, "\tbackground-size: clamp(0px, calc((100% - 179.75px) * 1000000), 100000px) 100%;"), "the line's paint goes under that width")
		ok(has(sheet, '::after {\n\tcontent: "5H\194\16062% ·\194\1607D\194\16041%\194\160+1";\n\toverflow: hidden;\n\twhite-space: pre-wrap;'), "the copy is the tips' layer's text")
		ok(has(sheet, "clamp(0px, calc((179.75px - 100%) * 1000000), 100000px) 13px"), "painted under it")
		ok(has(sheet, '\n\tcontent: "5H\194\16062% ·\194\1607D\194\16041%\194\160+1\\A Claude  5H'), "the hover's copy has both, a row each")
		ok(has(sheet, "padding-top: clamp(0px, calc((191.75px - 100%) * 1000), 15px);"), "and moves the narrow one into view under the same width")
		-- bars' tips go with the line
		ok(has(sheet, "clamp(0px, calc((100% - 179.75px) * 1000), 10px) 6px"), "the first bar's tip shows from that width up")
		-- nothing to fall back to: a line whose first window is as short as it gets, a stacked line, the panel's preview
		local _, data2, render2 = setup({ ["omp-usage.style"] = "compact", ["omp-usage.line-parts"] = { provider = false } })
		eq(drawn(data2, render2, nil).short, nil, "`5H 62%` is the copy already")
		local _, data3, render3 = setup({ ["omp-usage.place"] = "stack" })
		eq(drawn(data3, render3, nil).short, nil, "Stacked rows don't wrap")
		eq(render.line_of(model, settings, true).short, nil, "the preview draws the line itself")
	end)

	it("keeps the narrow copy under a change's comets", function()
		local w, data, render = setup()
		local line, model, settings = drawn(data, render, nil)
		local sheet = render.sheet(model, settings, { seq = 3, until_ms = w.tern.now() + 1000, moved = { [line.bars[1].key] = "down" } }, "hint")
		ok(has(sheet, "@keyframes omp-usage-run-3 {"), "the comets run")
		-- the tips' layer's text is the copy, and its paint the one layer clipped to it, in every frame
		local copy_paint = "linear-gradient(90deg, rgb(from var(--ou-lbl) r g b) 0em 1.2em, "
		ok(has(sheet, "\t0% { background-image: " .. copy_paint), "first in the first frame")
		ok(has(sheet, "\t100% { background-image: " .. copy_paint), "and the last")
		ok(has(sheet, "linear 1 both;\n\tbackground-clip: text, border-box, border-box"), "clipped to the text, the comets not")
	end)

	it("says how far a window past its limit is used, in every style and with shares left or used", function()
		local function past(used: number): any
			return F.doc(NOW, { claude = {
				F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 0, at = NOW + 2 * F.H, used = used }),
				F.win({ label = "7d", key = "7d", ms = 7 * F.D, r = 0.4, at = NOW + 3 * F.D }),
			} })
		end
		eq(text_of(nil, past(1.07)), "Claude  5H ━━━━━━━━ 107% used  2h · 7D ━━━━━━━━ 40% left  3d", "among shares left")
		eq(text_of({ ["omp-usage.style"] = "compact" }, past(1.07)), "Claude  5H 107% used  2h · 7D 40%  3d", "Compact, which drops `left`")
		eq(text_of({ ["omp-usage.metric"] = "used" }, past(1.2)), "Claude  5H ━━━━━━━━ 120% used  2h · 7D ━━━━━━━━ 60% used  3d", "among shares used")
		eq(text_of(nil, past(1.004)), "Claude  5H ━━━━━━━━ 0% left  2h · 7D ━━━━━━━━ 40% left  3d", "not before a whole percent past it")
		local stacked = text_of({ ["omp-usage.place"] = "stack", ["omp-usage.style"] = "compact" }, past(1.07))
		ok(has(stacked, "107% used") and not has(stacked, "40% left"), "Stacked")
		local reset = past(1.07)
		reset.providers.anthropic.windows[1].resetsAt = NOW - F.M
		T.matches(text_of({ ["omp-usage.mode"] = "all" }, reset), "^Claude  5H reset", "nothing once it has reset")
	end)

	it("keeps a `;` (and what else a sheet could trip on) in a status and in a source's note as text", function()
		local note = "Stale Keeper snapshot: Keeper hasn't refreshed this quota recently; turn on its scheduled quota refresh"
		local status = 'lint: 2 errors; "strict" {x} /* y */ a\\b'
		local doc = F.doc(NOW)
		doc.models["Opus 5.5"].details = json.array({ { text = note, kind = "stale" } })
		local _, data, render = setup(nil, doc)
		local line, model, settings = drawn(data, render, status)
		ok(has(plain((string.gsub(line.text, WJ, ""))), " · " .. status), "the status on the line as it came")
		local sheet = render.sheet(model, settings, nil, "hint")
		ok(has(sheet, 'lint:\194\1602\194\160errors;\194\160\\"strict\\"\194\160{x}\194\160/' .. WJ .. '*\194\160y\194\160*/\194\160a\\\\b"'), "in the line's string: only the quote and the backslash escaped (and no break after the slash)")
		ok(has(sheet, "\\A   refreshed this quota recently; turn on its\\A "), "the note's `;` in the card's string")
		ok(has(sheet, '\\A lint: 2 errors; \\"strict\\" {x} /* y */ a\\\\b\\A '), "and the status's")
		table.insert(model.others, "one\ntwo\tthree")
		ok(has(render.line_of(model, settings).text, "one\ntwo"), "(a line break in a status)")
		ok(has(render.sheet(model, settings, nil, "hint2"), "one two three"), "a control character reads as a space: it would end the string")
	end)

	it("keeps a status that could break inside whole, and counts wide characters as wide as they draw", function()
		local _, data, render = setup()
		local short = drawn(data, render, "ci: ok")
		local line, model, settings = drawn(data, render, "ci: build-status 日本 🙂")
		ok(has(line.text, "build-" .. WJ .. "status"), "no break after a hyphen")
		ok(has(line.text, "日" .. WJ .. "本"), "nor between East Asian characters")
		-- 18 characters a glyph each, and three an em wide (10px, of the line's 6px glyphs), against `ci: ok`'s six
		eq(line.glyphs - short.glyphs, 18 + 3 * 10 / 6 - 6, "an East Asian character or an emoji takes an em")
		eq(line.marks[#line.marks].ends, line.glyphs, "the status is the line's last part: all of it fits, or the dots stand for it")
		T.near(full_width(render.sheet(model, settings, nil, "hint")), line.glyphs * 6 + 12, 0.01, "the capsule as wide as the text draws")
		-- the card too: a row of 45 East Asian characters is 75 of its glyphs wide, and the shares stay at its right edge
		local wide = string.rep("完", 45)
		local _, model2, settings2 = drawn(data, render, wide)
		ok(
			has(render.sheet(model2, settings2, nil, "hint"), "5-hour window" .. string.rep(" ", 75 - 13 - 8) .. "62% left\\A "),
			"a window's share right-aligned to the card's real width"
		)
	end)

	it("keeps a symbol several characters make up whole, and counts it once", function()
		local woman, tech = "\u{1F469}", "\u{1F469}\u{200D}\u{1F4BB}" -- a woman; with a joiner and a laptop, a technologist
		local keycap, thumb, heart = "1\u{FE0F}\u{20E3}", "\u{1F44D}\u{1F3FD}", "\u{2764}\u{FE0F}"
		local japan, usa = "\u{1F1EF}\u{1F1F5}", "\u{1F1FA}\u{1F1F8}"
		local england = "\u{1F3F4}\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F}"
		local _, data, render = setup()
		-- how much wider than `ci: ok` a status makes the line, in px: a glyph is 6, an em 10
		local short = drawn(data, render, "ci: ok").glyphs
		local function px(text: string): number
			return math.round((drawn(data, render, text).glyphs - short) * 6 * 1000) / 1000
		end
		local status = "Build: " .. tech .. tech .. " " .. keycap .. " " .. japan .. usa .. " " .. thumb .. " " .. heart .. " " .. england
		local line = drawn(data, render, status)
		ok(has(line.text, tech .. WJ .. tech), "a joined emoji whole, and no break between two of them")
		ok(has(line.text, japan .. WJ .. usa), "a flag's two letters together, and no break between two flags")
		for _, whole in { keycap, thumb, heart, england } do
			ok(has(line.text, whole), "nothing put inside " .. whole)
		end
		eq(select(2, string.gsub(line.text, WJ, "")), 2, "a word joiner only between the symbols: one inside draws it in pieces")
		-- `Build: ` and five spaces a glyph each, and eight symbols an em each, against `ci: ok`'s six glyphs
		eq(px(status), 12 * 6 + 8 * 10 - 6 * 6, "each symbol counted once, an em wide")
		-- what isn't an emoji without its selector, and what a text selector makes text again
		eq({ px("ci: \u{2764}"), px("ci: " .. heart) }, { -6, -2 }, "an emoji selector makes a symbol an em wide")
		eq({ px("ci: \u{26A1}"), px("ci: \u{26A1}\u{FE0E}") }, { -2, -6 }, "a text selector, a glyph")
		eq({ px("ci: " .. tech), px("ci: " .. woman .. woman) }, { -2, 8 }, "two emoji a joiner doesn't tie are two")
		eq({ px("ci: \u{1F1EF}"), px("ci: " .. japan .. "\u{1F1FA}") }, { -2, 8 }, "a flag's letter alone draws too, and a third starts another")
		-- Hangul spelled out in its letters, and kana with its voicing mark apart, are one symbol each
		eq({ px("ci: \u{D55C}"), px("ci: \u{1112}\u{1161}\u{11AB}") }, { -2, -2 }, "a syllable's letters")
		eq({ px("ci: \u{65E5}"), px("ci: \u{65E5}\u{3099}") }, { -2, -2 }, "a voicing mark")
	end)

	it("counts half-width forms half an em, and kana as wide as Tern draws them on Windows", function()
		-- (the other tests' world isn't Windows: kana an em there, as East Asian fonts usually have them)
		local _, data, render = setup()
		local base = drawn(data, render, "qa: extra").glyphs
		local function px(render_: any, data_: any, status: string, from: number): number
			return math.round((drawn(data_, render_, status).glyphs - from) * 6 * 1000) / 1000
		end
		eq(px(render, data, "qa: extra ｶﾀｶﾅ", base), 6 + 4 * 5, "half-width katakana: 5px each of the line's 10px")
		eq(px(render, data, "qa: extra ｶﾞ｡￨", base), 6 + 4 * 5, "their marks and the half-width symbols too")
		eq(px(render, data, "qa: extra Ａ１￥", base), 6 + 3 * 10, "full-width forms an em")
		eq(px(render, data, "qa: extra ステータス", base), 6 + 5 * 10, "kana an em off Windows")
		local w = H.world({ now = NOW, kv = H.kv_store(nil) })
		eq(w.tern.runtime.os, "windows", "the harness's world is Windows")
		local render2, data2 = w:load("render"), w:load("data")
		w:write_cache(F.doc(NOW))
		local base2 = drawn(data2, render2, "qa: extra").glyphs
		eq(base2, base, "(the same line)")
		-- ス 1595, テ 1575, ー 1350 and タ 1575 of the font's 2048 units an em: 37.55px, and a text counts whole px
		eq(px(render2, data2, "qa: extra ステータス", base2), 6 + 38, "kana as wide as their font has each")
		eq(px(render2, data2, "qa: extra ｶﾀｶﾅ", base2), 6 + 4 * 5, "half-width forms as anywhere")
		-- what Tern draws 156.47px wider than `extra`: 日本語 30, の 8.36, ステータス 37.55, 表示 20, テスト 22.55, 🙂🙂 20, three spaces 18
		eq(px(render2, data2, "qa: 日本語のステータス表示 テスト 🙂🙂 extra", base2), 157, "kanji, kana and emoji together: the next whole px")
		local line, model, settings = drawn(data2, render2, "qa: ステータス")
		local wide = math.round(line.glyphs * 6 * 1000) / 1000
		eq(wide % 1, 0, "the line a whole number of px wide, as its box is")
		T.near(full_width(render2.sheet(model, settings, nil, "hint")), wide + 12, 0.01, "and its capsule")
	end)

	it("counts a character and a mark spelled apart as Tern draws the two: as the one character they make, or side by side", function()
		-- on Windows, where kana are as wide as their font has each (every width below was measured in a headless Tern)
		local w = H.world({ now = NOW, kv = H.kv_store(nil) })
		local render, data = w:load("render"), w:load("data")
		w:write_cache(F.doc(NOW))
		local base = drawn(data, render, "qa: extra").glyphs
		-- how many px of the line `text` takes: what it and a space before it add to the status `qa: extra`
		local function px(text: string): number
			return math.round((drawn(data, render, "qa: extra " .. text).glyphs - base) * 6 * 1000) / 1000 - 6
		end
		local V, S = "\u{3099}", "\u{309A}" -- the voicing mark and the semi-voicing one, as characters of their own
		-- き is 1583 and ぎ 1702 of the font's 2048 units an em: 19 of them are 146.86px and 157.90px
		eq({ px(string.rep("き", 19)), px(string.rep("ぎ", 19)) }, { 147, 158 }, "(a kana and its voiced one aren't as wide)")
		eq(px(string.rep("き" .. V, 19)), 158, "a kana and its voicing mark: as wide as the character the two make")
		for _, pair in {
			{ "は" .. S, "ぱ" }, { "ホ" .. S, "ポ" }, { "と" .. V, "ど" }, { "う" .. V, "ゔ" }, { "ウ" .. V, "ヴ" }, { "ヲ" .. V, "ヺ" },
			{ "ゝ" .. V, "ゞ" }, { "か" .. V .. S, "が" }, { "あ" .. V, "あ" }, { "ん" .. S, "ん" },
		} do
			eq(px(string.rep(pair[1], 10)), px(string.rep(pair[2], 10)), pair[1] .. " as wide as " .. pair[2])
		end
		eq(px("か" .. S .. "セ" .. S .. "ト" .. S .. "ㇷ" .. S), 40, "a sound Unicode has no character for is one symbol, an em wide")
		-- ㇷ is 1133 of the 2048: 55.32px for ten
		eq(px(string.rep("ㇷ", 10)), 56, "the small katakana as wide as their font has each")
		eq({ px("日" .. V), px("Ａ" .. V), px("ｶ" .. V), px("🙂" .. V) }, { 10, 10, 5, 10 }, "on any other East Asian character or emoji, the mark takes no room")
		eq({ px("a" .. V), px("a" .. V .. V), px("1" .. S), px("e\u{0301}" .. V) }, { 12, 18, 12, 12 }, "after what the line's font draws, it takes a glyph")
		-- accents: the line's font has them, the fonts East Asian characters are drawn from put them beside (あ is 8.36px)
		eq({ px("e\u{0301}"), px("x\u{0301}\u{0302}"), px("a\u{20DD}") }, { 6, 6, 6 }, "an accent on a letter")
		eq({ px("あ\u{0301}"), px("ｶ\u{0308}"), px("あ\u{0323}"), px("き" .. V .. "\u{0301}") }, { 14, 10, 19, 14 }, "after kana: half an em, or an em")
		eq({ px("日\u{0301}"), px("Ａ\u{0301}") }, { 17, 17 }, "after another East Asian character: 6.97px")
		eq(px("🙂\u{0301}"), 10, "on an emoji: none")
		-- a joiner ties emoji only (あ and い are 8.36px each)
		eq({ px("a\u{200D}b"), px("あ\u{200D}い"), px("🙂\u{200D}a"), px("日\u{200D}本") }, { 12, 17, 16, 20 }, "what a joiner doesn't make one symbol of is two")
		eq({ px("\u{1F3F3}\u{FE0F}\u{200D}\u{26A7}\u{FE0F}"), px("\u{1F469}\u{1F3FD}\u{200D}\u{2695}\u{FE0F}") }, { 10, 10 }, "(an emoji joined to a symbol is one)")
		-- selectors and a keycap's box make an emoji only of what has one
		eq({ px("a\u{FE0F}"), px("\u{A9}\u{FE0F}"), px("7\u{FE0F}") }, { 6, 10, 10 }, "an emoji selector after a letter changes nothing")
		eq({ px("a\u{20E3}"), px("#\u{20E3}"), px("7\u{FE0F}\u{20E3}") }, { 12, 10, 10 }, "a keycap's box after what isn't a key stands beside it")
	end)

	it("puts a source's long note on several rows of the card, and whole in the quota details", function()
		local note = "Stale Keeper snapshot: Keeper hasn't refreshed this quota recently; turn on its scheduled quota refresh"
		local doc = F.doc(NOW)
		doc.models["Opus 5.5"].details = json.array({ { text = note, kind = "stale" } })
		local _, data, render = setup(nil, doc)
		local _, model, settings = drawn(data, render, nil)
		local texts: { string } = {}
		for _, row in render.card(model, "hint", settings.card_rows) do
			ok(#row.text <= 46, "no row wider than the card usually is: " .. row.text)
			table.insert(texts, row.text)
		end
		local at = table.find(texts, "  Stale Keeper snapshot: Keeper hasn't")
		ok(at ~= nil, "the note's first row")
		eq(
			{ texts[(at :: number) + 1], texts[(at :: number) + 2] },
			{ "  refreshed this quota recently; turn on its", "  scheduled quota refresh" },
			"and the rest of it, to its end"
		)
		local whole = false
		for _, row in render.card(model, "", settings.card_rows, "details") do
			whole = whole or row.text == "  " .. note
		end
		ok(whole, "the quota details keep the source's text as it came")
	end)

	it("reads a note an older extension broke into rows as the one note it was", function()
		-- 0.8's extension wrapped at 67 characters and dropped the kind: the Keeper note broke right after its `;`
		local doc = F.doc(NOW)
		doc.models["Opus 5.5"].details = json.array({
			{ text = "Plan: Max", kind = "plan", valueText = "Max" },
			{ text = "Stale Keeper snapshot: Keeper hasn't refreshed this quota recently;" },
			{ text = "turn on its scheduled quota refresh" },
			{ text = "Balance: 12 credits" },
			{ text = "Requests: 40" },
		})
		local _, data = setup(nil, doc)
		local texts: { string } = {}
		for _, detail in data.read_cache(data.now_ms()).models["Opus 5.5"].details do
			table.insert(texts, detail.text)
		end
		eq(
			texts,
			{
				"Plan: Max",
				"Stale Keeper snapshot: Keeper hasn't refreshed this quota recently; turn on its scheduled quota refresh",
				"Balance: 12 credits",
				"Requests: 40",
			},
			"the two halves joined; short rows stay apart"
		)
	end)

	it("keeps the hover card inside its pane: capped at the target's room, its text shrinking to fit", function()
		local _, data, render = setup()
		local line, model, settings = drawn(data, render, nil)
		local sheet = render.sheet(model, settings, nil, "details Alt+Shift+U · settings Ctrl+Alt+O")
		-- the line wraps to 204px (target 216px) right where the pane still has room for the card (~282px): uncap that step
		ok(has(sheet, "\n\tmax-width: calc(100% + 12px + clamp(0px, calc((0.5px - max(100% - 216px, 216px - 100%)) * 100000), 100000px));\n\toverflow: hidden;\n\ttext-fit: shrink consistent;"), "a line that wraps below its card width uncapped at that step, capped at the pane's room below it")
		ok(has(sheet, "\t--ou-hw: calc(min(max(calc(min(calc(calc(100% - 44px) - 12px), calc(48px + "), "the target hugs each wrapped step, widening to the room only when the pane is narrower than the card")
		-- a line shorter than its card: in a pane too narrow for the card its target takes the room, so the card can tell
		local _, data2, render2 = setup({ ["omp-usage.style"] = "compact", ["omp-usage.line-parts"] = { provider = false, reset = false, saved = false } })
		local short_line, model2, settings2 = drawn(data2, render2, nil)
		eq(plain(short_line.text), "5H 62% · 7D 41% · FABLE 7D 83%")
		local sheet2 = render2.sheet(model2, settings2, nil, "details Alt+Shift+U · settings Ctrl+Alt+O")
		ok(
			has(sheet2, "clamp(0px, calc((282.35px - calc(100% - 44px)) * 100000), 282.35px)), calc(100% - 44px)) + min(clamp(0px, calc((0.75px - max(calc(100% - 44px) - 192px, 192px - calc(100% - 44px))) * 1000), 2px), clamp(0px, calc((282.35px - calc(100% - 44px)) * 100000), 2px)));"),
			"the target: its visible width, or the room in a pane with less than the card needs"
		)
		ok(
			has(sheet2, "\n\tmax-width: calc(100% + 12px + clamp(0px, calc((0.5px - max(100% - 192px, 192px - 100%)) * 100000), 100000px));"),
			"the card: no cap while the target is its line's width"
		)
		ok(has(render2.card_css(render2.card(model2, "hint", settings2.card_rows), ".preview"), "\n\tmax-width: calc(100%);\n\toverflow: hidden;\n\ttext-fit: shrink consistent;"), "the panel's preview: capped at its box in the panel")
		eq(line.glyphs, 102)
	end)

	it("says it the same way in the card and the quota details, toned by what's left", function()
		local doc = F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.08 }) })
		local _, data, render = setup({ ["omp-usage.metric"] = "used" }, doc)
		local line, model, settings = drawn(data, render, nil)
		local rows = render.card(model, "hint", settings.card_rows)
		eq({ rows[2].text, rows[2].right, rows[2].color }, { "5-hour window", "92% used", "var(--oc-win-bad)" }, "the card's row")
		T.near(rows[2].share, 0.92, 1e-9, "its meter fills to what's used")
		local details = render.card(model, "", settings.card_rows, "details")
		local found = false
		for _, row in details do
			found = found or (row.text == "Weekly window" and row.right == "59% used")
		end
		ok(found, "the quota details' row")
		ok(has(render.line_paint(line), "var(--ou-num-bad)"), "the line's share is red at 8% left")
		ok(has(render.palette_css(model, settings), "--ou-ring: rgb(from var(--bad)"), "the capsule's ring follows what's left")
	end)

	it("keeps `reset` for a passed window, and the signature apart", function()
		local doc = F.doc(NOW, { claude = F.claude(NOW, { in5 = -F.M }) })
		T.matches(text_of({ ["omp-usage.metric"] = "used" }, doc), "^Claude  5H reset · 7D ━━━━━━━━ 59%% used", "used")
		local _, data = setup()
		local left = data.build_model(data.load_settings(), F.dock("Opus 5.5", nil), data.read_cache(data.now_ms()))
		local settings = data.load_settings()
		settings.metric = "used"
		local used = data.build_model(settings, F.dock("Opus 5.5", nil), data.read_cache(data.now_ms()))
		ok(left.signature ~= used.signature, "a change of Shares redraws the line, the card and the details")
		eq({ data.share_word(left), data.share_word(used) }, { "left", "used" })
	end)

	it("lists a window's saved resets with no date after its dated ones, as many as the line counts", function()
		local claude = F.claude(NOW)
		claude[2].saved = 2
		local _, data, render = setup(nil, F.doc(NOW, { claude = claude }))
		local _, model, settings = drawn(data, render, nil)
		local texts: { string } = {}
		for _, row in render.card(model, "hint", settings.card_rows) do
			if string.find(row.text, "saved reset", 1, true) then
				table.insert(texts, (string.gsub(row.text, "^%s+", "")))
			end
		end
		eq(#texts, 2, "two rows")
		T.matches(texts[1], "^saved reset · in 10d", "the dated one")
		eq(texts[2], "1 more saved reset", "the one with no date")
	end)

	it("draws no meter for a window that has reset, in the card or the quota details, left or used", function()
		local function count(s: string, part: string): number
			return select(2, string.gsub(s, part, "")) :: number
		end
		for _, metric in { "left", "used" } do
			local w, data, render = setup({ ["omp-usage.metric"] = metric }, F.doc(NOW, { claude = F.claude(NOW, { in5 = -F.M }) }))
			local _, model, settings = drawn(data, render, nil)
			local rows = render.card(model, "hint", settings.card_rows)
			eq({ rows[2].text, rows[2].right, rows[2].share == nil }, { "5-hour window", "reset", true }, metric .. ": the card's row")
			local _, fresh_data, fresh_render = setup({ ["omp-usage.metric"] = metric })
			local _, fresh, fresh_settings = drawn(fresh_data, fresh_render, nil)
			local tracks = count(render.card_css(rows), "%(%-%-oc%-track%)")
			local fresh_tracks = count(fresh_render.card_css(fresh_render.card(fresh, "hint", fresh_settings.card_rows)), "%(%-%-oc%-track%)")
			eq(tracks, fresh_tracks * 2 // 3, metric .. ": the card's meters, but the reset window's")
			local view: any = nil
			w.cx.canvas.open = function(_self: any, spec: any): (number?, string?)
				view = spec.view
				return 7, nil
			end
			local details = w:load("details")
			details.show(w.cx, render.card(model, "", settings.card_rows, "details"), "", "sig", true)
			local windows, meters = 0, 0
			local function walk(node: any)
				if type(node) ~= "table" then
					return
				end
				if node.ui == "el" and type(node.args[2]) == "table" then
					local class = node.args[2].class
					windows += if class == "oud-window" or class == "oud-window oud-low" then 1 else 0
					meters += if class == "oud-track" then 1 else 0
				end
				for _, child in (if node.ui then node.args else node) do
					walk(child)
				end
			end
			walk(view)
			eq({ windows, meters }, { 3, 2 }, metric .. ": the quota details' windows, a meter for the two with numbers")
		end
	end)
end)

describe("Display, On the line", function()
	local function without(part: string, status: string?): string
		return text_of({ ["omp-usage.line-parts"] = { [part] = false } }, nil, status)
	end

	it("takes each part off the line", function()
		eq(without("provider"), "5H ━━━━━━━━ 62% left  2h · 7D ━━━━━━━━ 41% left  3d 4h  +1 · FABLE 7D ━━━━━━━━ 83% left  3d 4h", "provider")
		eq(without("window"), "Claude  ━━━━━━━━ 62% left  2h · ━━━━━━━━ 41% left  3d 4h  +1 · ━━━━━━━━ 83% left  3d 4h", "window")
		eq(without("bar"), "Claude  5H 62% left  2h · 7D 41% left  3d 4h  +1 · FABLE 7D 83% left  3d 4h", "bar")
		eq(without("share"), "Claude  5H ━━━━━━━━  2h · 7D ━━━━━━━━  3d 4h  +1 · FABLE 7D ━━━━━━━━  3d 4h", "share")
		eq(without("reset"), "Claude  5H ━━━━━━━━ 62% left · 7D ━━━━━━━━ 41% left  +1 · FABLE 7D ━━━━━━━━ 83% left", "countdown")
		eq(without("saved"), "Claude  5H ━━━━━━━━ 62% left  2h · 7D ━━━━━━━━ 41% left  3d 4h · FABLE 7D ━━━━━━━━ 83% left  3d 4h", "saved resets")
		eq(text_of(nil, nil, OTHER), LINE .. " · " .. OTHER, "other statuses, on")
		eq(without("others", OTHER), LINE, "other statuses, off")
	end)

	it("keeps a window's bar or its share: with neither on, it shows its share", function()
		local _, data, render = setup({ ["omp-usage.line-parts"] = { bar = false, share = false } })
		local shown = data.line_parts(data.load_settings())
		eq({ shown.bar, shown.share }, { false, true }, "the share stands in")
		eq(plain(drawn(data, render, nil).text), "Claude  5H 62% left  2h · 7D 41% left  3d 4h  +1 · FABLE 7D 83% left  3d 4h")
		-- Compact draws no bar, so its share stays whatever is stored
		eq(text_of({ ["omp-usage.style"] = "compact", ["omp-usage.line-parts"] = { share = false } }), "Claude  5H 62%  2h · 7D 41%  3d 4h  +1 · FABLE 7D 83%  3d 4h", "Compact")
		eq(text_of({ ["omp-usage.style"] = "ring", ["omp-usage.line-parts"] = { share = false } }), "Claude  ◑ 5H  2h · ◑ 7D  3d 4h  +1 · ◕ FABLE 7D  3d 4h", "Dial: its glyph is its bar")
	end)

	it("won't switch off the last of a window's bar and share, nor Compact's bar", function()
		local w, data = setup({ ["omp-usage.line-parts"] = { bar = false } })
		local pickers = w:load("pickers")
		eq(pickers.toggle_part("share"), false, "the share is all that's left of the window")
		eq(w.kv.raw("omp-usage.line-parts"), '{"bar":false}', "nothing stored")
		eq(pickers.toggle_part("bar"), true, "the bar comes back")
		eq(pickers.toggle_part("share"), true, "and then the share can go")
		eq(data.load_settings().parts.share, false)
		eq(pickers.toggle_part("nonsense"), false, "an unknown part")
		w.kv.set("omp-usage.style", "compact")
		eq(pickers.toggle_part("bar"), false, "Compact has no bar to switch")
	end)

	it("stores only the parts switched from their default", function()
		local w = setup()
		local pickers = w:load("pickers")
		eq(pickers.toggle_part("plan"), true)
		eq(pickers.toggle_part("reset"), true)
		eq(json.decode(w.kv.raw("omp-usage.line-parts") :: string), { plan = true, reset = false })
		eq(pickers.toggle_part("plan"), true)
		eq(json.decode(w.kv.raw("omp-usage.line-parts") :: string), { reset = false }, "back at its default")
	end)

	it("rides the plan after its provider as a pill, off unless switched on", function()
		local doc = F.doc(NOW)
		doc.models["Opus 5.5"].details = json.array({ { text = "Plan Max 20x", kind = "plan", valueText = "Max 20x" } })
		local _, data, render = setup({ ["omp-usage.line-parts"] = { plan = true } }, doc)
		local line = drawn(data, render, nil)
		T.matches(plain(line.text), "^Claude  Max 20x   5H ━━━━━━━━ 62%% left", "the plan between the provider and its first window")
		eq(#line.pills, 1, "one pill")
		eq({ line.pills[1].at, line.pills[1].glyphs, line.pills[1].row }, { 7, 9, 0 }, "around the plan and a space either side")
		ok(#render.tips(line, 55).images > 3, "drawn with the tips")
		eq(text_of(nil, doc), LINE, "off by default: the card has it either way")
	end)

	it("still says what is wrong with the cache file with Other statuses off", function()
		local _, data, render = setup({ ["omp-usage.line-parts"] = { others = false } })
		local settings = data.load_settings()
		local model = data.build_model(settings, F.dock("Opus 5.5", OTHER), data.read_cache(data.now_ms()))
		table.insert(model.others, "usage cache too big to read (1.1 MB)")
		model.trouble = "usage cache too big to read (1.1 MB)"
		eq(plain(render.line_of(model, settings).text), LINE .. " · usage cache too big to read (1.1 MB)")
		settings.place = "stack"
		T.matches(render.line_of(model, settings).text, "\nusage cache too big to read %(1.1 MB%)$", "stacked")
	end)

	it("draws nothing, and no sheet, when all it could show is switched off", function()
		local _, data, render = setup({ ["omp-usage.line-parts"] = { others = false } }, F.doc(NOW, { observed = NOW - 31 * F.M }))
		local settings = data.load_settings()
		local model = data.build_model(settings, F.dock("Opus 5.5", OTHER), data.read_cache(data.now_ms()))
		eq({ #model.groups, model.others }, { 0, { OTHER } }, "only another extension's status")
		eq(render.sheet(model, settings, nil, "hint"), "", "no sheet")
		eq(data.redrawn_facts(F.dock("Opus 5.5", OTHER, { hide = { "hook-0" }, texts = { ["hook-0"] = OTHER } }), settings, model), {}, "and the status stays in omp's bar")
	end)
end)

describe("Display, Stacked", function()
	local STACK = { ["omp-usage.place"] = "stack" }

	it("gives each window a row, its columns lined up", function()
		local _, data, render = setup(STACK)
		local line = drawn(data, render, nil)
		eq(plain(line.text), table.concat({
			"Claude  5H                62% left  2h",
			"        7D                41% left  3d 4h  +1",
			"        FABLE 7D          83% left  3d 4h",
		}, "\n"), "Instrument: blank glyphs where its bars are drawn")
		eq(#line.rows, 3, "rows")
		eq(line.glyphs, 45, "as wide as its longest row")
		eq(render.line_height(line), 43, "three rows, 15px apart")
		local bars = {}
		for _, bar in line.bars do
			table.insert(bars, { bar.at, bar.row, bar.boxed })
		end
		eq(bars, { { 17, 0, true }, { 17, 1, true }, { 17, 2, true } }, "a boxed bar per row, in one column")
		eq(line.rows[1].color, "var(--ou-num-ok)", "a row takes its window's tone")
	end)

	it("repeats a provider, faint, on its other rows, so every row starts at the same column", function()
		for _, style in { "instrument", "blocks", "ring", "compact" } do
			local _, data, render = setup(with(STACK, { ["omp-usage.style"] = style }))
			local line, model, settings = drawn(data, render, OTHER)
			eq(line.ghosts, { "", "Claude", "Claude", "" }, style .. ": on the rows after its first, none on another status's")
			T.matches(line.rows[2].text, "^        %S", style .. ": the row's own text keeps the blanks they are drawn in")
			T.matches(line.hovered[2], "^Claude  %S", style .. ": the hover's copy has them in")
			eq(line.hovered[1], line.rows[1].text, style .. ": the first row as it is")
			local sheet = render.sheet(model, settings, nil, "hint")
			-- (after the block's four rows, in a string of their own, the blocks a short pane shows instead: three rows, two, one)
			ok(has(sheet, '::after {\n\tcontent: "\\A Claude\\A Claude\\A " "\\A \\A Claude\\A \\A \\A \\A ";\n\toverflow: hidden;\n\tclip-path: inset('), style .. ": the tips' layer's text")
			ok(has(sheet, ");\n\twhite-space: pre;\n\tfont: 500 10px/15px var(--mono);\n\tcolor: transparent;"), style .. ": a row a line, no color of its own")
			ok(has(sheet, "\tbackground-image: linear-gradient(180deg, rgb(from var(--t4) r g b) 0px 15px, rgb(from var(--t4) r g b) 15px 30px, "), style .. ": drawn faint, a row at a time")
			ok(has(sheet, "\n\tbackground-clip: text"), style .. ": that paint clipped to the repeats")
			ok(has(sheet, "position: absolute;\n\tcontent: \"Claude  "), style .. ": the hover's copy")
		end
	end)

	it("repeats nothing with Provider switched off, nor on a single line", function()
		local _, data, render = setup(with(STACK, { ["omp-usage.line-parts"] = { provider = false } }))
		local line = drawn(data, render, nil)
		eq({ line.ghosts, line.hovered }, { nil, nil }, "Provider off: as before")
		T.matches(line.text, "^5H .-\n7D .-\nFABLE 7D ", "its rows start with their windows")
		local _, data2, render2 = setup()
		local single, model, settings = drawn(data2, render2, nil)
		eq(single.ghosts, nil, "Above the bar")
		ok(has(render2.sheet(model, settings, nil, "hint"), '::after {\n\tcontent: "5H\194\16062% ·\194\1607D'), "its tips' layer has its narrow copy for text, no repeats")
	end)

	it("repeats an account under its provider, and the provider before each further account", function()
		local seats = {
			F.win({ label = "alice 5h", key = "5h", ms = 5 * F.H, r = 0.55, at = NOW + 2 * F.H, account = "alice" }),
			F.win({ label = "alice 7d", key = "7d", ms = 7 * F.D, r = 0.38, at = NOW + 3 * F.D, account = "alice" }),
			F.win({ label = "bob 5h", key = "5h", ms = 5 * F.H, r = 0.9, at = NOW + 2 * F.H, account = "bob" }),
		}
		local doc = F.doc(NOW)
		doc.providers.anthropic = F.provider("anthropic", "Claude", seats, NOW, { accounts = { "alice", "bob" } })
		local _, data, render = setup(with(STACK, { ["omp-usage.mode"] = "all" }), doc)
		local line = drawn(data, render, nil)
		eq(line.ghosts, { "", "Claude alice", "Claude" }, "what each row repeats")
		T.matches(line.rows[1].text, "^Claude alice  5H", "the first row names both")
		T.matches(line.rows[2].text, "^              7D", "alice's second window")
		T.matches(line.rows[3].text, "^       bob    5H", "bob, under alice")
		T.matches(line.hovered[3], "^Claude bob    5H", "hovered")
	end)

	it("lines its columns up after names with wide characters, the plan's pill and the bars where the text has them", function()
		local IDEO = "\u{3000}" -- an ideographic space: an em of nothing
		local function seats(first: string, second: string): any
			local doc = F.doc(NOW)
			doc.providers.anthropic = F.provider("anthropic", "Claude", {
				F.win({ label = first .. " 5h", key = "5h", ms = 5 * F.H, r = 0.55, at = NOW + 2 * F.H, account = first }),
				F.win({ label = first .. " 7d", key = "7d", ms = 7 * F.D, r = 0.38, at = NOW + 3 * F.D, account = first }),
				F.win({ label = second .. " 5h", key = "5h", ms = 5 * F.H, r = 0.9, at = NOW + 2 * F.H, account = second }),
			}, NOW, {
				accounts = { first, second },
				details = {
					{ text = "Plan: Max", kind = "plan", valueText = "Max", account = first },
					{ text = "Plan: Pro", kind = "plan", valueText = "Pro", account = second },
				},
			})
			return doc
		end
		-- places in px: a glyph is 6, an East Asian character or an emoji 10
		local function px(x: number): number
			return math.round(x * 6 * 1000) / 1000
		end
		local function places(list: { any }): { any }
			local out = {}
			for _, item in list do
				table.insert(out, { px(item.at), px(item.glyphs), item.row })
			end
			return out
		end
		local kv = with(STACK, { ["omp-usage.mode"] = "all", ["omp-usage.line-parts"] = { plan = true } })
		local _, data, render = setup(kv, seats("田中太郎", "🦊fox"))
		local line = drawn(data, render, nil)
		eq(line.ghosts, { "", "Claude 田中太郎", "Claude" }, "what each row repeats")
		-- `Claude ` 42px, 田中太郎 40, a space, then the pill; `Claude ` 42, 🦊fox 28, a space, then the pill
		eq(places(line.pills), { { 88, 30, 0 }, { 76, 30, 2 } }, "each plan's pill starts where its text does, as wide as it")
		-- the widest row's `Claude 田中太郎  Max ` is 118px: two glyphs on the windows start, then `5H ` and the bar
		eq(places(line.bars), { { 148, 48, 0 }, { 148, 48, 1 }, { 148, 48, 2 } }, "every row's bar at the same px, over its blanks")
		T.matches(line.rows[1].text, "^Claude 田中太郎  Max   5H ", "the first row")
		-- under the name, blanks as wide as it draws: 40px is five spaces and an ideographic one
		eq(string.sub(line.rows[2].text, 1, 12 + #IDEO + 8 + 2), string.rep(" ", 12) .. IDEO .. string.rep(" ", 8) .. "7D", "the second row's blanks as wide as the names above")
		T.matches(line.rows[3].text, "^       🦊fox  Pro     5H ", "the third row padded to the first's width")
		T.matches(line.hovered[2], "^Claude 田中太郎        7D ", "the hover's copy has the names in")
		-- names 2px apart: no blanks are 2px wide, so the column is a little wider and both rows reach it to the px
		local _, data2, render2 = setup(with(STACK, { ["omp-usage.mode"] = "all" }), seats("田中", "bob"))
		local narrow = drawn(data2, render2, nil)
		T.matches(narrow.rows[1].text, "^Claude 田中  " .. IDEO .. "5H ", "the wider name: an em more of blank after it")
		T.matches(narrow.rows[3].text, "^       bob    5H ", "the other: two glyphs more")
		eq(places(narrow.bars), { { 102, 48, 0 }, { 102, 48, 1 }, { 102, 48, 2 } }, "their bars in one column")
		-- a name with its voicing marks spelled apart (as macOS has file names) draws as the name with them in: on
		-- Windows, where kana are as wide as their font has each, 19 `ぎ` are 158px
		local function windows(name: string): any
			local w = H.world({ now = NOW, kv = H.kv_store(kv) })
			local render3, data3 = w:load("render"), w:load("data")
			w:write_cache(seats(name, "qa"))
			return drawn(data3, render3, nil)
		end
		local whole, apart = windows(string.rep("ぎ", 19)), windows(string.rep("き\u{3099}", 19))
		eq(places(whole.pills)[1], { 42 + 158 + 6, 30, 0 }, "a kana name's pill starts after the name as it draws")
		eq({ places(apart.pills), places(apart.bars) }, { places(whole.pills), places(whole.bars) }, "the same name with its marks apart: every pill and bar at the same px")
		eq((string.gsub(apart.rows[2].text, "%S.*", "")), (string.gsub(whole.rows[2].text, "%S.*", "")), "and the same blanks under it")
	end)

	it("draws each style's rows", function()
		eq(text_of(with(STACK, { ["omp-usage.style"] = "blocks" })), table.concat({
			"Claude  5H                62% left  2h",
			"        7D                41% left  3d 4h  +1",
			"        FABLE 7D          83% left  3d 4h",
		}, "\n"), "Blocks: blanks under its bars, as Instrument")
		eq(text_of(with(STACK, { ["omp-usage.style"] = "arc" })), table.concat({
			"Claude     5H       62% left  2h",
			"           7D       41% left  3d 4h  +1",
			"           FABLE 7D 83% left  3d 4h",
		}, "\n"), "Ring: two blanks under each ring")
		eq(text_of(with(STACK, { ["omp-usage.style"] = "ring" })), table.concat({
			"Claude  ◑ 5H       62% left  2h",
			"        ◑ 7D       41% left  3d 4h  +1",
			"        ◕ FABLE 7D 83% left  3d 4h",
		}, "\n"), "Dial")
		eq(text_of(with(STACK, { ["omp-usage.style"] = "compact" })), table.concat({
			"Claude  5H       62%  2h",
			"        7D       41%  3d 4h  +1",
			"        FABLE 7D 83%  3d 4h",
		}, "\n"), "Compact")
	end)

	it("lines shares up to the right, used or left", function()
		local doc = F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.004, r7 = 0.05 }) })
		eq(text_of(with(STACK, { ["omp-usage.style"] = "compact" }), doc), table.concat({
			"Claude  5H       <1%  2h",
			"        7D        5%  3d 4h  +1",
			"        FABLE 7D 83%  3d 4h",
		}, "\n"), "left")
		eq(text_of(with(STACK, { ["omp-usage.style"] = "compact", ["omp-usage.metric"] = "used" }), doc), table.concat({
			"Claude  5H       >99% used  2h",
			"        7D        95% used  3d 4h  +1",
			"        FABLE 7D  17% used  3d 4h",
		}, "\n"), "used")
	end)

	it("past four rows, sums up the rest in the last one: `+N more · lowest …`", function()
		local _, data, render = setup(with(ALL, STACK), two_providers(NOW))
		local settings = data.load_settings()
		local function stacked(status: string?): any
			return render.line_of(data.build_model(settings, F.dock("Opus 5.5", status), data.read_cache(data.now_ms())), settings)
		end
		local line = stacked(nil)
		eq(#line.rows, 4, "five windows in four rows")
		eq(line.rows[4].text, "+2 more · lowest 7D 58%", "Codex's two windows")
		eq(line.rows[4].color, "var(--ou-soft)", "nothing low among them")
		T.matches(line.rows[3].text, "FABLE 7D", "the first three stay")
		eq(stacked(OTHER).rows[4].text, "+3 more · lowest 7D 58%", "another extension's status counts too")
		settings.metric = "used"
		eq(stacked(nil).rows[4].text, "+2 more · most used 7D 42%", "used")
	end)

	it("tones the last row by the lowest window it sums up", function()
		local doc = two_providers(NOW)
		doc.providers["openai-codex"] = F.provider("openai-codex", "Codex", {
			F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 0.004, at = NOW + 3 * F.H, provider = "openai-codex" }),
			F.win({ label = "7d", key = "7d", ms = 7 * F.D, r = 0.58, at = NOW + 5 * F.D, provider = "openai-codex" }),
		}, NOW)
		local _, data, render = setup(with(ALL, STACK), doc)
		local line = drawn(data, render, nil)
		eq({ line.rows[4].text, line.rows[4].color }, { "+2 more · lowest 5H <1%", "var(--ou-num-bad)" })
		eq(line.rows[4].dim, nil, "new numbers: at full strength")
	end)

	it("takes an empty window for lower than one with under 1% left", function()
		local doc = two_providers(NOW)
		doc.providers["openai-codex"] = F.provider("openai-codex", "Codex", {
			F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 0.004, at = NOW + 3 * F.H, provider = "openai-codex" }),
			F.win({ label = "7d", key = "7d", ms = 7 * F.D, r = 0, at = NOW + 5 * F.D, provider = "openai-codex" }),
		}, NOW)
		local _, data, render = setup(with(ALL, STACK), doc)
		local settings = data.load_settings()
		local function stacked(): any
			return render.line_of(data.build_model(settings, F.dock("Opus 5.5", nil), data.read_cache(data.now_ms())), settings)
		end
		local line = stacked()
		eq(line.rows[4].text, "+2 more · lowest 7D 0%", "both read 0 as whole percents: `<1%` is the higher")
		eq(line.folds.rows[10].text, "5 rows · lowest 7D 0%", "in a folded block too")
		settings.metric = "used"
		eq(stacked().rows[4].text, "+2 more · most used 7D 100%", "used: 100% over `>99%`")
	end)

	it("draws the last row faint while the numbers it sums up are old", function()
		local doc = two_providers(NOW)
		doc.providers["openai-codex"] = F.provider("openai-codex", "Codex", {
			F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 0.004, at = NOW + 3 * F.H, provider = "openai-codex" }),
			F.win({ label = "7d", key = "7d", ms = 7 * F.D, r = 0.58, at = NOW + 5 * F.D, provider = "openai-codex" }),
		}, NOW, { observed = NOW - 11 * F.M })
		local _, data, render = setup(with(ALL, STACK), doc)
		local line = drawn(data, render, nil)
		eq({ line.rows[4].text, line.rows[4].dim }, { "+2 more · lowest 5H <1%", true }, "Codex's numbers are 11 minutes old")
		eq(line.rows[1].dim, nil, "Claude's rows, with new numbers, stay as they are")
		ok(has(render.line_paint(line), "rgb(from var(--ou-num-bad) r g b / 45%) 45px 60px"), "the row keeps its tone, faint")
	end)

	it("keeps four rows as they are", function()
		local _, data, render = setup(STACK)
		local line = drawn(data, render, OTHER)
		eq(#line.rows, 4, "three windows and another extension's status")
		eq({ line.rows[4].text, line.rows[4].color }, { OTHER, "var(--ou-soft)" })
	end)

	it("has, for a pane too short for it, the blocks of fewer rows it folds to: its first rows and one that sums up the rest", function()
		local _, data, render = setup(with(ALL, STACK), two_providers(NOW))
		local line = drawn(data, render, nil)
		local folds = line.folds
		local texts = {}
		for _, row in folds.rows do
			table.insert(texts, row.text)
		end
		local first, second, third = line.rows[1].text, line.rows[2].text, line.rows[3].text
		eq(texts, {
			first, second, third, "+2 more · lowest 7D 58%",
			first, second, "+3 more · lowest 7D 58%",
			first, "+4 more · lowest 7D 41%",
			"5 rows · lowest 7D 41%",
		}, "the line's four rows, then three, two and one: the last row counts what the block leaves out, and its lowest window")
		eq({ #line.rows, #line.bars, render.line_height(line) }, { 4, 3, 58 }, "the line itself is its own four rows")
		eq(render.line_height(folds), 148, "ten rows in all")
		local bars = {}
		for _, bar in folds.bars do
			table.insert(bars, { bar.row, bar.at })
		end
		eq(bars, { { 0, 17 }, { 1, 17 }, { 2, 17 }, { 4, 17 }, { 5, 17 }, { 7, 17 } }, "each row's bar comes with it")
		eq(folds.ghosts, { "", "Claude", "Claude", "", "", "Claude", "", "", "", "" }, "and what it repeats")
		eq({ folds.hovered[6], folds.hovered[10] }, { line.hovered[2], "5 rows · lowest 7D 41%" }, "hovered too")
		ok(has(render.line_paint(folds), "rgb(from var(--ou-soft) r g b) 135px 150px"), "a row's color where it is drawn")
	end)

	it("tones and dims a folded block's last row as the rows it sums up, and says the count alone in a block too narrow for more", function()
		local doc = two_providers(NOW)
		doc.providers["openai-codex"] = F.provider("openai-codex", "Codex", {
			F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 0.004, at = NOW + 3 * F.H, provider = "openai-codex" }),
			F.win({ label = "7d", key = "7d", ms = 7 * F.D, r = 0.58, at = NOW + 5 * F.D, provider = "openai-codex" }),
		}, NOW, { observed = NOW - 11 * F.M })
		local _, data, render = setup(with(ALL, STACK), doc)
		local rows = drawn(data, render, nil).folds.rows
		eq({ rows[10].text, rows[10].color, rows[10].dim }, { "5 rows · lowest 5H <1%", "var(--ou-num-bad)", true }, "all of it: Codex's lowest, 11 minutes old")
		local _, data2, render2 = setup(with(STACK, { ["omp-usage.line-parts"] = { provider = false, bar = false, reset = false, saved = false } }))
		local narrow = drawn(data2, render2, nil)
		eq(narrow.glyphs, 17, "rows of a label and a share")
		eq({ narrow.folds.rows[5].text, narrow.folds.rows[6].text, narrow.folds.glyphs }, { "+2 more", "3 rows", 17 }, "the block keeps its width")
		local _, data3, render3 = setup(STACK, (function()
			local one = F.doc(NOW)
			one.models["Opus 5.5"] = F.model("anthropic", "Claude", { F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 0.62, at = NOW + 2 * F.H }) }, NOW)
			return one
		end)())
		eq(drawn(data3, render3, nil).folds, nil, "a block of one row has nothing to fold to")
		local _, data4, render4 = setup()
		eq(drawn(data4, render4, nil).folds, nil, "nor a single line")
	end)

	it("draws old numbers' rows faint", function()
		local _, data, render = setup(STACK, F.doc(NOW, { observed = NOW - 11 * F.M }))
		local line = drawn(data, render, nil)
		eq({ line.rows[1].dim, line.bars[1].dim }, { true, true })
		ok(has(render.line_paint(line), "rgb(from var(--ou-num-ok) r g b / 45%) 0px 15px"), "the first row's paint")
		local _, model, settings = drawn(data, render, nil)
		ok(
			has(render.sheet(model, settings, nil, "hint"), "linear-gradient(180deg, rgb(from var(--t4) r g b / 45%) 0px 15px, rgb(from var(--t4) r g b / 45%) 15px 30px, "),
			"and its provider's repeats on the rows under it fade with them"
		)
	end)
end)

describe("Display, where the line sits", function()
	local EDITOR = ".sf-col[data-role^='omp.editor']"
	local function whole_sheet_of(kv: { [string]: any }?): (string, any)
		local _, data, render = setup(kv)
		local _, model, settings = drawn(data, render, nil)
		return render.sheet(model, settings, nil, "hint"), render
	end
	-- The sheet as the tests read it: its selectors without what keeps the line and its room from a composer that has
	-- none (a dialog over it, Tern's compact one), and without what a tab on the composer changes (tests of their own,
	-- next).
	local function sheet_of(kv: { [string]: any }?): string
		local sheet, render = whole_sheet_of(kv)
		for part, plain in { [render.BARE_DOCK] = ".sf-dock", [render.ON_METER] = "", [render.NOT_COMPACT] = "" } do
			sheet = table.concat(string.split(sheet, part), plain)
		end
		sheet = string.gsub(sheet, "calc%((%-?[%d.]+px) %+ var%(%-%-ou%-tab, 0px%)%)", "%1")
		return (string.gsub(sheet, " %+ var%(%-%-ou%-tab, 0px%)", ""))
	end
	-- The height of a pane's view, as the sheet writes it: what its container queries set for it.
	local VIEW = "var(--ou-view, 100vh)"
	-- What that comes to in `sheet` for a view `view` px tall: of the queries the view is under, the last one's.
	local function said_view(sheet: string, view: number): number
		local said = math.huge
		for under, px in string.gmatch(sheet, "@container ou%-view %(height < ([%d.]+)px%) {\n\t%.sf%-dock {\n\t\t%-%-ou%-view: ([%d.]+)px;\n\t}\n}") do
			if view < (tonumber(under) :: number) then
				said = tonumber(px) :: number
			end
		end
		return said
	end
	-- How many of a stacked block's `count` rows `sheet` shows in `dock` (the rule's selector) while the pane's view is
	-- `view` px tall: a row goes for each height the dock's fold names that the view is under.
	local function rows_shown(sheet: string, dock: string, count: number, view: number): number
		local from = string.find(sheet, "\n" .. dock .. " {\n\t--ou-cut: ", 1, true)
		ok(from ~= nil, "a fold for " .. dock)
		local to = string.find(sheet, ";\n", from :: number, true) :: number
		local shown = count
		for px in string.gmatch(string.sub(sheet, from :: number, to), "([%d.]+)px %- var%(%-%-ou%-view, 100vh%)") do
			if (tonumber(px) :: number) > said_view(sheet, view) then
				shown -= 1
			end
		end
		return shown
	end
	-- How many of them it shows at least, in a pane however short, while the block's origin stands `above` px under
	-- its view's top (what shows above the composer holds it there): a row goes for each height the fold names that
	-- is more than that.
	local function rows_held(sheet: string, dock: string, count: number, above: number): number
		local from = string.find(sheet, "\n" .. dock .. " {\n\t--ou-cut: ", 1, true)
		ok(from ~= nil, "a fold for " .. dock)
		local to = string.find(sheet, ";\n", from :: number, true) :: number
		local shown = count
		for px in string.gmatch(string.sub(sheet, from :: number, to), ", ([%d.]+)px %- var%(%-%-ou%-above, 0px%)%)") do
			if (tonumber(px) :: number) > above then
				shown -= 1
			end
		end
		return shown
	end

	it("goes away whole while omp has a dialog over the composer (a call, a question): the line, its capsule, and the room they take", function()
		for _, place in { "above", "below", "stack" } do
			local sheet, render = whole_sheet_of({ ["omp-usage.place"] = place })
			local gone = ""
			for selectors in string.gmatch(sheet_of({ ["omp-usage.place"] = place }), "\n([^\n{}@][^{}]*) {\n\tdisplay: none !important;\n}") do
				if has(selectors, ".tn-pane.on .sf-dock:has(> .sf-col > .sf-col[data-role='omp.dock.dialog']") then
					gone ..= selectors
				end
			end
			for _, what in { ".sf-meter[data-role='omp.composer.context']::before", ".sf-meter[data-role='omp.composer.context']::after", ".sf-row[data-role='omp.composer.chips']:is(.sf-hidden, .sf-void)" } do
				ok(has(gone, what), place .. ": hidden there, " .. what)
			end
			local rooms = 0
			for selectors, body in string.gmatch(sheet, "\n([^\n{}@][^{}]*) {\n([^{}]*)\n}") do
				if string.find(body, "margin") or string.find(body, "padding") or string.find(body, "flex:") or string.find(body, "order:") then
					for _, selector in string.split(selectors, ",\n") do
						if string.sub(selector, 1, 8) == ".sf-dock" then
							rooms += 1
							ok(has(selector, render.BARE_DOCK), place .. ": no room there, " .. selector)
						end
					end
				end
			end
			ok(rooms > 0, place .. ": rules that make room")
		end
	end)

	it("leaves Tern's compact composer alone (its quick terminal as a card), whose context bar is a ring in a chat", function()
		for _, place in { "above", "below", "stack" } do
			local sheet, render = whole_sheet_of({ ["omp-usage.place"] = place })
			-- each rule for the bar the line is drawn on, and for the target (whose selector ends in its slot's)
			for named, but in {
				[".sf-meter[data-role='omp.composer.context']"] = render.ON_METER,
				[":is(.sf-hidden, .sf-void))"] = render.NOT_COMPACT,
			} do
				local rest = string.split(sheet, named)
				ok(#rest > 1, place .. ": names " .. named)
				for i = 2, #rest do
					eq(string.sub(rest[i], 1, #but), but, place .. ": after " .. named)
				end
				ok(has(but, ".sf-compact *"), "not in a compact one")
			end
			ok(has(render.BARE_DOCK, ".sf-compact"), "nor the room")
		end
	end)

	-- omp puts a tab on the composer's top edge for a `!`, `$` or `?` draft and a side chat, and Tern runs its context
	-- line round it with the bar's own `::after`: the line's bars went, and in Console its text left its capsule
	it("beside a tab on the composer (a command, a question on the side), leaves the context bar to Tern and draws the line on its target", function()
		local TAB = "[data-role='omp.composer.line'] > [data-role='omp.composer.mode']"
		local tabbed = ".tn-pane.on .sf-dock:has(" .. EDITOR .. " > " .. TAB .. ")"
		-- how far down the target goes there, by dock
		local function lowered(sheet: string): { [string]: string }
			local by: { [string]: string } = {}
			for selector, px in string.gmatch(sheet, "\n([^\n{}]*) {\n\t%-%-ou%-tab: ([^\n]*);\n}") do
				eq(string.sub(selector, 1, #tabbed), tabbed, "only beside a tab")
				by[string.match(string.sub(selector, #tabbed + 1), "^(%S*)") :: string] = px
			end
			return by
		end
		local lift, tab = "max(0px - 8px, 0px - var(--bud-h, 0px))", "var(--bud-h, 0px)"
		local console, plain = ".sf-chat-console:not(.sf-tray-ctx)", ":not(.sf-chat-console):not(.sf-tray-ctx):not(.sf-folded)"
		-- over the composer: its tab in Console, folded or not, and Tern's agents tray, which rises by the tab
		local over = {
			[console .. ".sf-folded"] = tab,
			[console .. ":not(.sf-folded)"] = "max(0px, var(--bud-h, 0px) - 8px)",
			[".sf-tray-ctx:not(.sf-chat-console):not(.sf-folded)"] = "calc(0px - var(--bud-h, 0px))",
		}
		local wanted = {
			above = { [plain .. ":not(.sf-chat-spine)"] = lift },
			stack = { [plain] = lift },
			below = { [console] = tab },
		}
		for place, docks in wanted do
			local sheet, render = whole_sheet_of({ ["omp-usage.place"] = place })
			ok(has(render.ON_METER, ":has(> " .. TAB .. ") > *"), "no rule for the bar beside a tab")
			local from = string.find(sheet, "\n" .. tabbed .. " :is(", 1, true)
			ok(from ~= nil, place .. ": the target's copy there")
			local rule = string.match(sheet, "^[^\n]*:not%(:hover%)::before {\n([^{}]*)\n}", (from :: number) + 1) or ""
			ok(has(rule, "\topacity: 1;\n\ttransition: none;") and has(rule, "--ou-num-ok: var(--t2);") and has(rule, "--ou-tip: 55%;"), place .. ": shows at rest, in the line's tones")
			local folded = string.match(sheet, "\n%.tn%-pane%.on %.sf%-dock:has[^\n]*%.sf%-folded :is[^\n]*:not%(:hover%)::before {\n([^{}]*)\n}") or ""
			ok(has(folded, "--ou-num-ok: var(--glass-t2, var(--t2));"), place .. ": in a composer not typed in, in those its context bar has there")
			for dock, px in if place == "below" then {} else over do
				docks[dock] = px
			end
			eq(lowered(sheet), docks, place .. ": clear of the tab, in Console down by it")
		end
	end)

	it("keeps a stacked block's repeated names faint beside a tab, where one color paints each row", function()
		local _, data, render = setup({ ["omp-usage.place"] = "stack" })
		local line, model, settings = drawn(data, render, nil)
		eq(line.ghosts, { "", "Claude", "Claude" }, "the rows that repeat a name")
		local sheet = render.sheet(model, settings, nil, "hint")
		local faint = "linear-gradient(rgb(0 0 0 / 22%), rgb(0 0 0 / 22%))"
		-- (each of them, and those of the shorter blocks a short pane folds to)
		ok(has(sheet, "mask-image: linear-gradient(#000, #000), " .. faint .. ", " .. faint), "a part of them cut out")
		ok(has(sheet, "mask-position: 0 0, 0px 15px, 0px 30px"), "on their rows")
		ok(has(sheet, "mask-size: 100% 100%, 36px 15px, 36px 15px"), "as wide as the name")
	end)

	it("Above the bar: room over every composer, and the line lifted clear of the context bar's labels", function()
		local sheet = sheet_of(nil)
		-- the room is a box of the dock's, right above the composer, that a short pane takes back (see Stacked's)
		ok(has(sheet, ".sf-dock:has(" .. EDITOR .. "):not(.sf-chat-spine):not(.sf-chat-reader):not(.sf-chat-console):not(.sf-tray-ctx)::after,\n"), "the room")
		ok(has(sheet, "::after {\n\tcontent: '';\n\tdisplay: block;\n\tflex: 0 100000 18px;\n\tmin-height: 0;\n\tmargin-top: -4px;\n\tpointer-events: none;\n}"), "18px, first to give way")
		ok(not has(sheet, ".sf-dock " .. EDITOR .. " {\n\tmargin-top: 18px;\n}"), "not a margin on the composer, which no pane could take back")
		ok(has(sheet, ".sf-dock.sf-chat-spine:not(.sf-tray-ctx) " .. EDITOR .. " {\n\tmargin-top: calc(23px - var(--sp-context-room, 0px)) !important;\n}"), "Spine's is under its hairline, in the composer with the line")
		ok(has(sheet, ":not(:last-child) {\n\tmargin-bottom: 12px;\n}"), "another block above keeps clear")
		ok(has(sheet, "top: auto;\n\tbottom: 100%;\n\tmargin-bottom: 5px;"), "the line over the meter")
		ok(has(sheet, "top: -30.5px;"), "the hover target over it, its copy on the line")
		ok(has(sheet, "height: 13px;") and has(sheet, "white-space: pre-wrap;"), "one row")
		local slot = " > .sf-row[data-role='omp.composer.chips']:has(> .sf-expand) > .sf-card:first-child > .sf-card-head > .sf-card-end:is(.sf-hidden, .sf-void) {\n\t--sp-side: 0px;\n\tmargin-top: "
		ok(has(sheet, ".sf-dock.sf-chat-spine:not(.sf-tray-ctx):not(.sf-folded) " .. EDITOR .. slot .. "-35px !important;\n}"), "Spine with attachments: the target back on the line from the chips row, under Tern's 12px and the room")
		ok(has(sheet, ".sf-dock.sf-chat-spine:not(.sf-tray-ctx).sf-folded " .. EDITOR .. slot .. "-28px !important;\n}"), "and under its 5px while folded")
	end)

	it("Under the bar: the input moves down instead, the line in the composer with Tern's agents tray open or not", function()
		local sheet = sheet_of({ ["omp-usage.place"] = "below" })
		ok(not has(sheet, ".sf-dock " .. EDITOR .. " {\n\tmargin-top"), "no room over every composer")
		ok(has(sheet, ".sf-dock.sf-chat-spine " .. EDITOR .. " {\n\tmargin-top: calc(23px - var(--sp-context-room, 0px)) !important;\n}"), "Spine keeps its room under the hairline, over the tray too")
		local rest = ":not(.sf-chat-spine):not(.sf-chat-console) " .. EDITOR .. " {\n\tpadding-top: "
		ok(has(sheet, ".sf-dock.sf-chat-reader.sf-fresh:not(.sf-folded)" .. rest .. "32px;\n}"), "Reader's opening composer: a line more over Tern's 18px")
		ok(has(sheet, ".sf-dock.sf-folded" .. rest .. "20px;\n}") and not has(sheet, ".sf-dock.sf-chat-reader.sf-fresh" .. rest), "folded, the opening composer's too: over Tern's 6px, not the 18 that made it 12px too tall")
		ok(has(sheet, "top: calc(100% + 14px);"), "Spine's line under Tern's labels there")
		T.matches(sheet, "%.sf%-chat%-spine :is%([^\n]*%) {\n\t%-%-ou%-gap: 18px;\n}", "its card opens above the hairline, as much further over the target")
		ok(has(sheet, ".sf-dock.sf-chat-spine " .. EDITOR .. "::after {\n\tcontent: '';\n\tdisplay: block;"), "a box far up keeps Spine's column from cutting the line off at rest")
		ok(has(sheet, ".tv:has(> .tv-layer .sf-picker.at-composer) .sf-dock.sf-chat-spine:not(.sf-tray-ctx) " .. EDITOR .. "::after {\n\ttop: -47.5px;\n}"), "but only over the line and the context bar's marks while a picker rises from the composer, which Tern places from the same bounds")
		ok(has(sheet, ".tv:has(> .tv-layer .sf-picker.at-composer) .sf-dock.sf-chat-spine.sf-tray-ctx " .. EDITOR .. "::after {\n\ttop: calc(-47.5px - " .. TRAY_LIFT .. ");\n}"), "and as much higher as Tern lifts the context bar over its agents tray, the line staying under it")
		-- over Tern's agents tray the meter is lifted above the tray's cards: the line stays in the composer, as far
		-- under the meter as Tern lifted it
		ok(not has(sheet, ".sf-col.sf-tray {\n\tpadding-top") and not has(sheet, ".sf-col.sf-tray {\n\tmargin-top"), "the tray keeps its own room")
		ok(has(sheet, ".sf-tray-ctx .sf-meter[data-role='omp.composer.context']::after {\n\tleft: 0;\n\tright: 0;\n\ttop: calc(100% + 4px + " .. TRAY_LIFT .. ");\n\tbottom: auto;\n\tmargin-bottom: 0;\n}"), "the line back down in the composer")
		T.matches(sheet, "%.sf%-tray%-ctx :is%([^\n]*%) {\n\tleft: calc%(var%(%-%-sf%-tray%-ctx%-l, var%(%-%-ou%-tray%-side, 24px%)%) %- 6px%);\n\ttop: 5px;", "and its hover target with it (Tern lifts the meter from 0.5px higher there)")
		ok(has(sheet, ".sf-chat-spine.sf-tray-ctx .sf-meter[data-role='omp.composer.context']::after {\n\ttop: calc(100% + 14.5px + " .. TRAY_LIFT .. ");\n}"), "Spine's: in its room under the hairline, 1px under its target's top as without the tray")
		T.matches(sheet, "%.sf%-chat%-spine%.sf%-tray%-ctx :is%([^\n]*%) {\n\ttop: 15%.5px;\n}", "its target there too")
		local above = sheet_of(nil)
		ok(has(above, ".sf-dock.sf-tray-ctx > .sf-col.sf-tray {\n\tmargin-top: 18px;\n}") and has(above, "top: calc(-30.5px - 0.5px - " .. TRAY_LIFT .. ");"), "Above the bar: over the lifted meter, as before")
		ok(not has(above, ".sf-chat-spine.sf-tray-ctx .sf-meter") and not has(above, ".sf-chat-console.sf-tray-ctx .sf-meter"), "with no Spine or Console rule of its own")
		ok(has(above, ".tv:has(> .tv-layer .sf-picker.at-composer) .sf-dock.sf-chat-spine.sf-tray-ctx " .. EDITOR .. "::after {\n\ttop: calc(-43.5px - " .. TRAY_LIFT .. ");\n}"), "a picker over the tray clears the line over the lifted bar; the composer keeps no room under the tray")
		ok(has(sheet, ".sf-dock.sf-chat-reader:not(.sf-chat-spine):not(.sf-chat-console) " .. EDITOR .. " {\n\tpadding-top: 28px;\n}"), "Reader's input, a line lower, tray or not")
		-- Console's meter is in the column's flow, on the input's box: the box grows instead, the line in it
		ok(not string.find(sheet, "%.sf%-dock%.sf%-chat%-console[^\n{]*omp%.editor'%] {\n\tpadding"), "Console's column keeps its padding")
		ok(has(sheet, ".sf-dock.sf-chat-console " .. EDITOR .. " > [data-role='omp.composer.line'] {\n\tpadding-top: calc((40px - var(--sf-lh, 17px)) / 2 + 18px);\n}"), "Console's input box, a line taller at the top, the line inset from its border")
		-- the inset's 4px made the dock that much taller than 0.12.5's, and put omp's bar out of a short pane that
		-- much sooner: a box right above the composer holds Tern's gap there and gives way first
		local console = ".sf-dock:has(" .. EDITOR .. ").sf-chat-console:not(.sf-tray-ctx)"
		ok(has(sheet, console .. " > :last-child {\n\torder: 1;\n\tmargin-top: -4px;\n}"), "the composer starts the inset's 4px higher")
		ok(has(sheet, console .. "::after {\n\tcontent: '';\n\tdisplay: block;\n\tflex: 0 100000 4px;\n\tmin-height: 0;\n\tmargin-top: -4px;\n\tpointer-events: none;\n}"), "under a box that holds them at rest, and that a pane too short for the dock takes back before anything else")
		ok(not has(above, console .. " > :last-child {\n\torder: 1;\n\tmargin-top"), "only Under the bar, where the box is taller")
		T.matches(sheet, "%.sf%-chat%-console :is%([^\n]*%) {\n\tz%-index: 1;\n}", "its target over the input's box, which would take its pointer")
		T.matches(sheet, "%.sf%-dock%.sf%-chat%-console :is%([^\n]*%) {\n\t%-%-ou%-hw: [^\n]*\n\tleft: calc%([^\n]*%+ 6px%);\n\tright: auto;\n\ttop: 5%.5px;\n\twidth: var%(%-%-ou%-hw%);", "inset from the box's border by the capsule's pad, over the tray too")
		ok(
			has(sheet, ".sf-dock.sf-chat-console.sf-tray-ctx .sf-meter[data-role='omp.composer.context']::after {\n\tleft: calc(max(0px, (100% + " .. TRAY_L .. " + " .. TRAY_R .. " - 1040px) / 2) + var(--cn-gut) - " .. TRAY_L .. ");\n\tright: calc(max(0px, (100% + " .. TRAY_L .. " + " .. TRAY_R .. " - 1040px) / 2) + 12px - " .. TRAY_R .. ");\n\tmargin-top: 4.5px;\n}"),
			"and the line at the same place in the box from the lifted meter, which runs between the tray's sides and starts half a px higher"
		)
		ok(has(sheet, ".sf-chat-console .sf-meter[data-role='omp.composer.context'] {\n\tz-index: 2;\n}"), "and the line over the target's capsule")
		for _, s in { sheet, above } do
			ok(has(s, ".sf-dock.sf-tray-ctx " .. EDITOR .. " {\n\t--ou-tray-cards: 78px;"), "the tray's height, where Tern says the lift to the context bar alone")
			ok(has(s, ".sf-dock.sf-tray-ctx:has(> .sf-col.sf-tray.tier-row) " .. EDITOR .. " {\n\t--ou-tray-cards: 28px;\n}"), "a line tall in a short pane")
			ok(has(s, ".sf-dock.sf-tray-ctx:has(> .sf-col.sf-tray.peek) " .. EDITOR .. " {\n\t--ou-tray-peek: 152px;\n}"), "and the closer look over it")
		end
		ok(has(sheet, "left: 0;\n\tright: 0;\n\ttop: calc(100% + 4px);\n\tbottom: auto;\n\tmargin-bottom: 0;"), "the line under the meter")
		ok(has(sheet, ":not(:last-child) {\n\tmargin-bottom: 12px;\n}"), "another block above still clears the context bar's labels")
	end)

	it("Stacked: a block as tall as its rows, and what omp shows above the composer clear of all of it", function()
		local sheet = sheet_of({ ["omp-usage.place"] = "stack" })
		ok(has(sheet, "height: 88px;") and has(sheet, "white-space: pre;"), "three rows, and under them the two and the one a short pane shows instead")
		ok(has(sheet, "62% left  2h\\A "), "a row a line")
		ok(has(sheet, "left: auto;\n\tright: 0;\n\twidth: 270px;\n\tmax-width: 100%;"), "at the meter's right end, no wider than it")
		-- what shows above the line keeps what it keeps Above the bar; the rows' room is the dock's box (below)
		ok(has(sheet, ":not(:last-child) {\n\tmargin-bottom: 12px;\n}"), "another block above: its 12px")
		local no_jobs = ":not(:has(> [data-role='omp.hud.jobs']:not(.sf-void):not(.sf-hidden)))"
		local working = " > .sf-row[data-role='omp.hud.activity']"
		ok(has(sheet, ".sf-dock:not(.sf-chat-spine)" .. no_jobs .. working .. ",\n.sf-dock.sf-chat-spine.sf-tray-ctx" .. no_jobs .. working .. " {\n\tmargin-bottom: 6px;\n}"), "the working row 6px, while no job rows come after it")
		ok(has(sheet, ".sf-dock.sf-chat-spine:not(.sf-tray-ctx)" .. no_jobs .. working .. " {\n\tmargin-bottom: 6px;\n}"), "Spine's too")
		local jobs = " > [data-role='omp.hud.jobs']:not(.sf-void):not(.sf-hidden):not(:last-child)"
		-- (Console without attachments, or folded, where their row has no height)
		local attached = ":is(.sf-folded, :not(:has(" .. EDITOR .. " > .sf-row[data-role='omp.composer.chips']:not(.sf-void):not(.sf-hidden))))"
		ok(has(sheet, ".sf-dock.sf-chat-spine:not(.sf-tray-ctx).sf-chat-console:not(.sf-tray-ctx)" .. attached .. jobs .. " {\n\tmargin-bottom: 15px;\n}"), "Spine's job rows: 3px over the block, not flush on it")
		ok(has(sheet, ".sf-dock:not(.sf-chat-spine).sf-chat-console:not(.sf-tray-ctx)" .. attached .. jobs .. " {\n\tmargin-bottom: 17px;\n}"), "Console's job rows, a line tall: 7px over it, as over the tray")
		ok(has(sheet_of(nil), ".sf-dock:not(.sf-chat-spine).sf-chat-console:not(.sf-tray-ctx)" .. attached .. jobs .. " {\n\tmargin-bottom: 17px;\n}"), "Above the bar too")
		ok(not has(sheet_of({ ["omp-usage.place"] = "below" }), "margin-bottom: 17px;"), "Under the bar the line is in the composer")
		ok(has(sheet, ".tv:has(> .tv-layer .sf-picker.at-composer) .sf-dock.sf-chat-spine:not(.sf-tray-ctx) " .. EDITOR .. "::after {\n\ttop: -73.5px;\n}"), "over all its rows and Tern's padding while a picker rises from the composer")
		ok(has(sheet, ".tv:has(> .tv-layer .sf-picker.at-composer) .sf-dock.sf-chat-spine.sf-tray-ctx " .. EDITOR .. "::after {\n\ttop: calc(-73.5px - " .. TRAY_LIFT .. ");\n}"), "and over the tray, lifted with the bar: Spine's composer keeps no room there")
		ok(has(sheet, ".sf-dock.sf-chat-spine:not(.sf-tray-ctx):not(.sf-folded) " .. EDITOR .. " > .sf-row[data-role='omp.composer.chips']:has(> .sf-expand) > .sf-card:first-child > .sf-card-head > .sf-card-end:is(.sf-hidden, .sf-void) {\n\t--sp-side: 0px;\n\tmargin-top: -12px !important;\n}"), "Spine with attachments: no room over the input, the target only under Tern's 12px")
		T.matches(sheet_of(nil), "%.sf%-chat%-spine :is%([^\n]*%) {\n[^}]*calc%(100%% %- 2 %* var%(%-%-sp%-side%) %+ 12px%)[^\n]*;\n\twidth: var%(%-%-ou%-hw%);\n\tz%-index: 0;\n}", "Spine's hover target takes the pointer at rest")
		ok(has(sheet, "position: sticky;\n\ttop: 5px;\n\tfloat: right;\n"), "the card opens from the right")
		local left = sheet_of({ ["omp-usage.place"] = "stack", ["omp-usage.line-align"] = "left" })
		ok(has(left, "left: 0;\n\tright: auto;\n\twidth: 270px;"), "at the left end")
		ok(has(left, "position: sticky;\n\ttop: 5px;\n\tfloat: left;\n"), "the card from the left")
		local kept = sheet_of({ ["omp-usage.place"] = "stack", ["omp-usage.align"] = "left" })
		ok(has(kept, "left: 0;\n\tright: auto;\n\twidth: 270px;"), "0.9's Stacked at Left still places a stacked line")
	end)

	it("Stacked keeps its room in a box of the dock's, which a short pane takes back before the composer", function()
		local sheet = sheet_of({ ["omp-usage.place"] = "stack" })
		local shown = ":not(.sf-void):not(.sf-hidden)"
		local function box(height: string, gap: string): string
			return "::after {\n\tcontent: '';\n\tdisplay: block;\n\tflex: 0 100000 " .. height .. ";\n\tmin-height: 0;\n\tmargin-top: " .. gap .. ";\n\tpointer-events: none;\n}"
		end
		-- (a dock with omp's composer in it: another program's has no line to keep room for)
		local omp = ".sf-dock:has(" .. EDITOR .. ")"
		ok(has(sheet, omp .. " > :last-child {\n\torder: 1;\n}"), "right above the tray and the composer, which come last")
		ok(
			has(
				sheet,
				omp .. ":not(.sf-chat-spine):not(.sf-chat-reader):not(.sf-chat-console):not(.sf-tray-ctx)::after,\n"
					.. omp .. ".sf-chat-console:not(.sf-tray-ctx):is(.sf-folded, :not(:has(" .. EDITOR .. " > .sf-row[data-role='omp.composer.chips']" .. shown .. ")))::after,\n"
					.. omp .. ".sf-chat-reader:not(.sf-fresh):not(.sf-tray-ctx)::after,\n"
					.. omp .. ".sf-chat-reader.sf-fresh:not(.sf-tray-ctx):has(> :not(:last-child)" .. shown .. ")::after,\n"
					.. omp .. ".sf-chat-reader.sf-fresh:not(.sf-tray-ctx):has(> .sf-tray-dotted)"
					.. box("calc(18px + var(--ou-rows, 0px))", "-4px")
			),
			"the first row's 18px and the rows past it, less the 4px Tern keeps between a dock's blocks; it shrinks 100000 times sooner than they do"
		)
		ok(has(sheet, omp .. ":not(.sf-chat-spine).sf-tray-ctx" .. box("var(--ou-rows, 0px)", "-4px")), "over the tray's cards the tray keeps the first row's room above itself")
		ok(has(sheet, omp .. ".sf-chat-spine" .. box("var(--ou-rows, 0px)", "0px")), "Spine keeps none above its hairline, and no gap")
		ok(not has(sheet, "\n.sf-dock.sf-chat-spine::after") and not has(sheet, "\n.sf-dock > :last-child"), "no dock without the composer gets the box")
		local above = ":has(> :not(:first-child):not(:last-child):not(.sf-tray)" .. shown .. ")"
		ok(has(sheet, ".sf-dock:not(.sf-chat-spine):not(.sf-chat-console)" .. above .. ",\n"), "the rows' room only while something shows above the line")
		ok(has(sheet, ".sf-dock.sf-chat-spine.sf-tray-ctx:has(> .sf-tray-dotted) {\n\t--ou-rows: 30px;\n}"), "the two rows more")
		ok(has(sheet, ".sf-dock.sf-chat-spine:not(.sf-tray-ctx)" .. above .. ",\n.sf-dock.sf-chat-spine:not(.sf-tray-ctx):has(> .sf-tray-dotted) {\n\t--ou-rows: 50px;\n}"), "Spine at rest: the first row too, and its capsule's 2px")
		-- margins were room a pane too short for its dock could not take back: the composer left its foot instead
		for _, px in { 42, 36, 56, 65, 47, 44, 60 } do
			ok(not has(sheet, "margin-bottom: " .. px .. "px;"), "no row above keeps the rows' room as a margin (" .. px .. "px)")
		end
		-- Tern picks the tray's tier by where the composer's block starts: taller over the cards than over the dots
		-- (Spine's), it made each tier call for the other, and the tray flickered in panes about 400px tall
		ok(not has(sheet, ".sf-tray-ctx " .. EDITOR .. " {\n\tmargin-top"), "the composer's block is as tall over the tray's cards as over its dots")
		ok(not has(sheet, ".sf-dock:not(.sf-chat-spine) " .. EDITOR .. " {\n\tmargin-top"), "in every chat style")
		local above_bar = sheet_of(nil)
		ok(not has(above_bar, "--ou-rows") and not has(above_bar, "--ou-cut"), "Above the bar has one row: its box is the line's room, and nothing folds")
		ok(has(above_bar, omp .. " > :last-child {\n\torder: 1;\n}"), "in the same place")
		local below = sheet_of({ ["omp-usage.place"] = "below" })
		ok(not has(below, "flex: 0 100000 18px;") and not has(below, "--ou-rows"), "Under the bar the line is in the composer")
		-- Tern keeps 20px under Reader's composer that nothing shows in: in a pane too short for its dock the composer
		-- comes down into them, whole, before the line's room gives way (0.12.5 took those px off the composer)
		local reader = omp .. ".sf-chat-reader:not(.sf-tray-ctx)"
		for _, s in { sheet, above_bar } do
			ok(has(s, reader .. " > :last-child {\n\tmargin-bottom: -18px;\n}"), "Reader's composer reaches 18px under its dock's box")
			ok(
				has(s, reader .. "::before {\n\tcontent: '';\n\tdisplay: block;\n\torder: 2;\n\tflex: 0 100000000 18px;\n\tmin-height: 0;\n\tmargin-top: -4px;\n\tpointer-events: none;\n}"),
				"a box under it holds the dock's height at rest, and gives way a thousand times sooner than the line's room"
			)
		end
		ok(not has(below, "::before {\n\tcontent: '';\n\tdisplay: block;\n\torder: 2;"), "not Under the bar, where the dock keeps no room of the line's")
		-- Tern fades the chat out towards where Reader's composer's block starts. With the room above that block the
		-- fade ended 18px lower than in 0.12.5, whose room was in the block, and the chat behind the line was brighter
		local block = " > :last-child {\n\tmargin-top: -18px;\n\tpadding-top: 18px;\n}"
		for _, s in { sheet, above_bar } do
			ok(
				has(
					s,
					omp .. ".sf-chat-reader:not(.sf-fresh):not(.sf-tray-ctx) > :last-child,\n"
						.. omp .. ".sf-chat-reader.sf-fresh:not(.sf-tray-ctx):has(> :not(:last-child)" .. shown .. ") > :last-child,\n"
						.. omp .. ".sf-chat-reader.sf-fresh:not(.sf-tray-ctx):has(> .sf-tray-dotted)" .. block
				),
				"Reader's composer's block starts over the box, 18px higher, and keeps as much empty at its top: the composer stands where it did"
			)
		end
		ok(not has(below, "margin-top: -18px;\n\tpadding-top: 18px;"), "not Under the bar, which keeps no box")
		ok(not has(sheet, ".sf-tray-ctx" .. block) and not has(sheet, ".sf-chat-console:not(.sf-tray-ctx)" .. block), "nor over the tray's cards, nor in Console, whose composer the chat doesn't fade under")
		ok(not has(sheet, omp .. ".sf-chat-console:not(.sf-tray-ctx)::before") and not has(sheet, omp .. ".sf-chat-spine::before"), "nor in Console or Spine, whose composers end at their pane's foot")
	end)

	it("Console with attachments keeps the line's room under them, where a short pane takes it back; a folded composer is as it is without them", function()
		local chips = EDITOR .. " > .sf-row[data-role='omp.composer.chips']:not(.sf-void):not(.sf-hidden)"
		local slot = " > .sf-card:first-child > .sf-card-head > .sf-card-end:is(.sf-hidden, .sf-void)"
		for place, room in { above = 18, stack = 48 } do
			local sheet = sheet_of({ ["omp-usage.place"] = place })
			-- a margin under the row was room a pane too short for its dock couldn't take back: omp's input and bar
			-- left the pane's foot by as much (65px more than without the plugin, with a block of four rows). The row
			-- holds it as a last line of its own, and shrinks before anything else in the composer does
			local row = ".sf-dock.sf-chat-console:not(.sf-tray-ctx):not(.sf-folded) " .. chips
			ok(has(sheet, row .. " {\n\tflex: 0 100000 auto;\n\tflex-wrap: wrap;\n\tmin-height: 0;\n}"), place .. ": the attachments' row gives way first")
			ok(
				has(sheet, row .. "::after {\n\tcontent: '';\n\tdisplay: block;\n\tflex: 0 0 100%;\n\theight: " .. room .. "px;\n\tmargin-top: calc(-0.5 * var(--sf-lh, 17px));"),
				place .. ": by the line's room, a line of the row's own under the attachments"
			)
			ok(not has(sheet, chips .. " {\n\tmargin-bottom: " .. 20 + room .. "px;"), place .. ": which is no margin a short pane can't take back")
			ok(
				has(sheet, "\n\ttop: calc(100% + 20px + " .. (if place == "stack" then "calc(-60.5px + var(--ou-cut, 0px)));" else "-30.5px);")),
				place .. ": the target from the row's foot, Tern's 20px over the context bar, so it stays on the line as the row gives way"
			)
			-- the line then lies over the attachments, which are drawn after its target: both go over them
			local live = ".tn-pane.on .sf-chat-console:not(.sf-tray-ctx):not(.sf-folded)"
			ok(has(sheet, live .. ":has(" .. chips .. ") .sf-meter[data-role='omp.composer.context'] {\n\tz-index: 2;\n}"), place .. ": the line over its target")
			ok(has(sheet, live .. " " .. chips .. slot .. " {\n\tz-index: 1;\n}\n" .. live .. " " .. chips .. slot .. ":hover {\n\tz-index: 5;\n}"), place .. ": the target over the attachments, and hovered over the line")
			-- a pane not typed in folds its composer: the row has no height there. With the line's room under it the
			-- composer stood that much taller, an empty band over the context bar; with less, the line lay on omp's
			-- job rows. The row keeps nothing, and the line has the room a dock without attachments keeps over the composer
			ok(has(sheet, ".sf-dock.sf-chat-console.sf-folded:not(.sf-tray-ctx) " .. chips .. " {\n\tmargin-bottom: 0;\n}"), place .. ": folded, nothing under the row")
			ok(has(sheet, ".tn-pane.on .sf-chat-console.sf-folded:not(.sf-tray-ctx) " .. chips .. slot .. " {\n\ttop: calc(100% + " .. (if place == "stack" then "calc(-60.5px" else "-30.5px")), place .. ": the target over the context bar, where it is without attachments")
			local bare = ".sf-chat-console:not(.sf-tray-ctx):is(.sf-folded, :not(:has(" .. chips .. ")))"
			ok(has(sheet, ".sf-dock:has(" .. EDITOR .. ")" .. bare .. "::after,\n"), place .. ": the dock's room over the composer, folded with attachments too")
			ok(has(sheet, ".sf-dock:not(.sf-chat-spine)" .. bare .. " > [data-role='omp.hud.jobs']:not(.sf-void):not(.sf-hidden):not(:last-child) {\n\tmargin-bottom: 17px;\n}"), place .. ": and omp's job rows clear of the line there")
			ok(not has(sheet, ".sf-dock.sf-chat-console:not(.sf-tray-ctx):has(" .. chips .. ") " .. EDITOR .. " {\n\tmargin-top: 0;\n}"), place .. ": the dock's box is left out there instead of a margin taken back")
		end
		local below = sheet_of({ ["omp-usage.place"] = "below" })
		ok(not has(below, ".sf-dock.sf-chat-console:not(.sf-tray-ctx) " .. chips .. " {\n\tmargin-bottom"), "Under the bar the line is in the input's box: the row keeps Tern's 20px")
		ok(not has(below, chips .. "::after {"), "and holds no room for it")
		ok(has(below, ".sf-dock.sf-chat-console.sf-folded:not(.sf-tray-ctx) " .. chips .. " {\n\tmargin-bottom: 0;\n}"), "but nothing in a folded composer, there too")
		ok(has(below, ".tn-pane.on .sf-chat-console.sf-folded:not(.sf-tray-ctx) " .. chips .. slot .. " {\n\ttop: calc(100% + 5.5px);\n}"), "its target in the input's box, where it is without attachments")
	end)

	it("Stacked folds its block in a pane too short for it and the composer", function()
		local sheet = sheet_of({ ["omp-usage.place"] = "stack" })
		-- (`--ou-cut`: a row less each time; `--ou-skip`: past the block of three rows, then the one of two)
		-- (`folded`: a composer not typed in, which folds by the view alone; typed in, also no further than what
		-- shows above it has room for: 59.5px for three rows, 44.5px for two)
		local function cut(three: number, two: number, folded: boolean?): string
			local function steps(first: number, second: number): string
				if folded then
					return string.format("calc(clamp(0px, calc((%spx - %s) * 1000), %dpx) + clamp(0px, calc((%spx - %s) * 1000), %dpx))", tostring(three), VIEW, first, tostring(two), VIEW, second)
				end
				return string.format(
					"calc(clamp(0px, calc(min(%spx - %s, 59.5px - var(--ou-above, 0px)) * 1000), %dpx) + clamp(0px, calc(min(%spx - %s, 44.5px - var(--ou-above, 0px)) * 1000), %dpx))",
					tostring(three), VIEW, first, tostring(two), VIEW, second
				)
			end
			return " {\n\t--ou-cut: " .. steps(15, 15) .. ";\n\t--ou-skip: " .. steps(45, 30) .. ";\n}"
		end
		-- three rows: the third goes in a pane whose view is under 1px less than the line's reach over the composer
		-- (17.5px, a row 15px less 2 and Tern 0.9.57's meter 1.5px lower) and where the composer's top stands over the
		-- view's foot; then the second
		ok(has(sheet, ".sf-dock.sf-chat-console:not(.sf-tray-ctx):not(.sf-folded)" .. cut(135.5, 120.5)), "Console: its composer's top is 76px over its view's foot")
		ok(has(sheet, ".sf-dock.sf-chat-spine:not(.sf-tray-ctx):not(.sf-folded)" .. cut(138.5, 123.5)), "Spine: 79px")
		ok(has(sheet, ".sf-dock.sf-chat-reader:not(.sf-fresh):not(.sf-tray-ctx):not(.sf-folded)" .. cut(167.5, 152.5)), "Reader: 108px")
		ok(has(sheet, ".sf-dock.sf-chat-console.sf-folded:not(.sf-tray-ctx)" .. cut(109.5, 94.5, true)), "a folded composer is shorter")
		ok(has(sheet, ".sf-dock.sf-chat-reader.sf-fresh.sf-folded:not(.sf-tray-ctx)" .. cut(97.5, 82.5, true)), "Reader's opening one too, which stands 38px over the foot: its block ran past the pane's top")
		ok(has(sheet, ":has(" .. EDITOR .. " > .sf-row[data-role='omp.composer.chips']:not(.sf-void):not(.sf-hidden))" .. cut(188.5, 173.5)), "Spine's attachments make it 50px taller")
		ok(has(sheet, "height: calc(45px - var(--ou-cut, 0px));"), "the target is as much shorter as the block")
		ok(has(sheet, "top: calc(-60.5px + var(--ou-cut, 0px));"), "and starts as much lower: the block stays in the pane")
		ok(has(sheet, "top: calc(calc(-60.5px + var(--ou-cut, 0px)) - 0.5px - " .. TRAY_LIFT .. ");"), "over the tray too")
		-- the line's boxes hold the block and, under it, the ones it folds to (three rows, two, one: 88px), and show one
		ok(has(sheet, '62% left  2h\\A +2 more · lowest 7D 41%\\A 3 rows · lowest 7D 41%";\n\theight: 88px;'), "the folded blocks' rows after the block's own")
		ok(has(sheet, '83% left  3d 4h" "\\A Claude  5H '), "in a string of their own: the first is the line's text, as without them")
		local clip = "\n\toverflow: hidden;\n\tclip-path: inset(var(--ou-skip, 0px) 0 calc(45px - var(--ou-skip, 0px) + var(--ou-cut, 0px)) 0);"
		ok(has(sheet, "height: 88px;" .. clip), "what is above the block that shows and under it is cut off")
		ok(has(sheet, "\n\tcontent: \"\\A Claude\\A Claude\" \"\\A \\A \\A \";" .. clip), "on the tips' layer too")
		ok(has(sheet, "bottom: 100%;\n\tmargin-bottom: calc(-40px + var(--ou-skip, 0px) - var(--ou-cut, 0px));"), "and the boxes go down by what is under it: it ends 5px over the bar, as the whole block does")
		ok(has(sheet, "top: calc(1px - var(--ou-skip, 0px));"), "the hover's copy shows the same block, over the line's")
		local above = sheet_of(nil)
		ok(not has(above, "--ou-cut") and not has(above, "--ou-skip") and not has(above, "clip-path"), "a single line has nothing to fold")
		local doc = F.doc(NOW)
		doc.models["Opus 5.5"] = F.model("anthropic", "Claude", { F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 0.62, at = NOW + 2 * F.H }) }, NOW)
		local _, data, render = setup({ ["omp-usage.place"] = "stack" }, doc)
		local _, model, settings = drawn(data, render, nil)
		local one = render.sheet(model, settings, nil, "hint")
		ok(not has(one, "--ou-cut") and not has(one, "--ou-skip") and not has(one, "clip-path"), "nor a block of one row")
		ok(has(one, "height: 13px;") and has(one, "margin-bottom: 5px;"), "which is drawn as the line Above the bar is")
	end)

	it("folds by the height of its own pane, a split's as a window's", function()
		-- (each pane's body answers for itself: a block in the upper of two panes went by the window's height, and ran
		-- past its pane's top)
		for _, kv in {
			{ ["omp-usage.place"] = "stack" },
			{ ["omp-usage.place"] = "stack", ["omp-usage.mode"] = "all" },
			{ ["omp-usage.place"] = "above" },
			{ ["omp-usage.place"] = "above", ["omp-usage.mode"] = "all" },
		} do
			local sheet = sheet_of(kv)
			local name = kv["omp-usage.place"] .. " " .. (kv["omp-usage.mode"] or "current")
			ok(has(sheet, ".tn-body:has(> .tv) {\n\tcontainer: ou-view / size;\n}"), name .. ": a pane's body is what the queries measure")
			ok(not has(sheet, "100vh -"), name .. ": nothing counts from the window's height")
			-- what the queries say compares with every height the sheet names as the view's own height does
			local named = 0
			for px in string.gmatch(sheet, "([%d.]+)px %- var%(%-%-ou%-view, 100vh%)") do
				local height = tonumber(px) :: number
				named += 1
				for _, view in { 0, height - 40, height - 0.5, height, height + 0.5, height + 40, 2000 } do
					if (said_view(sheet, view) < height) ~= (view < height) then
						error(string.format("%s: a view of %gpx reads %g beside %gpx", name, view, said_view(sheet, view), height))
					end
				end
			end
			ok(named > 0, name .. ": it names some")
		end
		local sheet = sheet_of({ ["omp-usage.place"] = "stack" })
		local console = ".sf-dock.sf-chat-console:not(.sf-tray-ctx):not(.sf-folded)"
		-- (its composer's top is 76px over the view's foot and the line reaches 14.5px over that, the view's top 3px
		-- under the pane's: three rows take 135.5px)
		eq({ rows_shown(sheet, console, 3, 135.5), rows_shown(sheet, console, 3, 135), rows_shown(sheet, console, 3, 120) }, { 3, 2, 1 }, "a block of three rows in Console")
	end)

	it("folds on Reader's opening screen with rows above the composer too", function()
		local sheet = sheet_of({ ["omp-usage.place"] = "stack" })
		local fresh = ".sf-dock.sf-chat-reader.sf-fresh:not(.sf-folded)"
		local shown = ":not(.sf-void):not(.sf-hidden)"
		-- omp's job rows, the working row or Tern's dotted tray over the composer: the line's room is the dock's box
		-- there, and never folded: the block ran past the pane's top
		local under = fresh .. ":not(.sf-tray-ctx):is(:has(> :not(:last-child)" .. shown .. "), :has(> .sf-tray-dotted))"
		-- (Tern holds that dock 10px inside its view at both ends, and the composer has come down to 2px over the
		-- view's foot by then: its top is 140px over it)
		eq({ rows_shown(sheet, under, 3, 200), rows_shown(sheet, under, 3, 199), rows_shown(sheet, under, 3, 184) }, { 3, 2, 1 }, "three rows down to a view of 199.5px, as the pane has them")
		eq(rows_shown(sheet, under .. ":has(" .. EDITOR .. " > .sf-row[data-role='omp.composer.chips']" .. shown .. ")", 3, 251), 2, "attachments make the composer 52px taller")
		local alone = fresh .. ":not(:has(> :not(:last-child)" .. shown .. ")):not(:has(> .sf-tray-dotted))"
		eq({ rows_shown(sheet, alone, 3, 200), rows_shown(sheet, alone, 3, 199) }, { 3, 2 }, "alone in its dock the same: the composer comes down whole, to 2px over the view's foot")
		-- a conversation's composer comes down the same 18px in a pane too short for its dock, which it only is with
		-- something over the composer
		local talk = ".sf-dock.sf-chat-reader:not(.sf-fresh):not(.sf-tray-ctx):not(.sf-folded)"
		local rows_above = ":is(:has(> :not(:first-child):not(:last-child):not(.sf-tray)" .. shown .. "), :has(> .sf-tray-dotted))"
		eq({ rows_shown(sheet, talk, 3, 168), rows_shown(sheet, talk, 3, 167) }, { 3, 2 }, "Reader's conversation, nothing above: where the composer always stood")
		eq({ rows_shown(sheet, talk .. rows_above, 3, 150), rows_shown(sheet, talk .. rows_above, 3, 149) }, { 3, 2 }, "with rows above: 18px lower")
	end)

	it("folds no further than what shows above the composer leaves room for", function()
		local sheet = sheet_of({ ["omp-usage.place"] = "stack" })
		local shown = ":not(.sf-void):not(.sf-hidden)"
		local function jobs(rows: number): string
			return ":has(> [data-role='omp.hud.jobs']" .. shown .. " > :nth-child(" .. rows .. ")" .. shown .. ")"
		end
		local working = ":has(> [data-role='omp.hud.activity']" .. shown .. ")"
		local function above(dock: string, px: string): boolean
			return has(sheet, "\n" .. dock .. " {\n\t--ou-above: " .. px .. "px;\n}")
		end
		-- In a pane too short for its dock Tern holds the dock's top in the pane: the composer is as far down as omp's
		-- rows above it are tall, out of the pane's foot, and the block, folded by the window's height, showed its
		-- last row alone with room for more over it (Spine, two job rows, 170px of window: 57px)
		local spine = ".sf-dock.sf-chat-spine:not(.sf-tray-ctx):not(.sf-folded)"
		ok(above(spine .. jobs(1), "67") and above(spine .. jobs(2), "89") and above(spine .. jobs(3), "111"), "Spine's job rows: 22px each (omp shows two and a row for the rest)")
		ok(above(spine .. ":has(> .sf-tray-dotted)", "68"), "Tern's dotted tray alone")
		ok(above(spine .. working .. jobs(2), "117"), "the working row, or the tray's, over the job rows")
		eq({ rows_held(sheet, spine, 3, 0), rows_held(sheet, spine, 3, 67), rows_held(sheet, spine, 3, 44) }, { 1, 3, 1 }, "with a job row above, a block of three rows never folds; with nothing a sheet can tell, as the view has it")
		local console = ".sf-dock.sf-chat-console:not(.sf-tray-ctx):not(.sf-folded)"
		local bare = console .. ":not(:has(" .. EDITOR .. " > .sf-row[data-role='omp.composer.chips']" .. shown .. "))"
		ok(above(bare .. jobs(1), "47.5") and above(bare .. jobs(3), "80.5") and above(bare .. ":has(> .sf-tray-dotted)", "46.5"), "Console's rows are a line tall; not with attachments, whose row gives way in such a pane")
		eq({ rows_held(sheet, console, 3, 47.5), rows_held(sheet, console, 3, 64) }, { 2, 3 }, "one of Console's job rows has room for two of the block's rows, two for all three")
		local talk = ".sf-dock.sf-chat-reader:not(.sf-fresh):not(.sf-tray-ctx):not(.sf-folded)"
		local fresh = ".sf-dock.sf-chat-reader.sf-fresh:not(.sf-tray-ctx):not(.sf-folded)"
		ok(above(fresh .. jobs(1), "48") and above(fresh .. ":has(> .sf-tray-dotted)", "54") and above(fresh .. working .. jobs(1), "78"), "Reader's opening screen")
		ok(above(talk .. jobs(1), "72") and above(talk .. ":has(> .sf-tray-dotted)", "78") and above(talk .. working .. jobs(3), "146"), "its conversations: the dock's 24px more")
		ok(not has(sheet, ".sf-folded" .. jobs(1)) and not has(sheet, ".sf-tray-ctx" .. jobs(1)), "not a composer not typed in, nor over the tray's cards")
		ok(not has(sheet_of(nil), "--ou-above"), "a single line has nothing to fold")
	end)

	it("keeps the capsule over omp's rows where the line lies over them", function()
		local rows_above = ".sf-dock:not(.sf-chat-spine):is(:has(> :not(:first-child):not(:last-child):not(.sf-tray):not(.sf-void):not(.sf-hidden)), :has(> .sf-tray-dotted))"
		local sheet = sheet_of(nil)
		-- at rest the target lies under its composer's blocks, so in a pane too short for its dock, where the line
		-- gives up its room, omp's job row was drawn over the capsule and ran through the line's text
		ok(has(sheet, ".tn-pane.on " .. rows_above .. " .sf-meter[data-role='omp.composer.context'] {\n\tz-index: 2;\n}"), "the line over its target")
		T.matches(sheet, "%.sf%-tray%-dotted%)%) :is%([^\n]*%):not%(:hover%) {\n\tz%-index: 1;\n\tbackground%-image:", "the target over the rows above, in docks that show any")
		-- Liquid Glass lets what is behind it show through: opaque under its sheen in a view under 330px, where a
		-- dock with a few of omp's rows is too tall for its pane; in a taller one as ever, so it looks no different
		-- while omp works
		ok(has(sheet, "linear-gradient(rgb(from var(--ou-glass) r g b / alpha), rgb(from var(--ou-glass) r g b / alpha));\n\tbackground-size: auto, auto, 100% clamp(0px, calc((330px - " .. VIEW .. ") * 1000), 1000px);\n\tbackground-repeat: no-repeat;\n}"), "Glass: the capsule's own color under the sheen, only in a short view")
		local solid = sheet_of({ ["omp-usage.backdrop"] = "solid" })
		T.matches(solid, "%.sf%-tray%-dotted%)%) :is%([^\n]*%):not%(:hover%) {\n\tz%-index: 1;\n}", "Solid is opaque already: over the rows, as it is")
		ok(not has(sheet_of({ ["omp-usage.backdrop"] = "clear" }), rows_above .. " .sf-meter"), "no background, no capsule to lie over them")
		-- Spine's target is level with its column, over those rows already: only its glass let them show through
		local spine = ".sf-dock.sf-chat-spine" .. string.sub(rows_above, 29)
		ok(not has(sheet, spine .. " .sf-meter") and not has(solid, spine), "Spine's line and target lie as they do; Solid is opaque there too")
		T.matches(
			sheet,
			"%.sf%-dock%.sf%-chat%-spine:is%(:has%([^\n]*%.sf%-tray%-dotted%)%) :is%([^\n]*%):not%(:hover%) {\n\tbackground%-image:[^}]*calc%(%(330px %- ",
			"Spine's Glass: opaque under its sheen in a short view, as the other styles'"
		)
	end)

	it("the opening screen's tray: the composer hangs under the dock by what the cards add, so Tern doesn't swap them for dots and back", function()
		-- Tern shows the cards while the dock is a third of its pane at most, and the dock is 82px shorter with the
		-- dots: in between the tray flickered (586 to 832px of window on Tern's own). Only while the cards show
		local cards = ".sf-dock.sf-fresh.sf-tray-ctx:not(:has(> .sf-col.sf-tray.tier-dots)) > .sf-tray-low:not(.sf-tray)"
		for _, place in { "above", "below" } do
			ok(has(sheet_of({ ["omp-usage.place"] = place }), cards .. " {\n\tmargin-bottom: -86px;\n}"), place .. ": the cards' 82px and 4, more than the line's room adds")
		end
		ok(has(sheet_of({ ["omp-usage.place"] = "stack" }), cards .. " {\n\tmargin-bottom: -96px;\n}"), "Stacked, three rows: what its room adds is more (the tray's 18px, a block's 12px, the rows' 30px, and those again with the working row's 6px)")
		ok(not has(sheet_of(nil), ".sf-dock.sf-fresh.sf-tray-ctx > .sf-tray-low"), "never with the dots: the dock would be short enough for the cards again")
	end)

	it("keeps Tern's dotted row, the tray's dots in a short pane, clear of the line", function()
		local dotted = ":not(:has(> [data-role='omp.hud.jobs']:not(.sf-void):not(.sf-hidden))) > .sf-row[data-role='omp.hud.activity'].sf-tray-dotted"
		local reader = ".sf-dock:not(.sf-chat-spine):not(.sf-chat-console)" .. dotted
		local spine = ".sf-dock.sf-chat-spine:not(.sf-tray-ctx)" .. dotted
		local above = sheet_of(nil)
		ok(has(above, reader .. " {\n\tmargin-bottom: 14px;\n}"), "Reader's `1 agent in the background`: 8px more below it than Tern's 6")
		ok(not has(above, spine), "Spine's line is under its hairline")
		local stacked = sheet_of({ ["omp-usage.place"] = "stack" })
		ok(has(stacked, reader .. " {\n\tmargin-bottom: 14px;\n}"), "Stacked: the same, over the rows' room")
		ok(has(stacked, spine .. " {\n\tmargin-bottom: 10px;\n}"), "Spine's block is all above the hairline: the row over its room, less the 4px below")
		ok(has(stacked, ".sf-dock.sf-chat-spine:not(.sf-tray-ctx) > .sf-col.sf-tray.tier-dots {\n\tmargin-bottom: 0;\n}"), "and the 4px Tern takes back under a tray of dots stay over the block, for the job rows too")
		ok(not has(above, " > .sf-col.sf-tray.tier-dots {"), "(only where a block is above the hairline)")
		ok(not has(sheet_of({ ["omp-usage.place"] = "below" }), "'].sf-tray-dotted {"), "Under the bar the line is in the composer")
	end)

	it("Reader's opening composer in a short pane: the room holds the whole line, so it stays in the pane", function()
		local alone = ".sf-dock.sf-chat-reader.sf-fresh:not(:has(> :not(:last-child):not(.sf-void):not(.sf-hidden))):not(:has(> .sf-tray-dotted))"
		local above = sheet_of(nil)
		local function open(short: number, over: number): string
			return string.format(" {\n\t--ou-open: clamp(0px, calc((%spx - %s) * 1000), %spx);\n}", tostring(short), VIEW, tostring(over))
		end
		ok(has(above, alone .. open(221.5, 12.5)), "under 221.5px of view the line's top came within 8px of the pane's")
		-- Tern keeps the dock's height in a pane too short for it: as a margin on the composer that room came off
		-- the composer, whose bar hung up to 23px under its box (windows 200 to 260px tall). It is a box of the
		-- dock's that gives way; only the line's own 18px stay the composer's
		ok(has(above, alone .. " " .. EDITOR .. " {\n\tmargin-top: 18px;\n}"), "the composer keeps the line's own room over itself, while nothing else is")
		ok(
			has(above, ".sf-dock:has(" .. EDITOR .. ")" .. string.sub(alone, 9) .. "::after {\n\tcontent: '';\n\tdisplay: block;\n\tflex: 0 100000 calc(0px + var(--ou-open, 0px));\n\tmin-height: 0;\n\tmargin-top: -4px;\n\tpointer-events: none;\n}"),
			"what of the line was over its dock is a box of the dock's, which a pane too short for the dock takes back before the composer loses a pixel"
		)
		ok(not has(above, "margin-top: calc(18px + var(--ou-open, 0px));"), "and no margin")
		ok(has(above, alone .. ":has(" .. EDITOR .. " > .sf-row[data-role='omp.composer.chips']:not(.sf-void):not(.sf-hidden))" .. open(273.5, 12.5)), "with attachments, from a pane their row taller")
		ok(has(sheet_of({ ["omp-usage.place"] = "stack" }), alone .. open(251.5, 42.5)), "a stacked block from two rows taller")
		ok(not has(sheet_of({ ["omp-usage.place"] = "below" }), "--ou-open:"), "Under the bar the line is in the composer")
	end)

	it("Align puts a single line in the composer's middle or at its right edge, its target and card with it", function()
		local left = sheet_of(nil)
		ok(not has(left, "Display's Align"), "Left, unset for a single line: as it always was")
		ok(not has(sheet_of({ ["omp-usage.align"] = "right" }), "Display's Align"), "0.9's Stacked at Right doesn't move a single line")
		local right = sheet_of({ ["omp-usage.line-align"] = "right" })
		ok(has(right, "\tleft: auto;\n\tright: 0;\n\twidth: var(--ou-w);\n\tbox-sizing: border-box;"), "the line as wide as what visibly fits, at the meter's right end")
		ok(has(right, "left: auto;\n\tright: 10px;"), "its target over it")
		ok(has(right, "\tleft: auto;\n\tright: 6px;\n\twidth: var(--ou-cw);\n\tbox-sizing: border-box;"), "its copy at the target's right end, as wide as what fits")
		ok(has(right, "position: sticky;\n\ttop: 5px;\n\tfloat: right;\n"), "the card opens from the right")
		local center = sheet_of({ ["omp-usage.line-align"] = "center" })
		ok(has(center, "\tleft: calc(0px + max(0px, (100% - 0px - 0px - var(--ou-w)) / 2));\n\tright: auto;\n\twidth: var(--ou-w);\n\tbox-sizing: border-box;"), "the line in the meter's middle, centered even when wrapped")
		ok(has(center, "left: calc(10px + max(0px, (100% - 10px - 10px - var(--ou-hw)) / 2));"), "its target over it, by the wrapped width it's drawn at")
		ok(has(center, "\tleft: calc(50% - var(--ou-cw) / 2);\n\tright: auto;\n\twidth: var(--ou-cw);\n\tbox-sizing: border-box;"), "its copy in the target's middle")
		ok(has(center, "transform-origin: 50% 100%;"), "the card rises from its middle")
		T.matches(center, "float: left;\n\tmargin: calc%([^\n]*%) 0 %-100000px calc%(50%% %- min%([%d.]+px, calc%(100%% %+ ", "over the line's middle, no wider than the pane lets it")
		local stacked = sheet_of({ ["omp-usage.place"] = "stack", ["omp-usage.line-align"] = "center" })
		ok(has(stacked, "left: calc(0px + max(0px, (100% - 0px - 0px - 270px) / 2));\n\tright: auto;\n\twidth: 270px;"), "a stacked line in the middle too")
	end)

	-- Tern's context bar reaches 8px past Spine's composer column at either end, and the target ends with the column:
	-- a line that ends anywhere else shows beside its copy when it's hovered
	it("Align keeps Spine's line on the composer's column, under its hover copy", function()
		local line = ".sf-chat-spine:not(.sf-tray-ctx) .sf-meter[data-role='omp.composer.context']::after {\n\t"
		ok(has(sheet_of(nil), line .. "left: 8px;\n\tright: 8px;"), "Left: from the column's start, as far as its end")
		ok(has(sheet_of({ ["omp-usage.place"] = "stack" }), line .. "left: auto;\n\tright: 8px;\n\tmax-width: calc(100% - 16px);"), "Stacked, at the column's end")
		for _, place in { "above", "below" } do
			local right = sheet_of({ ["omp-usage.place"] = place, ["omp-usage.line-align"] = "right" })
			T.matches(right, "%.sf%-chat%-spine:not%(%.sf%-tray%-ctx%) %.sf%-meter[^\n]*::after {\n\t%-%-ou%-w: [^\n]*\n\tleft: auto;\n\tright: 8px;", place .. ", Right")
			local center = sheet_of({ ["omp-usage.place"] = place, ["omp-usage.line-align"] = "center" })
			ok(has(center, "left: calc(8px + max(0px, (100% - 8px - 8px - var(--ou-w)) / 2));"), place .. ", Center")
		end
	end)

	it("opens the card above the line, and brings it down over the line in a pane too short to hold it there", function()
		local _, data, render = setup()
		local _, model, settings = drawn(data, render, nil)
		local sheet = render.sheet(model, settings, nil, "hint")
		local tall = #render.card(model, "hint", settings.card_rows) * 18 + 14
		-- Tern places the card, which knows where the target is in its pane (the opening composer under its lockup,
		-- job rows, attachments, a lower pane): in the target's flow, its height and the gap over the target's top,
		-- stuck 5px under the top of the pane's view, with a bottom margin that lets it out of the target
		ok(
			has(sheet, string.format("\n\tposition: sticky;\n\ttop: 5px;\n\tfloat: left;\n\tmargin: calc(-%dpx - var(--ou-gap, 8px)) 0 -100000px 0;\n\tz-index: 1;", tall)),
			"its own height and 8px over its target, or as far down as keeps its top in the pane"
		)
		for _, place in { "above", "stack", "below" } do
			local placed = sheet_of({ ["omp-usage.place"] = place })
			ok(not has(placed, "--ou-col") and not has(placed, "--ou-jobs") and not has(placed, "--ou-up"), place .. ": no guess at where Tern put the target, which held the card on the line with room above it")
			-- (a stacked block's boxes are cut to the block its pane has room for, see "Stacked folds its block": never by the card)
			local function count(part: string): number
				local n, at = 0, 1
				while true do
					local from, to = string.find(placed, part, at, true)
					if not from then
						return n
					end
					n, at = n + 1, (to :: number) + 1
				end
			end
			local folds = count("clip-path: inset(var(--ou-skip, 0px) 0 calc(45px - var(--ou-skip, 0px) + var(--ou-cut, 0px)) 0);")
			eq({ count("clip-path"), folds > 0 }, { folds, place == "stack" }, place .. ": the hover's copy is whole, so a stacked block's rows stay lit under a card that sits over them")
		end
		T.matches(sheet, "%.sf%-chat%-spine:not%(%.sf%-tray%-ctx%) :is%([^\n]*%) {\n\t%-%-ou%-gap: 18px;\n}", "Spine's line under the hairline: the card above the hairline")
		ok(not has(sheet_of({ ["omp-usage.place"] = "stack" }), "--ou-gap:"), "a stacked block is all above the hairline")
		-- the card is drawn over the hover's copy and covers it where it has come down; so that its shadow doesn't dim
		-- the copy under it, the hovered target casts one shadow for the capsule and the card, behind both
		T.matches(sheet, ":hover {\n\tfilter: drop%-shadow%(0 6px 8px light%-dark%(", "one shadow for the capsule and its card")
		ok(not has(sheet, "0 22px 44px -18px"), "and none of the card's own on the copy")
		local preview = render.card_css(render.card(model, "hint", settings.card_rows), ".preview")
		ok(has(preview, "0 22px 44px -18px") and not has(preview, "sticky") and not has(preview, "\tfilter:"), "the panel's preview card keeps its own, in its place")
	end)

	it("keeps the line's capsule in a folded composer that holds attachments", function()
		-- Tern fades a folded composer's rows out (a pane not typed in): with attachments the hover target is in
		-- their row, so the line lost its backdrop, capsule and card there (the opening screen's art ran through it)
		local row = ".sf-folded " .. EDITOR .. " > .sf-row[data-role='omp.composer.chips']:not(.sf-void):not(.sf-hidden)"
		for _, place in { "above", "stack", "below" } do
			local sheet = sheet_of({ ["omp-usage.place"] = place })
			ok(has(sheet, ".tn-pane.on " .. row .. " {\n\topacity: 1;\n\tvisibility: hidden;\n}"), place .. ": the row shows again, with nothing of it to see")
			ok(has(sheet, ".tn-pane.on " .. row .. " > .sf-card:first-child > .sf-card-head > .sf-card-end:is(.sf-hidden, .sf-void) {\n\tvisibility: visible;\n}"), place .. ": but the target")
		end
	end)

	it("Console over Tern's tray: the row above clear of the line", function()
		local above = sheet_of(nil)
		local dock = ".sf-dock:not(.sf-chat-spine).sf-chat-console.sf-tray-ctx"
		ok(has(above, dock .. ":not(:has(> [data-role='omp.hud.jobs']:not(.sf-void):not(.sf-hidden))) > .sf-row[data-role='omp.hud.activity'] {\n\tmargin-bottom: 13px;\n}"), "`1 agent in the background`, a line tall there, keeps 7px over the capsule")
		local stacked = sheet_of({ ["omp-usage.place"] = "stack" })
		ok(has(stacked, dock .. ":not(:has(> [data-role='omp.hud.jobs']:not(.sf-void):not(.sf-hidden))) > .sf-row[data-role='omp.hud.activity'] {\n\tmargin-bottom: 13px;\n}"), "Stacked too, over the rows' room")
		ok(not has(above, "6 * var(--sf-lh, 17px)"), "the target needs no place of its own with attachments")
	end)

	it("keeps a picker rising from the composer clear of the line with attachments too", function()
		local open = ".tv:has(> .tv-layer .sf-picker.at-composer) .sf-dock"
		local above = sheet_of(nil)
		ok(has(above, open .. ":not(.sf-chat-spine):not(.sf-chat-console):not(.sf-tray-ctx) " .. EDITOR .. "::after {\n\tcontent: '';"), "a box of the composer's, which Tern raises the picker over")
		ok(has(above, "\n\ttop: -30.5px;\n}"), "at the target's top")
		ok(has(above, "\n\ttop: calc(-30.5px - 0.5px - " .. TRAY_LIFT .. ");\n}"), "over the tray")
		ok(has(above, open .. ":not(.sf-chat-spine).sf-tray-ctx " .. EDITOR .. "::after {"), "Console's too")
		ok(has(sheet_of({ ["omp-usage.place"] = "stack" }), "\n\ttop: -60.5px;\n}"), "over a stacked line's rows")
		ok(not has(sheet_of({ ["omp-usage.place"] = "below" }), open .. ":not(.sf-chat-spine)"), "Under the bar the line is in the composer")
	end)

	it("Motion Reduced holds the line still: no change sweep or comets, the card shown at once", function()
		local w, data, render = setup({ ["omp-usage.motion"] = "reduced" })
		local line, model, settings = drawn(data, render, nil)
		local sheet = render.sheet(model, settings, { seq = 3, until_ms = w.tern.now() + 1000, moved = { [line.bars[1].key] = "down" } }, "hint")
		ok(not has(sheet, "omp-usage-reveal-") and not has(sheet, "omp-usage-run-"), "a change draws no sweep or comets")
		ok(not has(sheet, ".sf-still"), "whatever Tern says")
		ok(has(sheet, "::after {\n\tanimation: omp-usage-card-still 0s 0.35s both !important;\n}"), "the card waits its beat, then shows at once")
		local full = sheet_of(nil)
		ok(has(full, ".sf-still :is("), "Full follows Tern's Reduce Motion where Tern says so")
		-- held (`both`), a finished fill's sizes stayed over a new sheet's while the card was open: when the numbers
		-- changed under the pointer, the card's layers were drawn at their old places' sizes
		ok(has(full, "omp-usage-fill 0.7s var(--out) 0.4s backwards;") and not has(full, "0.4s both;"), "Full: the card's meters fill from empty, then take the card's own sizes again")
	end)

	it("Stacked with one row takes the room the line does", function()
		local doc = F.doc(NOW)
		doc.models["Opus 5.5"] = F.model("anthropic", "Claude", { F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 0.62, at = NOW + 2 * F.H }) }, NOW)
		local _, data, render = setup({ ["omp-usage.place"] = "stack" }, doc)
		local line, model, settings = drawn(data, render, nil)
		eq({ #line.rows, render.line_height(line) }, { 1, 13 })
		local sheet = render.sheet(model, settings, nil, "hint")
		ok(has(sheet, ":not(:last-child) {\n\tmargin-bottom: 12px;\n}"), "as Above the bar")
		ok(not has(sheet, ".sf-dock:not(.sf-chat-spine) > .sf-row[data-role='omp.hud.activity']"), "the working row as it is")
	end)

	it("Glass is Liquid Glass: a light tint and blur, a sheen and a rim", function()
		local sheet = sheet_of(nil)
		ok(has(sheet, "backdrop-filter: blur(2.5px) saturate(180%);"), "the chat behind stays visible")
		ok(has(sheet, "radial-gradient(90% 160% at 0% 0%"), "the sheen")
		local solid = sheet_of({ ["omp-usage.backdrop"] = "solid" })
		ok(not has(solid, "backdrop-filter: blur(2.5px)"), "Solid as before")
	end)

	it("draws the same background under the panel's preview of the line, at rest only", function()
		local function strip(kv: { [string]: any }?): string
			local _, data, render = setup(kv)
			return render.backdrop_css(data.load_settings(), ".stage .host", false)
		end
		local glass = strip(nil)
		ok(has(glass, ".stage .host {\n\tbackground-color: light-dark("), "Glass, on the preview's own box")
		ok(has(glass, "backdrop-filter: blur(2.5px) saturate(180%);") and has(glass, "radial-gradient(90% 160% at 0% 0%"), "the same glass")
		ok(not has(glass, ":hover"), "no capsule to hover there")
		eq(strip({ ["omp-usage.backdrop"] = "solid" }), ".stage .host {\n\tbackground-color: var(--ou-glass);\n}", "Solid")
		eq(strip({ ["omp-usage.backdrop"] = "clear" }), "", "Clear")
		ok(has(sheet_of(nil), ":hover {\n\tbackground-image: none;\n\tbackdrop-filter: none;\n}"), "the composer's capsule still takes the sheen off")
	end)

	it("fills the card by Card background, the hovered capsule always solid", function()
		local popover = sheet_of(nil)
		ok(has(popover, "--ou-card: var(--ou-glass);\n\t--ou-card-filter: none;\n\t--ou-capsule: var(--ou-glass);"), "the popover face by default")
		ok(has(popover, "--ou-glass: light-dark(rgb(from var(--bg-6, var(--card)) r g b / 1), rgb(from var(--bg-6, var(--pop-face, var(--pop-bg))) r g b / 1));"), "Tern 0.9.57's face, else the older ones")
		ok(has(popover, "background-color: var(--ou-card);\n\tbackdrop-filter: var(--ou-card-filter);"), "the card takes it")
		ok(has(popover, ":hover {\n\tz-index: 5;\n\tbackground-color: var(--ou-capsule);"), "the capsule takes its own")
		local glass = sheet_of({ ["omp-usage.card-fill"] = "glass" })
		ok(has(glass, "--ou-card: rgb(from var(--ou-glass) r g b / 60%);\n\t--ou-card-filter: var(--pop-filter, glass());\n\t--ou-capsule: var(--ou-glass);"), "Glass: Tern's glass on the card, tinted, the capsule solid over the line")
		ok(not has(popover, "--ou-t1:") and not has(glass, "--ou-t1:"), "Tern's own text tones but for Custom")
		local custom = sheet_of({ ["omp-usage.card-fill"] = "custom", ["omp-usage.card-color"] = "#1e1e24", ["omp-usage.card-opacity"] = 80 })
		ok(has(custom, "--ou-card: rgb(from #1e1e24 r g b / 80%);\n\t--ou-card-filter: var(--pop-filter, glass());\n\t--ou-capsule: rgb(from #1e1e24 r g b / 1);"), "Custom at 80%: frosted, the capsule solid")
		ok(has(custom, "--ou-t1: #ededed;"), "a dark color takes light text in either theme")
		ok(has(sheet_of({ ["omp-usage.card-fill"] = "custom", ["omp-usage.card-color"] = "#f4f1ea" }), "--ou-t1: #1b1c20;"), "a light one dark text")
		local pair = sheet_of({ ["omp-usage.card-fill"] = "custom", ["omp-usage.card-color"] = "#1e1e24, #f4f1ea" })
		ok(has(pair, "--ou-card: rgb(from light-dark(#1e1e24, #f4f1ea) r g b / 1);\n\t--ou-card-filter: none;"), "a color for each theme, solid by default")
		ok(has(pair, "--ou-t1: light-dark(#ededed, #1b1c20);"), "each theme's text reads on its own color")
		local bad = sheet_of({ ["omp-usage.card-fill"] = "custom", ["omp-usage.card-color"] = "teal", ["omp-usage.card-opacity"] = 55 })
		ok(has(bad, "--ou-card: rgb(from var(--ou-glass) r g b / 1);\n\t--ou-card-filter: none;"), "a stored color that isn't one, or an opacity off the steps: the popover face, solid")
		ok(has(sheet_of({ ["omp-usage.card-fill"] = "nope" }), "--ou-card: var(--ou-glass);"), "an unknown fill: the default")
	end)

	it("tints and lights the card in the focused model's provider color with several on the line", function()
		for _, order in { { "anthropic", "openai-codex" }, { "openai-codex", "anthropic" } } do
			local _, data, render = setup({ ["omp-usage.mode"] = "all", ["omp-usage.order"] = order, ["omp-usage.card-fill"] = "tinted" }, two_providers(NOW))
			local _, model, settings = drawn(data, render, nil)
			eq(#model.groups, 2)
			local claude = if order[1] == "anthropic" then 1 else 2
			eq(model.groups[claude].id, "anthropic")
			local sheet = render.sheet(model, settings, nil, "hint")
			ok(has(sheet, string.format("--ou-glow: var(--ou-g%d-a);", claude)), "Claude's color on Opus, Claude at " .. tostring(claude))
		end
	end)

	it("redraws when a Display setting changes", function()
		local _, data = setup()
		local before = data.display_key(data.load_settings())
		for key, value in { ["omp-usage.style"] = "ring", ["omp-usage.place"] = "below", ["omp-usage.line-align"] = "center", ["omp-usage.motion"] = "reduced", ["omp-usage.line-parts"] = { plan = true }, ["omp-usage.card-fill"] = "deep", ["omp-usage.card-color"] = "#123456", ["omp-usage.card-opacity"] = 70 } :: { [string]: any } do
			local _, other = setup({ [key] = value })
			ok(other.display_key(other.load_settings()) ~= before, key)
		end
	end)
end)

describe("Display, provider logos", function()
	-- Provider logo on, Provider (the name) off: the logo alone
	local LOGO = { ["omp-usage.line-parts"] = { logo = true, provider = false } }
	local CLAY_LIGHT = "fill='%23c6613f'"
	local CLAY_DARK = "fill='%23d97757'"

	it("draws Claude's logo in its colors, alone or before its name; the card keeps the name", function()
		local _, data, render = setup(LOGO)
		local line, model, settings = drawn(data, render, nil)
		eq(string.sub(plain(line.text), 1, 6), "    5H", "two blank glyphs for the logo, then the window")
		eq(string.sub(text_of({ ["omp-usage.line-parts"] = { logo = true } }), 1, 11), "   Claude  ", "with Provider on too: the logo, then the name")
		local sheet = render.sheet(model, settings, nil, "hint")
		ok(has(sheet, "light-dark(url(\"data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' " .. CLAY_LIGHT), "the light theme's side")
		ok(has(sheet, CLAY_DARK), "the dark theme's")
		ok(has(sheet, "0.5px 2px"), "over its blank glyphs, level with the text")
		T.matches(plain(render.card(model, "", 26)[1].text), "^Claude", "the card names it")
		local headed = render.card_logos(render.card(model, "", 26), model, settings)[1]
		eq({ string.sub(plain(headed.text), 1, 9), headed.icons[1].kind }, { "   Claude", "logo" }, "after its logo")
		ok(has(sheet, "10px 10px"), "the card draws it")
		local _, data2, render2 = setup(with(ALL, { ["omp-usage.line-parts"] = { logo = true } }), two_providers(NOW))
		local _, model2, settings2 = drawn(data2, render2, nil)
		local rows = render2.card_logos(render2.card(model2, "", 26), model2, settings2)
		local headings = {}
		for _, row in rows do
			if row.icons and row.icons[1].kind == "logo" then
				table.insert(headings, (string.gsub(plain(row.text), "^%s+", "")))
			end
		end
		eq(headings, { "Claude", "Codex" }, "with several, each provider's heading")
		local _, data3, render3 = setup(ALL, two_providers(NOW))
		local _, model3, settings3 = drawn(data3, render3, nil)
		local plain_rows = render3.card(model3, "", 26)
		eq(render3.card_logos(plain_rows, model3, settings3), plain_rows, "with Provider logo off, none")
		eq(string.sub(text_of(nil), 1, 6), "Claude", "unset: the name")
	end)

	it("takes the provider's chosen color, and its brand's for one only Tern knows (the theme accent)", function()
		local function sheet_of(colors: any): string
			local _, data, render = setup(with(LOGO, { ["omp-usage.colors"] = colors }))
			local _, model, settings = drawn(data, render, nil)
			return render.sheet(model, settings, nil, "hint")
		end
		local mint = sheet_of({ anthropic = "#22d3ee" })
		ok(has(mint, "url(\"data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='%2322d3ee'"), "a typed color, on both themes")
		ok(has(sheet_of({ anthropic = "named:accent" }), CLAY_DARK), "the theme accent: Claude's own clay")
	end)

	it("draws Stencil's in its own cyan, and keeps it there with the theme accent on its bars", function()
		local doc = two_providers(NOW)
		doc.providers.stencil = F.provider("stencil", "Stencil", {
			F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 1, at = NOW + 5 * F.H, provider = "stencil" }),
		}, NOW)
		for name, colors in { preset = {}, accent = { stencil = "named:accent" } } do
			local _, data, render = setup(with(ALL, { ["omp-usage.line-parts"] = { logo = true }, ["omp-usage.colors"] = colors }), doc)
			local line, model, settings = drawn(data, render, nil)
			ok(has(plain(line.text), "·    Stencil  5H"), name .. ": blank glyphs for it, then the name")
			local sheet = render.sheet(model, settings, nil, "hint")
			ok(has(sheet, "fill='%2344cfff'") and has(sheet, "fill='%230a7cb5'"), name .. ": in both themes")
		end
	end)

	it("leads a stacked line's rows, faint where it repeats", function()
		local _, data, render = setup(with(LOGO, { ["omp-usage.place"] = "stack" }))
		local line, model, settings = drawn(data, render, nil)
		eq(string.sub(plain(line.text), 1, 4), "    ", "blank glyphs for it")
		local sheet = render.sheet(model, settings, nil, "hint")
		ok(has(sheet, "fill-opacity='1'") and has(sheet, "fill-opacity='0.4'"), "full on the first row, faint on the others")
	end)

	it("leads a provider with no windows, before its details", function()
		local doc = F.doc(NOW)
		local entry = doc.models["Opus 5.5"]
		entry.line, entry.windows = "Claude quota details", json.array({})
		entry.details = json.array({ { text = "No usage windows reported right now" } })
		for _, case in { { parts = { logo = true }, text = "   Claude details" }, { parts = { logo = true, provider = false }, text = "   details" } } do
			for _, place in { "above", "stack" } do
				local _, data, render = setup({ ["omp-usage.line-parts"] = case.parts, ["omp-usage.place"] = place }, doc)
				local line, model, settings = drawn(data, render, nil)
				eq(plain(line.text), case.text, place .. ": its logo over blank glyphs")
				ok(has(render.sheet(model, settings, nil, "hint"), CLAY_DARK), place .. ": and drawn there")
			end
		end
		local _, data, render = setup(nil, doc)
		eq(plain((drawn(data, render, nil)).text), "Claude details", "without it, the name")
	end)

	it("keeps what follows a provider's label, and the name of one without a logo", function()
		local w = setup(LOGO)
		local icons = w:load("icons")
		eq({ icons.logo_for("keeper:dashboard:anthropic", "Claude@dashboard") }, { "claude", "@dashboard" }, "a source's provider")
		eq({ icons.logo_for("zai-coding-plan", "Zai-Coding") }, { nil, "Zai-Coding" }, "told apart by its id: its name")
		eq({ icons.logo_for("factory-droid", "Factory") }, { nil, "Factory" }, "no logo")
	end)

	it("heads each provider in the quota details, whatever the line draws", function()
		local _, data, render = setup(ALL, two_providers(NOW))
		local _, model, settings = drawn(data, render, nil)
		local rules, has_logo = render.logo_rules(model, settings, "[data-role='omp-usage.details']")
		eq({ has_logo[1], has_logo[2] }, { true, true }, "Claude and Codex")
		ok(has(rules, "[data-role='omp-usage.details'] .oud-logo[data-group='2'] {\n\tbackground-image: light-dark("), "Codex's, by its place")
	end)

	it("switches on and off as a part of its own", function()
		local w, data = setup()
		local pickers = w:load("pickers")
		ok(pickers.toggle_part("logo"), "on")
		local settings = data.load_settings()
		eq({ settings.parts.logo, settings.parts.provider }, { true, true }, "beside the name")
		ok(pickers.toggle_part("provider"), "the name off")
		eq(data.load_settings().parts.provider, false, "the logo alone")
	end)
end)

describe("the card, with more providers than fit", function()
	-- Claude and Codex, then four providers more, each with a 5-hour window at 50% and a weekly one at 8% left
	local function six(now: number): any
		local doc = two_providers(now)
		for _, id in { "kimi-code", "google-gemini-cli", "minimax-code", "synthetic" } do
			doc.providers[id] = F.provider(id, id, {
				F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = 0.5, at = now + 2 * F.H, provider = id }),
				F.win({ label = "7d", key = "7d", ms = 7 * F.D, r = 0.08, at = now + 3 * F.D, provider = id }),
			}, now)
		end
		return doc
	end
	-- Each row's text and what it is: a provider's heading in full (`full`), summed up on one row (`sum`), or the
	-- providers' last row (`fold`).
	local function shown(rows: { any }): { full: { string }, sum: { string }, fold: string? }
		local out = { full = {}, sum = {}, fold = nil :: string? }
		for _, row in rows do
			local text = plain(row.text)
			if row.sum then
				table.insert(out.sum, text)
			elseif row.heading and row.a then
				table.insert(out.full, text)
			elseif string.match(text, "^%+%d+ more providers? · ") then
				out.fold = text
			end
		end
		return out
	end

	it("keeps the first providers in full and sums up the others a row each, then folds the last of those", function()
		local _, data, render = setup(ALL, six(NOW))
		local _, model, settings = drawn(data, render, nil)
		eq(#model.groups, 6, "six providers")
		local function label(g: number): string
			return model.groups[g].label
		end
		local rows = render.card(model, "hint", settings.card_rows)
		local seen = shown(rows)
		ok(#rows <= settings.card_rows, string.format("Card height %d: %d rows", settings.card_rows, #rows))
		ok(#seen.full >= 1 and seen.full[1] == label(1), "the first in full: " .. table.concat(seen.full, ", "))
		eq(#seen.full + #seen.sum, 6, "every provider, in full or on a row")
		eq(seen.sum[#seen.sum], label(6) .. " · 5H 50% · 7D 8%", "the last on one row, its windows' shares")
		local row = rows[#rows - 1]
		eq({ row.sum, row.color }, { 6, "var(--oc-win-bad)" }, "in the tone of its lowest window")
		eq(seen.fold, nil, "nothing folded")
		rows = render.card(model, "hint", 6)
		seen = shown(rows)
		eq(#rows, 6, "a card of six rows")
		eq({ #seen.full, #seen.sum }, { 0, 3 }, "three providers on a row each, none in full")
		eq(seen.fold, "+3 more providers · lowest " .. label(4) .. " 7D 8%", "the last three on the row before the hint")
		eq(render.card(model, "", 6, "details")[2].text, label(1), "the quota details keep every provider in full")
	end)

	it("keeps a provider alone on the card in full, however tall", function()
		local _, data, render = setup({ ["omp-usage.mode"] = "selected", ["omp-usage.selected"] = { "kimi-code" } }, six(NOW))
		local _, model = drawn(data, render, nil)
		eq(#model.groups, 1, "one provider")
		local rows = render.card(model, "hint", 3)
		eq(#shown(rows).sum, 0, "not summed up")
		ok(#rows > 3, "taller than the limit")
	end)
end)

describe("Display, pace on the bars", function()
	-- 5h: 20% left with 2h of its 5h to go, 1.33× (empty before its reset). 7d: 80% left halfway through, 0.4×
	-- (60% left at its reset).
	local function paced(o: any?): any
		local opts = o or {}
		return F.doc(NOW, { claude = F.claude(NOW, { r5 = opts.r5 or 0.2, in5 = opts.in5 or 2 * F.H, r7 = 0.8, in7 = 3.5 * F.D }) })
	end
	local ALWAYS = { ["omp-usage.pace"] = "always" }
	local function with(kv: { [string]: any }): { [string]: any }
		local out = table.clone(ALWAYS)
		for key, value in kv do
			out[key] = value
		end
		return out
	end
	local function goings(rows: { any }): { any }
		local out = {}
		for _, row in rows do
			if row.going then
				table.insert(out, row.going)
			end
		end
		return out
	end

	it("draws a bar strong up to what stays at the reset and paler for what goes, the whole fill in the warning color when it runs out first", function()
		local _, data, render = setup(ALWAYS, paced())
		local line = drawn(data, render, nil)
		local fast, slow = line.bars[1].going, line.bars[2].going
		-- 60% of 48px is 28.8px: on the 29th
		T.near(slow.from, 29 / 6, 1e-9, "what stays, to the px")
		T.near(slow.to, 0.8 * 8, 1e-9, "up to the fill's end")
		eq({ slow.over, slow.ink, slow.pale }, { nil, line.bars[2].b, 42 }, "what goes: the bar's own color, paler")
		eq({ fast.from, fast.over, fast.ink, fast.pale }, { 0, nil, "var(--warn)", 68 }, "nothing stays: all of it goes, in the warning color")
		T.near(fast.to, 0.2 * 8, 1e-9, "the whole fill")
		eq(line.bars[3].going ~= nil, true, "every window with a pace")
		ok(has(render.line_paint(line), " 42%, var(--ou-track)) r g b)") and has(render.line_paint(line), " 68%, var(--ou-track)) r g b)"), "painted on the line, over the track")
	end)

	it("draws what is still to go after the fill with shares used", function()
		local _, data, render = setup(with({ ["omp-usage.metric"] = "used" }), paced())
		local line = drawn(data, render, nil)
		local fast, slow = line.bars[1].going, line.bars[2].going
		T.near(slow.from, 0.2 * 8, 1e-9, "from the fill's end")
		-- 40% of 48px is 19.2px
		T.near(slow.to, 19 / 6, 1e-9, "to what is used at the reset")
		eq({ slow.over, slow.pale }, { true, 42 }, "over the track")
		eq({ fast.to, fast.over, fast.ink, fast.pale }, { 8, true, "var(--warn)", 68 }, "out before the reset: to the bar's end")
	end)

	it("draws it on the card's meters and on a stacked line's bars and rings", function()
		local _, data, render = setup(ALWAYS, paced())
		local _, model, settings = drawn(data, render, nil)
		local rows = render.card(model, "hint", settings.card_rows)
		local on_card = goings(rows)
		eq({ on_card[1].from, on_card[1].to, on_card[1].ink }, { 0, 0.2, "var(--warn)" }, "the card's 5h")
		eq({ on_card[2].from, on_card[2].to, on_card[2].pale }, { 0.6, 0.8, 42 }, "the card's 7d")
		ok(has(render.card_css(rows), "r g b / 42%)"), "painted on the meter")

		local _, data2, render2 = setup(with({ ["omp-usage.place"] = "stack" }), paced())
		local stacked = drawn(data2, render2, nil)
		eq({ stacked.bars[2].boxed, stacked.bars[2].going ~= nil }, { true, true }, "a stacked line's bars")

		local _, data3, render3 = setup(with({ ["omp-usage.style"] = "blocks", ["omp-usage.place"] = "stack" }), paced())
		local blocks = drawn(data3, render3, nil)
		eq({ blocks.bars[2].blocks, blocks.bars[2].going ~= nil }, { true, true }, "a stacked line's Blocks")
		local _, data4, render4 = setup(with({ ["omp-usage.style"] = "arc", ["omp-usage.place"] = "stack" }), paced())
		local rings = drawn(data4, render4, nil).arcs
		eq({ rings[2].row, rings[2].at, rings[2].going ~= nil }, { 1, rings[1].at, true }, "a stacked line's rings, in one column")
	end)

	it("follows Show pace, and draws nothing for a window without a pace or one used up", function()
		local function marked(kv: { [string]: any }?, doc: any): { boolean }
			local _, data, render = setup(kv, doc)
			local line = drawn(data, render, nil)
			return { line.bars[1].going ~= nil, line.bars[2].going ~= nil }
		end
		eq(marked(nil, paced()), { true, false }, "When ahead: only the window running ahead")
		eq(marked({ ["omp-usage.pace"] = "off" }, paced()), { false, false }, "Off")
		eq(marked(ALWAYS, paced({ r5 = 0 })), { false, true }, "used up")
		eq(marked(ALWAYS, paced({ r5 = 0.9, in5 = 4.75 * F.H })), { false, true }, "too young for a pace")
	end)

	it("with Pace on bars off marks no bar and no meter, while the card still says the pace", function()
		local _, data, render = setup(with({ ["omp-usage.pace-bars"] = false }), paced())
		local line, model, settings = drawn(data, render, nil)
		for _, bar in line.bars do
			eq(bar.going, nil, "no bar")
		end
		local rows = render.card(model, "hint", settings.card_rows)
		eq(#goings(rows), 0, "no meter")
		local said = false
		for _, row in rows do
			said = said or has(row.text, "0.4× pace · ~60% left at reset")
		end
		ok(said, "the card's pace row")
		-- the line is the one Show pace Off draws, and turning it on redraws
		local _, data2, render2 = setup({ ["omp-usage.pace"] = "off" }, paced())
		eq(render.line_paint(line), render2.line_paint((drawn(data2, render2, nil))), "the line's paint")
		local _, data3, render3 = setup(ALWAYS, paced())
		local _, model3 = drawn(data3, render3, nil)
		ok(model.signature ~= model3.signature, "a change redraws")
	end)
end)

return true -- run.mjs checks it: the Luau CLI's `require` returns a file's compile error instead of raising it
