--!strict
-- Credits: what an account can go on spending once its plan's limits run out (Codex's credit balance, Claude's extra
-- usage, …), shown on the line in the place of its windows. The omp extension puts each account's wallet in the cache
-- (usage-sources/credits.js says which numbers count); here is the setting, which windows a wallet stands for, and how
-- its amount reads. render.luau draws it: two coins in a color of its own, then the amount, never a bar for a balance
-- without a cap, whose share nobody knows.

-- `left`: the amount left; `used` and `cap`: pay-per-use money, spent so far and at most (without a cap, only `used`).
-- In `currency`, else in credits. `general`: it pays only for the plan's general windows, not a scoped one's
-- (`Spark 5h`). `window`: the label of the window that measures the same money. `as_of`: while the amount is old, how
-- old, as a provider's numbers say it.
export type Wallet = {
	account: string?,
	left: number?,
	used: number?,
	cap: number?,
	unlimited: boolean?,
	currency: string?,
	general: boolean?,
	window: string?,
	observed_at: number?,
	as_of: string?,
}
-- What a wallet says: its amount, the word after it ("": none), its tone (by the share of its cap left; without a cap
-- always `ok`) and that share left (0–100).
export type Said = { amount: string, word: string, tone: string, share: number? }

local M = {}

M.KV = "omp-usage.credits"
-- Off unless set: with omp before 19.8.16 the extension has to ask Codex for the balance itself (see `sync`).
M.CHOICES = {
	{ id = "off", label = "Off", detail = "windows only, even once one has run out" },
	{ id = "empty", label = "When used up", detail = "credits or pay-per-use money take the place of a window that has run out; its countdown stays" },
	{ id = "always", label = "Always", detail = "an account with credits or pay-per-use money shows that in place of its windows" },
}

