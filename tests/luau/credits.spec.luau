--!strict
-- The Credits setting: which of an account's windows what it can still spend stands in for, how amounts read on the
-- line and in the card, when they warn or go stale, and the file that has the omp extension read a Codex balance.
local T = require("./t")
local H = require("./harness")
local F = require("./fixtures")

local describe, it, eq, ok = T.describe, T.it, T.eq, T.ok

local NOW = 1795400000000
local KV = "omp-usage.credits"

-- The line's text with its no-break spaces as spaces, no word joiners, and the coins' two blanks and the space after
-- them as ` $$ `-less text: `7D    48,200 credits` is a label, a space, the coins' blanks, a space and the amount.
local function plain(s: string): string
	return (string.gsub(string.gsub(s, "\194\160", " "), "\226\129\160", ""))
end

local function codex(o: any): { any }
	local list = {
		F.win({ label = "5h", key = "5h", ms = 5 * F.H, r = o.r5 or 0.91, at = NOW + (o.in5 or 3 * F.H), provider = "openai-codex" }),
		F.win({ label = "7d", key = "7d", ms = 7 * F.D, r = o.r7 or 0.58, at = NOW + 3 * F.D + 19 * F.H, saved = 1, provider = "openai-codex" }),
	}
	if o.spark then
		table.insert(list, F.win({ label = "Spark 5h", key = "5h", ms = 5 * F.H, r = o.spark, at = NOW + 2 * F.H, provider = "openai-codex", scope = "Spark" }))
	end
	return list
end

local BALANCE = { left = 48200, general = true, observedAt = NOW }
local function money(left: number?, used: number, cap: number?, more: any?): any
	local wallet: any = { left = left, used = used, cap = cap, currency = "USD", observedAt = NOW }
	for key, value in more or {} do
		wallet[key] = value
	end
	return wallet
end

-- Codex (`codex`'s options) and Claude (`claude`'s) with what each can spend.
local function doc(o: any): any
	local d = F.doc(NOW, { claude = F.claude(NOW, o.claude), extra_providers = {
		["openai-codex"] = F.provider("openai-codex", "Codex", codex(o.codex or {}), NOW, { wallets = o.balance and { o.balance } or nil }),
	} })
	d.providers.anthropic.wallets = o.money and { o.money } or nil
	return d
end

local function setup(kv: { [string]: any }, cache: any): (any, any, any)
	local w = H.world({ now = NOW, kv = H.kv_store(kv) })
	w.tern.runtime.os = "ios"
	local render, data = w:load("render"), w:load("data")
	w:write_cache(cache)
	return w, data, render
end

local function drawn(data: any, render: any): (any, any, any)
	local settings = data.load_settings()
	local model = data.build_model(settings, F.dock("Opus 5.5", nil), data.read_cache(data.now_ms()))
	return render.line_of(model, settings), model, settings
end

local CODEX = { ["omp-usage.mode"] = "selected", ["omp-usage.selected"] = { "openai-codex" } }
local CLAUDE = { ["omp-usage.mode"] = "selected", ["omp-usage.selected"] = { "anthropic" } }
local BOTH = { ["omp-usage.mode"] = "all", ["omp-usage.order"] = { "anthropic", "openai-codex" } }
local function with(base: any, credits: string?, more: any?): any
	local out = table.clone(base)
	out[KV] = credits
	for key, value in more or {} do
		out[key] = value
	end
	return out
end

local function text_of(kv: any, cache: any): string
	local _, data, render = setup(kv, cache)
	return plain(drawn(data, render).text)
end

-- The card's rows as `text|right`.
local function card_of(kv: any, cache: any): ({ string }, { any })
	local _, data, render = setup(kv, cache)
	local _, model, settings = drawn(data, render)
	local said: { string } = {}
	local rows = render.card(model, "hint", settings.card_rows)
	for _, row in rows do
		table.insert(said, plain(row.text) .. (if row.right then "|" .. plain(row.right) else ""))
	end
	return said, rows
end

