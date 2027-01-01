--!strict
-- data.luau end to end: the cache as the poll reads it, through `build_model` (what the line and card show) and
-- `alert_candidates` (what alerts may say), on the world's clock.
local T = require("./t")
local H = require("./harness")
local F = require("./fixtures")
local json = require("./json")

local describe, it, eq, ok = T.describe, T.it, T.eq, T.ok

local NOW = 1795400000000
local STATUS = "Claude 5h ███░░░░░ 33% left (1h 2m) · 7d ██████░░ 77% left (3d 4h)"

-- A world with data.luau loaded and `doc` read by its poll; `kv`: settings to store first.
local function setup(doc: any?, kv: { [string]: any }?): (any, any)
	local w = H.world({ now = NOW, kv = H.kv_store(kv) })
	local data = w:load("data")
	if doc ~= nil then
		w:write_cache(doc)
	end
	return data, w
end

local function model_of(data: any, dock: any): any
	return data.build_model(data.load_settings(), dock, data.read_cache(data.now_ms()))
end

local function shares_of(group: any): { [string]: string }
	local out: { [string]: string } = {}
	for _, window in group.windows do
		out[window.label] = tostring(window.pct) .. (if window.passed then "/reset" else "")
	end
	return out
end

describe("build_model, Current model", function()
	it("shows the cache's line for the model chip while it's fresh", function()
		local data = setup(F.doc(NOW, { observed = NOW - 60000 }))
		local model = model_of(data, F.dock("Opus 5.5", STATUS))
		eq(model.source, "model:Opus 5.5", "source")
		eq(#model.groups, 1, "one provider")
		eq(model.groups[1].label, "Claude", "label")
		eq(shares_of(model.groups[1]), { ["5h"] = "62", ["7d"] = "41", ["Fable 7d"] = "83" }, "the cache's numbers, not the status's")
		eq(model.groups[1].as_of, nil, "not dimmed")
	end)

	it("dims numbers observed over 10 minutes ago and says how old they are", function()
		local data = setup(F.doc(NOW, { observed = NOW - 11 * F.M }))
		local model = model_of(data, F.dock("Opus 5.5", STATUS))
		eq(model.source, "model:Opus 5.5", "still the cache's")
		eq(model.groups[1].as_of, "as of 11m ago", "age note")
	end)

	it("falls back to the status past 30 minutes, and comes back with fresh numbers", function()
		local data, w = setup(F.doc(NOW, { observed = NOW - 31 * F.M }))
		local model = model_of(data, F.dock("Opus 5.5", STATUS))
		eq(model.source, "status", "fallback")
		eq(shares_of(model.groups[1]), { ["5h"] = "33", ["7d"] = "77" }, "the status's numbers")
		w:write_cache(F.doc(w.epoch_ms, { observed = w.epoch_ms - 30000 }))
		local back = model_of(data, F.dock("Opus 5.5", STATUS))
		eq(back.source, "model:Opus 5.5", "recovered")
		eq(back.groups[1].as_of, nil, "fresh again")
	end)

	it("keeps the age of numbers the status says again, for that pane alone", function()
		local data = setup(F.doc(NOW, { observed = NOW - 45 * F.M }))
		local same = model_of(data, F.dock("Opus 5.5", F.line("Claude", F.claude(NOW), NOW)))
		eq({ same.source, same.groups[1].as_of }, { "status", "as of 45m ago" })
		local other = model_of(data, F.dock("Opus 5.5", STATUS, { remote = true }))
		eq({ other.source, other.groups[1].as_of }, { "status", nil }, "a pane over SSH says its own omp's")
	end)

	it("shows nothing past 30 minutes without a status to fall back to", function()
		local data = setup(F.doc(NOW, { observed = NOW - 31 * F.M }))
		local model = model_of(data, F.dock("Opus 5.5", nil))
		eq({ #model.groups, model.title }, { 0, "Status" })
	end)

	it("ignores the whole file once its writer has stopped for 30 minutes", function()
		local data = setup(F.doc(NOW, { written = NOW - 31 * F.M, observed = NOW - 31 * F.M }))
		eq(data.read_cache(data.now_ms()), nil, "no usable cache")
	end)

	it("never uses this machine's cache for a remote or WSL pane", function()
		local data = setup(F.doc(NOW, { observed = NOW - 60000 }))
		local model = model_of(data, F.dock("Opus 5.5", STATUS, { remote = true }))
		eq(model.source, "status")
	end)

	it("ignores an entry for another provider than the one the status names", function()
		local doc = F.doc(NOW, { observed = NOW - 60000 })
		doc.models["Opus 5.5"].provider = "openai"
		local data = setup(doc)
		eq(model_of(data, F.dock("Opus 5.5", STATUS)).source, "status")
	end)

	it("reads the chip as omp 19.4 can draw it: with its provider, as its id or `<id> (<name>)`, cut short", function()
		local doc = F.doc(NOW, { observed = NOW - 60000, chips = { "Opus 5.5", "Sonnet 5" } })
		doc.ids = { ["claude-opus-5-5"] = "Opus 5.5", ["claude-sonnet-5"] = "Sonnet 5" }
		local data = setup(doc)
		local function source(chip: string): string
			return model_of(data, F.dock(chip, STATUS)).source
		end
		eq(source("anthropic/Opus 5.5"), "model:anthropic/Opus 5.5", "showProvider")
		eq(source("claude-opus-5-5"), "model:claude-opus-5-5", "display: id")
		eq(source("claude-opus-5-5 (Opus 5.5)"), "model:claude-opus-5-5 (Opus 5.5)", "display: full")
		eq(source("anthropic/claude-opus-5-5 (Opus 5.5)"), "model:anthropic/claude-opus-5-5 (Opus 5.5)", "both")
		eq(source("Opus 5…"), "model:Opus 5…", "maxLength: the one name it starts")
		eq(source("anthropic/claude-op…"), "model:anthropic/claude-op…", "an id cut short, with its provider")
		eq(source("claude-…"), "status", "cut where two models start alike: neither")
		eq(source("anthropic/…"), "status", "cut right after its provider: says no model")
		eq(source("vendor/claude-op…"), "status", "an id with a `/` of its own: its tail isn't another model")
		eq(source("anthropic/Haiku 5"), "status", "a model the cache doesn't have")
	end)

	it("reads a chip with its provider as that provider's entry where two models share a name", function()
		local doc = F.doc(NOW, { observed = NOW - 60000 })
		doc.models["anthropic/Opus 5.5"] = doc.models["Opus 5.5"]
		doc.models["Opus 5.5"] = json.null
		local data = setup(doc)
		eq(model_of(data, F.dock("anthropic/Opus 5.5", STATUS)).source, "model:anthropic/Opus 5.5")
	end)

	it("reads a chip with its provider for a model a proxy's pool serves", function()
		local doc = F.doc(NOW, { observed = NOW - 60000 })
		doc.models["Opus 5.5"].provider = "cpa:pool:anthropic"
		local data = setup(doc)
		eq(model_of(data, F.dock("anthropic/Opus 5.5", nil)).source, "model:anthropic/Opus 5.5")
	end)

	it("reads `reset` once a window's reset time passes while the cache is read", function()
		local claude = F.claude(NOW, { inf = 20 * 1000 })
		local data, w = setup(F.doc(NOW, { claude = claude, observed = NOW - 1000 }))
		local before = model_of(data, F.dock("Opus 5.5", nil)).groups[1].windows[3]
		eq({ before.label, before.passed }, { "Fable 7d", nil }, "before")
		w:advance(25 * 1000)
		local after = model_of(data, F.dock("Opus 5.5", nil)).groups[1].windows[3]
		eq({ after.passed, data.pct_text(after), after.reset, after.pace }, { true, "reset", nil, nil }, "after")
	end)

	it("reads `reset` from a line the writer wrote after the reset passed", function()
		local claude = F.claude(NOW, { in5 = -5 * F.M })
		local data = setup(F.doc(NOW, { claude = claude }))
		local window = model_of(data, F.dock("Opus 5.5", nil)).groups[1].windows[1]
		eq({ window.label, window.passed, data.pct_text(window) }, { "5h", true, "reset" })
	end)

	it("keeps each reset time the cache states, however old the numbers get", function()
		local claude = F.claude(NOW)
		local at = claude[1].at
		local data, w = setup(F.doc(NOW, { claude = claude, observed = NOW }))
		local first = model_of(data, F.dock("Opus 5.5", nil)).groups[1].windows[1]
		w:advance(9 * F.M)
		-- the heartbeat rewrites the file with the same numbers: its countdowns are counted from the new write
		w:write_cache(F.doc(w.epoch_ms, { claude = F.claude(NOW), written = w.epoch_ms, observed = NOW }))
		local later = model_of(data, F.dock("Opus 5.5", nil)).groups[1].windows[1]
		eq({ first.resets_at, later.resets_at }, { at, at }, "the stated time both times")
		eq(later.reset, F.short(at - w.epoch_ms), "the countdown from now")
	end)

	-- omp states some resets from a countdown at fetch time: Claude's 7d and Fable 7d, the same reset, came as
	-- …27999873 and …28000246. Both read the same clock time and countdown, to the nearest minute.
	it("reads one reset stated a few hundred ms either side of a minute as one time and one countdown", function()
		local x = 1795428000000 -- a whole minute, 7h 46m 40s after NOW
		local claude = F.claude(NOW)
		claude[2].at = x - 127
		claude[3].at = x + 246
		local data, w = setup(F.doc(NOW, { claude = claude }))
		-- now 7h 46m 29.95s before x: unrounded, x - 127 counts down 7h 46m and x + 246 counts 7h 47m
		w:advance(10050)
		local windows: { [string]: any } = {}
		for _, window in model_of(data, F.dock("Opus 5.5", nil)).groups[1].windows do
			windows[window.label] = window
		end
		local week, fable = windows["7d"], windows["Fable 7d"]
		eq({ week.reset, fable.reset }, { "7h 46m", "7h 46m" }, "countdowns")
		local clock = data.clock_of(x, true)
		eq({ data.clock_of(week.resets_at, true), data.clock_of(fable.resets_at, true) }, { clock, clock }, "clock times")
		ok(data.clock_of(x - 60000, true) ~= clock, "a whole minute earlier still reads earlier")
	end)

	it("counts an old cache's countdowns from when it was written, not when it's read", function()
		local data, w = setup(F.doc(NOW, { v1 = true }))
		local first = model_of(data, F.dock("Opus 5.5", nil)).groups[1].windows[1]
		w:advance(8 * F.M)
		local later = model_of(data, F.dock("Opus 5.5", nil)).groups[1].windows[1]
		eq(first.resets_at, NOW + 2 * F.H, "written + countdown")
		eq(later.resets_at, first.resets_at, "8 minutes later")
	end)

	it("reads a first-version cache, fresh from its heartbeat", function()
		local data = setup(F.doc(NOW, { v1 = true }))
		local model = model_of(data, F.dock("Opus 5.5", STATUS))
		eq({ model.source, model.groups[1].as_of }, { "model:Opus 5.5", nil })
		eq(shares_of(model.groups[1]), { ["5h"] = "62", ["7d"] = "41", ["Fable 7d"] = "83" })
	end)

	it("reads Show pace from its three choices, and the on/off it was before while none is stored", function()
		local function stored(kv: { [string]: any }?): string
			local data = setup(nil, kv)
			return data.load_settings().pace
		end
		eq(stored(nil), "ahead", "nothing stored")
		eq(stored({ ["omp-usage.show-pace"] = true }), "ahead", "was on")
		eq(stored({ ["omp-usage.show-pace"] = false }), "off", "was off")
		eq(stored({ ["omp-usage.show-pace"] = false, ["omp-usage.pace"] = "always" }), "always", "a stored choice wins")
		eq(stored({ ["omp-usage.show-pace"] = false, ["omp-usage.pace"] = "ahead" }), "ahead", "also over an old off")
		eq(stored({ ["omp-usage.pace"] = "sometimes" }), "ahead", "an unknown choice")
	end)

	it("shows the pace Show pace asks for: of windows running ahead, of every window, or of none", function()
		-- 5h: 80% used with 3h of 5h gone (1.3×); 7d: 20% used with half of it gone (0.4×)
		local claude = F.claude(NOW, { r5 = 0.2, in5 = 2 * F.H, r7 = 0.8, in7 = 3.5 * F.D })
		local data, w = setup(F.doc(NOW, { claude = claude }))
		local function shown(): ({ [string]: { any } }, string)
			local model = model_of(data, F.dock("Opus 5.5", nil))
			local out: { [string]: { any } } = {}
			for _, window in model.groups[1].windows do
				out[window.label] = { data.pace_text(window.pace, window.remaining) }
			end
			return out, model.signature
		end
		local ahead, ahead_signature = shown()
		eq(ahead["5h"], { "1.3× pace · empty ~45m", true }, "ahead by default")
		eq(ahead["7d"], { nil, false }, "a window that lasts says nothing")
		eq(data.furthest_ahead(model_of(data, F.dock("Opus 5.5", nil))).label, "5h", "the window running ahead")

		w.kv.set(data.KV_PACE, "always")
		local always, always_signature = shown()
		eq(always["5h"], { "1.3× pace · empty ~45m", true }, "always: ahead still warns")
		eq(always["7d"], { "0.4× pace · ~60% left at reset", false }, "always: a window that lasts says so")
		eq(data.furthest_ahead(model_of(data, F.dock("Opus 5.5", nil))).label, "5h", "always: only a window running ahead")

		w.kv.set(data.KV_PACE, "off")
		local off, off_signature = shown()
		eq({ off["5h"], off["7d"], off["Fable 7d"] }, { { nil, false }, { nil, false }, { nil, false } }, "off")
		eq(data.furthest_ahead(model_of(data, F.dock("Opus 5.5", nil))), nil, "off: no window runs ahead")

		ok(ahead_signature ~= always_signature and always_signature ~= off_signature and ahead_signature ~= off_signature, "each choice has its own signature, so the line redraws")
	end)

	it("picks the window furthest ahead as its pace reads, then the soonest to run out", function()
		local function furthest(claude: any): any
			local data = setup(F.doc(NOW, { claude = claude }))
			return data.furthest_ahead(model_of(data, F.dock("Opus 5.5", nil)))
		end
		-- 5h at 1.3× (empty in 45m), 7d at 1.6×
		local far = furthest(F.claude(NOW, { r5 = 0.2, in5 = 2 * F.H, r7 = 0.2, in7 = 3.5 * F.D }))
		eq({ far.label, string.format("%.1f", far.pace.ratio) }, { "7d", "1.6" }, "the highest ratio")
		-- 5h at 1.30× (empty in ~51m), 7d at 1.34× (empty in ~1d 17h): both read 1.3×
		local tie = furthest(F.claude(NOW, { r5 = 0.22, in5 = 2 * F.H, r7 = 0.33, in7 = 3.5 * F.D }))
		eq({ tie.label, string.format("%.1f", tie.pace.ratio) }, { "5h", "1.3" }, "a tie: the soonest to run out")
		-- used up: nothing left to warn about
		eq(furthest(F.claude(NOW, { r5 = 0, in5 = 2 * F.H })), nil, "a window used up")
		eq(setup(F.doc(NOW)).furthest_ahead(nil), nil, "no model")
	end)

	it("changes the signature with Show pace even when no row changes", function()
		-- every window runs ahead, so When ahead and Always draw the same rows
		local claude = F.claude(NOW, { r5 = 0.2, in5 = 2 * F.H, r7 = 0.2, in7 = 3.5 * F.D, rf = 0.2, inf = 3.5 * F.D })
		local data, w = setup(F.doc(NOW, { claude = claude }))
		local ahead = model_of(data, F.dock("Opus 5.5", nil)).signature
		w.kv.set(data.KV_PACE, "always")
		ok(model_of(data, F.dock("Opus 5.5", nil)).signature ~= ahead, "the signature names the choice")
	end)
end)

describe("build_model, the cache file", function()
	it("reads the cache from the home directory", function()
		local _, w = setup(F.doc(NOW))
		eq(w.reads[1], "C:\\Users\\tester/.omp/cache/usage-remaining.json")
	end)

	it("keeps the last numbers and says so when the file grows over 1 MiB, warning once", function()
		local data, w = setup(F.doc(NOW))
		local big = json.encode(F.doc(w.epoch_ms))
		big = string.sub(big, 1, #big - 1) .. ',"padding":"' .. string.rep("x", 1100 * 1024) .. '"}'
		w:write_cache(big)
		w:advance(9000)
		local model = model_of(data, F.dock("Opus 5.5", nil))
		eq(model.others, { "usage cache too big to read (1.1 MB)" }, "the note")
		eq(#model.groups, 1, "the last numbers stay")
		eq(#w:warnings(), 1, "one warning")
		w:write_cache(F.doc(w.epoch_ms))
		eq(model_of(data, F.dock("Opus 5.5", nil)).others, {}, "a normal file again clears it")
	end)

	it("decodes a file that won't decode once, keeps the last numbers, and says it's unreadable", function()
		local data, w = setup(F.doc(NOW))
		eq(#model_of(data, F.dock("Opus 5.5", nil)).groups, 1, "the good file, decoded (the line's poll decodes what the cache poll read)")
		local decodes = 0
		local decode = w.tern.json.decode
		w.tern.json.decode = function(text: string): any
			decodes += 1
			return decode(text)
		end
		w:write_cache('{"generatedAt": 1, "models": {')
		model_of(data, F.dock("Opus 5.5", nil))
		w:advance(9000)
		local model = model_of(data, F.dock("Opus 5.5", nil))
		eq(decodes, 1, "decoded once")
		eq(model.others, { "usage cache unreadable" }, "the note")
		eq(#model.groups, 1, "the last numbers stay")
	end)

	-- A pool of accounts, two windows each, and `models` compact model entries, as the extension writes them.
	local function pool_doc(now: number, accounts: number, models: number, first: number?): any
		local windows: { any } = {}
		local names: { string } = {}
		for i = 1, accounts do
			local name = "team" .. i
			table.insert(names, name)
			local r = if i == 1 and first then first else 0.75
			table.insert(windows, F.win({ label = name .. " 5h", key = "5h", ms = 5 * F.H, r = r, at = now + F.H, account = name }))
			table.insert(windows, F.win({ label = name .. " 7d", key = "7d", ms = 7 * F.D, r = 0.75, at = now + F.D, account = name }))
		end
		local doc = F.doc(now, { claude = windows, resets = {} })
		doc.providers.anthropic.accounts = json.array(names)
		doc.models = {}
		for i = 1, models do
			doc.models["Opus " .. i] = { provider = "anthropic", observedAt = now }
		end
		return doc
	end

	it("reads a big pool's cache in a few ms, well inside a callback's 50", function()
		local w = H.world({ now = NOW, expose = { ["data.luau"] = { "parse_cache" } } })
		local data = w:load("data")
		for _, shape in { { 16, 76 }, { 32, 38 }, { 32, 76 }, { 64, 76 } } do
			local doc = pool_doc(NOW, shape[1], shape[2])
			local start = os.clock()
			local cache = data.__test.parse_cache(doc)
			local ms = (os.clock() - start) * 1000
			eq(#cache.providers[1].windows, 2 * shape[1], "every window")
			-- about 2 ms in Tern's VM for 32 accounts and 76 models (0.12.5: over 50 there, 41 ms with 38 models)
			ok(ms < 10, string.format("%d accounts, %d models: %.1f ms", shape[1], shape[2], ms))
		end
	end)

	-- tests/cache-size.test.mjs's pool: 32 Claude and 32 Codex seats with each seat's plan, tokens and cost as details
	-- (416 and 288 rows), and 220 models, written compact: each lists its provider's details, the same list.
	it("reads each detail list of a big pool's cache once, however many models list it", function()
		local w = H.world({ now = NOW, expose = { ["data.luau"] = { "parse_cache" } } })
		local data = w:load("data")
		local function seats(provider: string, keys: { string }, rows: number): ({ any }, { string }, { any })
			local windows, names, details = {}, {}, json.array({})
			for i = 1, 32 do
				local name = string.format("seat-%02d", i - 1)
				table.insert(names, name)
				for _, key in keys do
					table.insert(windows, F.win({ label = name .. " " .. key, key = key, ms = 5 * F.H, r = 0.5, at = NOW + F.H, account = name, provider = provider }))
				end
				table.insert(details, { text = "Plan: Pro 20x", kind = "plan", valueText = "Pro 20x", account = name })
				for j = 2, rows do
					local key = keys[(j % #keys) + 1]
					table.insert(details, { text = "Observed used: " .. j .. ".00M tokens", kind = "tokens-used", valueText = j .. ".00M tokens", account = name, window = name .. " " .. key })
				end
			end
			return windows, names, details
		end
		local claude, claude_names, claude_details = seats("anthropic", { "5h", "7d", "Fable 7d" }, 13)
		local codex, codex_names, codex_details = seats("openai-codex", { "5h", "7d" }, 9)
		local doc = F.doc(NOW, {
			claude = claude,
			resets = {},
			extra_providers = { ["openai-codex"] = F.provider("openai-codex", "Codex", codex, NOW, { accounts = codex_names, details = codex_details }) },
		})
		doc.providers.anthropic.accounts = json.array(claude_names)
		doc.providers.anthropic.details = claude_details
		doc.models = {}
		for i = 1, 220 do
			doc.models["model " .. i] = { provider = if i % 2 == 0 then "anthropic" else "openai-codex", observedAt = NOW }
		end
		-- decoded as Tern decodes the file: every model's details the one list its provider entry holds
		local start = os.clock()
		local cache = data.__test.parse_cache(doc)
		local ms = (os.clock() - start) * 1000
		eq(#cache.models["model 2"].details, 416, "a Claude model's details")
		eq(#cache.models["model 1"].details, 288, "a Codex model's details")
		eq(cache.models["model 220"].details[416].text, "Observed used: 13.00M tokens", "the last row")
		-- 0.12.7 read the list again for every model, 84,800 rows: over Tern's 50 ms with the decode
		ok(ms < 10, string.format("%.1f ms", ms))
	end)

	it("reads a cache text again when reading it was cut off, instead of keeping the older numbers", function()
		local data, w = setup(pool_doc(NOW, 16, 8, 0.58))
		local function team1(): number?
			for _, window in data.read_cache(data.now_ms()).providers[1].windows do
				if window.label == "team1 5h" then
					return window.pct
				end
			end
			return nil
		end
		eq(team1(), 58, "the first numbers")
		-- Tern stops a callback that runs over 50 ms wherever it is: here, partway into reading the new text
		local decode = w.tern.json.decode
		local cut = true
		w.tern.json.decode = function(text: string): any
			local doc = decode(text)
			if cut then
				cut = false
				return setmetatable({}, {
					__index = function(): any
						error("tern: timer exceeded 50 ms")
					end,
				})
			end
			return doc
		end
		w:write_cache(pool_doc(w.epoch_ms, 16, 8, 0.07))
		eq(pcall(data.read_cache, data.now_ms()), false, "the read cut off")
		eq(team1(), 58, "the older numbers until the file is read again")
		w:advance(3000)
		eq(team1(), 7, "the file still holds it: read again")
		eq(model_of(data, F.dock(nil, nil)).others, {}, "nothing wrong with the file")
	end)

	-- Tern pauses a plugin's timers after one runs over 50 ms; when they resume, the line's refresh runs before the
	-- file is read again. Trying the text that was cut off then runs over again, every time, and a newer, smaller file
	-- is never read (0.12.7).
	it("reads a newer file before trying a text whose reading was cut off again", function()
		local data, w = setup(pool_doc(NOW, 16, 8, 0.58))
		local function team1(): number?
			for _, window in data.read_cache(data.now_ms()).providers[1].windows do
				if window.label == "team1 5h" then
					return window.pct
				end
			end
			return nil
		end
		eq(team1(), 58, "the first numbers")
		local big = json.encode(pool_doc(w.epoch_ms, 16, 8, 0.07))
		local decode = w.tern.json.decode
		local tries = 0
		w.tern.json.decode = function(text: string): any
			local doc = decode(text)
			if text ~= big then
				return doc
			end
			tries += 1
			return setmetatable({}, {
				__index = function(): any
					error("tern: timer exceeded 50 ms")
				end,
			})
		end
		w:write_cache(big)
		eq(pcall(data.read_cache, data.now_ms()), false, "the read cut off")
		for _ = 1, 3 do
			eq(team1(), 58, "the older numbers meanwhile")
		end
		eq(tries, 1, "not tried again before the file is read again")
		w:write_cache(pool_doc(w.epoch_ms, 16, 8, 0.33))
		eq(team1(), 33, "the newer file, at the next refresh after the poll reads it")
		eq(tries, 1, "the text cut off never tried again")
	end)

	it("reads every 3 s while something shows the numbers, else every 15 s", function()
		local data, w = setup(nil)
		w:set_cache(F.doc(NOW))
		local watching = true
		data.set_watching(function(_cx: any): boolean
			return watching
		end)
		w:advance(30000)
		local busy = #w.reads
		watching = false
		table.clear(w.reads)
		w:advance(30000)
		ok(busy >= 9, "every 3 s: " .. busy .. " reads in 30 s")
		ok(#w.reads >= 1 and #w.reads <= 2, "every 15 s: " .. #w.reads .. " reads in 30 s")
	end)
end)

describe("build_model, providers", function()
	-- zai and zai-coding-plan both signed in: the extension labels them Zai and Zai-Coding, and keys a chip name both
	-- have (GLM-5) by provider, with the plain name null (left out here, as the decoder drops it).
	local function zai_doc(now: number): any
		local zai = { F.win({ label = "5h", ms = 5 * F.H, r = 0.72, at = now + F.H, provider = "zai" }), F.win({ label = "mo", key = "monthly", ms = 30 * F.D, r = 0.64, at = now + 12 * F.D, provider = "zai" }) }
		local coding = { F.win({ label = "5h", ms = 5 * F.H, r = 0.18, at = now + 4 * F.H, provider = "zai-coding-plan" }) }
		local doc = F.doc(now, {
			extra_providers = {
				zai = F.provider("zai", "Zai", zai, now),
				["zai-coding-plan"] = F.provider("zai-coding-plan", "Zai-Coding", coding, now),
			},
		})
		doc.models["zai/GLM-5"] = F.model("zai", "Zai", zai, now)
		doc.models["zai-coding-plan/GLM-5"] = F.model("zai-coding-plan", "Zai-Coding", coding, now)
		return doc
	end

	it("keeps Zai's and Zai Coding Plan's windows apart in All providers", function()
		local data = setup(zai_doc(NOW), { ["omp-usage.mode"] = "all" })
		local model = model_of(data, F.dock(nil, nil))
		local by: { [string]: any } = {}
		for _, group in model.groups do
			by[group.id] = group
		end
		eq({ by.zai.label, by["zai-coding-plan"].label }, { "Zai", "Zai-Coding" }, "labels")
		eq(shares_of(by.zai), { ["5h"] = "72", mo = "64" }, "Zai")
		eq(shares_of(by["zai-coding-plan"]), { ["5h"] = "18" }, "Zai-Coding")
	end)

	it("finds a shared chip name's entry by the provider its status names", function()
		local data = setup(zai_doc(NOW))
		local coding = model_of(data, F.dock("GLM-5", "Zai-Coding 5h █░░░░░░░ 18% left (4h)"))
		eq({ coding.source, coding.groups[1].id }, { "model:GLM-5", "zai-coding-plan" }, "Zai-Coding")
		local zai = model_of(data, F.dock("GLM-5", "Zai 5h ██████░░ 72% left (1h) · mo █████░░░ 64% left (12d)"))
		eq({ zai.groups[1].id, shares_of(zai.groups[1]) }, { "zai", { ["5h"] = "72", mo = "64" } }, "Zai")
	end)

	it("shows nothing, never the other provider's numbers, for a shared chip name without a status", function()
		local data = setup(zai_doc(NOW))
		eq(#model_of(data, F.dock("GLM-5", nil)).groups, 0)
	end)

	it("combined, names the accounts that have no current numbers", function()
		local now = NOW
		local alice = {
			F.win({ label = "alice 5h", key = "5h", ms = 5 * F.H, r = 0.55, at = now + 2 * F.H, account = "alice" }),
			F.win({ label = "alice 7d", key = "7d", ms = 7 * F.D, r = 0.38, at = now + 3 * F.D, account = "alice" }),
		}
		local doc = F.doc(now)
		doc.providers.anthropic = F.provider("anthropic", "Claude", alice, now, { accounts = { "alice", "bob" } })
		local data = setup(doc, { ["omp-usage.mode"] = "all", ["omp-usage.account"] = { anthropic = "\1combined" } })
		local group = model_of(data, F.dock(nil, nil)).groups[1]
		eq(group.details[1], { text = "1 of 2 accounts · no current numbers for bob", kind = "stale", whole = true }, "the note")
		eq(group.windows[1].label, "alice 5h", "a group of one keeps the account's name")
	end)

	it("redraws when only what a window covers changes", function()
		local now = NOW
		local function with_bob(bob_has_7d: boolean): any
			local ws = {
				F.win({ label = "alice 5h", key = "5h", ms = 5 * F.H, r = 0.55, at = now + 2 * F.H, account = "alice" }),
				F.win({ label = "alice 7d", key = "7d", ms = 7 * F.D, r = 0.38, at = now + 3 * F.D, account = "alice" }),
				F.win({ label = "bob 5h", key = "5h", ms = 5 * F.H, r = 0.55, at = now + 2 * F.H, account = "bob" }),
			}
			if bob_has_7d then
				table.insert(ws, F.win({ label = "bob 7d", key = "7d", ms = 7 * F.D, r = 0.38, at = now + 3 * F.D, account = "bob" }))
			end
			local doc = F.doc(now)
			doc.providers.anthropic = F.provider("anthropic", "Claude", ws, now, { accounts = { "alice", "bob" } })
			return doc
		end
		local data, w = setup(with_bob(false), { ["omp-usage.mode"] = "all", ["omp-usage.account"] = { anthropic = "\1combined" } })
		local a = model_of(data, F.dock(nil, nil))
		w:write_cache(with_bob(true))
		local b = model_of(data, F.dock(nil, nil))
		eq({ a.groups[1].windows[2].covers, b.groups[1].windows[2].covers }, { "1 of the 2 accounts", nil }, "covers")
		eq(a.groups[1].windows[2].pct, b.groups[1].windows[2].pct, "same share")
		ok(a.signature ~= b.signature, "the signature changes")
	end)
end)

describe("alert_candidates", function()
	-- the candidate for one window, by its id
	local function by_id(list: { any }, id: string): any
		for _, item in list do
			if item.id == id then
				return item
			end
		end
		return nil
	end

	it("lists each window that hasn't reset, by provider and label, with its share and stated reset time", function()
		local claude = F.claude(NOW, { r5 = 0.2 })
		local data = setup(F.doc(NOW, { claude = claude, resets = {} }))
		local list = data.alert_candidates(data.now_ms())
		eq(#list, 3, "every window, low or not")
		local five = by_id(list, "anthropic/5h")
		eq(
			{ five.kind, five.provider_label, five.label, five.remaining, five.resets_at, five.stated },
			{ "window", "Claude", "5h", 0.2, claude[1].at, true }
		)
		eq(by_id(list, "anthropic/7d").remaining, 0.41, "7d")
	end)

	it("lists a saved reset expiring within 3 days, not one further off or gone", function()
		local now = NOW
		local data = setup(F.doc(now, {
			resets = {
				{ expiresAt = now + 5 * F.H, count = 1, window = "7d" },
				{ expiresAt = now + 73 * F.H, count = 1, window = "7d" },
				{ expiresAt = now - F.H, count = 1, window = "7d" },
			},
		}))
		local saved: { any } = {}
		for _, item in data.alert_candidates(data.now_ms()) do
			if item.kind == "saved_reset_expiring" then
				table.insert(saved, item)
			end
		end
		eq(#saved, 1, "one")
		eq({ saved[1].id, saved[1].expires_at }, { "anthropic/7d@" .. tostring(now + 5 * F.H), now + 5 * F.H })
	end)

	it("leaves out numbers past 30 minutes old and windows whose reset has passed", function()
		local stale = setup(F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.05 }), observed = NOW - 31 * F.M, resets = {} }))
		eq(#stale.alert_candidates(stale.now_ms()), 0, "stale")
		local passed = setup(F.doc(NOW, { claude = F.claude(NOW, { r5 = 0.05, in5 = -F.M }), resets = {} }))
		local list = passed.alert_candidates(passed.now_ms())
		eq(by_id(list, "anthropic/5h"), nil, "passed")
		eq(#list, 2, "the others stay")
	end)

	-- omp states some resets to the millisecond from a countdown at fetch time (the real cache had Claude's Fable 7d at
	-- …27999873, 127 ms before a whole minute): the id leaves the reset time out, so one fetch's time on each side of
	-- a minute is the same window (alerts.luau tells the periods apart by `resets_at`).
	it("keeps a window's id when its stated reset time moves by less than a second across a minute", function()
		local claude = F.claude(NOW, { r5 = 0.2 })
		claude[1].at = 1795427999873
		local data, w = setup(F.doc(NOW, { claude = claude, resets = {} }))
		local first = by_id(data.alert_candidates(data.now_ms()), "anthropic/5h")
		local moved = F.claude(NOW, { r5 = 0.2 })
		moved[1].at = 1795428000250
		w:write_cache(F.doc(w.epoch_ms, { claude = moved, written = w.epoch_ms, resets = {} }))
		local again = by_id(data.alert_candidates(data.now_ms()), "anthropic/5h")
		eq({ first.resets_at, again.resets_at }, { 1795427999873, 1795428000250 }, "each fetch's reset time")
	end)

	it("lists a window without any reset time with no `resets_at`", function()
		local claude = F.claude(NOW, { r5 = 0.2 })
		claude[1].at = nil
		local data = setup(F.doc(NOW, { claude = claude, resets = {} }))
		local five = by_id(data.alert_candidates(data.now_ms()), "anthropic/5h")
		eq({ five.remaining, five.resets_at, five.stated }, { 0.2, nil, nil })
	end)
end)

-- The compact layout (usage-remaining.js `compactEntry`): a model entry names its provider and carries only what
-- differs from the provider's entry: `windows` as indexes into the provider's (0-based) or whole windows, `text` when
-- the line isn't the provider's label and the windows' pieces, `resets` and `details` the same way.
local function compact_doc(now: number): any
	local claude = F.claude(now)
	local doc = F.doc(now, { claude = claude })
	local base = json.array({})
	for _, w in claude do
		local item = F.cache_window(w)
		item.text = F.piece(w, now, nil)
		table.insert(base, item)
	end
	doc.providers.anthropic.windows = base
	local spark = F.win({ label = "Spark 5h", key = "5h", ms = 5 * F.H, r = 0.5, at = now + F.H, scope = "Spark" })
	local spark_item = F.cache_window(spark)
	spark_item.text = F.piece(spark, now, nil)
	doc.models = {
		["Opus 5.5"] = { provider = "anthropic" },
		["Haiku 5.5"] = { provider = "anthropic", windows = json.array({ 0, 1 }) },
		["Sonnet 5.5"] = { provider = "anthropic", windows = json.array({ 0, spark_item }) },
		["Broken 5"] = { provider = "anthropic", windows = json.array({ 0, 7 }) },
		["Orphan 5"] = { provider = "nowhere" },
	}
	return doc
end

describe("build_model, compact model entries", function()
	it("reads an entry that is its provider's view as the provider's line, saved resets and all", function()
		local data = setup(compact_doc(NOW))
		local model = model_of(data, F.dock("Opus 5.5", STATUS))
		eq(model.source, "model:Opus 5.5", "from the cache")
		eq(shares_of(model.groups[1]), { ["5h"] = "62", ["7d"] = "41", ["Fable 7d"] = "83" }, "windows")
		eq(#(model.groups[1].resets or {}), 1, "the provider's saved reset")
	end)

	it("reads windows by index into the provider's, and whole windows of its own", function()
		local data = setup(compact_doc(NOW))
		eq(shares_of(model_of(data, F.dock("Haiku 5.5", STATUS)).groups[1]), { ["5h"] = "62", ["7d"] = "41" }, "a subset")
		eq(shares_of(model_of(data, F.dock("Sonnet 5.5", STATUS)).groups[1]), { ["5h"] = "62", ["Spark 5h"] = "50" }, "its own window")
	end)

	it("treats an entry that doesn't resolve as missing: the status, never other numbers", function()
		local data = setup(compact_doc(NOW))
		eq(model_of(data, F.dock("Broken 5", STATUS)).source, "status", "an index the provider doesn't have")
		eq(model_of(data, F.dock("Orphan 5", STATUS)).source, "status", "a provider the file doesn't have")
	end)
end)

describe("build_model, what the cache can't vouch for", function()
	it("never lists this machine's providers for a remote or WSL pane", function()
		for _, mode in { "all", "selected" } do
			local data = setup(F.doc(NOW), { ["omp-usage.mode"] = mode, ["omp-usage.selected"] = { "anthropic" } })
			local model = model_of(data, F.dock("Opus 5.5", STATUS, { remote = true }))
			eq({ model.source, shares_of(model.groups[1]) }, { "status", { ["5h"] = "33", ["7d"] = "77" } }, mode)
		end
	end)

	it("drops the estimates of a window whose reset has passed, and keeps the others'", function()
		local function estimate(kind: string, window: string, value: string): any
			return { text = value .. " left", kind = kind, valueText = value, window = window }
		end
		local details = {
			estimate("tokens-estimate", "5h", "2.15M tokens"),
			estimate("cost-estimate", "5h", "USD 32.71"),
			estimate("tokens-estimate", "7d", "9.40M tokens"),
		}
		-- written 3 minutes ago, when the 5-hour window had 2 minutes to go
		local doc = F.doc(NOW, { claude = F.claude(NOW - 3 * F.M, { in5 = 2 * F.M }), written = NOW - 3 * F.M, observed = NOW - 3 * F.M })
		doc.providers.anthropic.details = json.array(details)
		doc.models["Opus 5.5"].details = json.array(details)
		for _, mode in { "current", "all" } do
			local data = setup(doc, { ["omp-usage.mode"] = mode })
			local group = model_of(data, F.dock("Opus 5.5", STATUS)).groups[1]
			local left: { string } = {}
			for _, detail in group.details do
				table.insert(left, detail.window .. " " .. detail.value)
			end
			eq({ shares_of(group)["5h"], left }, { "100/reset", { "7d 9.40M tokens" } }, mode)
		end
	end)

	it("doesn't count a saved reset that has expired since the line was written, nor its countdown", function()
		local function doc_with(resets: { any }, extra: string): any
			local doc = F.doc(NOW, { written = NOW - 12 * F.M, observed = NOW - 12 * F.M, resets = resets })
			for _, entry in { doc.providers.anthropic, doc.models["Opus 5.5"] } do
				entry.line = string.gsub(entry.line, "%(%+1%)", extra)
			end
			return doc
		end
		local gone = doc_with({ { expiresAt = NOW - 5 * F.M, count = 1, window = "7d" } }, "(!1 - 7m left)")
		local kept = doc_with({
			{ expiresAt = NOW - 5 * F.M, count = 1, window = "7d" },
			{ expiresAt = NOW + 2 * F.H, count = 1, window = "7d" },
		}, "(!2 - 7m left)")
		for _, mode in { "current", "all" } do
			local function seven(doc: any): any
				local data = setup(doc, { ["omp-usage.mode"] = mode })
				for _, window in model_of(data, F.dock("Opus 5.5", STATUS)).groups[1].windows do
					if window.label == "7d" then
						return { window.saved, window.expires }
					end
				end
				return nil
			end
			eq(seven(gone), {}, mode .. ": none left")
			eq(seven(kept), { 1, "2h" }, mode .. ": the one still ahead, counted from now")
		end
	end)

	it("lists a window only some models have in All providers and among the alerts", function()
		local data = setup(compact_doc(NOW), { ["omp-usage.mode"] = "all" })
		eq(shares_of(model_of(data, F.dock(nil, nil)).groups[1]), { ["5h"] = "62", ["7d"] = "41", ["Fable 7d"] = "83", ["Spark 5h"] = "50" }, "All")
		local spark = nil
		for _, item in data.alert_candidates(data.now_ms()) do
			if item.id == "anthropic/spark 5h" then
				spark = item
			end
		end
		eq(spark and spark.remaining, 0.5, "alerts")
	end)

	it("leaves a plain window an older model entry has out of its provider's", function()
		local doc = F.doc(NOW)
		local seats = {
			F.win({ label = "alice 5h", key = "5h", ms = 5 * F.H, r = 0.55, at = NOW + 2 * F.H, account = "alice" }),
			F.win({ label = "bob 5h", key = "5h", ms = 5 * F.H, r = 0.9, at = NOW + 2 * F.H, account = "bob" }),
		}
		doc.providers.anthropic = F.provider("anthropic", "Claude", seats, NOW, { accounts = { "alice", "bob" } })
		local data = setup(doc, { ["omp-usage.mode"] = "all" })
		eq(shares_of(model_of(data, F.dock(nil, nil)).groups[1]), { ["alice 5h"] = "55", ["bob 5h"] = "90" })
	end)

	it("reads windows in omp's status whatever their ids, as 0.12.5 did", function()
		local id = "cpa:proxy:openai-codex"
		-- a cache that has never heard of them (gone stale, another computer's) and none at all
		for name, doc in { ["a stale cache without them"] = F.doc(NOW, { observed = NOW - 31 * F.M }), ["no cache"] = false } do
			for _, case in {
				{ "Codex@proxy Burst_Pool ██████░░ 63% left (1h) · Primary ░░░░░░░░ 4% left (2h)", { Burst_Pool = "63", Primary = "4" } },
				{ "Codex@proxy 2w ██████░░ 63% left (1h) · 1H ░░░░░░░░ 4% left (2h)", { ["2w"] = "63", ["1H"] = "4" } },
				-- a numbered id's reset reads as the length it names, as in 0.12.5, alone too
				{ "Codex@proxy 2w reset · 2h ██████░░ 74% left (2h)", { ["2w"] = "100/reset", ["2h"] = "74" } },
				{ "Codex@proxy 1H reset · 2w reset", { ["1H"] = "100/reset", ["2w"] = "100/reset" } },
			} do
				local status = case[1]
				for _, others in { true, false } do
					local data = setup(doc or nil, { ["omp-usage.line-parts"] = { others = others } })
					local dock = F.dock("GPT-6 Luna", status, { hide = { "hook-0" }, texts = { ["hook-0"] = status } })
					local model = model_of(data, dock)
					local where = name .. ", " .. status .. (if others then "" else ", Other statuses off")
					eq({ model.others, model.groups[1] and shares_of(model.groups[1]) }, { {}, case[2] }, where)
					eq(data.redrawn_facts(dock, data.load_settings(), model), { "hook-0" }, where .. ": the line has it")
				end
			end
		end
		-- a fresh cache the older extension wrote, whose first window has reset: `2w reset`, from its own line
		local week = F.win({ label = "2w", key = "2w", r = 0.63, at = NOW - F.M, provider = id })
		local hours = F.win({ label = "2h", key = "2h", ms = 2 * F.H, r = 0.04, at = NOW + 2 * F.H, provider = id })
		local doc = F.doc(NOW, { extra_providers = { [id] = F.provider(id, "Codex@proxy", { week, hours }, NOW) } })
		doc.models["GPT-6 Luna"] = F.model(id, "Codex@proxy", { week, hours }, NOW)
		local model = model_of(setup(doc), F.dock("GPT-6 Luna", "Codex@proxy 2w reset · 2h ░░░░░░░░ 4% left (2h)"))
		eq({ model.source, model.others, shares_of(model.groups[1]) }, { "model:GPT-6 Luna", {}, { ["2w"] = "100/reset", ["2h"] = "4" } })
	end)

	it("shows a window its source names only by its role (CPA's `primary`, of no known length) everywhere", function()
		local cpa = "cpa:proxy:openai-codex"
		local week = F.win({ label = "7d", key = "7d", ms = 7 * F.D, r = 0.82, at = NOW + 2 * F.D, provider = cpa })
		local primary = F.win({ label = "primary", key = "primary", r = 0.04, at = NOW + F.H, provider = cpa })
		local doc = F.doc(NOW, { extra_providers = { [cpa] = F.provider(cpa, "Codex@proxy", { week, primary }, NOW) } })
		local data = setup(doc, { ["omp-usage.mode"] = "all" })
		local codex = nil
		for _, group in model_of(data, F.dock(nil, nil)).groups do
			if group.id == cpa then
				codex = group
			end
		end
		eq(codex and shares_of(codex), { ["7d"] = "82", primary = "4" }, "All")
		local found = nil
		for _, candidate in data.alert_candidates(data.now_ms()) do
			if candidate.id == cpa .. "/primary" then
				found = candidate
			end
		end
		eq(found and found.remaining, 0.04, "alerts")
		-- omp's status, once the cache's numbers are too old to show: the extension's meter makes an id a span there
		local status = "Codex@proxy 7d ███████░ 82% left (2d 12h) · primary ░░░░░░░░ 4% left (1h)"
		local stale = F.doc(NOW, { observed = NOW - 31 * F.M, extra_providers = { [cpa] = F.provider(cpa, "Codex@proxy", { week, primary }, NOW - 31 * F.M) } })
		local model = model_of(setup(stale), F.dock("GPT-6 Luna", status))
		eq({ model.others, shares_of(model.groups[1]) }, { {}, { ["7d"] = "82", primary = "4" } }, "omp's status")
		-- and so it is with no cache at all, or one that has never heard of it (a remote or WSL pane's)
		for name, doc in { ["no cache"] = false, ["a cache without it"] = F.doc(NOW, { observed = NOW - 31 * F.M }), ["a fresh one without it"] = F.doc(NOW) } do
			local unknown = model_of(setup(doc or nil), F.dock("GPT-6 Luna", status))
			eq({ unknown.others, shares_of(unknown.groups[1]) }, { {}, { ["7d"] = "82", primary = "4" } }, name)
		end
		local remote = F.dock("GPT-6 Luna", "Codex@proxy primary ░░░░░░░░ 4% left (1h)")
		remote.remote = true
		local data = setup(F.doc(NOW))
		for _, mode in { "current", "all", "selected" } do
			data.store.set("omp-usage.mode", mode)
			local seen = model_of(data, remote)
			eq({ seen.others, seen.groups[1] and shares_of(seen.groups[1]) }, { {}, { primary = "4" } }, "a remote pane's, " .. mode)
		end
	end)

	it("counts down and alerts on the saved resets of a window only some models have", function()
		local doc = F.doc(NOW)
		local opus = F.win({ label = "Opus 7d", key = "7d", ms = 7 * F.D, r = 0.51, at = NOW + F.D, scope = "Opus", saved = 2 })
		local item = F.cache_window(opus)
		item.text = F.piece(opus, NOW)
		doc.providers.anthropic.modelWindows = json.array({ item })
		table.insert(doc.providers.anthropic.resets, { expiresAt = NOW + F.M, count = 1, window = "Opus 7d" })
		table.insert(doc.providers.anthropic.resets, { expiresAt = NOW + 23 * F.H, count = 1, window = "Opus 7d" })
		local data, w = setup(doc, { ["omp-usage.mode"] = "all" })
		w:advance(3 * F.M)
		local window = nil
		for _, candidate in model_of(data, F.dock(nil, nil)).groups[1].windows do
			if candidate.label == "Opus 7d" then
				window = candidate
			end
		end
		eq({ window and window.saved, window and window.expires }, { 1, "22h 57m" }, "All: the one still ahead")
		local alerts: { number } = {}
		for _, candidate in data.alert_candidates(data.now_ms()) do
			if candidate.kind == "saved_reset_expiring" and candidate.label == "Opus 7d" then
				table.insert(alerts, candidate.expires_at)
			end
		end
		eq(alerts, { NOW + 23 * F.H }, "alerts: the one still ahead")
	end)

	it("lists a window only some models have from its provider's entry, whatever models the cache has", function()
		local doc = F.doc(NOW)
		local spark = F.win({ label = "Spark 5h", key = "5h", ms = 5 * F.H, r = 0.03, at = NOW + F.H, scope = "Spark" })
		local item = F.cache_window(spark)
		item.text = F.piece(spark, NOW)
		doc.providers.anthropic.modelWindows = json.array({ item })
		local data = setup(doc, { ["omp-usage.mode"] = "all" })
		eq(shares_of(model_of(data, F.dock(nil, nil)).groups[1])["Spark 5h"], "3", "All")
		local found = nil
		for _, candidate in data.alert_candidates(data.now_ms()) do
			if candidate.id == "anthropic/spark 5h" then
				found = candidate
			end
		end
		eq({ found and found.remaining, found and found.stated }, { 0.03, true }, "alerts, with its stated reset")
	end)

	it("reads an account named fable's weekly window as a general one, and Fable 7d as Fable's", function()
		local seats = {
			F.win({ label = "fable 7d", key = "7d", ms = 7 * F.D, r = 0.37, at = NOW + 3 * F.D, account = "fable", saved = 1 }),
			F.win({ label = "fable Fable 7d", key = "7d", ms = 7 * F.D, r = 0.5, at = NOW + 3 * F.D, account = "fable", scope = "Fable", saved = 1 }),
			F.win({ label = "bob 7d", key = "7d", ms = 7 * F.D, r = 0.37, at = NOW + 3 * F.D, account = "bob", saved = 1 }),
		}
		local doc = F.doc(NOW)
		doc.providers.anthropic = F.provider("anthropic", "Claude", seats, NOW, { accounts = { "fable", "bob" }, resets = {} })
		local data = setup(doc, { ["omp-usage.mode"] = "all" })
		local fable: { [string]: boolean } = {}
		for _, window in model_of(data, F.dock(nil, nil)).groups[1].windows do
			fable[window.label] = data.is_fable("anthropic", window)
		end
		eq(fable, { ["fable 7d"] = false, ["fable Fable 7d"] = true, ["bob 7d"] = false })
	end)

	it("never names this machine's accounts for a remote pane's combined line", function()
		local seats = {
			F.win({ label = "local-one 5h", key = "5h", ms = 5 * F.H, r = 0.62, at = NOW + 3 * F.H, account = "local-one" }),
			F.win({ label = "local-two 5h", key = "5h", ms = 5 * F.H, r = 0.4, at = NOW + 3 * F.H, account = "local-two" }),
		}
		local doc = F.doc(NOW)
		doc.providers.anthropic = F.provider("anthropic", "Claude", seats, NOW, { accounts = { "local-one", "local-two" } })
		for _, mode in { "current", "all", "selected" } do
			local data = setup(doc, { ["omp-usage.mode"] = mode, ["omp-usage.selected"] = { "anthropic" }, ["omp-usage.account"] = { anthropic = "\1combined" } })
			local model = model_of(data, F.dock("Opus 5.5", "Claude 5h ██░░░░░░ 33% left (1h 2m)", { remote = true }))
			eq({ shares_of(model.groups[1]), #model.groups[1].details }, { { ["5h"] = "33" }, 0 }, mode .. ": the remote share, no local note")
			eq(#model_of(data, F.dock("Opus 5.5", nil, { remote = true })).groups, 0, mode .. ": an empty remote status draws nothing")
		end
	end)

	it("says nothing is missing for an account whose windows are all hidden", function()
		local seats = {
			F.win({ label = "alice 5h", key = "5h", ms = 5 * F.H, r = 0.55, at = NOW + 2 * F.H, account = "alice" }),
			F.win({ label = "alice 7d", key = "7d", ms = 7 * F.D, r = 0.38, at = NOW + 3 * F.D, account = "alice" }),
			F.win({ label = "bob 5h", key = "5h", ms = 5 * F.H, r = 0.9, at = NOW + 2 * F.H, account = "bob" }),
		}
		local doc = F.doc(NOW)
		doc.providers.anthropic = F.provider("anthropic", "Claude", seats, NOW, { accounts = { "alice", "bob" } })
		local data = setup(doc, {
			["omp-usage.mode"] = "all",
			["omp-usage.account"] = { anthropic = "\1combined" },
			["omp-usage.hidden"] = { anthropic = { "alice 5h", "alice 7d" } },
		})
		local group = model_of(data, F.dock(nil, nil)).groups[1]
		eq({ #group.details, group.windows[1].label }, { 0, "bob 5h" })
	end)
end)

describe("the 0.7.10 reader (copies that haven't updated) on today's cache", function()
	local function released(doc: any): any
		if not H.has_source("v0.7.10/data.luau") then
			T.skip("needs git and commit 24208a0")
		end
		local w = H.world({ now = NOW, release = "v0.7.10" })
		local data = w:load("data")
		w:write_cache(doc)
		return data
	end

	it("falls back to the status for compact entries, never showing other numbers", function()
		local data = released(compact_doc(NOW))
		for _, chip in { "Opus 5.5", "Haiku 5.5", "Sonnet 5.5" } do
			local model = model_of(data, F.dock(chip, STATUS))
			eq({ model.source, shares_of(model.groups[1]) }, { "status", { ["5h"] = "33", ["7d"] = "77" } }, chip)
		end
	end)

	it("still reads whole schema-2 entries", function()
		local data = released(F.doc(NOW))
		local model = model_of(data, F.dock("Opus 5.5", STATUS))
		eq({ model.source, shares_of(model.groups[1]) }, { "model:Opus 5.5", { ["5h"] = "62", ["7d"] = "41", ["Fable 7d"] = "83" } })
	end)
end)

return true -- run.mjs checks it: the Luau CLI's `require` returns a file's compile error instead of raising it
