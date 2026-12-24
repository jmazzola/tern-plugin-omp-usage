--!strict
-- alerts.luau as one or more Tern windows run it: opt-in, a toast per crossing (25%, 10%, nothing left) per reset
-- period, one window toasting for all of them, and the seed that keeps switching on from toasting what's low already.
local T = require("./t")
local H = require("./harness")
local F = require("./fixtures")

local describe, it, eq, ok = T.describe, T.it, T.eq, T.ok

local NOW = 1795400000000
local KV_ALERTS = "omp-usage.alerts"
local KV_SEEN = "omp-usage.alerts-seen"

-- A window with data.luau and alerts.luau loaded, sharing `kv` with any other window made with it.
local function window(kv: any, key: string?): (any, any)
	local w = H.world({ now = NOW, kv = kv, key = key })
	w:load("data")
	local alerts = w:load("alerts")
	return w, alerts
end

-- The cache with Claude's 5h at `r5` left (resetting at `at`), nothing else low and no saved resets.
local function doc_with(r5: number, written: number, at: number?): any
	local claude = F.claude(written, { r5 = r5 })
	if at then
		claude[1].at = at
	end
	return F.doc(written, { claude = claude, resets = {} })
end

local RESET_AT = NOW + 2 * F.H

local function all_toasts(...: any): { any }
	local out: { any } = {}
	for _, w in { ... } do
		for _, toast in w.toasts do
			table.insert(out, toast)
		end
	end
	return out
end