describe("Credits, which windows they stand for", function()
	it("changes nothing while it is off, unset or not a choice", function()
		local bare = doc({ codex = { r7 = 0 } })
		local cache = doc({ codex = { r7 = 0 }, balance = BALANCE })
		for _, value in { "off", "nonsense" } :: { string? } do
			eq(text_of(with(CODEX, value), cache), text_of(CODEX, bare), "the line")
			eq(card_of(with(CODEX, value), cache), card_of(CODEX, bare), "the card")
		end
		eq(text_of(CODEX, cache), text_of(CODEX, bare), "unset")
	end)

	it("takes a used-up window's bar and share, and keeps its label, countdown and saved resets", function()
		eq(text_of(with(CODEX, "empty"), doc({ codex = { r7 = 0 }, balance = BALANCE })),
			"Codex  5H ━━━━━━━━ 91% left  3h · 7D    48,200 credits  3d 19h  +1")
	end)

	it("waits until a window reads 0%: not at <1%, nor once its reset has passed", function()
		local bare = doc({ codex = { r7 = 0.004 } })
		eq(text_of(with(CODEX, "empty"), doc({ codex = { r7 = 0.004 }, balance = BALANCE })), text_of(CODEX, bare), "<1%")
		local cache = doc({ codex = { r5 = 0, in5 = -F.M }, balance = BALANCE })
		T.matches(text_of(with(CODEX, "empty"), cache), "^Codex  5H reset · 7D ━", "passed")
	end)

	it("follows Shares on Used the same way: 100% used", function()
		eq(text_of(with(CODEX, "empty", { ["omp-usage.metric"] = "used" }), doc({ codex = { r7 = 0 }, balance = BALANCE })),
			"Codex  5H ━━━━━━━━ 9% used  3h · 7D    48,200 credits  3d 19h  +1")
	end)

	it("says the amount once: a second used-up window has the coins alone, with its own countdown", function()
		eq(text_of(with(CODEX, "empty"), doc({ codex = { r5 = 0, r7 = 0 }, balance = BALANCE })),
			"Codex  5H    48,200 credits  3h · 7D     3d 19h  +1")
	end)

	it("on Always, shows the amount instead of the account's windows, but keeps one that has run out", function()
		eq(text_of(with(CODEX, "always"), doc({ balance = BALANCE })), "Codex     48,200 credits", "none used up")
		eq(text_of(with(CODEX, "always"), doc({ codex = { r7 = 0 }, balance = BALANCE })), "Codex  7D    48,200 credits  3d 19h  +1", "one used up")
	end)

	it("leaves an account with nothing to spend as it is", function()
		local bare = doc({ codex = { r7 = 0 } })
		eq(text_of(with(CODEX, "always"), bare), text_of(CODEX, bare))
	end)

	it("keeps the windows Codex's balance doesn't pay for (Spark)", function()
		T.matches(text_of(with(CODEX, "empty"), doc({ codex = { spark = 0 }, balance = BALANCE })), "SPARK 5H ━━━━━━━━ 0%% left", "Spark alone")
		T.matches(text_of(with(CODEX, "always"), doc({ codex = { spark = 0 }, balance = BALANCE })), "^Codex     48,200 credits · SPARK 5H ━━━━━━━━ 0%% left", "Always")
	end)

	it("says Claude's extra usage once: its own window goes while the money shows", function()
		local function cache(r5: number): any
			local d = doc({ claude = { r5 = r5 }, money = money(87.6, 12.4, 100, { window = "extra" }) })
			local windows = F.claude(NOW, { r5 = r5 })
			table.insert(windows, F.win({ label = "extra", key = "extra", r = 0.876 }))
			d.providers.anthropic.line = F.line("Claude", windows, NOW)
			return d
		end
		T.matches(text_of(with(CLAUDE, "empty"), cache(0.62)), "EXTRA ━━━━━━━━ 87%% left$", "nothing used up: as ever")
		local line = text_of(with(CLAUDE, "empty"), cache(0))
		T.matches(line, "^Claude  5H    %$87%.60 left  2h · 7D ━", "used up")
		ok(not string.find(line, "EXTRA", 1, true), "without its window")
		local said = card_of(with(CLAUDE, "empty"), cache(0))
		ok(table.find(said, "   Pay-per-use|$87.60 left") ~= nil, "a row in the card: " .. table.concat(said, " / "))
		eq(table.find(said, "extra window|87% left"), nil, "in the place of the window's")
	end)

	it("goes by account: each its own amount, none for accounts combined", function()
		local accounts = { "alice", "bob" }
		local function win(name: string, r: number): any
			return F.win({ label = name .. " 7d", key = "7d", ms = 7 * F.D, r = r, at = NOW + F.D, provider = "openai-codex", account = name })
		end
		local d = doc({})
		d.providers["openai-codex"] = F.provider("openai-codex", "Codex", { win("alice", 0), win("bob", 0) }, NOW, {
			accounts = accounts,
			wallets = { { account = "bob", left = 40, general = true, observedAt = NOW } },
		})
		eq(text_of(with(CODEX, "empty"), d), "Codex alice  7D ━━━━━━━━ 0% left  1d · bob  7D    40 credits  1d", "all accounts")
		eq(text_of(with(CODEX, "always"), d), "Codex alice  7D ━━━━━━━━ 0% left  1d · bob  7D    40 credits  1d", "Always")
		eq(text_of(with(CODEX, "empty", { ["omp-usage.account"] = { ["openai-codex"] = "bob" } }), d), "Codex bob  7D    40 credits  1d", "bob picked")
		T.matches(text_of(with(CODEX, "always", { ["omp-usage.account"] = { ["openai-codex"] = "\1combined" } }), d), "^Codex 2 accounts  7D ━━━━━━━━ 0%% left", "combined")
	end)

	it("keeps an account named when Always leaves out its first window", function()
		local d = doc({})
		local function win(name: string, label: string, r: number): any
			return F.win({ label = name .. " " .. label, key = label, ms = 5 * F.H, r = r, at = NOW + F.D, provider = "openai-codex", account = name })
		end
		d.providers["openai-codex"] = F.provider("openai-codex", "Codex", { win("alice", "5h", 0.5), win("bob", "5h", 0.5), win("bob", "7d", 0) }, NOW, {
			accounts = { "alice", "bob" },
			wallets = { { account = "bob", left = 40, general = true, observedAt = NOW } },
		})
		T.matches(text_of(with(CODEX, "always"), d), " · bob  7D    40 credits", "bob's 5h left out")
	end)

	it("stands in for `details` where a provider reports no windows", function()
		local d = doc({})
		d.providers["openai-codex"] = F.provider("openai-codex", "Codex", {}, NOW, { details = { { text = "No usage windows reported right now" } }, wallets = { BALANCE } })
		d.providers["openai-codex"].line = "Codex quota details"
		eq(text_of(with(CODEX, "empty"), d), "Codex     48,200 credits")
		eq(text_of(CODEX, d), "Codex details", "off")
	end)

	it("shows for the model you're on, in Current model", function()
		T.matches(text_of({ [KV] = "empty" }, doc({ claude = { r5 = 0 }, money = money(87.6, 12.4, 100) })), "^Claude  5H    %$87%.60 left  2h · ")
	end)
end)

