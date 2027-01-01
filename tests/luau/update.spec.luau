--!strict
-- update.luau in a linked clone: Download Update's fast-forward, and what a window makes of its end when Tern's
-- reload ended the VM that started it (the end comes to the new VM as `process_exit`), plus the load-time check that
-- drops a pending update the clone already has (T2.3). Then an installed copy's: landing its files, finishing one that
-- couldn't, and the windows that load meanwhile, on Terns that write at once and (from 1.0.8 on) later.
local T = require("./t")
local H = require("./harness")

local describe, it, eq, ok = T.describe, T.it, T.eq, T.ok

local NOW = 1795400000000
local DIR = "C:/plugins/omp-usage"
local C2 = "c2c2c2c2c2c2c2c2c2c2c2c2c2c2c2c2c2c2c2c2"
local KV_PENDING = "omp-usage.update-pending"
local KV_MERGING = "omp-usage.update-merging"
local KV_OUTCOME = "omp-usage.update-outcome"
local KV_APPLYING = "omp-usage.update-applying"
local PENDING = { sha = C2, short = "c2c2c2c", version = "9.1.0", latest = C2 }

local function merging(extra: any?): any
	local m: any = { sha = C2, name = "9.1.0", pid = 4242, window = "window-1", extension = false, at = NOW // 1000 }
	for key, value in extra or {} do
		m[key] = value
	end
	return m
end

-- A window of a linked clone (its `.git` is there) whose git answers `merge-base --is-ancestor` with `has` (0: HEAD
-- has the commit, 1: it doesn't); update checks are off, so only what a load does runs.
local function clone_window(kv: { [string]: any }, has: number): (any, any)
	local store = H.kv_store(kv)
	store.set("omp-usage.update-every", "off")
	local w = H.world({ now = NOW, kv = store, files = { [DIR .. "/.git"] = true } })
	w.tern.plugin.dir = DIR
	w.processes = function(argv: { string }, _opts: any): any
		if argv[2] == "merge-base" then
			return { status = has }
		elseif argv[2] == "diff" then
			return { status = 0, stdout = "render.luau\n" }
		elseif argv[2] == "merge" then
			return { status = 0, pid = 4242 }
		end
		return { status = 0, stdout = "" }
	end
	local update = w:load("update")
	return w, update
end

local function process_exit(w: any, ev: any)
	for _, handler in w.handlers.process_exit or {} do
		handler(ev, w.cx)
	end
end

local function exit_event(status: number, stderr: string?): any
	return { pid = 4242, status = status, stdout = "", stderr = stderr or "", timed_out = false }
end

describe("a clone's Download Update", function()
	it("fast-forwards with a process whose end lands it", function()
		local w, update = clone_window({ [KV_PENDING] = PENDING }, 1)
		update.download(w.cx)
		w:advance(1600) -- every window's panel gets to see it coming first
		eq(w.ran[#w.ran], "git merge --ff-only --quiet " .. C2, "the fast-forward")
		local m = w.kv.get(KV_MERGING)
		eq({ m and m.sha, m and m.pid, m and m.window }, { C2, 4242, "window-1" }, "its record, for the next VM")
		w.children[4242].opts.exit({ status = 0, stdout = "", stderr = "" }, w.cx)
		eq(#w.toasts, 1, "one toast")
		eq({ w.toasts[1].level, w.toasts[1].text }, { "success", "omp Usage updated to 9.1.0" })
		eq({ w.kv.get(KV_MERGING), w.kv.get(KV_PENDING) }, { nil, nil }, "nothing pending or merging")
	end)

	it("when a reload ends its VM first, reports the fast-forward's end once, from `process_exit`", function()
		local w = clone_window({ [KV_PENDING] = PENDING, [KV_MERGING] = merging() }, 1)
		w:advance(3000) -- the load's check: HEAD doesn't have it yet, and it's recent: wait for its end
		eq({ #w.toasts, w.kv.get(KV_MERGING) ~= nil }, { 0, true }, "still waiting")
		process_exit(w, exit_event(0))
		eq(#w.toasts, 1, "one toast")
		eq({ w.toasts[1].level, w.toasts[1].text }, { "success", "omp Usage updated to 9.1.0" })
		eq({ w.kv.get(KV_MERGING), w.kv.get(KV_PENDING) }, { nil, nil }, "nothing pending or merging")
		local outcome = w.kv.get(KV_OUTCOME)
		eq({ outcome.ok, outcome.reason, outcome.version }, { true, "updated", "9.1.0" }, "outcome")
		process_exit(w, exit_event(0))
		eq(#w.toasts, 1, "an end said twice is said once")
	end)

	it("when HEAD already has it at load (its end went with the old VM), says so once", function()
		local w = clone_window({ [KV_PENDING] = PENDING, [KV_MERGING] = merging() }, 0)
		w:advance(3000)
		eq({ #w.toasts, w.toasts[1] and w.toasts[1].text }, { 1, "omp Usage updated to 9.1.0" }, "the load says it")
		process_exit(w, exit_event(0))
		eq(#w.toasts, 1, "the late `process_exit` says nothing more")
	end)

	it("says why a fast-forward failed, and keeps the update on offer", function()
		local w = clone_window({ [KV_PENDING] = PENDING, [KV_MERGING] = merging(), [KV_APPLYING] = { name = "9.1.0", at = NOW // 1000 } }, 1)
		w:advance(3000)
		process_exit(w, exit_event(128, "fatal: Not possible to fast-forward, aborting.\n"))
		eq({ #w.toasts, w.toasts[1] and w.toasts[1].level, w.toasts[1] and w.toasts[1].text, w.toasts[1] and w.toasts[1].sub }, { 1, "error", "omp Usage didn't update", "Not possible to fast-forward, aborting." })
		eq({ w.kv.get(KV_MERGING), w.kv.get(KV_APPLYING) }, { nil, nil }, "nothing merging or applying")
		eq(w.kv.get(KV_PENDING) ~= nil, true, "still pending")
	end)

	it("names the files with changes of your own that stopped a fast-forward", function()
		local function said(files: { string }): string
			local w = clone_window({ [KV_PENDING] = PENDING, [KV_MERGING] = merging() }, 1)
			w:advance(3000)
			local lines = "error: Your local changes to the following files would be overwritten by merge:\n\t" .. table.concat(files, "\n\t") .. "\nPlease commit your changes or stash them before you merge.\nAborting\n"
			process_exit(w, exit_event(1, lines))
			return w.toasts[1] and w.toasts[1].sub
		end
		local message = "Your local changes to the following files would be overwritten by merge: "
		eq(said({ "render.luau", "my data.luau" }), message .. "render.luau, my data.luau")
		eq(said({ "a", "b", "c", "d", "e" }), message .. "a, b, c and 2 more", "no more than three")
	end)

	it("ignores the end of another process", function()
		local w = clone_window({ [KV_PENDING] = PENDING, [KV_MERGING] = merging() }, 1)
		w:advance(3000)
		process_exit(w, { pid = 999, status = 0, stdout = "", stderr = "", timed_out = false })
		eq({ #w.toasts, w.kv.get(KV_MERGING) ~= nil }, { 0, true })
	end)

	it("toasts only in the window that started it, but every window drops the pending update", function()
		local w = clone_window({ [KV_PENDING] = PENDING, [KV_MERGING] = merging({ window = "window-2" }) }, 1)
		w:advance(3000)
		process_exit(w, exit_event(0))
		eq(#w.toasts, 0, "no toast here")
		eq({ w.kv.get(KV_MERGING), w.kv.get(KV_PENDING) }, { nil, nil }, "nothing pending or merging")
	end)

	it("forgets a fast-forward whose end never came, after two minutes", function()
		local w = clone_window({ [KV_PENDING] = PENDING, [KV_MERGING] = merging({ at = NOW // 1000 - 200 }) }, 1)
		w:advance(3000)
		eq({ w.kv.get(KV_MERGING), #w.toasts }, { nil, 0 })
	end)
end)

describe("a clone at load", function()
	it("drops a pending update its HEAD already has (pulled by hand)", function()
		local w, update = clone_window({ [KV_PENDING] = PENDING }, 0)
		ok(update.pending() ~= nil, "pending before")
		w:advance(3000)
		eq({ update.pending(), #w.toasts }, { nil, 0 })
	end)

	it("keeps a pending update its HEAD doesn't have", function()
		local w, update = clone_window({ [KV_PENDING] = PENDING }, 1)
		w:advance(3000)
		ok(update.pending() ~= nil)
	end)
end)

local DATA = "C:/plugin-data/omp-usage"
local KV_LANDING = "omp-usage.update-landing"
local KV_INSTALLED = "omp-usage.installed"
-- What an installed copy has before the update, and what the update is made of: it changes three files, adds one in a
-- folder of its own, and its history deleted the old folder's.
local BEFORE = { ["plugin.toml"] = 'version = "9.0.0"\n', ["update.luau"] = "9.0.0", ["render.luau"] = "9.0.0", ["old/gone.luau"] = "9.0.0", ["mine.txt"] = "the user's" }
local AFTER = { ["plugin.toml"] = 'version = "9.1.0"\n', ["update.luau"] = "9.1.0", ["render.luau"] = "9.1.0", ["new/part.luau"] = "9.1.0" }

-- A window of that copy, with the update pending and its mirror there; `like`: the window whose disk and `tern.kv` it
-- shares. `later`: on Tern 1.0.8 or later (see the harness's disk).
local function copy_window(later: boolean, like: any?, key: string?): (any, any)
	local store, files = if like then like.kv else H.kv_store(), if like then like.files else {}
	if like == nil then
		store.set("omp-usage.update-every", "off")
		store.set("omp-usage.setup-at", NOW // 1000) -- the omp extension is set up
		store.set(KV_PENDING, PENDING)
		files[DATA .. "/source/HEAD"] = "ref"
		files[DIR .. "/upstream"] = "https://example.invalid/omp-usage.git\n"
		for path, text in BEFORE do
			files[DIR .. "/" .. path] = text
		end
	end
	local w = H.world({ now = if like then like.epoch_ms else NOW, kv = store, files = files, key = key })
	w.disk, w.later = true, later
	w.tern.plugin.dir = DIR
	w.processes = function(argv: { string }, opts: any): any
		if table.find(argv, "checkout") then
			for path, text in AFTER do
				w.files[opts.cwd .. "/" .. path] = text
			end
		elseif table.find(argv, "ls-files") then
			return { status = 0, stdout = "new/part.luau\0plugin.toml\0render.luau\0update.luau\0" }
		elseif table.find(argv, "log") then
			return { status = 0, stdout = "\nold/gone.luau\0" }
		end
		return { status = 0, stdout = "" }
	end
	return w, w:load("update")
end

-- The copy's files whose text isn't the update's, the ones it deleted that are still there, and "staging" while a
-- staging folder is.
local function not_landed(w: any): { string }
	local out: { string } = {}
	for path, text in AFTER do
		if w.files[DIR .. "/" .. path] ~= text then
			table.insert(out, path)
		end
	end
	if w.files[DIR .. "/old/gone.luau"] then
		table.insert(out, "old/gone.luau")
	end
	if w.tern.fs.exists(DATA .. "/staging") then
		table.insert(out, "staging")
	end
	table.sort(out)
	return out
end

local function said(w: any): { string }
	local out: { string } = {}
	for _, toast in w.toasts do
		table.insert(out, toast.text)
	end
	return out
end

describe("an installed copy's Download Update", function()
	for _, later in { false, true } do
		local on = if later then "on Tern 1.0.8, " else "on Tern 1.0.7, "

		it(on .. "lands the update's files and deletes what it dropped", function()
			local w, update = copy_window(later)
			update.download(w.cx)
			w:advance(2000)
			eq(not_landed(w), {})
			eq(w.files[DIR .. "/mine.txt"], "the user's", "a file of the user's own stays")
			eq({ w.kv.get(KV_LANDING), w.kv.get(KV_PENDING), w.kv.get(KV_INSTALLED) }, { nil, nil, { sha = C2, version = "9.1.0" } } :: { any })
			eq(said(w), { "omp Usage updated to 9.1.0" })
		end)

		it(on .. "says why when a file can't be written, and the next load finishes it", function()
			local w, update = copy_window(later)
			w.held[DIR .. "/render.luau"] = true
			update.download(w.cx)
			w:advance(2000)
			eq(said(w), { "omp Usage didn't update" })
			eq(w.toasts[1].sub, "render.luau: Access is denied. (os error 5)", "the reason")
			eq({ w.kv.get(KV_LANDING).sha, w.kv.get(KV_INSTALLED) }, { C2, nil }, "still landing")
			eq(w.files[DIR .. "/plugin.toml"], BEFORE["plugin.toml"], "plugin.toml goes once all the others are in")
			eq(update.landing(), "9.1.0", "the panel says it's finishing")

			local again = copy_window(later, w)
			again:advance(100)
			eq(not_landed(again), {})
			eq({ again.kv.get(KV_LANDING), again.kv.get(KV_INSTALLED).sha }, { nil, C2 })
			eq(said(again), { "omp Usage finished updating to 9.1.0" })
		end)
	end

	it("is left to the window that's copying by one that loads meanwhile", function()
		local w, update = copy_window(true)
		update.download(w.cx)
		w:advance(1500) -- its writes are under way
		eq(#not_landed(w), 6, "nothing in yet")
		local other = copy_window(true, w, "window-2")
		other:advance(400)
		eq(#not_landed(w), 6, "the other window doesn't copy")
		w:advance(100)
		eq(not_landed(w), {})
		other:advance(5000)
		eq({ said(w), said(other) }, { { "omp Usage updated to 9.1.0" }, {} }, "said once")
	end)

	it("is finished by another window when the reload took the one that was copying", function()
		local w, update = copy_window(true)
		update.download(w.cx)
		w:advance(1500) -- and it never gets any further
		local two, three = copy_window(true, w, "window-2"), copy_window(true, w, "window-3")
		for _ = 1, 50 do
			two:advance(100)
			three:advance(100)
		end
		eq({ w.kv.get(KV_LANDING), w.kv.get(KV_INSTALLED).sha }, { nil, C2 })
		eq(w.files[DIR .. "/plugin.toml"], AFTER["plugin.toml"])
		local both = said(two)
		table.move(said(three), 1, #said(three), #both + 1, both)
		eq(both, { "omp Usage finished updating to 9.1.0" }, "by one of them")
	end)

	it("clones its mirror again only once what a cut-off clone left is gone", function()
		local w, update = copy_window(true)
		local left: { string }? = nil
		w.processes = function(argv: { string }, _opts: any): any
			if table.find(argv, "clone") then
				left = w.tern.fs.list(DATA .. "/source")
				return { status = 128, stderr = "fatal: offline" }
			end
			return { status = if table.find(argv, "rev-parse") then 128 else 0, stdout = "" }
		end
		update.check(w.cx, true)
		w:advance(100)
		eq(left, {}, "what git finds there")
	end)
end)

local TIP = "d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4d4"

-- The notes (the Markdown) on the update card a manual check of a clone opens, when its upstream has `commits`
-- (newest first), every one changing the plugin.
local function card_notes(commits: { { subject: string, body: string } }): string
	local records: { string } = {}
	for i, commit in commits do
		local sha = string.format("%040x", i)
		table.insert(records, sha .. "\31" .. string.sub(sha, 34) .. "\31" .. "2 hours ago\31Tester\31" .. commit.subject .. "\31" .. commit.body .. "\30\n")
	end
	local store = H.kv_store()
	store.set("omp-usage.update-every", "off")
	local w = H.world({ now = NOW, kv = store, files = { [DIR .. "/.git"] = true } })
	w.tern.plugin.dir = DIR
	w.processes = function(argv: { string }, _opts: any): any
		local verb = argv[2]
		if verb == "rev-parse" then
			return { status = 0, stdout = if argv[3] == "--abbrev-ref" then "origin/main\n" elseif argv[3] == "--short" then "a1a1a1a\n" else TIP .. "\n" }
		elseif verb == "rev-list" then
			local n = tostring(#commits)
			return { status = 0, stdout = if table.find(argv, "--left-right") then "0\t" .. n .. "\n" else n .. "\n" }
		elseif verb == "log" then
			return { status = 0, stdout = table.concat(records) }
		elseif verb == "show" then
			return { status = 0, stdout = 'version = "9.1.0"\n' }
		elseif verb == "ls-remote" then
			return { status = 0, stdout = "https://github.com/owner/omp-usage.git\n" }
		end
		return { status = 0, stdout = "" }
	end
	local opened: any = nil
	w.cx.canvas.open = function(_self: any, spec: any): number
		opened = spec
		return 7
	end
	w:load("update").check(w.cx, true)
	ok(opened ~= nil, "the card opened")
	local function md(node: any): string?
		if type(node) ~= "table" then
			return nil
		end
		if node.ui == "md" then
			return node.args[1]
		end
		for _, child in node.args or node do
			local found = md(child)
			if found then
				return found
			end
		end
		return nil
	end
	return md(opened.view) :: string
end

describe("the update card's notes", function()
	it("show a long message in full, whatever character ends its first 4,000 bytes", function()
		for _, character in { "é", "文" } do
			local body = string.rep("x", 3999) .. character .. " Restart your omp sessions after updating."
			local notes = card_notes({ { subject = "Long notes", body = body } })
			ok(utf8.len(notes) ~= nil, "valid UTF-8 after " .. character)
			ok(string.find(notes, body, 1, true) ~= nil, "the whole message after " .. character)
		end
	end)

	it("say what a message's picture shows, and never load it", function()
		local notes = card_notes({ { subject = "New look", body = "Before ![the old bar](https://example.com/a.png) and after." } })
		eq(string.find(notes, "![", 1, true), nil, "no picture")
		ok(string.find(notes, "the old bar", 1, true) ~= nil, "its text")
	end)

	it("list every new commit, past a hundred of them", function()
		local commits = {}
		for i = 150, 1, -1 do
			table.insert(commits, { subject = "Change " .. i, body = "What change " .. i .. " does." })
		end
		local notes = card_notes(commits)
		for i = 1, 150 do
			ok(string.find(notes, "### Change " .. i .. "\n", 1, true) ~= nil, "change " .. i)
		end
		eq(string.find(notes, "earlier commit", 1, true), nil, "no link to the rest")
	end)

	it("end whole commits, the newest always, and link to the ones past 256 KB", function()
		local big = string.rep("y", 300 * 1024)
		local notes = card_notes({
			{ subject = "Newest", body = big .. " end of the newest." },
			{ subject = "Middle", body = big },
			{ subject = "Oldest", body = big },
		})
		ok(string.find(notes, " end of the newest.", 1, true) ~= nil, "the newest in full")
		eq(string.find(notes, "### Middle", 1, true), nil, "no part of the next")
		ok(
			string.find(notes, "[…and 2 earlier commits](https://github.com/owner/omp-usage/compare/a1a1a1a..." .. TIP .. ")", 1, true) ~= nil,
			"a link to the other two"
		)
	end)
end)

return true -- run.mjs checks it: the Luau CLI's `require` returns a file's compile error instead of raising it