describe("alerts", function()
	it("stay quiet until switched on", function()
		local kv = H.kv_store()
		local w = window(kv)
		w:write_cache(doc_with(0.05, NOW, RESET_AT))
		w:advance(60000)
		eq(#w.toasts, 0, "no toasts")
		eq(kv.raw("omp-usage.alerts-claim"), nil, "no claims")
	end)

	it("toast each crossing once: a quarter left, a tenth left, used up", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local w = window(kv)
		w:write_cache(doc_with(0.30, NOW, RESET_AT))
		w:advance(20000)
		eq(#w.toasts, 0, "30%: nothing to say")
		w:write_cache(doc_with(0.20, w.epoch_ms, RESET_AT))
		w:advance(20000)
		eq(#w.toasts, 1, "20%")
		eq({ w.toasts[1].level, w.toasts[1].text }, { "warning", "Claude 5h is down to 20% left" }, "first toast")
		T.matches(w.toasts[1].sub, "^Resets in 1h 5%dm, at ", "when it comes back")
		w:advance(60000)
		eq(#w.toasts, 1, "no repeat while it stays there")
		w:write_cache(doc_with(0.09, w.epoch_ms, RESET_AT))
		w:advance(20000)
		eq({ #w.toasts, w.toasts[2] and w.toasts[2].level, w.toasts[2] and w.toasts[2].text }, { 2, "error", "Claude 5h is down to 9% left" }, "9%")
		w:write_cache(doc_with(0, w.epoch_ms, RESET_AT))
		w:advance(20000)
		eq({ #w.toasts, w.toasts[3] and w.toasts[3].text }, { 3, "Claude 5h is used up" }, "0%")
		eq(#w.errors, 0, "no timer errors")
	end)

	it("say when a low grant expires, and give anything a week or more away a date", function()
		local w = window(H.kv_store({ [KV_ALERTS] = true }))
		local kiro = {
			F.win({ label = "mo", key = "monthly", ms = 31 * F.D, r = 0.2, at = NOW + 12 * F.D + 30 * F.M, provider = "kiro" }),
			F.win({ label = "Bonus", key = "bonus-0", r = 0.08, at = NOW + 345 * F.D + 30 * F.M, ends = true, provider = "kiro" }),
		}
		w:write_cache(F.doc(NOW, { resets = {}, extra_providers = { kiro = F.provider("kiro", "Kiro", kiro, NOW) } }))
		w:advance(25000)
		eq({ w.toasts[1].text, w.toasts[2].text }, { "Kiro Bonus is down to 8% left", "Kiro mo is down to 20% left" })
		T.matches(w.toasts[1].sub, "^Expires in 345d, on %u%l%l %d+ %d%d%d%d%. 1 more to follow$")
		T.matches(w.toasts[2].sub, "^Resets in 12d, on %u%l%l %d+$")
	end)

	it("switched on, mark what's low already instead of toasting it", function()
		local kv = H.kv_store()
		local w, alerts = window(kv)
		w:write_cache(doc_with(0.20, NOW, RESET_AT))
		alerts.set_enabled(true)
		w:advance(20000)
		eq(#w.toasts, 0, "already low: no toast")
		ok(kv.get(KV_SEEN) ~= nil, "marked as seen")
		w:write_cache(doc_with(0.09, w.epoch_ms, RESET_AT))
		w:advance(20000)
		eq({ #w.toasts, w.toasts[1] and w.toasts[1].text }, { 1, "Claude 5h is down to 9% left" }, "the next crossing toasts")
	end)

	it("say several events due together a toast each, the most pressing first, counting the rest", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local w = window(kv)
		local claude = F.claude(NOW, { r5 = 0.08, r7 = 0.2 })
		w:write_cache(F.doc(NOW, { claude = claude, resets = {} }))
		w:advance(5000)
		eq(#w.toasts, 1, "one toast")
		eq(w.toasts[1].text, "Claude 5h is down to 8% left", "the most pressing first")
		T.matches(w.toasts[1].sub, "^Resets in [^.]+%. 1 more to follow$", "its own second line, the rest counted")
		w:advance(15000)
		eq({ #w.toasts, w.toasts[2] and w.toasts[2].text }, { 2, "Claude 7d is down to 20% left" }, "the next check")
	end)

	it("say a saved reset expires 3 days, 1 day and 2 hours before it does, once each", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local w = window(kv)
		local expires = NOW + 4 * 24 * F.H
		-- the clock jumps to `before` the expiry; the cache is fetched again then, so its numbers stay fresh
		local function at(before: number)
			w.epoch_ms = expires - before
			w:write_cache(F.doc(w.epoch_ms, { resets = { { expiresAt = expires, count = 1, window = "7d" } } }))
			w:advance(20000)
		end
		at(3 * 24 * F.H + 10 * F.M)
		eq(#w.toasts, 0, "more than 3 days out: quiet")
		at(3 * 24 * F.H - 10 * F.M)
		eq(#w.toasts, 1, "within 3 days")
		T.matches(w.toasts[1].text, "^Your saved Claude 7d reset expires in 2d 23h$", "3 days")
		eq(w.toasts[1].level, "warning", "3 days: warning")
		at(2 * 24 * F.H)
		eq(#w.toasts, 1, "nothing new between thresholds")
		at(24 * F.H - 10 * F.M)
		eq(#w.toasts, 2, "within a day")
		eq(w.toasts[2].level, "warning", "1 day: warning")
		at(2 * F.H - 10 * F.M)
		eq(#w.toasts, 3, "within 2 hours")
		T.matches(w.toasts[3].text, "^Your saved Claude 7d reset expires in 1h 50m$", "2 hours")
		eq(w.toasts[3].level, "error", "2 hours: an error toast, like a window at 10%")
		at(30 * F.M)
		eq(#w.toasts, 3, "said once each")
	end)

	it("say when a saved reset expires within a day", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local w = window(kv)
		w:write_cache(F.doc(NOW, { resets = { { expiresAt = NOW + 5 * F.H, count = 1, window = "7d" } } }))
		w:advance(20000)
		eq(#w.toasts, 1, "one toast")
		T.matches(w.toasts[1].text, "^Your saved Claude 7d reset expires in 5h$", "headline (4h 59m 37s rounds to 5h)")
		T.matches(w.toasts[1].sub, "^Use it before ", "second line")
	end)

	it("switched on, still say a saved reset within 3 days, while marking what's low already", function()
		local kv = H.kv_store()
		local w, alerts = window(kv)
		local claude = F.claude(NOW, { r5 = 0.2 })
		w:write_cache(F.doc(NOW, { claude = claude, resets = { { expiresAt = NOW + 48 * F.M, count = 1, window = "7d" } } }))
		alerts.set_enabled(true)
		w:advance(40000)
		eq(#w.toasts, 1, "one toast")
		eq(w.toasts[1].level, "error", "the reset, red")
		T.matches(w.toasts[1].text, "^Your saved Claude 7d reset expires in 4%dm$", "the reset")
		T.matches(w.toasts[1].sub, "^Use it before [^.]*$", "not the 20% window, marked when switched on")
		w:advance(60000)
		eq(#w.toasts, 1, "said once")
	end)

	it("lead with the most severe event, then the most urgent, so an expiry in 1h is never said as a warning", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local w = window(kv)
		local claude = F.claude(NOW, { r7 = 0.2 })
		w:write_cache(F.doc(NOW, {
			claude = claude,
			resets = {
				{ expiresAt = NOW + F.H, count = 1, window = "Fable 7d" },
				{ expiresAt = NOW + 60 * F.H, count = 1, window = "7d" },
			},
		}))
		w:advance(5000)
		eq(#w.toasts, 1, "one toast")
		eq({ w.toasts[1].level, w.toasts[1].text }, { "error", "Your saved Claude Fable 7d reset expires in 1h" }, "the 1h reset first, red")
		T.matches(w.toasts[1].sub, "^Use it before [^.]+%. 2 more to follow$", "the others counted")
	end)

	it("lead with a window at 10% over a saved reset a day out, and keep the toast red", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local w = window(kv)
		local claude = F.claude(NOW, { r5 = 0.09 })
		w:write_cache(F.doc(NOW, { claude = claude, resets = { { expiresAt = NOW + 20 * F.H, count = 1, window = "7d" } } }))
		w:advance(20000)
		eq({ w.toasts[1].level, w.toasts[1].text }, { "error", "Claude 5h is down to 9% left" })
		T.matches(w.toasts[1].sub, "%. 1 more to follow$", "the reset counted")
		w:advance(15000)
		eq(w.toasts[2] and w.toasts[2].text, "Your saved Claude 7d reset expires in 19h 59m", "the reset next")
	end)

	it("say how many resets a grant holds, and each further expiry in its own toast", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local w = window(kv)
		w:write_cache(F.doc(NOW, { resets = { { expiresAt = NOW + 90 * F.M, count = 4, window = "7d" } } }))
		w:advance(20000)
		eq(w.toasts[1].text, "Your 4 saved Claude 7d resets expire in 1h 30m", "four")
		T.matches(w.toasts[1].sub, "^Use them before ", "them")
		local kv2 = H.kv_store({ [KV_ALERTS] = true })
		local v = window(kv2)
		v:write_cache(F.doc(NOW, {
			resets = {
				{ expiresAt = NOW + F.H, count = 1, window = "7d" },
				{ expiresAt = NOW + 22 * F.H, count = 1, window = "7d" },
				{ expiresAt = NOW + 40 * F.H, count = 2, window = "7d" },
			},
		}))
		v:advance(20000)
		eq(v.toasts[1].text, "Your saved Claude 7d reset expires in 1h", "the soonest")
		T.matches(v.toasts[1].sub, "^Use it before [^.]+%. 2 more to follow$", "the others counted")
		v:advance(30000)
		eq(v.toasts[2] and v.toasts[2].text, "Your saved Claude 7d reset expires in 21h 59m", "the next")
		T.matches(v.toasts[2].sub, "%. 1 more to follow$", "one more")
		eq(v.toasts[3] and v.toasts[3].text, "Your 2 saved Claude 7d resets expire in 1d 15h", "the last, both of its resets")
		T.matches(v.toasts[3].sub, "^Use them before [^.]+$", "nothing more")
	end)

	-- Accounts named alike but for case (`Sam`, `sam`) label their windows `Sam 7d` and `sam 7d`, which the plugin
	-- reads as one window: said once, never again every poll, whatever the other account's numbers.
	it("say a window two accounts' labels share but for case once, never every poll", function()
		for _, apart in { 3, 2 } do
			local kv = H.kv_store({ [KV_ALERTS] = true })
			local w = window(kv)
			local function with(r: number)
				local claude = {
					F.win({ label = "Sam 7d", r = 0.09, account = "Sam", at = NOW + 2 * F.H }),
					F.win({ label = "sam 7d", r = r, account = "sam", at = NOW + apart * F.H }),
				}
				local doc = F.doc(w.epoch_ms, { claude = claude, resets = {} })
				doc.providers.anthropic.accounts = H.json.array({ "Sam", "sam" })
				w:write_cache(doc)
				w:advance(20000)
			end
			with(0.40)
			with(0.06)
			w:advance(120000)
			eq(#w.toasts, 1, "resets " .. apart .. "h out: one toast")
		end
	end)

	it("toast again in the next reset period", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local w = window(kv)
		w:write_cache(doc_with(0.20, NOW, RESET_AT))
		w:advance(20000)
		eq(#w.toasts, 1, "this period")
		-- the window reset: new numbers, and the next reset time
		w:write_cache(doc_with(0.20, w.epoch_ms, RESET_AT + 5 * F.H))
		w:advance(20000)
		eq(#w.toasts, 2, "next period")
	end)

	it("stop toasting once switched off, even with a claim under way", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local w, alerts = window(kv)
		w:write_cache(doc_with(0.30, NOW, RESET_AT))
		w:advance(4000) -- the first check, 5 s after the load, finds nothing due
		w:set_cache(doc_with(0.20, w.epoch_ms, RESET_AT))
		w:advance(13100) -- the poll reads it; the next check, 15 s on, claims; its toast would come 2 s later
		ok(kv.raw("omp-usage.alerts-claim") ~= nil, "claimed")
		alerts.set_enabled(false)
		w:advance(30000)
		eq(#w.toasts, 0, "no toast")
	end)
end)

describe("alerts across windows", function()
	it("toast a crossing once when two windows check at the same moment", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local a = window(kv, "a")
		local b = window(kv, "b")
		for _, w in { a, b } do
			w:write_cache(doc_with(0.20, NOW, RESET_AT))
		end
		-- both check at 5 s, before either delivers at 7 s
		a:advance(2000)
		b:advance(2000)
		a:advance(2000)
		b:advance(2000)
		eq(#all_toasts(a, b), 1, "one toast between them")
	end)

	it("toast a crossing once when the windows check a second apart, or seconds apart", function()
		for _, offset in { 1000, 1900, 2500, 7000 } do
			local kv = H.kv_store({ [KV_ALERTS] = true })
			local a = window(kv, "a")
			local b = window(kv, "b")
			a:write_cache(doc_with(0.20, NOW, RESET_AT))
			b:write_cache(doc_with(0.20, NOW, RESET_AT))
			-- a runs `offset` ahead, so b checks `offset` after a does
			a:advance(offset)
			local step = 100
			for _ = 1, 200 do
				a:advance(step)
				b:advance(step)
			end
			eq(#all_toasts(a, b), 1, "offset " .. offset .. " ms")
		end
	end)

	it("toast a crossing once when each window sees the other's writes half a second late", function()
		local kv = H.kv_store({ [KV_ALERTS] = true }, { lag_ms = 500 })
		local a = window(kv, "a")
		local b = window(kv, "b")
		for _, w in { a, b } do
			w:write_cache(doc_with(0.20, NOW, RESET_AT))
		end
		-- both check at 5 s and deliver at 7 s, each before it could see what the other toasted
		a:advance(2000)
		b:advance(2000)
		a:advance(2000)
		b:advance(2000)
		eq(#all_toasts(a, b), 1, "one toast between them")
	end)

	-- omp states some resets to the millisecond from a countdown at fetch time: the same reset can come back on the
	-- other side of a minute, or a little further off, and is still the same period.
	it("don't toast the same crossing again when the reset time moves by less than a second, or a few minutes", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local w = window(kv)
		w:write_cache(doc_with(0.20, NOW, 1795427999873))
		w:advance(20000)
		w:write_cache(doc_with(0.19, w.epoch_ms, 1795428000250))
		w:advance(20000)
		w:write_cache(doc_with(0.18, w.epoch_ms, 1795427999873 + 4 * F.M))
		w:advance(20000)
		eq(#w.toasts, 1, "toasts for one crossing")
		w:write_cache(doc_with(0.09, w.epoch_ms, 1795428000250))
		w:advance(20000)
		eq({ #w.toasts, w.toasts[2] and w.toasts[2].text }, { 2, "Claude 5h is down to 9% left" }, "the next threshold still toasts")
	end)
end)

describe("alerts without a reset time", function()
	-- The cache with Claude's 5h at `r5` left and no reset time for it.
	local function no_reset(r5: number, written: number): any
		local claude = F.claude(written, { r5 = r5 })
		claude[1].at = nil
		return F.doc(written, { claude = claude, resets = {} })
	end

	it("toast once while the share stays down, and again once it has come back and falls again", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local w = window(kv)
		w:write_cache(no_reset(0.20, NOW))
		w:advance(20000)
		eq(#w.toasts, 1, "20%")
		for _, r in { 0.22, 0.18, 0.21 } do
			w:write_cache(no_reset(r, w.epoch_ms))
			w:advance(20000)
		end
		eq(#w.toasts, 1, "no repeat while it hovers there")
		w:write_cache(no_reset(1, w.epoch_ms))
		w:advance(20000)
		eq(#w.toasts, 1, "back to full: nothing to say")
		w:write_cache(no_reset(0.20, w.epoch_ms))
		w:advance(20000)
		eq({ #w.toasts, w.toasts[2] and w.toasts[2].text }, { 2, "Claude 5h is down to 20% left" }, "the next period's crossing")
		eq(w.toasts[2].sub, nil, "no reset time to tell")
	end)
end)

describe("alerts' wording", function()
	it("say the share the line says (19% for 1 - 0.81, not 18%)", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local w = window(kv)
		w:write_cache(doc_with(1 - 0.81, NOW, RESET_AT))
		w:advance(20000)
		eq(w.toasts[1] and w.toasts[1].text, "Claude 5h is down to 19% left")
	end)

	it("say saved resets of a window expiring at the same moment as one, not one and an `Also`", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local w = window(kv)
		local at = NOW + 57 * F.M
		w:write_cache(F.doc(NOW, {
			resets = { { expiresAt = at, count = 1, window = "7d" }, { expiresAt = at, count = 1, window = "7d" } },
		}))
		w:advance(20000)
		eq(#w.toasts, 1, "one toast")
		eq(w.toasts[1].text, "Your 2 saved Claude 7d resets expire in 57m", "both in the headline")
		T.matches(w.toasts[1].sub, "^Use them before [^.]*$", "no Also")
	end)

	-- The extension lists each grant, so two that expire together come as two entries with the same expiry.
	it("say a window's grants expiring together in one toast after another headline, marking only what was said", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local w = window(kv)
		local claude = {
			F.win({ label = "alice 5h", r = 0, account = "alice" }),
			F.win({ label = "alice 7d", r = 0.71, account = "alice", at = NOW + 45 * F.H }),
			F.win({ label = "finance-accounting-group 7d", r = 0.44, account = "finance-accounting-group", at = NOW + 36 * F.H }),
		}
		local pair = { window = "finance-accounting-group 7d", count = 1, expiresAt = NOW + 90 * F.M }
		local doc = F.doc(NOW, { claude = claude, resets = { pair, pair, { window = "alice 7d", count = 1, expiresAt = NOW + 114 * F.M } } })
		doc.providers.anthropic.accounts = H.json.array({ "alice", "finance-accounting-group" })
		w:write_cache(doc)
		w:advance(60000)
		local told: { string } = {}
		for _, toast in w.toasts do
			table.insert(told, toast.text .. " / " .. (toast.sub or ""))
		end
		local all = table.concat(told, " | ")
		eq(w.toasts[1] and w.toasts[1].text, "Claude alice 5h is used up", "the used-up window leads")
		ok(string.find(all, "2 saved Claude finance-accounting-group 7d resets expir", 1, true) ~= nil, "the pair, together: " .. all)
		eq(select(2, string.gsub(all, "finance%-accounting%-group 7d", "")), 1, "the pair said once: " .. all)
		eq(select(2, string.gsub(all, "alice 7d reset", "")), 1, "alice's said once: " .. all)
		local _, more = string.gsub(all, "more to follow", "")
		eq(more, #w.toasts - 1, "each toast but the last says more follow: " .. all)
		local said = 0
		for _ in kv.get(KV_SEEN) do
			said += 1
		end
		eq(said, 3, "the window and both expiries marked")
	end)

	-- A toast says its lead alone and counts the rest, leaving them for the next checks to toast, so no event is
	-- marked said that a narrow toast would cut off (0.12.7 named two more under the lead, and marked them said).
	it("say one event a toast, counting the rest, and toast each next, marking only what was said", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local w = window(kv)
		local claude = F.claude(NOW, { r5 = 0, r7 = 0.2, rf = 0.08 })
		claude[1].at = NOW + 84 * F.M
		local grant = { expiresAt = NOW + 48 * F.M, count = 1, window = "7d" }
		local spark = F.win({ label = "Spark 5h", key = "5h", ms = 5 * F.H, r = 0.03, at = NOW + F.H, provider = "openai-codex", scope = "Spark" })
		w:write_cache(F.doc(NOW, {
			claude = claude,
			resets = { grant, grant },
			extra_providers = { ["openai-codex"] = F.provider("openai-codex", "Codex", { spark }, NOW) },
		}))
		for _ = 1, 30 do
			if #w.toasts > 0 then
				break
			end
			w:advance(1000)
		end
		local function marked(): number
			local n = 0
			for _ in kv.get(KV_SEEN) do
				n += 1
			end
			return n
		end
		eq({ #w.toasts, w.toasts[1] and w.toasts[1].text }, { 1, "Claude 5h is used up" }, "the used-up window leads")
		T.matches(w.toasts[1].sub, "^Resets in 1h 2%dm, at [^.]+%. 4 more to follow$", "its own second line, the rest counted")
		eq(marked(), 1, "only the lead marked")
		w:advance(65000)
		local expected = {
			{ "error", "Your 2 saved Claude 7d resets expire in 4%dm", "^Use them before [^.]+%. 3 more to follow$" },
			{ "error", "Codex Spark 5h is down to 3%% left", "^Resets in [^.]+%. 2 more to follow$" },
			{ "error", "Claude Fable 7d is down to 8%% left", "^Resets in [^.]+%. 1 more to follow$" },
			{ "warning", "Claude 7d is down to 20%% left", "^Resets in [^.]+$" },
		}
		eq(#w.toasts, 5, "a toast each, a check apart")
		for i, want in expected do
			local toast = w.toasts[i + 1]
			eq(toast and toast.level, want[1], "toast " .. (i + 1) .. " level")
			T.matches(toast and toast.text, "^" .. want[2] .. "$", "toast " .. (i + 1))
			T.matches(toast and toast.sub, want[3], "toast " .. (i + 1) .. " second line")
		end
		eq(marked(), 5, "every event marked once said")
		w:advance(60000)
		eq(#w.toasts, 5, "each said once")
	end)

	-- A pool of 150 accounts, both windows low at once: a lead toast that counts the rest, in a few ms, then the rest
	-- a toast each, every one said once.
	it("toast hundreds of events due together as a lead and a count, in a few ms, then each in turn", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local w = H.world({ now = NOW, kv = kv, expose = { ["alerts.luau"] = { "toast_for" } } })
		w:load("data")
		local alerts = w:load("alerts")
		for _, n in { 300, 600 } do
			local list = {}
			for i = 1, n do
				local label = "team" .. i .. " 5h"
				table.insert(list, { candidate = { id = "anthropic/" .. label, label = label, kind = "window", provider_label = "Claude", remaining = 0.05, resets_at = NOW + F.H }, level = 2 })
			end
			local start = os.clock()
			local _, text, sub, said = alerts.__test.toast_for(list, NOW)
			local ms = (os.clock() - start) * 1000
			-- linear in the events: well inside a callback's 50 ms
			ok(ms < 5, n .. " events: " .. string.format("%.2f", ms) .. " ms")
			eq(text, "Claude team1 5h is down to 5% left", n .. ": the lead")
			T.matches(sub, "^Resets in 1h, at [^.]+%. " .. (n - 1) .. " more to follow$", n .. ": the count")
			eq(said, 1, n .. ": what it says")
		end
		local windows: { any } = {}
		local names: { string } = {}
		for i = 1, 150 do
			table.insert(names, "team" .. i)
			table.insert(windows, F.win({ label = "team" .. i .. " 5h", r = 0.05, account = "team" .. i, at = NOW + 2 * F.H }))
			table.insert(windows, F.win({ label = "team" .. i .. " 7d", r = 0.06, account = "team" .. i, at = NOW + 2 * F.D }))
		end
		local function write()
			local doc = F.doc(w.epoch_ms, { claude = windows, resets = {} })
			doc.providers.anthropic.accounts = H.json.array(names)
			w:write_cache(doc)
		end
		local function marked(): number
			local n = 0
			for _ in kv.get(KV_SEEN) do
				n += 1
			end
			return n
		end
		write()
		w:advance(5000) -- the first check, 5 s after the load, toasts 2 s later
		eq(#w.toasts, 1, "one toast")
		T.matches(w.toasts[1].sub, "^Resets in [^.]+%. 299 more to follow$", "the rest counted")
		eq(marked(), 1, "only what it said marked")
		-- the rest, a check apart, the cache fetched again every 10 minutes so its numbers stay fresh
		for _ = 1, 8 do
			w:advance(10 * F.M - 3000)
			write()
		end
		eq(#w.toasts, 300, "a toast for each event")
		local told: { [string]: boolean } = {}
		local sevens = false
		for i, toast in w.toasts do
			told[toast.text] = true
			local seven = string.find(toast.text, " 7d ", 1, true) ~= nil
			ok(seven or not sevens, "every 5h at 5% before any 7d at 6%: " .. i .. " " .. toast.text)
			sevens = sevens or seven
			local rest = 300 - i
			T.matches(toast.sub, if rest > 0 then "%. " .. rest .. " more to follow$" else "^Resets in [^.]+$", "toast " .. i)
		end
		local distinct = 0
		for _ in told do
			distinct += 1
		end
		eq(distinct, 300, "each said once")
		eq(marked(), 300, "every event marked")
		eq(#w.errors, 0, "no errors")
	end)

	it("say each saved reset's expiry in its own toast, the soonest first, each said once", function()
		local kv = H.kv_store({ [KV_ALERTS] = true })
		local w = window(kv)
		local start = NOW
		w.epoch_ms = start
		local resets = {}
		for i, minutes in { 49, 106, 256, 1370, 2850 } do
			table.insert(resets, { expiresAt = start + minutes * F.M + 30000, count = if i == 2 then 2 elseif i == 3 then 3 else 1, window = "7d" })
		end
		for _, minutes in { 130, 1205 } do
			table.insert(resets, { expiresAt = start + minutes * F.M + 30000, count = 1, window = "Fable 7d" })
		end
		table.insert(resets, { expiresAt = start + 300 * F.M + 30000, count = 1, window = "Opus 7d" })
		w:write_cache(F.doc(start, { resets = resets }))
		w:advance(5 * F.M)
		-- red within 2 hours, then within a day, then the rest, each the soonest first
		local expected = {
			"Your saved Claude 7d reset expires in [45]%dm",
			"Your 2 saved Claude 7d resets expire in 1h 4%dm",
			"Your saved Claude Fable 7d reset expires in 2h[ %dm]*",
			"Your 3 saved Claude 7d resets expire in 4h[ %dm]*",
			"Your saved Claude [Oo]pus 7d reset expires in [45]h[ %dm]*",
			"Your saved Claude Fable 7d reset expires in 20h[ %dm]*",
			"Your saved Claude 7d reset expires in 22h[ %dm]*",
			"Your saved Claude 7d reset expires in 1d 23h",
		}
		eq(#w.toasts, #expected, "a toast each")
		for i, want in expected do
			local toast = w.toasts[i]
			T.matches(toast and toast.text, "^" .. want .. "$", "toast " .. i)
			local rest = #expected - i
			T.matches(toast and toast.sub, if rest > 0 then "%. " .. rest .. " more to follow$" else "^Use [^.]+$", "toast " .. i .. " count")
		end
		local said = 0
		for _ in kv.get(KV_SEEN) do
			said += 1
		end
		eq(said, 8, "every reset marked once said")
	end)
end)

return true -- run.mjs checks it: the Luau CLI's `require` returns a file's compile error instead of raising it