describe("Credits, how amounts read", function()
	local function said(wallet: any, used: boolean?, brief: boolean?, bare: boolean?): string
		local credits = H.world({ now = NOW }):load("credits")
		local parsed = credits.parse({ wallet })[1]
		local s = credits.say(parsed, used == true, brief == true, bare == true)
		return plain(s.amount .. (if s.word ~= "" then " " .. s.word else ""))
	end

	it("never says there is more left than there is, nor less spent", function()
		eq({ said({ left = 48249 }), said({ left = 48249 }, false, true, true) }, { "48,249 credits", "48.2K" })
		eq({ said({ left = 999999.9 }), said({ left = 999999 }, false, true, true) }, { "999,999 credits", "999K" })
		eq({ said({ left = 1250000 }), said({ left = 1259999 }) }, { "1.25M credits", "1.25M credits" })
		eq({ said({ left = 0.4 }), said({ left = 250 }) }, { "<1 credits", "250 credits" })
		eq(said(money(87.6789, 12.3211, 100)), "$87.67 left")
		eq(said(money(87.6789, 12.3211, 100), true), "$12.33 spent")
		eq(said(money(nil, 1234.5), false, true), "$1,235 spent")
		eq({ said(money(0.4, 99.6, 100)), said(money(0.004, 99.996, 100)) }, { "$0.40 left", "<$0.01 left" })
	end)

	it("says what's spent of a cap with Shares on Used, and what's left of a balance either way", function()
		eq({ said(money(87.6, 12.4, 100)), said(money(87.6, 12.4, 100), true) }, { "$87.60 left", "$12.40 spent" })
		eq({ said({ left = 250 }), said({ left = 250 }, true) }, { "250 credits", "250 credits" })
		eq(said(money(nil, 12.4)), "$12.40 spent", "no cap")
	end)

	it("says which side of its cap a number of credits is on, as money does", function()
		local overage = { left = 9987.5, used = 12.5, cap = 10000 }
		eq({ said(overage), said(overage, true) }, { "9,987 credits left", "13 credits spent" })
		eq({ said(overage, false, true, true), said(overage, true, true, true) }, { "9.98K", "13 spent" }, "with several providers")
	end)

	it("names other currencies, and credits without end", function()
		eq(said(money(nil, 12.4, nil, { currency = "EUR" })), "€12.40 spent")
		eq(said(money(1234.5, 0, 2000, { currency = "CHF" })), "1,234.50 CHF left")
		eq({ said({ unlimited = true }), said({ unlimited = true }, false, true, true) }, { "unlimited credits", "∞" })
	end)

	it("drops the word after what's left in Compact and with several providers, never `spent`", function()
		local cache = doc({ claude = { r5 = 0 }, codex = { r7 = 0 }, balance = BALANCE, money = money(87.6, 12.4, 100) })
		eq(text_of(with(CODEX, "empty", { ["omp-usage.style"] = "compact" }), cache), "Codex  5H 91%  3h · 7D    48,200  3d 19h  +1")
		T.matches(text_of(with(BOTH, "empty"), cache), "^Claude  5H    %$87%.60  7D ━.* · Codex  5H ━━━━━━ 91%%  7D    48%.2K %+1$")
		T.matches(text_of(with(BOTH, "empty", { ["omp-usage.metric"] = "used" }), cache), "^Claude  5H    %$12%.40 spent  7D ━")
	end)

	it("keeps the amount in a pane too narrow for the rest of the window", function()
		local _, data, render = setup(with(CODEX, "empty"), doc({ codex = { r5 = 0 }, balance = BALANCE }))
		local line = drawn(data, render)
		T.matches(plain(line.short.text), "^5H    48%.2K")
	end)

	it("lines up a stacked line's columns under a longer amount, and folds nothing into its lowest", function()
		local rows = string.split(text_of(with(BOTH, "empty", { ["omp-usage.place"] = "stack", ["omp-usage.hidden"] = { anthropic = { "fable 7d" } } }),
			doc({ claude = { r5 = 0 }, codex = { r7 = 0 }, balance = BALANCE, money = money(87.6, 12.4, 100) })), "\n")
		eq(#rows, 4, table.concat(rows, " / "))
		T.matches(rows[1], "^Claude  5H    %$87%.60 left     2h$")
		T.matches(rows[4], "       7D    48,200 credits  3d 19h  %+1$")
		eq(string.find(rows[1], "2h", 1, true), string.find(rows[4], "3d 19h", 1, true), "the countdowns' column")
	end)
end)

describe("Credits, in the card", function()
	it("keeps every window and adds the amount under them", function()
		local said, rows = card_of(with(CODEX, "empty"), doc({ codex = { r7 = 0 }, balance = BALANCE }))
		ok(table.find(said, "Weekly window|0% left") ~= nil, "the used-up window: " .. table.concat(said, " / "))
		local at = table.find(said, "   Credits|48,200") :: number
		ok(at ~= nil and at > (table.find(said, "Weekly window|0% left") :: number), "the balance after it")
		eq(rows[at].share, nil, "no meter: nobody knows a balance's share")
	end)

	it("gives capped money its real share, the other side of the cap, and the windows' warning tones", function()
		local function row(left: number, used: boolean?): (any, string)
			local said, rows = card_of(with(CLAUDE, "always", { ["omp-usage.metric"] = if used then "used" else nil }), doc({ money = money(left, 100 - left, 100) }))
			for i, text in said do
				if string.find(text, "Pay-per-use", 1, true) then
					return rows[i], said[i + 1]
				end
			end
			error("no row: " .. table.concat(said, " / "))
		end
		local fine, note = row(87.6)
		ok(math.abs(fine.share - 0.876) < 1e-9, tostring(fine.share))
		eq(note, "  $12.40 spent of $100")
		local gone, rest = row(87.6, true)
		ok(math.abs(gone.share - 0.124) < 1e-9, tostring(gone.share))
		eq(rest, "  $87.60 left of $100")
		eq({ (row(26)).a, (row(25)).a, (row(10)).a }, { fine.a, "var(--warn)", "var(--bad)" }, "25% and 10%")
	end)

	-- Kiro as the extension writes it: the month spent, then its trial credits, or paid overage once those are gone.
	local function kiro(more: any, wallet: any): any
		local windows = { F.win({ label = "mo", key = "monthly", ms = 31 * F.D, r = 0, at = NOW + 8 * F.D, provider = "kiro" }) }
		table.insert(windows, F.win(more))
		wallet.observedAt = NOW
		return F.doc(NOW, { extra_providers = { kiro = F.provider("kiro", "Kiro", windows, NOW, { wallets = { wallet } }) } })
	end
	local KIRO = { ["omp-usage.mode"] = "selected", ["omp-usage.selected"] = { "kiro" } }
	local TRIAL = { label = "Bonus", key = "bonus-0", r = 0.96, at = NOW + 345 * F.D, ends = true, provider = "kiro" }
	local OVERAGE = { label = "Overage mo", key = "monthly", ms = 31 * F.D, r = 0.99875, at = NOW + 8 * F.D, provider = "kiro", scope = "Overage" }
	local function under(said: { string }, row: string): string
		local at = table.find(said, row)
		return if at then said[at + 1] else "no such row: " .. table.concat(said, " / ")
	end

	it("says credits that go for good expire, and dates anything a week or more away", function()
		local doc = kiro(TRIAL, { left = 480, window = "Bonus" })
		local off = card_of(KIRO, doc)
		T.matches(under(off, "Monthly window|0% left"), "^  resets in 8d · %u%l%l %d+")
		T.matches(under(off, "Bonus window|96% left"), "^  expires in 345d · %u%l%l %d+ %d%d%d%d$")
		-- the amount takes the place of the window that counts the same credits, and keeps when they go
		local on = card_of(with(KIRO, "empty"), doc)
		eq({ table.find(on, "Bonus window|96% left"), under(on, "   Credits|480") }, { nil :: any, "  expires in 345d" })
		eq(text_of(with(KIRO, "empty"), doc), "Kiro  1M    480 credits  8d")
	end)

	it("gives paid credits up to a cap a meter, and both sides of it", function()
		local doc = kiro(OVERAGE, { left = 9987.5, used = 12.5, cap = 10000, window = "Overage mo" })
		local said, rows = card_of(with(KIRO, "empty"), doc)
		eq(under(said, "   Pay-per-use|9,987 credits left"), "  13 credits spent of 10,000")
		ok(math.abs(rows[table.find(said, "   Pay-per-use|9,987 credits left") :: number].share - 0.99875) < 1e-9, "its share")
		eq(text_of(with(KIRO, "empty"), doc), "Kiro  1M    9,987 credits left  8d")
		eq(text_of(KIRO, doc), "Kiro  1M ━━━━━━━━ 0% left  8d · OVERAGE 1M ━━━━━━━━ 99% left  8d", "off: a window of its own")
	end)

	it("marks an old amount and drops one too old to vouch for", function()
		local function at(age: number): any
			local wallet = table.clone(BALANCE)
			wallet.observedAt = NOW - age
			return doc({ codex = { r7 = 0 }, balance = wallet })
		end
		ok(table.find(card_of(with(CODEX, "empty"), at(12 * F.M)), "  as of 12m ago") ~= nil, "12 minutes")
		T.matches(text_of(with(CODEX, "empty"), at(12 * F.M)), "48,200 credits", "still on the line")
		T.matches(text_of(with(CODEX, "empty"), at(31 * F.M)), "7D ━━━━━━━━ 0%% left", "31 minutes")
	end)
end)

describe("Credits, the file that has the extension read a Codex balance", function()
	local PATH = "C:\\Users\\tester/.omp/cache/usage-remaining.credits"

	it("is there only while the setting is on", function()
		local w = H.world({ now = NOW, kv = H.kv_store({}) })
		w.disk = true
		local credits = w:load("credits")
		credits.sync()
		eq(w.files[PATH], nil, "unset")
		w.kv.set(KV, "empty")
		credits.sync()
		ok(w.files[PATH] ~= nil, "When used up")
		w.kv.set(KV, "always")
		credits.sync()
		ok(w.files[PATH] ~= nil, "Always")
		w.kv.set(KV, "off")
		credits.sync()
		eq(w.files[PATH], nil, "Off")
	end)

	it("goes when a reload finds it left behind, and is tried again when it can't be written", function()
		-- `later`: from Tern 1.0.8 on, a write that fails doesn't raise
		for _, later in { false, true } do
			local on = if later then " (Tern 1.0.8)" else ""
			local w = H.world({ now = NOW, kv = H.kv_store({}), files = { [PATH] = true } })
			w.disk, w.later = true, later
			w:load("credits").sync()
			w:advance(10)
			eq(w.files[PATH], nil, "left behind" .. on)
			local held = H.world({ now = NOW, kv = H.kv_store({ [KV] = "empty" }) })
			held.disk, held.later, held.held = true, later, { [PATH] = true }
			local credits = held:load("credits")
			credits.sync()
			held:advance(10)
			eq(held.files[PATH], nil, "couldn't be written" .. on)
			held.held = {}
			credits.sync()
			held:advance(10)
			ok(held.files[PATH] ~= nil, "the next poll" .. on)
		end
	end)
end)

return true -- run.mjs checks it: the Luau CLI's `require` returns a file's compile error instead of raising it