-- The coins (one path, filled even-odd over icons.luau's 24-unit square) and their color: a cyan that no warning and
-- no provider with credits takes (Stencil's is near it), at 4.5:1 or more on the line's and the card's faces in both
-- themes.
M.ICON = "credits"
M.TINT = "light-dark(#0c6a85, #22d3ee)"

local NBSP = "\194\160"

local function number_of(value: any): number?
	return if type(value) == "number" and value == value and value >= 0 then value else nil
end

-- A provider's wallets as the cache lists them.
function M.parse(value: any): { Wallet }
	local list: { Wallet } = {}
	if type(value) ~= "table" then
		return list
	end
	for _, item in ipairs(value) do
		if type(item) == "table" then
			local wallet: Wallet = {
				account = if type(item.account) == "string" then item.account else nil,
				left = number_of(item.left),
				used = number_of(item.used),
				cap = number_of(item.cap),
				unlimited = if item.unlimited == true then true else nil,
				currency = if type(item.currency) == "string" and string.match(item.currency, "^%u%u%u$") then item.currency else nil,
				general = if item.general == true then true else nil,
				window = if type(item.window) == "string" then string.lower(item.window) else nil,
				observed_at = number_of(item.observedAt),
			}
			if wallet.left or wallet.used or wallet.unlimited then
				table.insert(list, wallet)
			end
		end
	end
	return list
end

-- Whether a window is used up: it reads `0% left` or `100% used` (`<1%` isn't yet; past its limit it is).
local function used_up(window: any): boolean
	return window.pct == 0 and not window.under and not window.passed
end

-- `windows`, one provider's, as the line shows them with `mode` (a CHOICES id) and what its accounts can spend
-- (`wallets`, by account name, "" for a provider without accounts); nil when they show as they are.
-- `empty`: a used-up window has the wallet (`credit`) in the place of its bar and share; its label, countdown and saved
-- resets stay, as they say when the plan is back. The amount shows once an account: on its first such window, any
-- others having the coins alone (`coin`). `always`: that too, and the account's other windows are left out; with none
-- used up, the wallet stands alone (`solo`), without a window's label and countdown. Whenever it shows, the window that
-- measures the same money is left out, and windows the wallet doesn't pay for stay as they are.
function M.on_line(mode: string, windows: { any }, wallets: { [string]: Wallet }?): { any }?
	if mode == "off" or wallets == nil or next(wallets) == nil then
		return nil
	end
	if #windows == 0 then
		local own = wallets[""]
		return if own then { { label = "credits", pct = 100, credit = own, solo = true } } else nil
	end
	-- by the window's place: `out` (left out), `solo`, `coin` or `amount`
	local places: { [number]: string } = {}
	for name, wallet in wallets do
		local covered: { number }, empty: { number }, same: number? = {}, {}, nil
		for w, window in windows do
			if (window.account or "") ~= name then
				continue
			end
			if wallet.window == string.lower(window.label) then
				same = w
			elseif not wallet.general or not string.find(window.bare or window.label, " ", 1, true) then
				table.insert(covered, w)
				if used_up(window) then
					table.insert(empty, w)
				end
			end
		end
		if #empty == 0 and mode ~= "always" then
			continue
		end
		if mode == "always" then
			for _, w in covered do
				places[w] = "out"
			end
		end
		if same then
			places[same :: number] = "out"
		end
		for i, w in empty do
			places[w] = if i == 1 then "amount" else "coin"
		end
		local alone = if #empty == 0 then covered[1] or same else nil
		if alone then
			places[alone :: number] = "solo"
		end
	end
	if next(places) == nil then
		return nil
	end
	local out: { any } = {}
	-- an account is named on its first window: on the next one, when that is left out
	local unnamed: { [string]: boolean } = {}
	for w, window in windows do
		local place = places[w]
		local account = window.account or ""
		if place == "out" then
			unnamed[account] = unnamed[account] or window.lead == true
			continue
		end
		local shown = window
		if place or unnamed[account] then
			shown = table.clone(window)
			shown.lead = if window.lead or unnamed[account] then true else nil
			unnamed[account] = nil
			if place then
				shown.credit = wallets[account]
				shown.solo = if place == "solo" then true else nil
				shown.coin = if place == "coin" then true else nil
			end
		end
		table.insert(out, shown)
	end
	return out
end

local function commas(n: number): string
	local s = string.reverse((string.gsub(string.reverse(string.format("%d", n)), "(%d%d%d)", "%1,")))
	return if string.sub(s, 1, 1) == "," then string.sub(s, 2) else s
end

-- `value` to `scale`ths, never rounded in the reader's favor: down for what's left, up (`up`) for what's spent. (The
-- epsilon keeps 0.29 * 100 at 29.)
local function rounded(value: number, scale: number, up: boolean): number
	return if up then math.ceil(value * scale - 1e-6) / scale else math.floor(value * scale + 1e-6) / scale
end

local UNITS = { { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } } :: { { any } }
-- Three figures and a unit: `48.2K`, `1.25M`.
local function short(value: number, up: boolean): string
	for i, unit in UNITS do
		if value >= unit[1] then
			local v = value / unit[1]
			local digits = if v >= 100 then 0 elseif v >= 10 then 1 else 2
			v = rounded(v, 10 ^ digits, up)
			if v >= 1000 and i > 1 then
				return "1" .. UNITS[i - 1][2]
			end
			local s = string.format("%." .. tostring(digits) .. "f", v)
			return (if digits > 0 then (string.gsub((string.gsub(s, "0+$", "")), "%.$", "")) else s) .. unit[2]
		end
	end
	return commas(rounded(value, 1, up))
end

local SYMBOLS: { [string]: string } = { USD = "$", EUR = "€", GBP = "£" }
-- Money: to the cent, from 10,000 to the unit, from a million short; `brief` (several providers on the line, a narrow
-- pane) from 100 to the unit and from 10,000 short.
local function money(value: number, currency: string, brief: boolean, up: boolean): string
	local symbol = SYMBOLS[currency]
	local function named(s: string): string
		return if symbol then symbol .. s else s .. NBSP .. currency
	end
	if value >= (if brief then 1e4 else 1e6) then
		return named(short(value, up))
	elseif value >= (if brief then 100 else 1e4) then
		return named(commas(rounded(value, 1, up)))
	end
	local cents = math.floor(rounded(value, 100, up) * 100 + 0.5)
	if cents <= 0 and value > 0 then
		return "<" .. named("0.01")
	end
	return named(commas(cents // 100) .. "." .. string.format("%02d", cents % 100))
end

-- Credits: whole, from a million short; `brief` from a thousand.
local function count(value: number, brief: boolean, up: boolean): string
	if value >= (if brief then 1e3 else 1e6) then
		return short(value, up)
	end
	local n = rounded(value, 1, up)
	return if n <= 0 and value > 0 then "<1" else commas(n)
end

-- What `wallet` says: what's left (`48,200 credits`, `$87.60 left`, `9,987 credits left` of a cap), or with Shares on
-- Used (`used`) what's spent of a cap (`$12.40 spent`, `13 credits spent`). A balance has no cap, so it says what's left
-- either way, and spending without one what's spent. `brief`: see `money`; `bare`: without the word after what's left.
-- `spent` always stays, so an amount alone is what's left, as a share alone is.
function M.say(wallet: Wallet, used: boolean, brief: boolean, bare: boolean): Said
	local currency = wallet.currency
	local function amount(value: number, up: boolean): string
		return if currency then money(value, currency :: string, brief, up) else count(value, brief, up)
	end
	if wallet.unlimited then
		return { amount = if brief then "∞" else "unlimited", word = if bare then "" else "credits", tone = "ok" }
	elseif wallet.left == nil then
		return { amount = amount(wallet.used or 0, true), word = "spent", tone = "ok" }
	end
	local left, cap = wallet.left :: number, wallet.cap
	local share: number? = if cap and (cap :: number) > 0 then math.clamp(left / (cap :: number) * 100, 0, 100) else nil
	-- as a window's: amber at 25% left, red at 10%. A balance says nothing of how much it was.
	local tone = if share == nil then "ok" elseif share <= 10 then "bad" elseif share <= 25 then "warn" else "ok"
	if used and share then
		return { amount = amount(wallet.used or (cap :: number) - left, true), word = if currency or bare then "spent" else "credits spent", tone = tone, share = share }
	end
	local word = if bare then "" elseif currency then "left" elseif share then "credits left" else "credits"
	return { amount = amount(left, false), word = word, tone = tone, share = share }
end

-- A wallet's rows in the card, under its account's windows, which stay as they are (but the one that measures the same
-- money, whose place they take): the coins and what it is, with its amount at the right, over a meter where a cap gives
-- it a share; then the other side of the cap, and how old the amount is while it is old. `image`: the coins.
function M.rows(wallet: Wallet, used: boolean, image: string?): { any }
	local said = M.say(wallet, used, false, false)
	local currency = wallet.currency
	local name = if wallet.used then "Pay-per-use" elseif currency then "Balance" else "Credits"
	local ink = if said.tone == "ok" then M.TINT elseif said.tone == "warn" then "var(--warn)" else "var(--bad)"
	local rows: { any } = {
		{
			text = "   " .. name,
			right = if said.word == "credits" then said.amount else said.amount .. " " .. said.word,
			color = if said.tone == "ok" then M.TINT else "var(--oc-win-" .. said.tone .. ")",
			icons = if image then { { cell = 0, kind = "logo", image = image } } else nil,
			share = if said.share then (if used then 100 - said.share else said.share) / 100 else nil,
			a = ink,
			b = ink,
		},
	}
	local function note(text: string, color: string)
		table.insert(rows, { text = "  " .. text, color = color })
	end
	if wallet.left and wallet.cap then
		local other = M.say(wallet, not used, false, false)
		local cap = wallet.cap :: number
		local whole = if currency then string.gsub(money(cap, currency :: string, false, false), "%.00", "") else count(cap, false, false)
		note(other.amount .. " " .. other.word .. " of " .. whole, "var(--oc-mute)")
	elseif wallet.left == nil and not wallet.unlimited then
		note("no cap set", "var(--oc-mute)")
	end
	if wallet.as_of then
		note(wallet.as_of :: string, "var(--oc-warn)")
	end
	return rows
end

-- Everything about a wallet that the line and the card draw.
function M.signature(wallet: Wallet): string
	return string.format(
		"%s:%s:%s:%s:%s:%s",
		tostring(wallet.left),
		tostring(wallet.used),
		tostring(wallet.cap),
		tostring(wallet.unlimited),
		wallet.currency or "",
		wallet.as_of or ""
	)
end

-- omp before 19.8.16 leaves the balance out of its Codex report, so there the extension asks Codex for it with omp's
-- login, which it only does while this file is beside the cache: there while the setting is on. Every window keeps it
-- so, each looking only when the setting changes and after a reload, until the file is as it should be.
local FILE = "/.omp/cache/usage-remaining.credits"
local TEXT = "The Tern plugin omp Usage keeps this file here while its Credits setting is on: its omp extension then shows your Codex credit balance, and reads it from Codex on omp before 19.8.16.\n"
local synced: boolean? = nil
function M.sync()
	local home = tern.getenv("USERPROFILE") or tern.getenv("HOME")
	if home == nil or home == "" then
		return
	end
	local ok, value = pcall(tern.kv.get, M.KV)
	local on = ok and (value == "empty" or value == "always")
	if on == synced then
		return
	end
	local path = (home :: string) .. FILE
	local found, there = pcall(tern.fs.exists, path)
	synced = nil
	if found and there == on then
		synced = on
	elseif found and on then
		pcall(tern.fs.write, path, TEXT)
	elseif found then
		pcall(tern.fs.remove, path)
	end
	-- Tern 1.0.8 and later are still at it here, and either can fail (the folder isn't there before omp first runs, or
	-- the file is held): the next poll looks, and tries again.
end

return M
