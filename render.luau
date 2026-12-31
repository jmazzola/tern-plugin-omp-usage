--!strict
-- How omp Usage draws: the line over the composer's context hairline, its tips and comets, the hover card, and the
-- sheets that carry them (window.luau's header tells the design). It builds them from a model of the line
-- (data.luau); window.luau decides when, and the settings panel (panel.luau) previews them.
local data = require("./data")
local detail_view = require("./details")
local icons = require("./icons")
local credits = require("./credits")

type Detail = data.Detail
type Group = data.Group
type Model = data.Model
type Settings = data.Settings
type Window = data.Window

local now_ms = data.now_ms
local clock_of = data.clock_of
local reset_text = data.reset_text
local tone_of = data.tone_of
local is_fable = data.is_fable
local window_name = data.window_name
local window_short = data.window_short
local palette_for = data.palette_for
local pace_text = data.pace_text
local plan_in = data.plan_in
local line_parts = data.line_parts
local share_of = data.share_of
local share_label = data.share_label
local share_word = data.share_word
local share_said = data.share_said

-- A window's share left as it reads, to tell the lowest of several by: `<1%` (`under`), whose `pct` is 0 as an
-- empty window's is, comes after `0%`.
local function left_read(window: Window): number
	return window.pct + (if window.under then 0.5 else 0)
end

local SHEET = "usage"
-- A saved reset expiring this soon reads `--warn` in the card (the extension flags it with `!` in the line).
local RESET_WARN_MS = 5 * 86400 * 1000
-- How long a change's comets run; a comet for quota that came back is `--ok`, else its bar's color.
local PULSE_MS = 1400
local PULSE_UP = "var(--ok)"

-- The line's geometry. Its 10px var(--mono) is Berkeley Mono: every glyph it uses is 6px wide.
local GLYPH = 6
local NBSP = "\194\160" -- U+00A0, which joins a window's parts so it wraps whole
local BAR = "━"
local BAR_GLYPHS = 8
local COMPACT_BAR_GLYPHS = 6 -- with two providers on the line
local CROWDED_BAR_GLYPHS = 4 -- with three or more providers on the line
local BAR_Y = 7.25 -- px: the bar glyphs' center in the line's 13px box
-- A bar's lit tip; on a line of three or more providers, whose bars are 24px, half as wide, so the stretch a
-- forecast draws paler before it shows beside it (84% to 64% is 5px there).
local TIP_W, TIP_H = 10, 6
local TIP_CROWDED_W = 5
-- A forecast on a bar or a meter (see details.luau's Going): what goes by the reset is the bar's color at PALE
-- percent of its strength over the track, or for a window that runs out first the warning color at PALE_AHEAD (paler
-- amber reads as tan). Less than 42 is hard to tell from the track in some providers' colors, more from what stays.
-- Before a paler stretch the fill starts at SOLID percent instead of 40, so that all of what stays is stronger than
-- what goes and the bar doesn't seem to end twice.
local PALE, PALE_AHEAD, SOLID = 42, 68, 65
-- Blocks: a block a glyph, BLOCK_W px by BLOCK_H with a px between, leaning BLOCK_LEAN px sideways for each px down
-- (1 in 2 puts every step of an edge on a whole px, and is the lean of the `▰` glyphs they were) unless they stand
-- upright. A bar with anything in it is filled BLOCK_MIN px at least: 2px of its first block.
local BLOCK_W, BLOCK_H, BLOCK_LEAN, BLOCK_MIN = 5, 6, 0.5, 2.5
-- Ring (its id is `arc`: see data.luau's STYLES): a ring ARC_PX across over ARC_GLYPHS blank glyphs, its band from
-- ARC_IN to ARC_OUT px out from its middle. With anything in it it shows at least ARC_MIN of a turn, and its light is
-- a dot ARC_DOT px across on the band, where it stands.
local ARC_GLYPHS, ARC_PX, ARC_IN, ARC_OUT, ARC_MIN, ARC_DOT = 2, 11, 3, 5.2, 0.06, 3.4
-- Dial's glyphs (its id is `ring`), a quarter apart (all 0.6em wide in the line's font, too).
local DIALS = { "○", "◔", "◑", "◕", "●" }
-- A stacked line (Display's Stacked): at most this many rows, 15px apart (its font's line height).
local STACK_ROWS = 4
local LINE_ROW = 15
-- Above the hairline, the line's box ends this far over the meter: Tern (0.9.32) draws the context labels (`29%`,
-- `1M`) from 1px above the meter's top, and the backdrop's 1px rim and drop shadow reach below the box. 2px of room
-- left the rim on the labels' glyphs; LIFT_PX clears them, and the room above the composer grows by the same amount.
local LIFT_PX = 5
local ROOM_PX = 15 + LIFT_PX - 2
-- Spine draws its context labels (`2%`, `1M`) under the hairline, in a 14px box from the meter's top, right where
-- the line goes: the line goes under them (SPINE_UNDER px under the meter, its target's 1px over the line clear of
-- the box), and Spine's room above the input grows to match.
local SPINE_UNDER = 14
local SPINE_ROOM_PX = ROOM_PX + SPINE_UNDER - 9
-- How far over the composer's column Tern draws the meter: 13px in Tern 0.9.40, 11.5px from 0.9.57. The hover target
-- is placed from the column, so its copy of the line lands on the line only with this right (a px off, the line sat
-- that much off its capsule and jumped when hovered).
local METER_ABOVE = 11.5
-- How far over the column Tern lifts the meter over its agents tray (before TRAY_LIFT): 12px. The target goes
-- as much lower there as this is less than METER_ABOVE.
local TRAY_METER_ABOVE = 12
local TRAY_SHIFT = METER_ABOVE - TRAY_METER_ABOVE
-- TRAY_SHIFT as a term added in a `calc()`.
local TRAY_TERM = (if TRAY_SHIFT < 0 then " - " else " + ") .. tostring(math.abs(TRAY_SHIFT)) .. "px"
-- Spine's padding over its composer column in Tern 0.9.45 (`.sf-chat-spine.sf-dock > .sf-col`), and while folded.
local SPINE_PAD_TOP, SPINE_FOLDED_PAD_TOP = 12, 5
-- A single line too wide for its box ends in three dots, in DOTS_PX it keeps free for them at its end.
local DOTS_PX = 12
-- The slack in a test of a box's width against a threshold (see `within`).
local EDGE = 0.25
-- How far the hover card may pass its target's far end: to about the composer's edge.
local CARD_PASS = 12
-- The plan pill's gold, in the card and on the line.
local PLAN_A, PLAN_B = "light-dark(#b7791f, #f6c453)", "light-dark(#975a16, #d69e2e)"
-- The comet: its head and trail, and where in the run (0–1) it sets off, arrives and has flared.
local HEAD_W, HEAD_H = 18, 7
local TRAIL_W, TRAIL_H = 34, 2
local RUN_SET, RUN_ARRIVE, RUN_FLARE = 0.05, 0.6, 0.72
local RUN_STOPS = { 0, 0.05, 0.12, 0.2, 0.28, 0.36, 0.44, 0.52, 0.6, 0.66, 0.72, 0.84, 1 }
-- The compact hover summary: 11px var(--mono) in 18px rows. Full quantities use native UI nodes.
local CARD_ROW = 18
local CARD_INDENT = "  "

-- `moved`: the windows (by provider and label) whose share changed, and which way.
export type Pulse = { seq: number, until_ms: number, moved: { [string]: string } }
-- Both views consume the same scoped rows. The hover uses text/meters; the native details view also uses
-- heading and semantic value fields, without parsing formatted labels or recalculating quota quantities.
type Row = detail_view.Row

local last_css: string? = nil
-- The card's rows for the last model (see `card`).
local card_for: string? = nil
local card_rows: { Row } = {}
-- For the card `card` last built: how many rows each account shown in full takes, by `<group key>/<account>`
-- (the panel reads it straight after a `fixed = "all"` card, to find the picks that make the tallest card).
local card_runs: { [string]: number } = {}

-- The card's memo and the rows each account took in the card `card` last built, for the panel's preview
-- (panel.luau): it builds trial cards to measure them, then puts the memo back.
local function card_memo(): (string?, { Row })
	return card_for, card_rows
end

local function set_card_memo(key: string?, rows: { Row })
	card_for, card_rows = key, rows
end

local function last_card_runs(): { [string]: number }
	return card_runs
end

-- `s` as a CSS string. Tern reads a `;`, a brace or `/*` in one as text (checked with a `content`), so only the
-- quote and the backslash are escaped; a line break would end the string, and goes with any other control
-- character.
local function css_string(s: string): string
	return '"' .. s:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("%c", " ") .. '"'
end

-- Fills `$NAME` placeholders (CSS has no `$`).
local function fill(template: string, vars: { [string]: string }): string
	return (string.gsub(template, "%$([%w_]+)", function(name: string): string
		local value = vars[name]
		assert(value, "no value for $" .. name)
		return value
	end))
end

local function num(x: number, places: number?): string
	local s = string.format("%." .. tostring(places or 2) .. "f", x)
	s = (string.gsub(s, "0+$", ""))
	s = (string.gsub(s, "%.$", ""))
	return if s == "-0" then "0" else s
end

-- A color as a gradient stop: Tern drops a stop whose color is a `var()` holding `light-dark()` (the theme's
-- tokens can be), but takes it inside a relative color.
local function solid(color: string): string
	return "rgb(from " .. color .. " r g b)"
end

local function faded(color: string, percent: number): string
	return string.format("rgb(from %s r g b / %d%%)", color, percent)
end

-- What goes by a window's reset, on the line: `color` at `percent` over the track, as the card's meters draw it, whose
-- track lies under it. Without the track a silver bar's (z.ai) looked like the track itself.
local function pale_of(color: string, percent: number): string
	return string.format("rgb(from color-mix(in srgb, %s %d%%, var(--ou-track)) r g b)", color, percent)
end

-- A glyph offset on the line as a length: its 10px var(--mono) is Berkeley Mono, whose glyphs (letters, digits,
-- box drawing, `·`, no-break space) are all 0.6em wide.
local function em(glyph: number): string
	return num(glyph * 0.6, 3) .. "em"
end

local function glyph_count(s: string): number
	local _, n = string.gsub(s, "[^\128-\191]", "") -- UTF-8: every byte that doesn't continue a character
	return n
end

-- What Tern (0.9.53) draws from its fallback fonts an em wide, in the line's font and the card's: East Asian scripts
-- (but their half-width forms, see `drawn_w`) and emoji, those of the symbol blocks that show as emoji by default
-- included. Every other character is a glyph wide, the font's own or not.
local WIDE: { { number } } = {
	{ 0x1100, 0x115F }, { 0x231A, 0x231B }, { 0x23E9, 0x23EC }, { 0x23F0, 0x23F0 }, { 0x23F3, 0x23F3 }, { 0x25FD, 0x25FE },
	{ 0x2614, 0x2615 }, { 0x2648, 0x2653 }, { 0x267F, 0x267F }, { 0x2693, 0x2693 }, { 0x26A1, 0x26A1 }, { 0x26AA, 0x26AB },
	{ 0x26BD, 0x26BE }, { 0x26C4, 0x26C5 }, { 0x26CE, 0x26CE }, { 0x26D4, 0x26D4 }, { 0x26EA, 0x26EA }, { 0x26F2, 0x26F3 },
	{ 0x26F5, 0x26F5 }, { 0x26FA, 0x26FA }, { 0x26FD, 0x26FD }, { 0x2705, 0x2705 }, { 0x270A, 0x270B }, { 0x2728, 0x2728 },
	{ 0x274C, 0x274C }, { 0x274E, 0x274E }, { 0x2753, 0x2755 }, { 0x2757, 0x2757 }, { 0x2795, 0x2797 }, { 0x27B0, 0x27B0 },
	{ 0x27BF, 0x27BF }, { 0x2B1B, 0x2B1C }, { 0x2B50, 0x2B50 }, { 0x2B55, 0x2B55 }, { 0x2E80, 0x303E }, { 0x3041, 0x4DBF },
	{ 0x4E00, 0xA4CF }, { 0xA960, 0xA97F }, { 0xAC00, 0xD7A3 }, { 0xF900, 0xFAFF }, { 0xFE30, 0xFE4F }, { 0xFF01, 0xFF60 },
	{ 0xFFE0, 0xFFE6 }, { 0x1F004, 0x1F004 }, { 0x1F0CF, 0x1F0CF }, { 0x1F18E, 0x1F18E }, { 0x1F191, 0x1F19A },
	{ 0x1F1E6, 0x1F3FA }, { 0x1F400, 0x1FAFF }, { 0x20000, 0x3FFFD },
}
-- What belongs to the character it follows: combining marks (a keycap's box and kana's voicing marks among them), the
-- vowels and finals a Hangul syllable is spelled out with, zero-width and direction marks, joiners, variation
-- selectors, skin tones and a flag's tag letters. All but the marks between words are drawn as one symbol with what
-- they follow, and take no room of their own there but where its font can't put them on it (`marked`).
local NO_WIDTH: { { number } } = {
	{ 0x0300, 0x036F }, { 0x1160, 0x11FF }, { 0x200B, 0x200F }, { 0x202A, 0x202E }, { 0x2060, 0x2069 }, { 0x20D0, 0x20F0 },
	{ 0x3099, 0x309A }, { 0xFE00, 0xFE0F }, { 0xFE20, 0xFE2F }, { 0xFEFF, 0xFEFF }, { 0x1F3FB, 0x1F3FF },
	{ 0xE0000, 0xE0FFF },
}
-- Widths are counted in thousandths of an em, so that whole characters add up to whole numbers (kana, to the
-- fraction they draw at): a glyph is 0.6em, and a px of the line's 10px font 0.1em.
local EM, GLYPH_W, PX_W = 1000, 600, 100
-- Kana, U+3041 to U+30FF, as wide as Tern draws each on Windows, where its fallback font for them is proportional:
-- in the font's own units, 2048 an em (measured in a headless Tern 0.9.53: `ス` 0.779em, `ー` 0.659em). Anywhere
-- else they count an em, as East Asian fonts usually have them: a line measured too wide only loses its last part
-- sooner.
local KANA_EM = 2048
local KANA: { number }? = if tern.runtime.os == "windows"
	then {
		1446, 1712, 1386, 1712, 1128, 1386, 1321, 1649, 1427, 1692, 1712, 1755, 1583, 1702, 1260, 1380, 1645, 1733, 1368, 1522,
		1456, 1573, 1466, 1491, 1708, 1735, 1780, 1794, 1567, 1653, 1649, 1649, 1569, 1599, 1362, 1649, 1712, 1571, 1683, 1501,
		1516, 1794, 1636, 1780, 1841, 1712, 1794, 1812, 1812, 1712, 1767, 1767, 1712, 1735, 1735, 1712, 1712, 1712, 1794, 1808,
		1808, 1583, 1862, 1712, 1712, 1599, 1491, 1780, 1499, 1794, 1296, 1583, 1493, 1438, 1599, 1862, 1599, 1491, 1802, 1794,
		1794, 1583, 1712, 1610, 1411, 1419, 1229, 1229, 1229, 1229, 1024, 1024, 1294, 1325, 2048, 2048, 1321, 1628, 1262, 1491,
		1341, 1559, 1321, 1575, 1430, 1608, 1542, 1640, 1575, 1677, 1575, 1679, 1604, 1675, 1458, 1573, 1712, 1747, 1679, 1704,
		1595, 1688, 1712, 1782, 1511, 1591, 1575, 1694, 1575, 1645, 1434, 1567, 1610, 1575, 1655, 1448, 1481, 1595, 1567, 1538,
		1743, 1364, 1638, 1700, 1696, 1427, 1483, 1495, 1440, 1556, 1599, 1712, 1739, 1733, 1712, 1761, 1769, 1583, 1294, 1628,
		1481, 1563, 1477, 1712, 1399, 1712, 1294, 1425, 1450, 1470, 1735, 1503, 1518, 1272, 1563, 1712, 1712, 1485, 1567, 1638,
		1323, 1434, 1624, 1855, 2025, 1587, 1024, 1350, 1260, 1364, 2048,
	}
	else nil
-- The small katakana after them, U+31F0 to U+31FF (`ㇰ` to `ㇿ`), from the same font.
local KANA_SMALL: { number }? = if KANA
	then { 1214, 1321, 1270, 1214, 1149, 1403, 1214, 1133, 1403, 1436, 1368, 1239, 1092, 1403, 1264, 1403 }
	else nil
-- Kana and the character each makes with a voicing mark after it (U+3099: VOICED) or a semi-voicing one (U+309A:
-- SEMI_VOICED), as Unicode composes the two and Tern draws them: `き` and its mark are `ぎ`, as wide as `ぎ`. 0 for
-- the kana a semi-voicing mark makes a sound of that Unicode has no character for (`か゚`, `セ゚`, `ト゚`): Tern draws
-- each as one symbol, an em wide.
local VOICED: { [number]: number } = {
	[0x3046] = 0x3094, [0x309D] = 0x309E, [0x30A6] = 0x30F4, [0x30EF] = 0x30F7, [0x30F0] = 0x30F8, [0x30F1] = 0x30F9,
	[0x30F2] = 0x30FA, [0x30FD] = 0x30FE,
}
local SEMI_VOICED: { [number]: number } = { [0x30BB] = 0, [0x30C4] = 0, [0x30C8] = 0, [0x31F7] = 0 }
for _, row in { 0x3040, 0x30A0 } do -- hiragana, then katakana
	for at = 0x0B, 0x21, 2 do -- `か` to `ち`
		VOICED[row + at] = row + at + 1
	end
	for at = 0x24, 0x28, 2 do -- `つ`, `て`, `と`
		VOICED[row + at] = row + at + 1
	end
	for at = 0x2F, 0x3B, 3 do -- `は` to `ほ`
		VOICED[row + at], SEMI_VOICED[row + at] = row + at + 1, row + at + 2
	end
	for at = 0x0B, 0x13, 2 do -- `か` to `こ`
		SEMI_VOICED[row + at] = 0
	end
end
-- The accents Tern's font for kana has half an em wide (grave to caron, cedilla, ogonek and a few more), and how
-- wide its fonts for the other East Asian scripts have any (`marked`).
local ACCENTS: { { number } } = {
	{ 0x0300, 0x0308 }, { 0x030A, 0x030C }, { 0x030F, 0x030F }, { 0x0327, 0x0328 }, { 0x0332, 0x0332 }, { 0x0340, 0x0341 },
}
local ACCENT_W = 697
local function among(ranges: { { number } }, code: number): boolean
	for _, range in ranges do
		if code < range[1] then
			return false
		elseif code <= range[2] then
			return true
		end
	end
	return false
end

-- Whether a character belongs to the symbol the one before it (`last`) is of, so that no line breaks before it and
-- `cells` counts it with that symbol: what belongs to what it follows (NO_WIDTH), what follows a joiner (`👩‍💻` is
-- a woman, a joiner and a laptop) and a flag's second letter (`flag`: the one before it is a flag's first).
local function joins(code: number, last: number, flag: boolean): boolean
	if code < 0x0300 then
		return false
	end
	return last == 0x200D or (flag and code >= 0x1F1E6 and code <= 0x1F1FF) or among(NO_WIDTH, code)
end

-- How wide Tern draws a character that starts a symbol, see WIDE: an em, half an em for the half-width forms
-- (`ｶﾀｶﾅ`, U+FF61 to U+FFDC, and the half-width symbols from U+FFE8) or a glyph.
local function drawn_w(code: number): number
	if code < 0x1100 then
		return GLYPH_W
	elseif KANA and code >= 0x3041 and code <= 0x30FF then
		return KANA[code - 0x3040] * EM / KANA_EM
	elseif KANA_SMALL and code >= 0x31F0 and code <= 0x31FF then
		return KANA_SMALL[code - 0x31EF] * EM / KANA_EM
	elseif code >= 0xFF61 and code <= 0xFFEE and (code <= 0xFFDC or code >= 0xFFE8) then
		return EM / 2
	end
	return if among(WIDE, code) then EM else GLYPH_W
end

-- Whether a character is of the symbol blocks or the emoji ones: what a joiner can tie into one emoji.
local function pictorial(code: number): boolean
	return (code >= 0x2190 and code < 0x2E80) or (code >= 0x1F000 and code < 0x20000)
end

-- A symbol with one more character of it (`code`, see `joins`): the character it counts as starting with from
-- then on, and how wide Tern draws it, in the widths `drawn_w` has. `first` started it (0: nothing did) and it was
-- `w` wide. Measured in a headless Tern 0.9.53 on Windows, a mark is drawn on a character only where the font
-- drawing that character has the mark, and beside it otherwise:
-- - an emoji selector makes an emoji, an em wide, of what has one (a key, `©`, `®`, the symbol blocks: `❤️`), and so
--   does a keycap's box of a key (`1️⃣`); a text selector makes an emoji a glyph again;
-- - a voicing mark makes another character of kana that has one (VOICED, SEMI_VOICED), is drawn on any other East
--   Asian character or emoji, and takes a glyph after anything else, which the line's font draws;
-- - an accent (U+0300 to U+036F) or a symbol's mark (U+20D0 to U+20F0) is on what the line's font draws, but for
--   a keycap's box, which takes a glyph there; after kana and half-width forms it takes half an em or an em
--   (ACCENTS; some two dozen rare ones are drawn on the kana, and count an em too wide), after other East Asian
--   characters ACCENT_W, and on an emoji nothing.
-- Everything else of a symbol takes no room. (Not counted: a voicing mark after a Hangul syllable takes 0.66em, an
-- emoji selector after a letter draws it from another font, 0.4em to 0.57em wide, and the line's font has no glyph
-- for a dozen of the symbols' marks.)
local function marked(first: number, w: number, code: number): (number, number)
	local key = first == 0x23 or first == 0x2A or (first >= 0x30 and first <= 0x39)
	if code == 0xFE0F then
		if w == GLYPH_W and (key or first == 0xA9 or first == 0xAE or first >= 0x2000) then
			return first, EM
		end
	elseif code == 0xFE0E then
		if w == EM and (first < 0x2E80 or first >= 0x1F000) then
			return first, GLYPH_W
		end
	elseif code == 0x20E3 and key then
		return first, EM
	elseif code == 0x3099 or code == 0x309A then
		local whole: number? = if code == 0x3099 then VOICED[first] else SEMI_VOICED[first]
		if whole == 0 then
			return first, EM
		elseif whole then
			return whole, drawn_w(whole)
		elseif w ~= EM and drawn_w(first) == GLYPH_W then
			return first, w + GLYPH_W
		end
	elseif code < 0x0370 or (code >= 0x20D0 and code <= 0x20F0) then
		local base = drawn_w(first)
		if base == GLYPH_W then
			-- (an emoji a selector made of it has no box beside it)
			return first, if code == 0x20E3 and w ~= EM then w + GLYPH_W else w
		elseif base == EM / 2 or (first >= 0x3041 and first <= 0x30FF) or (first >= 0x31F0 and first <= 0x31FF) then
			return first, w + (if among(ACCENTS, code) then EM / 2 else EM)
		elseif (first >= 0x2E80 and first < 0x1F000) or first >= 0x20000 then
			return first, w + ACCENT_W
		end
	end
	return first, w
end

-- How many of its font's glyphs wide a text draws on the line or the card (a fraction, with wide characters): a
-- glyph a character, but for what Tern draws wider or narrower (`drawn_w`). What is drawn as one symbol (`joins`)
-- counts once, as wide as that symbol draws (`marked`): a flag or a joined emoji an em, kana with its voicing mark
-- apart as wide as the character the two make. A joiner ties emoji only: anything else after one is a symbol of its
-- own (and so are two emoji Tern's font has no joined one for, which can't be told here). A text with kana counts
-- up to the next whole px of the line's font, so that what the line is made of stays whole px wide: its boxes are,
-- and all of a line fits in one no narrower than its text.
local function cells(s: string): number
	-- nothing from U+0300 on (whose first byte is 204 or more), or not UTF-8: a glyph each
	if string.find(s, "[\204-\255]") == nil or utf8.len(s) == nil then
		return glyph_count(s)
	end
	-- `w`: the symbol being counted, which `first` started
	local sum, w, first, last, flag = 0, 0, 0, 0, false
	for _, code in utf8.codes(s) do
		local tied = joins(code, last, flag)
		if tied and last == 0x200D and not among(NO_WIDTH, code) then
			tied = w == EM and pictorial(first) and pictorial(code)
		end
		if tied then
			flag = false
			local was = w
			first, w = marked(first, w, code)
			sum += w - was
		else
			w, first = drawn_w(code), code
			flag = code >= 0x1F1E6 and code <= 0x1F1FF
			sum += w
		end
		last = code
	end
	return math.ceil(sum / PX_W - 0.001) * PX_W / GLYPH_W
end

local WJ = "\226\129\160" -- U+2060, a word joiner: no room, and no line break where it stands
-- `s` as text that wraps whole or not at all: no-break spaces for its spaces, and a word joiner wherever else Tern
-- would break a line (as Unicode's rules have it: after a hyphen, a slash, a bar, `!`, `?` or a closing bracket,
-- before an opening one, and around any character that isn't ASCII, East Asian ones and emoji among them). None
-- inside a symbol several characters make up (`joins`): Tern doesn't break there, and draws it in pieces with one.
local BREAKS_AFTER, BREAKS_BEFORE = "^[%-/|!?%)%]}\128-\255]", "^[%(%[{\128-\255]"
local function unbroken(s: string): string
	s = (string.gsub(s, " ", NBSP))
	if string.find(s, "^[%w\194\160]*$") or utf8.len(s) == nil then
		return s
	end
	local out: { string } = {}
	local before: string? = nil
	local last, flag = 0, false
	for char in string.gmatch(s, "[^\128-\191][\128-\191]*") do
		local code = utf8.codepoint(char)
		local joined = joins(code, last, flag)
		if
			before
			and not joined
			and before ~= NBSP
			and char ~= NBSP
			and (string.find(before :: string, BREAKS_AFTER) or string.find(char, BREAKS_BEFORE))
		then
			table.insert(out, WJ)
		end
		table.insert(out, char)
		before = char
		last, flag = code, not joined and code >= 0x1F1E6 and code <= 0x1F1FF
	end
	return table.concat(out)
end

local IDEO = "\227\128\128" -- U+3000, an ideographic space: an em of nothing
-- How many spaces (a glyph each) and ideographic spaces (an em each) come nearest to `glyphs` glyphs of nothing: a
-- wide character's width isn't a whole number of glyphs, and what lines up with it can't be either. 6px glyphs and
-- 10px ems add up to any even number of px but 2, 4, 8 and 14.
local function blank_counts(glyphs: number): (number, number)
	if glyphs % 1 == 0 then
		return math.max(glyphs, 0), 0
	end
	local want = glyphs * GLYPH_W
	local spaces, wide, off = 0, 0, math.huge
	for ems = 0, 2 do
		local n = math.max(math.round((want - ems * EM) / GLYPH_W), 0)
		local miss = math.abs(n * GLYPH_W + ems * EM - want)
		if miss < off - 0.001 then
			spaces, wide, off = n, ems, miss
		end
	end
	return spaces, wide
end
-- `s` without the blanks it ends with.
local function trimmed(s: string): string
	local cut = (string.gsub(s, "%s+$", ""))
	while string.sub(cut, -#IDEO) == IDEO do
		cut = (string.gsub(string.sub(cut, 1, -#IDEO - 1), "%s+$", ""))
	end
	return cut
end
-- Those blanks, and how many glyphs wide they are.
local function blanks(glyphs: number): (string, number)
	local spaces, wide = blank_counts(glyphs)
	if wide == 0 then
		return string.rep(" ", spaces), spaces
	end
	return string.rep(" ", spaces) .. string.rep(IDEO, wide), spaces + wide * EM / GLYPH_W
end
-- How wide (in glyphs) to make a column whose cells' texts are `widths` wide, so that blanks can pad every one of
-- them to it, to the px (or within one, where a text's own width isn't a whole px): as wide as the widest, or up to
-- 16px more.
local COLUMN_ROOM = { 0, 1, EM / GLYPH_W, 2 }
local function column_w(widths: { number }): number
	local most = 0
	for _, width in widths do
		most = math.max(most, width)
	end
	for _, room in COLUMN_ROOM do
		local fits = true
		for _, width in widths do
			local gap = most + room - width
			local spaces, wide = blank_counts(gap)
			if math.abs(spaces * GLYPH_W + wide * EM - gap * GLYPH_W) > 100.001 then
				fits = false
				break
			end
		end
		if fits then
			return most + room
		end
	end
	return most + 1600 / GLYPH_W
end

-- A provider's color variables (set on the composer, see `palette_css`) and a window's: its provider's, unless
-- its share is low.
local function group_color(group: number, part: string): string
	return string.format("var(--ou-g%d-%s)", group, part)
end

-- How many glyphs a provider's logo takes on the line (11px of their 12), and how strong a stacked line's faint
-- repeat of it is.
local LOGO_GLYPHS = 2
local LOGO_REPEAT = 0.4
-- A provider's logo, where Display's Provider logo part draws one (`always`: whatever the parts say, for the card
-- and the quota details): its name (icons.luau), what of its label stays beside it without the name (an external
-- source's `@dashboard`) and its color, the provider's own (the theme accent, which only Tern knows, gives way to
-- its preset's). Nil for a provider without one, which keeps its name.
local function logo_on(settings: Settings, group: Group, always: boolean?): (string?, string, string)
	if not (settings.parts.logo or always) then
		return nil, group.label, ""
	end
	local logo, rest = icons.logo_for(group.id, group.label)
	if logo == nil then
		return nil, group.label, ""
	end
	for _, palette in { palette_for(settings, group.id, group.label), data.preset_for(group.id, group.label) } do
		if icons.paints(palette.a) then
			return logo, rest, palette.a
		end
	end
	return nil, group.label, ""
end

-- What names a provider on the line, by Display's Provider and Provider logo parts (`space`: the blank the line
-- uses): its logo over LOGO_GLYPHS blanks, then its name, or with the name off what stays of its label; without a
-- logo, its name. Nil when neither part is on.
local function provider_text(on: { [string]: boolean }, label: string, logo: string?, rest: string, space: string): string?
	if not (on.provider or on.logo) then
		return nil
	end
	if logo == nil then
		return label
	end
	return string.rep(space, LOGO_GLYPHS) .. (if on.provider then space .. label else rest)
end

local function window_colors(tone: string, group: number): (string, string)
	if tone == "ok" then
		return group_color(group, "a"), group_color(group, "b")
	end
	local color = if tone == "warn" then "var(--warn)" else "var(--bad)"
	return color, color
end

-- A window's forecast on a bar or meter `length` long that is filled up to `fill` (see details.luau's Going, whose
-- lengths are in those units), with where it will stand at its reset rounded to the px (`px`: how many a unit draws
-- as). `b`: the color its fill ends in, which what goes takes, paler; a window that runs out first takes the
-- warning color (but a nearly empty one stays red). Nil for a window without a forecast (data.luau's `timed`: its
-- pace isn't shown, Pace on bars is off, it is used up), or where the two spots are the same. `dim`: drawn faint, for
-- old numbers. There a paler stretch can't be told from the track, and the bar would seem to end where what stays
-- does, so only a window that runs out first keeps its forecast.
local function going_on(model: Model, window: Window, length: number, fill: number, px: number, b: string, dim: boolean?): detail_view.Going?
	local forecast = window.forecast
	if forecast == nil then
		return nil
	end
	local share = if model.used then math.min(1, forecast :: number) else math.max(0, 1 - (forecast :: number))
	local at = math.floor(share * length * px + 0.5) / px
	local from, to = at, fill
	if model.used then
		from, to = fill, at
	end
	if to <= from then
		return nil
	end
	local _, ahead = pace_text(window.pace, window.remaining)
	if dim and not ahead then
		return nil
	end
	return {
		from = from,
		to = to,
		over = if model.used then true else nil,
		ink = if ahead and b ~= "var(--bad)" then "var(--warn)" else b,
		pale = if ahead then PALE_AHEAD else PALE,
	}
end

-- Where a bar or meter `length` long marks a window's time, in those units, with Time on bars (data.luau's `gone`):
-- how much of it is left, or with shares used gone. A bar that reaches past it (used: stays short of it) lasts to its
-- reset.
local function mark_on(model: Model, window: Window, length: number): number?
	local gone = window.gone
	return if gone then (if model.used then gone :: number else 1 - (gone :: number)) * length else nil
end

-- `dim`: a provider's numbers that are old (see data.luau's FRESH_MS), drawn faint.
type Paint = { from: number, to: number, color: string, dim: boolean? }
-- A window's bar: its first glyph, its length and how many glyphs it fills (a fraction), the glyph its window ends
-- at (0 on a stacked line, which doesn't wrap), the window's key (provider and label), its colors and its row (0
-- but on a stacked line). `boxed`: drawn as boxes in the tips' layer under blank glyphs (a stacked line's
-- Instrument bars: its rows take a color each, so its text can't fill a bar). `blocks`: Blocks' bar, drawn in the
-- tips' layer under blank glyphs on every line (see `blocks_on`); `upright`: its blocks don't lean (Display's
-- Blocks on Vertical), `image`: what draws them, once worked out. `going`: its window's forecast, in glyphs from the
-- bar's start, and `mark`: where its time stands (see `mark_on`).
type Bar = { at: number, glyphs: number, fill: number, ends: number, key: string, a: string, b: string, row: number, boxed: boolean, blocks: boolean?, upright: boolean?, image: string?, dim: boolean?, going: detail_view.Going?, mark: number? }
-- Ring's ring before a window, over ARC_GLYPHS blank glyphs, as a logo is placed: `now`, the share it is drawn to
-- (0–1), its window's forecast as shares of the turn, and the color its arc ends in. (No mark: beside its light, one
-- on a ring this small only looks like dirt.)
type Arc = { at: number, ends: number, row: number, now: number, b: string, dim: boolean?, going: detail_view.Going? }
-- A plan's pill around its glyphs (a no-break space of padding either side), as a bar is placed.
type Pill = { at: number, glyphs: number, ends: number, row: number, dim: boolean? }
-- A provider's logo over LOGO_GLYPHS blank glyphs, as a pill is placed: which one, in what color, how strong; `px`:
-- how big, 11 but for the coins before an amount to spend (credits.luau), which look as tall as its digits at 10.
type Logo = { at: number, ends: number, row: number, logo: string, color: string, opacity: number, px: number? }
-- A stacked line's row: its text, in one color.
type StackRow = { text: string, color: string, dim: boolean? }
-- `rows`: a stacked line's rows (`text` has them a line each). `ghosts`: while a provider or account runs over
-- several of them, what each row repeats of it, faint, in the glyphs `text` leaves blank there ("": nothing), so
-- every row starts at the same column; `hovered`: each row with its repeats in (the hover's copy, in one color).
-- `marks`: where a single line may wrap (the glyph of each plain space, and how many bytes of `text` come before
-- it), and the glyph what follows it ends at: while that doesn't fit and wraps onto the cut-off row, three dots
-- there say so (see `statics`).
-- `need`: the glyph a single line's first window has its share by. A box too narrow for that draws `short` instead,
-- the line's narrow copy (see `line_of`); `from` and `to` are the box widths (px) a line shows in, the line from
-- `from` up and its copy under `to`.
-- `folds`: a stacked line of several rows with, after them, the shorter blocks a pane too short for it shows instead
-- (see `stack_of`): what the line's boxes draw, one block at a time.
type Mark = { at: number, ends: number, bytes: number }
export type Line = {
	text: string,
	glyphs: number,
	paints: { Paint },
	bars: { Bar },
	pills: { Pill },
	logos: { Logo }?,
	arcs: { Arc }?,
	rows: { StackRow }?,
	ghosts: { string }?,
	hovered: { string }?,
	marks: { Mark }?,
	need: number?,
	short: Line?,
	from: number?,
	to: number?,
	folds: Line?,
}

-- How many of the `n` glyphs of a window's bar in `style` a share of `share`% fills (a fraction). Blocks keep their
-- least while anything is there (`some`: a share that reads `<1%` is something).
local function bar_fill(style: string, n: number, share: number, some: boolean): number
	local fill = math.clamp(share, 0, 100) / 100 * n
	return if style == "blocks" and some then math.max(fill, BLOCK_MIN / GLYPH) else fill
end

-- Dial's glyph for a share: empty, a quarter, half, three quarters or full, whichever is nearest.
local function dial_glyph(share: number): string
	return DIALS[math.round(math.clamp(share, 0, 100) / 25) + 1]
end

-- Ring's ring for a window, to go over the ARC_GLYPHS blank glyphs at `at` on `row`: filled to its share (`<1%` is
-- something, as for `bar_fill`), with its forecast to the degree.
local function arc_of(model: Model, window: Window, at: number, row: number, b: string, dim: boolean?): Arc
	local share = share_of(model, window.pct)
	local now = math.clamp(share, 0, 100) / 100
	if share > 0 or window.under == true then
		now = math.max(now, ARC_MIN)
	end
	-- (and at least that much of the track with anything missing: at 97% the dot hid the gap, and the ring read as full)
	if share < 100 then
		now = math.min(now, 1 - ARC_MIN)
	end
	return { at = at, ends = 0, row = row, now = now, b = b, dim = dim, going = going_on(model, window, 1, now, 360, b, dim) }
end

-- A saved reset's count as the line has it: `+2`, `+2F` for Claude's Fable resets.
local function saved_text(group_id: string?, window: Window): string
	return "+" .. tostring(window.saved) .. (if is_fable(group_id, window) then "F" else "")
end

-- The other statuses the line draws: all of them, or with Other statuses off (Display's On the line) only what is
-- wrong with the cache file, which is this plugin's to say.
local function others_on(model: Model, on: { [string]: boolean }): { string }
	if on.others then
		return model.others
	end
	return if model.trouble then { model.trouble :: string } else {}
end

-- A stacked line's row before it is laid out: a window (what's before it, its plan, label, countdown and saved
-- resets as the row has them), or, without one, `head` alone (a provider with details and no windows).
-- `head` has blanks where the row repeats a provider or account named on a row above; `ghost` has those repeats
-- (and blanks where `head` has text), `full` both.
type StackEntry = {
	head: string,
	ghost: string?,
	full: string?,
	plan: string?,
	label: string,
	window: Window?,
	reset: string,
	saved: string,
	key: string,
	a: string,
	b: string,
	color: string,
	dim: boolean?,
	-- its provider's logo in place of its name (`first`: the row its name would show on; the others repeat it faint)
	logo: { logo: string, color: string, first: boolean }?,
	-- what its account can spend, in the place of its bar and share: LOGO_GLYPHS blanks for the coins, then its text
	credit: string?,
}

-- What a window with credits in its place says after the coins on the line (`brief`, `bare`: see credits.luau's `say`),
-- and the color it says it in.
local function credit_said(window: Window, model: Model, brief: boolean, bare: boolean): (credits.Said, string)
	local said = credits.say(window.credit :: credits.Wallet, model.used, brief, bare)
	return said, if said.tone == "ok" then credits.TINT else "var(--ou-num-" .. said.tone .. ")"
end

local function coins(at: number, row: number, dim: boolean?): Logo
	return { at = at, ends = 0, row = row, logo = credits.ICON, color = credits.TINT, opacity = if dim then 0.45 else 1, px = 10 }
end

-- A stacked line: a row per window, its columns lined up (what's before the window, its plan, Dial's glyph or
-- Ring's ring, label, bar, share, countdown and saved resets), then the other statuses a row each. Past STACK_ROWS
-- rows the last one sums up the rest: `+3 more · lowest 7D 5%`. A row takes one color (its window's tone, faint
-- while its provider's numbers are old), so the provider's colors go to its bar, which the tips' layer draws under
-- blank glyphs (see `statics`): Instrument's as boxes, Blocks' as on any line. A window whose reset has passed
-- reads `5H reset` there too.
-- With the Credits setting, what an account can spend takes the bar's and the share's columns (`Group.line`), its row
-- in the credits' color.
-- A provider (and an account) is named in its row's color on its first row, and repeated, faint, on its other rows
-- (`ghosts`, drawn on the tips' layer: the row's own text is one color), so no row starts with a blank indent.
-- With Provider switched off nothing is repeated: accounts name their first row alone, as on the line.
-- A pane too short for the block and the composer shows fewer rows (`room_css` says how many fit): the block's first
-- ones, and a last one that sums up the rest as past STACK_ROWS, down to that row alone, which then counts all of them
-- (`6 rows · lowest 7D 5%`). `folds` has those blocks after the line's own, a row fewer each.
local function stack_of(model: Model, settings: Settings): Line
	local on = line_parts(settings)
	local style = settings.style
	local circle = on.bar and (style == "ring" or style == "arc")
	local barred = on.bar and (style == "instrument" or style == "blocks")
	-- Compact drops the word after a share, but not `used`: a bare `38%` reads as what's left
	local word = if style == "compact" and not model.used then "" else " " .. share_word(model)
	-- (nor for a window past its limit: `107% used`)
	local word_w = glyph_count(word)
	local entries: { StackEntry } = {}
	for g, group in model.groups do
		local windows = group.line or group.windows
		local dim = if group.as_of then true else nil
		local logo, rest, logo_color = logo_on(settings, group)
		if #windows == 0 then
			-- with a logo: over the row's first blanks, then the name (or with the name off what stays of the label)
			local head = group.label
			if logo then
				head = string.rep(" ", LOGO_GLYPHS) .. (if on.provider then " " .. group.label else rest)
			end
			table.insert(entries, {
				head = head .. " details", label = "", reset = "", saved = "", key = "", a = "", b = "", color = group_color(g, "a"), dim = dim,
				logo = if logo then { logo = logo :: string, color = logo_color, first = true } else nil,
			})
		end
		for w, window in windows do
			local account = if window.lead then window.account else nil
			local color = "var(--ou-num-" .. tone_of(window.pct) .. ")"
			local credit: string? = nil
			if window.credit then
				local said, tint = credit_said(window, model, false, style == "compact")
				color = tint
				credit = if window.coin then "" else " " .. said.amount .. (if said.word ~= "" then " " .. said.word else "")
			end
			local head, ghost, full = "", "", ""
			local repeats = false
			local function name(s: string, first: boolean)
				local gap = if full ~= "" then " " else ""
				-- (as wide as the name draws, so what follows it starts where it does on the name's own row)
				local blank = blanks(cells(s))
				head ..= gap .. (if first then s else blank)
				ghost ..= gap .. (if first then blank else s)
				full ..= gap .. s
				repeats = repeats or (not first and string.find(s, "%S") ~= nil)
			end
			local named = provider_text(on, group.label, logo, rest, " ")
			if named and group.label ~= "" then
				name(named :: string, w == 1)
				if window.account then
					name(window.account :: string, window.lead == true)
				end
			elseif account then
				name(account :: string, true)
			end
			local a, b = window_colors(tone_of(window.pct), g)
			table.insert(entries, {
				head = head,
				ghost = if repeats then trimmed(ghost) else nil,
				full = if repeats then full else nil,
				plan = if on.plan and (w == 1 or account ~= nil) then plan_in(group.details, account) else nil,
				label = if on.window and not window.solo then window_short(window.bare or window.label) else "",
				window = window,
				reset = if on.reset and window.reset and not window.solo then window.reset :: string else "",
				saved = if on.saved and window.saved and not window.solo then saved_text(group.id, window) .. (if window.expires then "!" else "") else "",
				key = group.key .. "/" .. window.label,
				a = a,
				b = b,
				color = color,
				dim = if window.credit and window.credit.as_of then true else dim,
				logo = if logo and group.label ~= "" then { logo = logo :: string, color = logo_color, first = w == 1 } else nil,
				credit = credit,
			})
		end
	end
	local others = others_on(model, on)
	-- The row that sums up what comes after a block's first `keep` rows, of all the windows and statuses there are:
	-- how many, and the lowest window among them, in its tone unless that is fine. Faint, as the rows it sums up would
	-- be, while what it says is old: its number's provider's numbers, or without a number all of them. `room`: the
	-- glyphs it may take (a folded block is as wide as the line's own): the count alone where the number doesn't fit.
	local all_entries, all_others = entries, others
	local function summed(keep: number, room: number?): StackRow
		local lowest: StackEntry? = nil
		local old = #all_others <= math.max(0, keep - #all_entries)
		for i = keep + 1, #all_entries do
			local window = all_entries[i].window
			old = old and all_entries[i].dim == true
			if window and not window.passed and not window.credit and (lowest == nil or left_read(window) < left_read((lowest :: StackEntry).window :: Window)) then
				lowest = all_entries[i]
			end
		end
		local rest = #all_entries + #all_others - keep
		local sum: StackRow = { text = if keep > 0 then string.format("+%d more", rest) else string.format("%d rows", rest), color = "var(--ou-soft)" }
		if lowest then
			local low = lowest :: StackEntry
			local window = low.window :: Window
			local said = string.format(
				"%s · %s %s%s",
				sum.text,
				if model.used then "most used" else "lowest",
				if low.label ~= "" then low.label .. " " else "",
				share_said(model, window)
			)
			if room == nil or cells(said) <= room :: number then
				sum.text = said
			end
			if tone_of(window.pct) ~= "ok" then
				sum.color = low.color
			end
			sum.dim = low.dim
		elseif old then
			sum.dim = true
		end
		return sum
	end
	local more: StackRow? = nil
	if #entries + #others > STACK_ROWS then
		local keep = STACK_ROWS - 1
		more = summed(keep)
		others = table.move(others, 1, math.max(0, keep - #entries), 1, {})
		entries = table.move(entries, 1, math.min(keep, #entries), 1, {})
	end
	-- the columns' widths, as wide as their texts draw: a name, a plan or a window's label can have wide characters
	-- (the shares and countdowns are this plugin's own text, a glyph a character)
	local label_w, share_w, reset_w, credit_w = 0, 0, 0, 0
	local heads: { number } = {}
	for _, entry in entries do
		local window = entry.window
		if window then
			local head = cells(entry.head)
			if entry.plan then
				head += (if head > 0 then 1 else 0) + cells(entry.plan :: string) + 2
			end
			table.insert(heads, head)
			label_w = math.max(label_w, cells(entry.label))
			if entry.credit then
				credit_w = math.max(credit_w, LOGO_GLYPHS + cells(entry.credit :: string))
			elseif not window.passed then
				share_w = math.max(share_w, glyph_count(share_label(model, window)))
				if window.past then
					word_w = glyph_count(" used")
				end
			end
			reset_w = math.max(reset_w, glyph_count(entry.reset))
		end
	end
	-- the bar's and the share's columns, which what an account can spend lies across: they grow by `wider` where that
	-- is longer
	local across = (if barred then BAR_GLYPHS else 0) + (if on.share then share_w + word_w + (if barred then 1 else 0) else 0)
	local wider = math.max(0, credit_w - across)
	local head_w = column_w(heads)
	local rows: { StackRow } = {}
	local ghosts: { string } = {}
	local hovered: { string } = {}
	local logos: { Logo } = {}
	local line: Line = { text = "", glyphs = 0, paints = {}, bars = {}, pills = {}, logos = logos, rows = rows }
	for _, entry in entries do
		local window = entry.window
		if window == nil then
			local logo = entry.logo
			if logo then
				table.insert(logos, { at = 0, ends = 0, row = #rows, logo = logo.logo, color = logo.color, opacity = if entry.dim then 0.45 else 1 })
			end
			table.insert(rows, { text = entry.head, color = entry.color, dim = entry.dim })
			continue
		end
		local at_row = #rows
		-- The row so far, the glyph its text ends at as it draws (`ends`) and the glyph its next cell starts at
		-- (`at`), which is every row's: blanks take the row there, however wide what it has draws (and only once
		-- something follows, so no row ends in them).
		local row, ends, at, first = "", 0, 0, true
		local function reach()
			local pad, width = blanks(at - ends)
			row ..= pad
			ends += width
		end
		-- A cell `width` glyphs wide (0: as wide as `s`, which `wide` glyphs draw when that is known), `gap` glyphs
		-- after the one before it.
		local function cell(s: string, width: number, gap: number, wide: number?)
			if not first then
				at += gap
			end
			first = false
			reach()
			row ..= s
			ends += wide or cells(s)
			at = if width > 0 then at + width else ends
		end
		if head_w > 0 then
			local head = entry.head
			local wide = cells(head)
			if entry.plan then
				local plan = " " .. (entry.plan :: string) .. " "
				local from = wide + (if head ~= "" then 1 else 0)
				wide = from + cells(plan)
				head ..= (if head ~= "" then " " else "") .. plan
				table.insert(line.pills, { at = from, glyphs = wide - from, ends = 0, row = at_row, dim = entry.dim })
			end
			cell(head, head_w, 0, wide)
			-- (the provider leads the row: its logo in the first glyphs)
			local logo = entry.logo
			if logo then
				local strength = (if logo.first then 1 else LOGO_REPEAT) * (if entry.dim then 0.45 else 1)
				table.insert(logos, { at = 0, ends = 0, row = at_row, logo = logo.logo, color = logo.color, opacity = strength })
			end
		end
		if circle and style == "arc" then
			cell(string.rep(NBSP, ARC_GLYPHS), ARC_GLYPHS, 2)
			if not (window.passed or entry.credit) then
				line.arcs = line.arcs or {}
				local ring = arc_of(model, window, at - ARC_GLYPHS, at_row, entry.b, entry.dim)
				-- (whole or not at all where a narrow pane cuts its row: the dots say something is missing)
				ring.ends = at
				table.insert(line.arcs :: { Arc }, ring)
			end
		elseif circle then
			cell(if window.passed or entry.credit then "" else dial_glyph(share_of(model, window.pct)), 1, 2)
		end
		if label_w > 0 then
			cell(entry.label, label_w, if circle then 1 else 2)
		end
		if entry.credit then
			cell("", across + wider, 1)
			table.insert(logos, coins(ends, at_row, entry.dim))
			-- (over the blanks its cell starts with)
			row ..= string.rep(" ", LOGO_GLYPHS) .. entry.credit :: string
			ends += LOGO_GLYPHS + cells(entry.credit :: string)
			if reset_w > 0 then
				cell(entry.reset, reset_w, 2)
			end
		elseif window.passed then
			-- `reset`, then on to where the other rows' saved resets start
			local to = at
				+ (if barred then 1 + BAR_GLYPHS else 0)
				+ (if on.share then 1 + share_w + word_w else 0)
				+ wider
				+ (if reset_w > 0 then 2 + reset_w else 0)
				- (if first then 1 else 0)
			cell("reset", 0, 1)
			at = math.max(at, to)
		else
			local share = share_of(model, window.pct)
			if barred then
				if not first then
					at += 1
				end
				first = false
				reach()
				local filled = bar_fill(style, BAR_GLYPHS, share, share > 0 or window.under == true)
				table.insert(line.bars, {
					-- (where the row's text has it, to the px)
					at = ends,
					glyphs = BAR_GLYPHS,
					fill = filled,
					ends = 0,
					key = entry.key,
					a = entry.a,
					b = entry.b,
					row = at_row,
					boxed = style == "instrument",
					blocks = if style == "blocks" then true else nil,
					upright = if style == "blocks" and settings.blocks == "vertical" then true else nil,
					dim = entry.dim,
					going = going_on(model, window, BAR_GLYPHS, filled, GLYPH, entry.b, entry.dim),
					mark = mark_on(model, window, BAR_GLYPHS),
				})
				-- (drawn over blanks, no-break ones: a row can end in its bar, and is as wide as it then)
				row ..= string.rep(NBSP, BAR_GLYPHS)
				ends += BAR_GLYPHS
				at += BAR_GLYPHS
			end
			if on.share then
				local said = share_label(model, window)
				cell(string.rep(" ", share_w - glyph_count(said)) .. said .. (if window.past then " used" else word), share_w + word_w, 1)
			end
			at += wider
			if reset_w > 0 then
				cell(entry.reset, reset_w, 2)
			end
		end
		if entry.saved ~= "" then
			cell(entry.saved, 0, 2)
		end
		table.insert(rows, { text = row, color = entry.color, dim = entry.dim })
		ghosts[#rows] = entry.ghost or ""
		if entry.ghost then
			-- the row starts with `head`: its repeats go in the blanks there
			hovered[#rows] = (entry.full :: string) .. string.sub(row, #entry.head + 1)
		end
	end
	for _, other in others do
		table.insert(rows, { text = other, color = "var(--ou-soft)" })
	end
	if more then
		table.insert(rows, more :: StackRow)
	end
	local texts: { string } = {}
	local repeats = false
	for i, row in rows do
		row.text = trimmed(row.text)
		ghosts[i] = ghosts[i] or ""
		hovered[i] = trimmed(hovered[i] or row.text)
		repeats = repeats or ghosts[i] ~= ""
		line.glyphs = math.max(line.glyphs, cells(row.text))
		table.insert(texts, row.text)
	end
	if repeats then
		line.ghosts, line.hovered = ghosts, hovered
	end
	line.text = table.concat(texts, "\n")
	if #rows > 1 then
		local folds: Line = {
			text = line.text,
			glyphs = line.glyphs,
			paints = {},
			bars = table.clone(line.bars),
			pills = table.clone(line.pills),
			logos = table.clone(logos),
			arcs = if line.arcs then table.clone(line.arcs :: { Arc }) else nil,
			rows = table.clone(rows),
		}
		local fold_rows = folds.rows :: { StackRow }
		local fold_ghosts, fold_hovered = table.clone(ghosts), table.clone(hovered)
		for keep = #rows - 2, 0, -1 do
			-- (the block's first rows again, with what is drawn on them, as many rows further down)
			local down = #fold_rows
			local function again(drawn: { any }, into: { any })
				for _, item in drawn do
					if item.row < keep then
						local copy = table.clone(item)
						copy.row += down
						table.insert(into, copy)
					end
				end
			end
			again(line.bars, folds.bars)
			again(line.pills, folds.pills)
			again(logos, folds.logos :: { Logo })
			again(line.arcs or {}, folds.arcs or {})
			for r = 1, keep do
				table.insert(fold_rows, rows[r])
				table.insert(fold_ghosts, ghosts[r])
				table.insert(fold_hovered, hovered[r])
			end
			local sum = summed(keep, line.glyphs)
			table.insert(fold_rows, sum)
			table.insert(fold_ghosts, "")
			table.insert(fold_hovered, sum.text)
		end
		if repeats then
			folds.ghosts, folds.hovered = fold_ghosts, fold_hovered
		end
		line.folds = folds
	end
	return line
end

-- The box width (px) from which what ends at glyph `ends` of a single line is on its row: with DOTS_PX to spare for
-- the dots, or, for the line itself, once all of it fits (it keeps no room then, see `reserve`). The narrow copy
-- only shows where the line doesn't fit, so it always keeps the room.
local function fit_px(line: Line, ends: number): number
	local px = ends * GLYPH + DOTS_PX
	return if line.to then px else math.min(px, line.glyphs * GLYPH - 0.5)
end

-- One provider: `Claude  5H ━━━━━━━━ 98% left  3h 57m · 7D ━━━━━━━━ 71% left  11h 37m  +1 · <other statuses>`.
-- Several (the composer is at most ~115 glyphs wide) go compact, the countdowns and the word `left` left to the
-- card, and a `·` only between providers: `Claude  5H ━━━━━━ 98%  7D ━━━━━━ 71% +1 · Codex  7D ━━━━━━ 79% +2`.
-- A provider with several accounts names each once, in its color, before its first window, which a `·` sets
-- apart from the account before: `Claude alice  7D ━━━━━━━━ 68% left … · bob  5H ━━━━━━━━ 40% left …`.
-- A window whose reset has passed reads `5H reset`, without a bar, until new numbers come; a provider whose
-- numbers are old is drawn faint (the card says how old). Pace is said in the card (the line has no room for it);
-- with Pace on bars a bar or Ring's ring draws its forecast (see details.luau's Going). Blocks' bars and Ring's
-- rings are drawn by the tips' layer, over blank glyphs.
-- Each window's parts are joined by no-break spaces (a provider's label with its first window) so it wraps
-- whole; with them, what colors each part. Display's settings pick the parts (a plan rides after its provider or
-- account as a gold pill), the style (Blocks: slanted blocks for the bar, Dial: a dial glyph before the window, Ring:
-- a drawn ring there, Compact: no bar and no `left`) and whether a share is what's left or what's used (`used`
-- always says so, wherever `left` goes).
-- With the Credits setting, what an account can spend shows in the place of a window's bar and share (`Group.line`):
-- two coins and the amount in a color of their own, `7D ⛁ 48,200 credits  3d 19h  +1`.
-- `short`: the line's narrow copy instead, for a pane too narrow for the line's first window: the shares alone, as
-- short as they go (`5H 62% · 7D 41% +1 · bob  5H 20%`), so a share is the last thing a narrow pane loses. No bars,
-- dials, rings, countdowns, plans or `left`, and its first window isn't named (its window and share stay together);
-- what follows wraps away whole, as on the line.
local function single_line(model: Model, settings: Settings, short: boolean): Line
	local on = line_parts(settings)
	local style = settings.style
	local parts: { string } = {}
	local logos: { Logo } = {}
	local line: Line = { text = "", glyphs = 0, paints = {}, bars = {}, pills = {}, logos = logos }
	local marks: { Mark } = {}
	local bytes = 0
	local several = #model.groups > 1
	-- several providers on the line, or its narrow copy: no countdown, no `left`, a saved reset's expiry as `!`
	local brief = several or short
	local bar_glyphs = if #model.groups >= 3 then CROWDED_BAR_GLYPHS elseif several then COMPACT_BAR_GLYPHS else BAR_GLYPHS
	local dim = false
	local function add(s: string, color: string?)
		local n = cells(s)
		if color then
			table.insert(line.paints, { from = line.glyphs, to = line.glyphs + n, color = color, dim = if dim then true else nil })
		end
		if string.sub(s, 1, 1) == " " then
			table.insert(marks, { at = line.glyphs, ends = 0, bytes = bytes }) -- a plain space: the line may wrap here
		end
		table.insert(parts, s)
		line.glyphs += n
		bytes += #s
	end
	local function next_part()
		if line.glyphs > 0 then
			add(" ") -- a plain space: the only places the line may wrap
			add("·" .. NBSP, "var(--ou-sep)")
		end
	end
	for g, group in model.groups do
		local windows = group.line or group.windows
		dim = group.as_of ~= nil
		if #windows == 0 then
			next_part()
			-- with a logo: over the first blanks, then the name (or with the name off what stays of the label)
			local mark, rest, color = logo_on(settings, group)
			local at = line.glyphs
			add(unbroken((provider_text(on, group.label, mark, rest, NBSP) or group.label) .. " details"), group_color(g, "a"))
			if mark then
				table.insert(logos, { at = at, ends = line.glyphs, row = 0, logo = mark :: string, color = color, opacity = if dim then 0.45 else 1 })
			end
		end
		for w, window in windows do
			dim = group.as_of ~= nil or (window.credit ~= nil and window.credit.as_of ~= nil)
			local tone = tone_of(window.pct)
			local share = share_of(model, window.pct)
			local accent = group_color(g, "a")
			local a, b = window_colors(tone, g)
			local account = if window.lead then window.account else nil
			-- The line's first window can't wrap away whole (nothing would be left): in a pane too narrow for it, it
			-- breaks between its own parts instead, so it ends after a whole part, never inside a number. (Where it
			-- has a share, a pane that narrow draws the narrow copy, whose first window stays whole.)
			local first = line.glyphs == 0
			local lead = first and not short
			if w > 1 and several and account == nil then
				add(" " .. NBSP)
			else
				next_part()
			end
			-- each part after the window's first `gap` no-break spaces after the one before: one between the
			-- window's own parts, two after what names it; returns the glyph the part starts at
			local started, own = false, false
			local function put(s: string, color: string?, gap: number?): number
				if started then
					add(string.rep(if lead then " " else NBSP, gap or (if own then 1 else 2)))
				end
				local at = line.glyphs
				add(s, color)
				started = true
				return at
			end
			local logo: Logo? = nil
			local mark, rest, color = logo_on(settings, group)
			local named = provider_text(on, group.label, mark, rest, NBSP)
			if w == 1 and group.label ~= "" and named and not (short and first) then
				-- the logo over blank glyphs, then the name or what stays of the label
				local at = put(unbroken(named :: string), accent)
				if mark then
					logo = { at = at, ends = 0, row = 0, logo = mark :: string, color = color, opacity = if dim then 0.45 else 1 }
				end
			end
			if account and not (short and first) then
				put(unbroken(account :: string), accent, 1)
			end
			local plan = if on.plan and not short and (w == 1 or account ~= nil) then plan_in(group.details, account) else nil
			local pill: Pill? = nil
			if plan then
				local at = put(NBSP .. unbroken(plan :: string) .. NBSP, PLAN_A, 1)
				pill = { at = at, glyphs = line.glyphs - at, ends = 0, row = 0, dim = if dim then true else nil }
			end
			local bar: Bar? = nil
			local ring: Arc? = nil
			local coin: Logo? = nil
			local label = unbroken(window_short(window.bare or window.label))
			if window.credit then
				if on.window and not window.solo then
					put(label, "var(--ou-lbl)")
					own = true
				end
				local said, tint = credit_said(window, model, brief, brief or style == "compact")
				local at = put(string.rep(NBSP, LOGO_GLYPHS) .. (if window.coin then "" else NBSP .. unbroken(said.amount)), tint)
				coin = coins(at, 0, dim)
				own = true
				if said.word ~= "" and not window.coin then
					add(NBSP .. said.word, "var(--ou-dim)")
				end
				if first then
					line.need = line.glyphs
				end
				if on.reset and not brief and window.reset and not window.solo then
					put(unbroken(window.reset :: string), "var(--ou-soft)", 2)
				end
			elseif window.passed then
				if on.window then
					put(label, "var(--ou-lbl)")
					own = true
				end
				put("reset", "var(--ou-soft)")
				own = true
				if first then
					line.need = line.glyphs
				end
			else
				if on.bar and style == "arc" and not short then
					ring = arc_of(model, window, put(string.rep(NBSP, ARC_GLYPHS)), 0, b, if dim then true else nil)
					own = true
				elseif on.bar and style == "ring" and not short then
					put(dial_glyph(share), b)
					own = true
				end
				if on.window then
					put(label, "var(--ou-lbl)")
					own = true
				end
				if on.bar and not short and (style == "instrument" or style == "blocks") then
					local filled = bar_fill(style, bar_glyphs, share, share > 0 or window.under == true)
					local at = put(string.rep(if style == "blocks" then NBSP else BAR, bar_glyphs))
					own = true
					bar = {
						at = at,
						glyphs = bar_glyphs,
						fill = filled,
						ends = 0, -- set below, once its saved resets are on
						key = group.key .. "/" .. window.label,
						a = a,
						b = b,
						row = 0,
						boxed = false,
						blocks = if style == "blocks" then true else nil,
						upright = if style == "blocks" and settings.blocks == "vertical" then true else nil,
						dim = if dim then true else nil,
						going = going_on(model, window, bar_glyphs, filled, GLYPH, b, dim),
						mark = mark_on(model, window, bar_glyphs),
					}
				end
				if on.share then
					put(share_label(model, window), "var(--ou-num-" .. tone .. ")")
					own = true
					-- a bare share always reads as what's left: `used` stays in every style, with several providers
					-- and in the narrow copy too
					if model.used or window.past or (not brief and style ~= "compact") then
						add(NBSP .. share_word(model, window), "var(--ou-dim)")
					end
					if first then
						line.need = line.glyphs
					end
				end
				if on.reset and not brief and window.reset then
					put(unbroken(window.reset :: string), "var(--ou-soft)", 2)
				end
			end
			if on.saved and window.saved and not window.solo then
				local saved = saved_text(group.id, window)
				if window.expires then
					saved ..= if brief then "!" else NBSP .. "exp" .. NBSP .. unbroken(window.expires :: string)
				end
				put(saved, if window.expires then "var(--ou-num-warn)" else accent, if brief then 1 else 2)
			end
			if logo then
				logo.ends = if lead then logo.at + LOGO_GLYPHS else line.glyphs
				table.insert(logos, logo :: Logo)
			end
			if coin then
				coin.ends = if lead then coin.at + LOGO_GLYPHS else line.glyphs
				table.insert(logos, coin :: Logo)
			end
			if pill then
				pill.ends = if lead then pill.at + pill.glyphs else line.glyphs
				table.insert(line.pills, pill :: Pill)
			end
			if bar then
				bar.ends = if lead then bar.at + bar.glyphs else line.glyphs
				table.insert(line.bars, bar :: Bar)
			end
			if ring then
				ring.ends = if lead then ring.at + ARC_GLYPHS else line.glyphs
				line.arcs = line.arcs or {}
				table.insert(line.arcs :: { Arc }, ring :: Arc)
			end
		end
	end
	dim = false
	for _, other in others_on(model, on) do
		next_part()
		add(unbroken(other), "var(--ou-soft)")
	end
	for i, mark in marks do
		mark.ends = if marks[i + 1] then marks[i + 1].at else line.glyphs
	end
	line.marks = if #marks > 0 then marks else nil
	line.text = table.concat(parts)
	return line
end

-- The line for Display's Position: a stacked one (`stack_of`), or a single line, with its narrow copy where a pane
-- could be too narrow for its first window's share (`plain`: without, for the settings panel's preview). The copy
-- shows in a box under the width that share needs, so it ends with the last window that could fit there: nothing
-- after it could ever show, and in the hover's copy (two rows in one box, see `line_css`) it must stay one row
-- while the line shows.
local function line_of(model: Model, settings: Settings, plain: boolean?): Line
	if settings.place == "stack" then
		return stack_of(model, settings)
	end
	local line = single_line(model, settings, false)
	if plain or line.need == nil then
		return line
	end
	local short = single_line(model, settings, true)
	local under = fit_px(line, line.need :: number)
	local kept: { Mark } = {}
	local keep, keep_bytes = short.glyphs, #short.text
	for _, mark in (short.marks or {}) :: { Mark } do
		table.insert(kept, mark)
		if mark.ends * GLYPH + DOTS_PX >= under then
			keep, keep_bytes = mark.at, mark.bytes
			break
		end
	end
	-- (a copy whose first window needs the room the line's does is no help)
	if (if #kept > 0 then kept[1].at else short.glyphs) * GLYPH + DOTS_PX >= under then
		return line
	end
	if keep < short.glyphs then
		short.text = string.sub(short.text, 1, keep_bytes)
		short.glyphs = keep
		local paints: { Paint } = {}
		for _, paint in short.paints do
			if paint.from < keep then
				table.insert(paints, paint)
			end
		end
		short.paints = paints
		local logos: { Logo } = {}
		for _, logo in (short.logos or {}) :: { Logo } do
			if logo.at < keep then
				table.insert(logos, logo)
			end
		end
		short.logos = logos
	end
	short.marks = if #kept > 0 then kept else nil
	short.to = under
	line.from = under
	line.short = short
	return line
end

-- A single line's paint as gradient stops: each part's color over its glyphs; each bar from its first color, faint,
-- to its second up to its share, then the track. Hard stops sit between glyphs, so nothing bleeds. `shift`: how
-- many glyphs further along the image they go.
-- A bar with a forecast (see details.luau's Going) is strong only up to what stays at the reset, and paler from
-- there to its tip; with shares used it is paler over the track after the tip, up to where it will stand.
-- Blocks' bars are no text: the tips' layer draws them.
local function paint_stops(line: Line, shift: number): { string }
	local items: { { at: number, stops: string } } = {}
	for _, paint in line.paints do
		table.insert(items, {
			at = paint.from,
			stops = string.format("%s %s %s", if paint.dim then faded(paint.color, 45) else solid(paint.color), em(paint.from + shift), em(paint.to + shift)),
		})
	end
	for _, bar in line.bars do
		if bar.blocks then
			continue
		end
		local start = bar.at + shift
		local tip = start + bar.fill
		local stops: { string } = {}
		local going = bar.going
		-- where the strong part ends, and where the track starts
		local kept, reach = tip, tip
		if going then
			kept, reach = math.min(tip, start + going.from), math.max(tip, start + going.to)
		end
		if kept > start then
			local first = if going then SOLID else 40
			table.insert(stops, string.format("%s %s", faded(bar.a, if bar.dim then first // 2 else first), em(start)))
			table.insert(stops, string.format("%s %s", if bar.dim then faded(bar.b, 45) else solid(bar.b), em(kept)))
		end
		if going then
			table.insert(stops, string.format("%s %s %s", pale_of(going.ink, if bar.dim then going.pale * 45 // 100 else going.pale), em(start + going.from), em(start + going.to)))
		end
		if reach < start + bar.glyphs then
			-- the track is already faint, and its color carries its own alpha: a dim bar keeps it as it is
			table.insert(stops, string.format("%s %s %s", solid("var(--ou-track)"), em(reach), em(start + bar.glyphs)))
		end
		table.insert(items, { at = bar.at, stops = table.concat(stops, ", ") })
	end
	table.sort(items, function(a, b)
		return a.at < b.at
	end)
	local stops: { string } = {}
	for _, item in items do
		table.insert(stops, item.stops)
	end
	return stops
end

-- The text's paint: a single line's stops, or a stacked line's rows, which take a color each, top to bottom. `none`
-- for a stacked line with nothing on it.
local function line_paint(line: Line): string
	if line.rows then
		local stops: { string } = {}
		for r, row in line.rows :: { StackRow } do
			table.insert(stops, string.format("%s %spx %spx", if row.dim then faded(row.color, 45) else solid(row.color), num((r - 1) * LINE_ROW), num(r * LINE_ROW)))
		end
		return if #stops > 0 then "linear-gradient(180deg, " .. table.concat(stops, ", ") .. ")" else "none"
	end
	local stops = paint_stops(line, 0)
	return if #stops > 0 then "linear-gradient(90deg, " .. table.concat(stops, ", ") .. ")" else "none"
end

-- What a single line shows depends on how wide its box is, and a sheet can only say that in lengths: in a
-- background's size 100% is the box's width, so `clamp(0px, (100% - N) * 1000, size)` is `size` in a box at least N
-- wide and nothing in a narrower one. EDGE keeps a box exactly N wide on the wide side.
-- `size` px while the box is at least `from` px wide and under `to` px (either may be nil), else 0.
local function within(from: number?, to: number?, size: number): string
	local px = num(size) .. "px"
	local parts: { string } = {}
	if from then
		table.insert(parts, string.format("clamp(0px, calc((100%% - %spx) * 1000), %s)", num((from :: number) - EDGE), px))
	end
	if to then
		table.insert(parts, string.format("clamp(0px, calc((%spx - 100%%) * 1000), %s)", num((to :: number) - EDGE), px))
	end
	return if #parts == 0 then px elseif #parts == 1 then parts[1] else "min(" .. parts[1] .. ", " .. parts[2] .. ")"
end

-- The width of a text's paint: all of it between those widths, none outside them.
local function wide_while(from: number?, to: number?): string
	if from then
		return string.format("clamp(0px, calc((100%% - %spx) * 1000000), 100000px)", num((from :: number) - EDGE))
	end
	return string.format("clamp(0px, calc((%spx - 100%%) * 1000000), 100000px)", num((to :: number) - EDGE))
end

-- The room a single line keeps free at its end, as a padding: `pad` (DOTS_PX by default; DOTS_PX - 2 inside a box
-- already sized to `visible_width`, leaving 2px of subpixel slack over the last glyph that fits while still
-- wrapping the next) while its box (`box`, its width as a length; a padding's percentage is of the containing
-- block's width, the meter's or the target's) is too narrow for all of it, where three dots then say that windows
-- are missing (`statics`).
local function reserve(line: Line, box: string, pad: number?): string
	return string.format("clamp(0px, calc((%spx - %s) * 1000), %spx)", num(line.glyphs * GLYPH - 0.5), box, num(pad or DOTS_PX))
end

-- `size` while what ends at glyph `ends` of `line` is on the row of the box drawing it, and the box shows that
-- line (not its narrow copy, or the other way round), else 0: so a window that wrapped away takes its tip and pill
-- along. A stacked line doesn't wrap (`ends` 0).
local function fits(line: Line, ends: number, size: number): string
	if ends == 0 then
		return num(size) .. "px"
	end
	local from = fit_px(line, ends)
	if line.from then
		from = math.max(from, line.from :: number)
	end
	return within(from, line.to, size)
end

-- Where a bar's lit tip centers, and how wide it is (see TIP_W): where its window stands, but no further than a px
-- short of half its width in from the bar's end, so a full bar's glow stays clear of the share after it (at the end
-- itself it ran into the share's first digit). Blocks have no tip (0 wide): their light is in the block the fill
-- ends in, which is where a change's comet lands.
local function tip_x(bar: Bar): (number, number)
	local w = if bar.glyphs <= CROWDED_BAR_GLYPHS then TIP_CROWDED_W else TIP_W
	return math.min((bar.at + bar.fill) * GLYPH, (bar.at + bar.glyphs) * GLYPH - (w / 2 - 1)), if bar.blocks then 0 else w
end

-- `strength`: its alpha.
local function tip_image(color: string, strength: string): string
	return string.format(
		"radial-gradient(closest-side, color-mix(in srgb, %s 45%%, white), rgb(from %s r g b / %s) 45%%, rgb(from %s r g b / 0%%))",
		color,
		color,
		strength,
		color
	)
end

local function trail_image(color: string): string
	return string.format("linear-gradient(90deg, rgb(from %s r g b / 0%%), rgb(from %s r g b / 80%%))", color, color)
end

-- `holes`: what is cut out of the layers, as mask images placed like them (Ring's rings: see `arc_on`, `mask_css`).
type Layers = { images: { string }, positions: { string }, sizes: { string }, holes: Layers? }

local function layer(layers: Layers, image: string, x: number, y: number, w: string, h: number)
	table.insert(layers.images, image)
	table.insert(layers.positions, string.format("%spx %spx", num(x), num(y)))
	table.insert(layers.sizes, string.format("%s %spx", w, num(h)))
end

-- The mask that cuts a box's `holes` out of all it draws, as declarations ("" without holes): the whole box, less
-- the holes. Its lengths are the background's: both start at the box's left and top, and neither box has a border.
local function mask_css(layers: Layers): string
	local holes = layers.holes
	if holes == nil then
		return ""
	end
	return string.format(
		"\n\tmask-image: linear-gradient(#000, #000), %s;\n\tmask-position: 0 0, %s;\n\tmask-size: 100%% 100%%, %s;\n\tmask-repeat: no-repeat;\n\tmask-composite: subtract%s;",
		table.concat(holes.images, ", "),
		table.concat(holes.positions, ", "),
		table.concat(holes.sizes, ", "),
		string.rep(", add", #holes.images)
	)
end

-- The light a fill ends in: on a dark face the color half way to white; on a light one, where that would fade
-- away, the color itself at full strength (never a shade toward black, which reads as a shadow).
local function light_of(color: string): string
	return string.format("rgb(from light-dark(%s, color-mix(in srgb, %s 40%%, white)) r g b)", color, color)
end

-- Blocks' bar, over its blank glyphs: one gradient across the blocks' lean, whose hard stops are their edges, so
-- where the fill or what stays ends inside a block, the cut leans as the block does. Filled to the half px: strong
-- up to what stays at the reset, paler up to where it stands (with shares used: paler after it, up to where it
-- will stand; see details.luau's Going), the rest in the track's color. Its light is the block the fill ends in:
-- the filled part of that block runs up to a lighter color, over a weak halo that stays inside the bar's own
-- glyphs (2px to spare), so nothing touches the label before it or the share after it, and an empty bar has none.
local function blocks_on(layers: Layers, line: Line, bar: Bar, dy: number)
	local soft = 0.25
	-- the blocks' lean, how far into its glyph each starts, and the px a fill goes by: upright ones keep to whole px,
	-- where all their edges are sharp
	local lean, edge, step = BLOCK_LEAN, (GLYPH - BLOCK_W) / 2, 0.5
	if bar.upright then
		lean, edge, step = 0, 0, 1
	end
	-- the gradient's line: `along` px of it for a px along the bar, `across` for a px down
	local along = 1 / math.sqrt(1 + lean * lean)
	local across = lean * along
	-- how far a block's top is to the right of its middle
	local lead = lean * BLOCK_H / 2
	local x0, total = bar.at * GLYPH, bar.glyphs * GLYPH
	local y = bar.row * LINE_ROW + math.floor(BAR_Y - BLOCK_H / 2 + 0.5) + dy
	local function spot(glyphs: number): number
		return math.floor(glyphs * GLYPH / step + 0.5) * step
	end
	local now = spot(bar.fill)
	-- A fill never ends under 2px into a block, where the light it carries would be a speck: under a px in, it ends
	-- with the block before; from there, 2px in.
	local into = (now - edge) % GLYPH
	if now > GLYPH and into < 1 then
		now -= into + GLYPH - BLOCK_W
	elseif now > GLYPH and into < 2 then
		now += 2 - into
	end
	local going = bar.going
	local keep, reach = now, now
	if going then
		keep, reach = math.min(now, spot(going.from)), math.max(now, spot(going.to))
		-- With shares used what stays is the fill, which the rule above may have moved; and a paler stretch under 2px
		-- before the fill's end would leave its light a speck or none, so it stays with the fill.
		if going.over or now - keep < 2 then
			keep = now
		end
	end
	local strong = if bar.dim then 45 else 100
	local ink = if going then going.ink else bar.b
	local stays = faded(bar.b, strong)
	local goes = if going then pale_of(ink, going.pale * strong // 100) else stays
	local track, clear = solid("var(--ou-track)"), faded(bar.b, 0)
	local light = if bar.dim then faded(ink, strong) else light_of(ink)
	-- a length along the gradient for `x` px along the bar's middle
	local function at(x: number): string
		return num((x + lead) * along + BLOCK_H * across / 2, 3) .. "px"
	end
	-- the block the fill ends in
	local current = if now > 0 then math.clamp(math.ceil((now - edge) / GLYPH) - 1, 0, bar.glyphs - 1) else -1
	local stops: { string } = {}
	-- (once a bar: the line at rest, its hover copy and a change's comets all draw the same one)
	for i = 0, if bar.image then -1 else bar.glyphs - 1 do
		local a, b = i * GLYPH + edge, i * GLYPH + edge + BLOCK_W
		local cuts = { a }
		-- (a cut within a px of a block's edge, or of the cut before it, is that edge)
		for _, cut in { keep, now, reach } do
			if cut > cuts[#cuts] + 0.9 and cut < b - 0.9 then
				table.insert(cuts, cut)
			end
		end
		table.insert(cuts, b)
		table.insert(stops, clear .. " " .. at(math.max(0, a - soft)))
		for k = 1, #cuts - 1 do
			local from, to = cuts[k], cuts[k + 1]
			local mid = (from + to) / 2
			local color = if mid < keep then stays elseif mid < reach then goes else track
			-- (the last filled part of that block: up to the fill's end, or the block's)
			local lit = i == current and mid < now and (k == #cuts - 1 or cuts[k + 1] >= now - 0.01)
			table.insert(stops, color .. " " .. at(from + soft))
			table.insert(stops, (if lit then light else color) .. " " .. at(to - soft))
		end
		table.insert(stops, clear .. " " .. at(b + soft))
	end
	local image = bar.image or string.format("linear-gradient(%sdeg, %s)", num(90 + math.deg(math.atan(lean)), 3), table.concat(stops, ", "))
	bar.image = image
	layer(layers, image, x0 - lead, y, fits(line, bar.ends, total + 2 * lead), BLOCK_H)
	if current >= 0 and not bar.dim then
		local left = math.max(-2, current * GLYPH + edge - 3)
		local right = math.min(total + 2, math.min(now, current * GLYPH + edge + BLOCK_W) + 3)
		layer(layers, string.format("radial-gradient(closest-side, %s, %s)", faded(ink, 42), faded(ink, 0)), x0 + left, y - 3, fits(line, bar.ends, right - left), BLOCK_H + 6)
	end
end

-- Ring's ring: an arc from the top, clockwise, to the share, as a bar is filled: strong up to what stays at the
-- reset, paler up to where it stands (with shares used: paler after it, up to where it will stand), the rest in
-- the track's color, and a lit dot where it stands. A conic gradient, so every color is the theme's own; the tips'
-- layer's mask cuts its square down to the ring's band (`holes`: its middle, and what lies outside it).
local function arc_on(layers: Layers, line: Line, ring: Arc, dy: number)
	local now, going = ring.now, ring.going
	local keep, reach = now, now
	if going then
		keep, reach = math.min(now, going.from), math.max(now, going.to)
	end
	local strong = if ring.dim then 45 else 100
	local ink = if going then going.ink else ring.b
	local stops: { string } = {}
	local function arc(color: string, from: number, to: number)
		if to > from then
			table.insert(stops, string.format("%s %sdeg %sdeg", color, num(from * 360, 1), num(to * 360, 1)))
		end
	end
	arc(faded(ring.b, strong), 0, keep)
	if going then
		arc(pale_of(ink, going.pale * strong // 100), keep, reach)
	end
	arc(solid("var(--ou-track)"), reach, 1)
	local x, y = ring.at * GLYPH, ring.row * LINE_ROW + 2 + dy
	if now > 0 and (going or not ring.dim) then
		local turn, out = now * 2 * math.pi, (ARC_IN + ARC_OUT) / 2
		local from = (ARC_PX - ARC_DOT) / 2
		layer(
			layers,
			string.format("radial-gradient(closest-side, %s 65%%, %s)", if ring.dim then faded(ink, strong) else light_of(ink), faded(ink, 0)),
			x + from + out * math.sin(turn), y + from - out * math.cos(turn), fits(line, ring.ends, ARC_DOT), ARC_DOT
		)
	end
	local w = fits(line, ring.ends, ARC_PX)
	layer(layers, "conic-gradient(" .. table.concat(stops, ", ") .. ")", x, y, w, ARC_PX)
	local holes: Layers = layers.holes or { images = {}, positions = {}, sizes = {} }
	layers.holes = holes
	layer(
		holes,
		string.format(
			"radial-gradient(closest-side, #000 %spx, transparent %spx, transparent %spx, #000 %spx)",
			num(ARC_IN - 0.5),
			num(ARC_IN + 0.5),
			num(ARC_OUT - 0.5),
			num(ARC_OUT + 0.5)
		),
		-- (a px past the ring's square all around: at 125% scaling its edges showed through a hole of the same size)
		x - 1, y - 1, fits(line, ring.ends, ARC_PX + 2), ARC_PX + 2
	)
end

-- What the tips' layer draws that doesn't move: each plan's pill (a gold ring, faintly filled, around its text),
-- a stacked line's boxed bars (the share in the bar's colors over the track, and its forecast as a single line's
-- bar paints it: see `paint_stops`), Blocks' bars and Ring's rings. The comets keep them. Old numbers' are faint,
-- as their text is. `dy`: how far down the box the line's row is; `into`: layers to add to.
local function statics(line: Line, dy: number, into: Layers?): Layers
	local layers: Layers = into or { images = {}, positions = {}, sizes = {} }
	-- Where a single line may wrap: three dots after what still fits, while what follows doesn't and has wrapped
	-- onto the row that is cut off. Else nothing shows that windows are missing in a narrow pane. They sit in the
	-- room the line keeps for them (`reserve`), so they show at any width.
	local dot, gap = solid("var(--ou-soft)"), faded("var(--ou-soft)", 0)
	local dots = string.format("linear-gradient(90deg, %s 0px 2px, %s 2px 3px, %s 3px 5px, %s 5px 6px, %s 6px 8px)", dot, gap, dot, gap, dot)
	for _, mark in (line.marks or {}) :: { Mark } do
		local from, to = fit_px(line, mark.at), fit_px(line, mark.ends)
		if line.from then
			from = math.max(from, line.from :: number)
		end
		if line.to then
			to = math.min(to, line.to :: number)
		end
		if from < to then
			layer(layers, dots, mark.at * GLYPH + 2, 9 + dy, within(from, to, 8), 2)
		end
	end
	-- each provider's logo, 11px square over its blank glyphs (it goes with its window when that wraps away), its
	-- middle on the capitals' (2px down: at 1px it sat a px high)
	for _, logo in (line.logos or {}) :: { Logo } do
		local image = icons.image(logo.logo, logo.color, logo.opacity)
		if image then
			local px = logo.px or 11
			layer(layers, image :: string, logo.at * GLYPH + (LOGO_GLYPHS * GLYPH - px) / 2, logo.row * LINE_ROW + 2 + dy, fits(line, logo.ends, px), px)
		end
	end
	for _, pill in line.pills do
		local x, y = pill.at * GLYPH, pill.row * LINE_ROW + 0.5 + dy
		local w, h, r = pill.glyphs * GLYPH, 12, 6
		local rim, body = if pill.dim then 36 else 80, if pill.dim then 10 else 22
		local edge = string.format("linear-gradient(90deg, %s, %s)", faded(PLAN_A, rim), faded(PLAN_B, rim))
		layer(layers, edge, x + r, y, fits(line, pill.ends, w - 2 * r), 1)
		layer(layers, edge, x + r, y + h - 1, fits(line, pill.ends, w - 2 * r), 1)
		for _, cap in { { color = PLAN_A, side = "100%", x = x }, { color = PLAN_B, side = "0%", x = x + w - r } } do
			layer(
				layers,
				string.format(
					"radial-gradient(%spx %spx at %s 50%%, %s 0%%, %s 80%%, %s 88%%, %s 96%%, %s 100%%)",
					num(r), num(r), cap.side,
					faded(cap.color, body), faded(cap.color, body), faded(cap.color, rim), faded(cap.color, rim), faded(cap.color, 0)
				),
				cap.x, y, fits(line, pill.ends, r), h
			)
		end
		layer(layers, string.format("linear-gradient(90deg, %s, %s)", faded(PLAN_A, body), faded(PLAN_B, body)), x + r, y, fits(line, pill.ends, w - 2 * r), h)
	end
	for _, ring in (line.arcs or {}) :: { Arc } do
		arc_on(layers, line, ring, dy)
	end
	for _, bar in line.bars do
		if bar.mark then
			-- where its window's time stands: a line across it, a px wide, 2px past the blocks (or 3 past a thin bar)
			local x = math.clamp(math.floor((bar.mark :: number) * GLYPH), 0, bar.glyphs * GLYPH - 1)
			local ink = if bar.dim then faded("var(--ou-mark)", 45) else solid("var(--ou-mark)")
			local h = if bar.blocks then BLOCK_H + 4 else 8
			layer(layers, string.format("linear-gradient(%s, %s)", ink, ink), bar.at * GLYPH + x, bar.row * LINE_ROW + 7 - h / 2 + dy, fits(line, bar.ends, 1), h)
		end
		if bar.blocks then
			blocks_on(layers, line, bar, dy)
		elseif bar.boxed then
			local x, y = bar.at * GLYPH, bar.row * LINE_ROW + BAR_Y - 1 + dy
			local going = bar.going
			local kept = if going then math.min(bar.fill, going.from) else bar.fill
			if kept > 0 then
				local first = if going then SOLID else 40
				layer(
					layers,
					string.format("linear-gradient(90deg, %s, %s)", faded(bar.a, if bar.dim then first // 2 else first), if bar.dim then faded(bar.b, 45) else solid(bar.b)),
					x, y, num(kept * GLYPH) .. "px", 2
				)
			end
			if going then
				local color = pale_of(going.ink, if bar.dim then going.pale * 45 // 100 else going.pale)
				layer(layers, string.format("linear-gradient(%s, %s)", color, color), x + going.from * GLYPH, y, num((going.to - going.from) * GLYPH) .. "px", 2)
			end
			layer(layers, string.format("linear-gradient(%s, %s)", solid("var(--ou-track)"), solid("var(--ou-track)")), x, y, num(bar.glyphs * GLYPH) .. "px", 2)
		end
	end
	return layers
end

-- The paint of a stacked line's faint repeats (`ghosts`), row by row as the rows' own (`line_paint`): `--t4`, fainter
-- still on a row whose numbers are old, so a repeated name never outshines the name it repeats.
local function ghost_paint(line: Line): string
	local stops: { string } = {}
	for r, row in (line.rows or {}) :: { StackRow } do
		table.insert(stops, string.format("%s %spx %spx", if row.dim then faded("var(--t4)", 45) else solid("var(--t4)"), num((r - 1) * LINE_ROW), num(r * LINE_ROW)))
	end
	return "linear-gradient(180deg, " .. table.concat(stops, ", ") .. ")"
end

-- How strong a bar's lit tip is: at rest 55%, on old numbers half that, and brighter in the hover's copy, which says
-- so in `--ou-tip` and `--ou-tip-old`.
local TIP_REST = "\n\t--ou-tip: 55%;\n\t--ou-tip-old: 27%;"
local TIP_HOVER = "\n\t--ou-tip: 70%;\n\t--ou-tip-old: 35%;"

-- The tips' layer of a line: its narrow copy's dots, what doesn't move, and (`lit`: at rest and hovered, not while
-- comets run) each bar's lit tip where its window stands. `text`: first, the paint of the text the layer carries,
-- for the box that has it (the meter's `::after`): the narrow copy's, or a stacked line's repeats'; the hover's copy
-- paints its text in one image (`line_css`).
local function decor(line: Line, lit: boolean, dy: number, text: boolean): Layers
	local layers: Layers = { images = {}, positions = {}, sizes = {} }
	local short = line.short
	if text and line.ghosts then
		layer(layers, ghost_paint(line), 0, 0, "100%", #(line.rows :: { StackRow }) * LINE_ROW)
	end
	if short then
		if text then
			layer(layers, line_paint(short :: Line), 0, 0, wide_while(nil, (short :: Line).to), 13)
		end
		statics(short :: Line, dy, layers)
	end
	statics(line, dy, layers)
	if lit then
		for _, bar in line.bars do
			local x, w = tip_x(bar)
			if w > 0 then
				layer(
					layers,
					tip_image(bar.b, if bar.dim then "var(--ou-tip-old, 27%)" else "var(--ou-tip, 55%)"),
					x - w / 2, bar.row * LINE_ROW + BAR_Y - TIP_H / 2 + dy, fits(line, bar.ends, w), TIP_H
				)
			end
		end
	end
	return layers
end

-- The tips' layer at rest: what doesn't move, and each bar's lit tip where its window stands (the settings panel's
-- preview draws it for a line without a narrow copy); first, the paint of a stacked line's repeats, the layer's text.
local function tips(line: Line): Layers
	return decor(line, true, 0, line.ghosts ~= nil)
end

-- What the tips' layer keeps while a change's comets run over it.
local function rest_layers(line: Line): Layers
	return decor(line, false, 0, true)
end

-- The hover target (see the header), laid over the usage line: the composer's chips row while it's empty, or the
-- first attachment chip's empty end slot while attachments show.
local CHIPS = ".sf-col[data-role^='omp.editor'] > .sf-row[data-role='omp.composer.chips']"
-- The first attachment chip's end slot, the hover target while the chips row holds Tern's expand button (and so is
-- its containing block): Spine's and Reader's rows.
local EXPAND_SLOT = CHIPS .. ":has(> .sf-expand) > .sf-card:first-child > .sf-card-head > .sf-card-end:is(.sf-hidden, .sf-void)"
-- The target's room across the composer: Reader's (its meter 28px in from each side, less the capsule's 6px pad),
-- and over the tray, between the tray's sides.
local READER_AVAIL = "calc(100% - 44px)"
-- Where Tern puts the meter over its agents tray: how much further up, and how far in from either side. Up to Tern
-- 1.0.1 the dock says so, to everything in it (`--sf-tray-lift`, `--sf-tray-ctx-l`, `--sf-tray-ctx-r`); 1.0.2 says it
-- on the meter alone, so the target beside the meter doesn't hear of it and sat on the tray's cards. What stands in
-- for it there (`--ou-tray-*`, on the composer) is worked out from how tall and how wide Tern makes the tray: see
-- TRAY_CSS.
local TRAY_LIFT = "var(--sf-tray-lift, var(--ou-tray-lift, 0px))"
local TRAY_L = "var(--sf-tray-ctx-l, var(--ou-tray-side, 24px))"
local TRAY_R = "var(--sf-tray-ctx-r, var(--ou-tray-end, 24px))"
local TRAY_AVAIL = "calc(100% - " .. TRAY_L .. " - " .. TRAY_R .. " + 12px)"
-- Tern's quick terminal as a card (its Summon style) has a compact composer, `.sf-compact`, with no place for a line:
-- its context meter lies on the card's edge, and in a chat is a ring, drawn by the pseudo-elements the line would take.
-- There the line was cut off or left its capsule empty over a garbled ring. So there is none, no target, no room for
-- them (`room_css`), and omp's own usage status stays (`hide_css`). Adds nothing to a selector's specificity.
local NOT_COMPACT = ":not(:where(.sf-compact *))"
-- omp says what becomes of a draft by a tab on the composer's top edge (its mode chip): a `!` or `$` command, a `?`
-- question on the side, and, for as long as it lasts, a side chat. Tern runs its context line round the tab, drawn by
-- the meter's `::after`, which is the line's: its bars went while a command was typed, and in Console, where Tern moves
-- the meter down by the tab's height, its text left its capsule. So there nothing here matches the meter, whose
-- pseudo-elements are Tern's, and the line is the target's copy, at rest as well (`tab_css`).
local TAB = "[data-role='omp.composer.line'] > [data-role='omp.composer.mode']"
-- The meter where the line is drawn on it: neither in a compact composer nor in one with a tab. No specificity either.
local ON_METER = ":not(:where(.sf-compact *, :has(> " .. TAB .. ") > *))"
local HOST = ":is("
	.. CHIPS
	.. ":is(.sf-hidden, .sf-void), "
	.. CHIPS
	.. " > .sf-card:first-child > .sf-card-head > .sf-card-end:is(.sf-hidden, .sf-void))"
	.. NOT_COMPACT
-- Spine's composer column, as a length from its context meter, which reaches 8px past the column at either end
-- (Tern's `--sp-reach`; up to Tern 0.9.56 it ran on at the right, to 16px from the dock's edge). Over Tern's agents
-- tray the meter sits on the tray's sides instead, as in every chat style: the tray's rules.
local SPINE_REGION = ".sf-chat-spine:not(.sf-tray-ctx)"
local SPINE_COL = "calc(100% - 16px)"

-- The room above the composer counts on omp's working row being what's right above the line: that row is 26px tall,
-- its text in the middle. Anything else omp shows there sits flush on the line: a progress row (such as the skill
-- optimizer's "Optimizing skills failed: …" as a session starts), an extension's widget, a panel. These match the
-- blocks those live in, while one shows, so it keeps its own room below. omp's dock starts with its HUD row, then
-- those blocks (one column of them since omp 19.2, one block each before), the working row's slot, Tern's tray, the
-- queue and the composer, so the match is by place: within the 9 blocks after the first, and never the slot (whose
-- row has its role, or Tern's dotted form), the tray or the last block (in omp 19.2, the composer's). It can't go by
-- the blocks around them: Tern doesn't restyle an element when one before it changes, so a `+` chain on a block that
-- comes and goes is matched late, if at all. `docks`: the docks to match them in (`.sf-dock` and what narrows it).
-- Only the block right above the line keeps that room (with all of them keeping it, Stacked's 57px came between
-- every two of them): omp 19.5 puts its job rows (`omp.hud.jobs`) after the working row's slot, right above the tray
-- and the composer, so while they show they are that block, and the others keep it only while neither the job rows
-- nor the working row show (the dock's `:has()`, which Tern does restyle as its blocks come and go).
local BLOCKS_ABOVE_SLOT = 9
local JOBS = "[data-role='omp.hud.jobs']"
local SHOWN = ":not(.sf-void):not(.sf-hidden)"
-- A dock with anything shown above its composer but the tray's cards: omp's job rows, the working row, a widget,
-- Tern's dotted tray.
local ROWS_ABOVE = ":is(:has(> :not(:first-child):not(:last-child):not(.sf-tray)" .. SHOWN .. "), :has(> .sf-tray-dotted))"
-- Console's dock without the tray or attachments (with attachments its line is under them, so its blocks keep no room
-- for it; over the tray it goes up with the meter again), after `dock`, as `other_above` names it. A folded composer
-- (a pane not typed in) counts as without them: their row has no height there, so the line is over the composer.
local CONSOLE_BARE = ".sf-chat-console:not(.sf-tray-ctx):is(.sf-folded, :not(:has(" .. CHIPS .. SHOWN .. ")))"
-- `exact`: the docks as given, which name their chat style themselves. `jobs`: omp's job rows alone.
local function other_above(given: { string }, exact: boolean?, jobs: boolean?): string
	local selectors: { string } = {}
	local docks: { string } = if exact then given else {}
	for _, dock in if exact then {} else given do
		table.insert(docks, dock .. ":not(.sf-chat-console)")
		table.insert(docks, dock .. ".sf-chat-console.sf-tray-ctx")
		table.insert(docks, dock .. CONSOLE_BARE)
	end
	for _, dock in docks do
		table.insert(selectors, dock .. " > " .. JOBS .. SHOWN .. ":not(:last-child)")
		if jobs then
			continue
		end
		local bare = dock
			.. ":not(:has(> " .. JOBS .. SHOWN .. "))"
			.. ":not(:has(> [data-role='omp.hud.activity']" .. SHOWN .. "))"
		for before = 0, BLOCKS_ABOVE_SLOT - 1 do
			table.insert(
				selectors,
				bare
					.. " > :first-child + "
					.. string.rep("* + ", before)
					.. SHOWN .. ":not(.sf-tray):not(.sf-tray-dotted)"
					.. ":not([data-role='omp.hud.activity']):not(:last-child)"
			)
		end
	end
	return table.concat(selectors, ",\n")
end

-- The pane the line is drawn in: the focused one (`.tn-pane.on`), or, while the settings panel has focus and its
-- tab holds a single agent pane, that pane (`.tn-pane.agent`), so a click in the panel shows on the line beside it at
-- once instead of when the agent pane has focus again. Set by `refresh` before it draws.
local FOCUSED_PANE = ".tn-pane.on"
local line_pane = FOCUSED_PANE

-- The context meter in the line's pane; `region` narrows it as in `host` (`.sf-chat-spine`).
local function meter(region: string?): string
	return line_pane .. " " .. (if region then region .. " " else "") .. ".sf-meter[data-role='omp.composer.context']" .. ON_METER
end

-- The target in the line's pane; `region` narrows it by a class of the surface region (`.sf-chat-reader`,
-- `.sf-still`), which sits between the pane and the composer.
local function host(region: string?): string
	return line_pane .. " " .. (if region then region .. " " else "") .. HOST
end

-- A dock with a dialog of omp's over its composer: a `/live` call, a question, a tool approval. Tern hides the context
-- meter then (the dialog stands where it does), and the line on it goes too; the target, in the composer, stayed: an
-- empty capsule, over the call's wave in Spine. So while one shows there is no line at all, nor the room it takes
-- (`room_css`): the dock is as Tern lays it out. Answered, the dialog fades out behind the composer (`.sf-leaving`),
-- the meter back at once, and the line with it.
local DIALOG = ":has(> .sf-col > .sf-col[data-role='omp.dock.dialog']:not(.sf-leaving))"
local function dialog_css(): string
	local docks = ".sf-dock" .. DIALOG
	return meter(docks) .. "::before,\n" .. meter(docks) .. "::after,\n" .. host(docks) .. " {\n\tdisplay: none !important;\n}"
end

-- The quota details' providers' logos (details.luau's headings), whatever the line draws: a rule each, under
-- `scope`, by the provider's place among the model's (its `--ou-gN` colors), which places have one, and each
-- place's image (the widget bar's card draws them itself, see widget.luau).
local function logo_rules(model: Model, settings: Settings, scope: string): (string, { [number]: boolean }, { [number]: string })
	local rules: { string } = {}
	local has: { [number]: boolean } = {}
	local images: { [number]: string } = {}
	for g, group in model.groups do
		local logo, _, color = logo_on(settings, group, true)
		local image = if logo then icons.image(logo :: string, color, 1) else nil
		if image then
			has[g] = true
			images[g] = image :: string
			table.insert(rules, string.format("%s .oud-logo[data-group='%d'] {\n\tbackground-image: %s;\n}", scope, g, image :: string))
		end
	end
	return table.concat(rules, "\n"), has, images
end

-- The card's fill by the Card background setting (data.luau's CARD_FILL), the backdrop filter under it, and the
-- hovered capsule's fill. The capsule stays opaque: it hides the line at rest beneath the bright copy, which a
-- see-through one would show doubled. A translucent card takes Tern's Liquid Glass (`glass()`, 0.9.55 on), tinted
-- enough to keep its text readable: on the card, glass dims the chat behind but leaves its text sharp, and a
-- `blur()` doesn't take at all.
local FROST = "var(--pop-filter, glass())"
-- Tern's opaque floating face (`--bg-6`, 0.9.57 on) at `light`'s alpha in light and `dark`'s in dark; before
-- 0.9.57, the card's color in light and the popover's in dark.
local function face(light: string, dark: string?): string
	return string.format(
		"light-dark(rgb(from var(--bg-6, var(--card)) r g b / %s), rgb(from var(--bg-6, var(--pop-face, var(--pop-bg))) r g b / %s))",
		light,
		dark or light
	)
end
local FACE = face("1")
-- Tern's text tones (`--t1`…`--t3`) for a card of `hex`: the light theme's dark ones on a light color, the dark
-- theme's light ones on a dark color, and the card's hint as each theme has it (CARD_CSS's `--oc-hint`).
local INKS = {
	dark = { "#1b1c20", "#55575f", "#6a6c74", "#6a6c74" },
	light = { "#ededed", "#a1a1a1", "#8a8a92", "color-mix(in srgb, #8a8a92 60%, #55555c)" },
}
local function ink_of(hex: string): { string }
	local luminance = 0
	for i, weight in { 0.2126, 0.7152, 0.0722 } do
		local c = (tonumber(string.sub(hex, i * 2, i * 2 + 1), 16) :: number) / 255
		luminance += weight * (if c <= 0.04045 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4)
	end
	return if luminance > 0.18 then INKS.dark else INKS.light
end
-- A custom card's text tones, as `--ou-t1`…`--ou-t3` and `--ou-hint` (CARD_CSS); none for the other fills.
local function card_ink(settings: Settings): { string }
	local colors = if settings.card_fill == "custom" and settings.card_color then data.parse_colors(settings.card_color :: string) else nil
	if colors == nil then
		return {}
	end
	local light, dark = ink_of(colors[1]), ink_of(colors[2] or colors[1])
	local lines: { string } = {}
	for i, name in { "--ou-t1", "--ou-t2", "--ou-t3", "--ou-hint" } do
		table.insert(lines, string.format("\t%s: %s;", name, if light == dark then light[i] else string.format("light-dark(%s, %s)", light[i], dark[i])))
	end
	return lines
end
local function card_fill(settings: Settings): (string, string, string)
	local fill = settings.card_fill
	if fill == "deep" then
		local deep = "light-dark(rgb(from var(--bg-5, var(--raise)) r g b / 1), rgb(from var(--bg-4, var(--card)) r g b / 1))"
		return deep, "none", deep
	elseif fill == "tinted" then
		local tinted = "color-mix(in srgb, var(--ou-glow) 10%, var(--ou-glass))"
		return tinted, "none", tinted
	elseif fill == "glass" then
		return "rgb(from var(--ou-glass) r g b / 60%)", FROST, "var(--ou-glass)"
	elseif fill == "custom" then
		local colors = if settings.card_color then data.parse_colors(settings.card_color :: string) else nil
		local color = if colors == nil then "var(--ou-glass)"
			elseif #colors == 1 then colors[1]
			else string.format("light-dark(%s, %s)", colors[1], colors[2])
		local opaque = string.format("rgb(from %s r g b / 1)", color)
		if settings.card_opacity >= 100 then
			return opaque, "none", opaque
		end
		return string.format("rgb(from %s r g b / %d%%)", color, settings.card_opacity), FROST, opaque
	end
	return "var(--ou-glass)", "none", "var(--ou-glass)"
end

-- The providers' colors as variables on the composer, which the line, its tips, the capsule and the card all
-- sit in; the capsule's ring and the card's glow follow the line's one provider (with several, the theme's), and
-- the ring turns `--warn` or `--bad` with the lowest window. `target` sets them elsewhere (the panel's preview).
local function palette_css(model: Model, settings: Settings, target: string?): string
	local lines: { string } = {}
	local lowest: number? = nil
	-- the provider the glow (and Tinted's tint) takes: the line's one, else the focused agent's, else the theme's
	local lit: number? = if #model.groups == 1 then 1 else nil
	for g, group in model.groups do
		if lit == nil and model.current ~= nil and group.id == model.current then
			lit = g
		end
		local palette = palette_for(settings, group.id, group.label)
		table.insert(lines, string.format("\t--ou-g%d-a: %s;", g, palette.a))
		table.insert(lines, string.format("\t--ou-g%d-b: %s;", g, palette.b or palette.a))
		-- (as the line has them: a window that credits stand in for counts by their own share, where a cap gives one)
		for _, window in group.line or group.windows do
			local pct = if window.credit then credits.say(window.credit :: credits.Wallet, false, true, true).share or 100 else window.pct
			lowest = if lowest == nil then pct else math.min(lowest :: number, pct)
		end
	end
	local low = if lowest then tone_of(lowest) else "ok"
	local one = #model.groups == 1
	local ring = if low == "warn"
		then faded("var(--warn)", 45)
		elseif low == "bad" then faded("var(--bad)", 50)
		elseif one then faded(group_color(1, "a"), 40)
		else "var(--l2)"
	table.insert(lines, "\t--ou-ring: " .. ring .. ";")
	table.insert(lines, "\t--ou-glow: " .. (if lit then group_color(lit :: number, "a") else "var(--accent)") .. ";")
	-- Tern's opaque floating face, `--bg-6`: the Solid line background, and the default card fill. Tern 0.9.57
	-- replaced `--card` and `--pop-face` (0.9.55, 0.9.56; `--pop-bg` before) with it
	table.insert(lines, "\t--ou-glass: " .. FACE .. ";")
	local card, filter, capsule = card_fill(settings)
	table.insert(lines, "\t--ou-card: " .. card .. ";")
	table.insert(lines, "\t--ou-card-filter: " .. filter .. ";")
	table.insert(lines, "\t--ou-capsule: " .. capsule .. ";")
	for _, ink in card_ink(settings) do
		table.insert(lines, ink)
	end
	return (target or line_pane .. " .sf-col[data-role^='omp.editor']") .. " {\n" .. table.concat(lines, "\n") .. "\n}"
end

-- The line's tones at rest: its labels, separators and shares, what's dim, a bar's track and marks, and the rest.
local REST_INKS = [==[

	--ou-lbl: var(--t3);
	--ou-sep: var(--t4);
	--ou-num-ok: var(--t2);
	--ou-dim: var(--t4);
	--ou-soft: var(--t3);
	--ou-track: color-mix(in srgb, var(--t1) 13%, transparent);
	--ou-mark: var(--t1);]==]
-- The hover target's copy (its `::before`, below) as the line at rest, for where the meter can't draw the line: in the
-- line's tones, its tips as strong, its repeats as faint. Those are in the copy's text, in their rows' color, and a
-- box paints its text in one image only, so the mask that cuts out Ring's rings (`lit`: the copy's layers) takes as
-- much of them as the line's `--t4` is fainter than a row's `--t2` (not of a logo before them, faint in its own way).
local GHOST_CUT = "linear-gradient(rgb(0 0 0 / 22%), rgb(0 0 0 / 22%))"
local function resting_copy(line: Line, lit: Layers): string
	local css = "\n\topacity: 1;\n\ttransition: none;" .. REST_INKS .. TIP_REST
	if line.ghosts == nil then
		return css
	end
	local cut = lit.holes or { images = {}, positions = {}, sizes = {} }
	local holes: Layers = { images = table.clone(cut.images), positions = table.clone(cut.positions), sizes = table.clone(cut.sizes) }
	for r, ghost in line.ghosts :: { string } do
		if ghost ~= "" then
			local from = #(string.match(ghost, "^ *") :: string)
			layer(holes, GHOST_CUT, from * GLYPH, (r - 1) * LINE_ROW, num((cells(ghost) - from) * GLYPH) .. "px", LINE_ROW)
		end
	end
	return css .. mask_css({ images = {}, positions = {}, sizes = {}, holes = holes })
end

-- The line twice: on the meter at rest, and on the hover target over it, at full strength. The target's two
-- pseudo-elements are all a hover can change: Tern restyles the hovered element and its own parts, not its
-- siblings (`:hover +` never updates there), and the line lives on the meter, which comes before the target. So
-- the target's box is the capsule, its `::before` the bright copy, glyph for glyph over the line, and its
-- `::after` the card.
local LINE_CSS = [==[
$ROOM
/* the providers' colors */
$PALETTE
/* the line: 10px mono in a box as tall as its rows, one but for Stacked (one row's box is 13px, its second line,
   where a window that doesn't fit wraps, cut off); one static gradient clipped to the text colors its parts and
   fills its bars. A folded composer's glass turns text it holds to its backdrop's tone (vibrancy): not the line's */
$METER::before,
$HOST::before {
	content: $CONTENT;
	height: $HEIGHT;
	overflow: hidden;$CLIP
	white-space: $WRAP;
	text-overflow: ellipsis;
	font: 500 10px/15px var(--mono);
	/* the target inherits the spacing of what holds it (an attachment chip's head), which drew the copy narrower */
	letter-spacing: 0;
	font-variant-numeric: tabular-nums;
	color: transparent;
	background-image: $PAINT;
	background-size: $PAINT_SIZE;
	background-repeat: no-repeat;
	background-clip: text;
	-stencil-vibrancy: none;
	pointer-events: none;$REST_INKS
	--ou-num-warn: var(--warn);
	--ou-num-bad: var(--bad);
}
/* the text is the focused agent's, so it shows on the focused pane only */
$METER::before {
	position: absolute;
}
$TIPS_CSS
$GEOMETRY
/* with attachments the target is the first chip's end slot: the row doesn't clip it, and the chip isn't its
   containing block, so it is placed from the composer, as the empty row is */
$CHIPS {
	overflow: visible;
}
$CHIPS > .sf-card:first-child {
	position: static;
}
/* a folded composer (a pane not typed in) fades its rows out, the attachments' too, and the target in their first
   chip with them: the line then had no capsule, no backdrop and no card. There the row shows again, with nothing
   in it to see but the target */
$FOLDED_CHIPS {
	opacity: 1;
	visibility: hidden;
}
$FOLDED_CHIPS > .sf-card:first-child > .sf-card-head > .sf-card-end:is(.sf-hidden, .sf-void) {
	visibility: visible;
}
/* the hover target over the line (placed above), widened by the capsule's 6px pad. At rest it sits under the
   line, as its backdrop (see below); hovered, over it. A folded composer (a pane not typed in) caps its rows'
   height at nothing, this one's too, unless it lets go */
$HOST {
	display: block !important;
	position: absolute;
	height: $HOST_HEIGHT;
	max-height: none !important;
	min-height: 0;
	margin: 0;
	padding: 0;
	overflow: visible;
	opacity: 1;
	z-index: -1;
	pointer-events: auto;
	border-radius: 8px;
	background-color: transparent;
	box-shadow: 0 0 0 1px transparent, 0 8px 20px -12px transparent, inset 0 1px 0 transparent;
	transition:
		background-color 0.2s var(--ease),
		box-shadow 0.2s var(--ease);
}
$BACKDROP
/* hovered, the line lifts into a glass capsule, ringed in its provider's color (or the lowest window's tone) */
$HOST:hover {
	z-index: 5;
	background-color: var(--ou-capsule);
	box-shadow:
		0 0 0 1px var(--ou-ring),
		0 8px 20px -12px light-dark(rgba(0, 0, 0, 0.28), rgba(0, 0, 0, 0.8)),
		inset 0 1px 0 var(--glass-hi);
}
/* and comes up to full strength: the copy shows over it at once, the capsule hiding the line beneath. Never faded
   in: the target goes over the line the moment it's hovered, and a copy still fading in would leave the line all but
   gone for a moment, every time the pointer comes back onto it. Hovered no more, the target drops under the line
   again, so the copy fades out unseen */
$HOST::before {
	position: absolute;$HOVER_BOX
	left: 6px;
	right: 6px;
	top: $COPY_TOP;
	background-image: $HOVER_PAINT$HOVER_IMAGES;
	background-position: $HOVER_PAINT_AT$HOVER_POSITIONS;
	background-size: $HOVER_PAINT_SIZE$HOVER_SIZES;
	background-clip: text$HOVER_CLIPS;
	opacity: 0;
	transition: opacity 0.2s var(--ease);
	/* (over the capsule, which takes a custom card's color: that card's text tones, see `card_ink`) */
	--ou-lbl: var(--ou-t2, var(--t2));
	--ou-sep: var(--ou-t3, var(--t3));
	--ou-num-ok: var(--ou-t1, var(--t1));
	--ou-dim: var(--ou-t3, var(--t3));
	--ou-soft: var(--ou-t2, var(--t2));
	--ou-track: color-mix(in srgb, var(--ou-t1, var(--t1)) 13%, transparent);
	--ou-mark: var(--ou-t1, var(--t1));$TIP_HOVER
}
$HOST:hover::before {
	opacity: 1;
	transition-duration: 0s;
}
]==]

-- Spine (see SPINE_COL): the line goes under the hairline and Tern's labels there, on the composer's column, in
-- the room the margin above leaves between them and the input, with the working row right above the meter. Its tips
-- and comets (`::after`) go with it. Filled into ROW_CSS's `$SPINE`.
local ROW_SPINE_CSS = [==[
$METER_SPINE::before,
$METER_SPINE::after {
	left: 8px;
	right: 8px;
	top: calc(100% + $SPINE_UNDER);
	bottom: auto;
	margin-bottom: 0;
}
$METER_SPINE::before {
	padding-right: $RESERVE_SPINE;
}]==]

-- Where the line sits, above the hairline or under it (Display's Position): the line and its tips' layer on the
-- meter, and the hover target over the line, the meter's place in each chat style, as long as the line (or the
-- meter, if that's shorter). A line longer than its box keeps DOTS_PX free at its end (`reserve`), where three
-- dots say so.
local ROW_CSS = [==[
/* the line's place on the meter */
$METER::before,
$METER::after {
	left: 0;
	right: 0;
	$LINE_Y
}
/* a line too wide for its pane keeps room at its end for the dots that say so */
$METER::before {
	padding-right: $RESERVE;
}
$SPINE
/* over the tray, Tern lifts the meter onto the tray's sides, above its cards, in every chat style: above the bar,
   the line goes with it; under the bar, it stays in the composer, as far under the meter as Tern lifted it */
$METER_TRAY::before,
$METER_TRAY::after {
	left: 0;
	right: 0;
	$LINE_Y_TRAY
}
$METER_TRAY::before {
	padding-right: $RESERVE;
}
$UNDER_STYLES
$HOST {
	left: 10px;
	top: $HOST_TOP;
	--ou-hw: $WIDTH;
	width: var(--ou-hw);
}
$HOST_READER {
	left: 22px;
	--ou-hw: $WIDTH_READER;
	width: var(--ou-hw);
}
/* Spine's composer column isn't a stacking context of its own, so a target under it (-1) would lie behind the
   column's box and never take the pointer: at rest it sits level with it, still under the line (the meter's) */
$HOST_SPINE {
	left: calc(var(--sp-side) - 6px);
	top: $SPINE_TOP;
	--ou-hw: $WIDTH_SPINE;
	width: var(--ou-hw);
	z-index: 0;
}
$HOST_CONSOLE {
	left: calc(max(0px, (100% - 1040px) / 2) + var(--cn-gut) - 12px);
	--ou-hw: $WIDTH_CONSOLE;
	width: var(--ou-hw);
}
/* over the tray, the target follows the line: else it would sit on the tray's cards, taking their hover and
   clicks */
$HOST_TRAY {
	left: calc($TRAY_L - 6px);
	top: $TRAY_HOST_TOP;
	--ou-hw: $WIDTH_TRAY;
	width: var(--ou-hw);
}]==]

-- Stacked: the block of rows over the meter's right (or left) end, in every chat style (Spine's too), as wide as
-- its longest row, or as the meter where that is narrower (a narrow pane cuts the rows' ends off); the target over
-- it, its edge as far in from the composer's as the meter's widest copy of the line ends (Spine's `--sp-side`,
-- Console's gutter, the tray's sides).
local STACK_CSS = [==[
/* the block's place on the meter */
$METER::before,
$METER::after {
	$METER_SIDE
	width: $LINE_WIDTH;
	max-width: 100%;
	top: auto;
	bottom: 100%;
	margin-bottom: $LIFT;
}
$SPINE
$METER_TRAY::before,
$METER_TRAY::after {
	$METER_SIDE
	max-width: 100%;
}
$HOST {
	$HOST_SIDE
	top: $HOST_TOP;
	width: $WIDTH;
}
$HOST_READER {
	$READER_SIDE
	width: $WIDTH_READER;
}
$HOST_SPINE {
	$SPINE_HOST_SIDE
	top: $HOST_TOP;
	width: $WIDTH_SPINE;
}
$HOST_CONSOLE {
	$CONSOLE_SIDE
	width: $WIDTH_CONSOLE;
}
$HOST_TRAY {
	$TRAY_SIDE
	top: calc($HOST_TOP$TRAY_TERM - $TRAY_LIFT);
	width: $WIDTH_TRAY;
}
$COPY]==]

-- The tips at rest, on the meter's `::after`, which a change's comets take over (pulse_css); it carries its own
-- track color (the plans' pills and a stacked line's bars use it), as its `::before` does.
-- A stacked line's faint repeats (`ghosts`) are this layer's text, row for row over the blanks the line leaves them.
-- A single line's narrow copy (`short`) is its text too, painted as the line is, in its place while the pane is too
-- narrow for the line's first window (SHORT_TIPS).
local TIPS_CSS = [==[
/* each bar's lit tip, where its window stands */
$METER::after {
	content: $TEXT;
	overflow: hidden;$CLIP
	white-space: $WRAP;
	font: 500 10px/15px var(--mono);
	color: $COLOR;
	position: absolute;
	height: $HEIGHT;
	background-image: $IMAGES;
	background-position: $POSITIONS;
	background-size: $SIZES;
	background-repeat: no-repeat;$SHORT
	letter-spacing: 0;
	-stencil-vibrancy: none;
	pointer-events: none;$REST_INKS
}]==]

local SHORT_TIPS = [==[

	font-variant-numeric: tabular-nums;
	padding-right: $DOTS;
	background-clip: $CLIPS;
	--ou-num-warn: var(--warn);
	--ou-num-bad: var(--bad);]==]

-- Liquid Glass's sheen (below), as background images.
local GLASS_SHEEN = "linear-gradient(180deg, rgb(from light-dark(rgb(255 255 255 / 55%), rgb(255 255 255 / 10%)) r g b / alpha), rgb(255 255 255 / 0%) 60%),\n"
	.. "\t\tradial-gradient(90% 160% at 0% 0%, rgb(from light-dark(rgb(255 255 255 / 40%), rgb(255 255 255 / 8%)) r g b / alpha), rgb(255 255 255 / 0%) 70%)"
-- The line's backdrop at rest, by the Line background setting (see data.luau's BACKDROPS): the target under the
-- line as Liquid Glass, opaque in the card's glass, or nothing; `hover`: what the hovered capsule takes back off.
local BACKDROP_CSS: { [string]: { rest: string, hover: string } } = {
	-- Liquid Glass: a faint tint the chat shows through, softened rather than blurred away (a light blur, more
	-- saturation), a sheen falling from the top edge and the top-left corner, a lit rim above and a shaded one below.
	-- Each color is a relative one: Tern drops a gradient stop that is a bare `light-dark()`.
	glass = {
		rest = [==[
$HOST {
	background-color: $GLASS_TINT;
	background-image:
		$SHEEN;
	backdrop-filter: blur(2.5px) saturate(180%);
	box-shadow:
		0 0 0 1px light-dark(rgb(255 255 255 / 55%), rgb(255 255 255 / 9%)),
		inset 0 1px 0 light-dark(rgb(255 255 255 / 85%), rgb(255 255 255 / 20%)),
		inset 0 -1px 0 light-dark(rgb(0 0 0 / 6%), rgb(0 0 0 / 30%)),
		0 6px 16px -10px light-dark(rgb(0 0 0 / 18%), rgb(0 0 0 / 60%));
}]==],
		hover = [==[
/* hovered, the opaque capsule as with any background: no sheen, nothing behind to soften */
$HOST:hover {
	background-image: none;
	backdrop-filter: none;
}]==],
	},
	solid = { rest = "$HOST {\n\tbackground-color: var(--ou-glass);\n}", hover = "" },
	clear = { rest = "", hover = "" },
}

-- The backdrop's rules for `target`, the box under a line: the composer's hover target, which also takes the
-- hover's (`hover`), or the one under the line in the panel's preview, which is never a capsule.
local function backdrop_css(settings: Settings, target: string, hover: boolean): string
	local css = BACKDROP_CSS[settings.backdrop]
	if css == nil then
		return ""
	end
	return fill(if hover and css.hover ~= "" then css.rest .. "\n" .. css.hover else css.rest, {
		HOST = target,
		SHEEN = GLASS_SHEEN,
		GLASS_TINT = face("30%", "22%"),
	})
end

-- Liquid Glass over Reader's opening composer (`.sf-fresh`): the chat there is its intro art, dots and dashes in the
-- line's own font and size, which the faint tint and light blur leave sharp enough to run into the line's text and
-- bars. There the glass takes more of its tint and blur; the hovered capsule is opaque as ever.
local function opening_glass(settings: Settings): string
	if settings.backdrop ~= "glass" then
		return ""
	end
	return "\n" .. host(".sf-chat-reader.sf-fresh") .. ":not(:hover) {\n"
		.. "\tbackground-color: " .. face("78%") .. ";\n"
		.. "\tbackdrop-filter: blur(6px) saturate(180%);\n}"
end

-- The line's box height in px: a row's 13px, or a stacked line's rows 15px apart.
local function line_height(line: Line): number
	return if line.rows then math.max(1, #(line.rows :: { StackRow })) * LINE_ROW - 2 else 13
end

-- Console with attachments: the room the line takes between the attachments and the meter, past Tern's 20px (the
-- column's own room above the meter, ROOM_PX, is above the chips there), which the chips row holds (`room_css`):
-- Above the bar the column's, Stacked as much more as the block is taller than a line, Under the bar none.
local function console_attached_room(line: Line, settings: Settings): number
	if settings.place == "below" then
		return 0
	end
	return ROOM_PX + (if settings.place == "stack" then line_height(line) - 13 else 0)
end

-- Rows (escaped for a string) as a `content` value, a row a line. `own`: how many of them are the line's own, where
-- the blocks it folds to in a short pane follow (a line's `folds`): those go in a second string after the first, so
-- the first is the line's text, as without them.
local function rows_content(rows: { string }, own: number?): string
	local first = math.min(own or #rows, #rows)
	local content = '"' .. table.concat(rows, "\\A ", 1, first) .. '"'
	if first < #rows then
		content ..= ' "\\A ' .. table.concat(rows, "\\A ", first + 1) .. '"'
	end
	return content
end

-- A stacked line's faint repeats as a `content` value, a row a line (`""` without any); `own`: see `rows_content`.
local function ghost_content(line: Line, own: number?): string
	if line.ghosts == nil then
		return '""'
	end
	local rows: { string } = {}
	for _, ghost in line.ghosts :: { string } do
		table.insert(rows, string.sub(css_string(ghost), 2, -2))
	end
	return rows_content(rows, own)
end

-- The line as a `content` value: a stacked line's rows broken with `\A`; `hover`: with its repeats in; `own`: see
-- `rows_content`.
local function line_content(line: Line, hover: boolean?, own: number?): string
	if line.rows == nil then
		return css_string(line.text)
	end
	local rows: { string } = {}
	for i, row in line.rows :: { StackRow } do
		local text = if hover and line.hovered then (line.hovered :: { string })[i] else row.text
		table.insert(rows, string.sub(css_string(text), 2, -2))
	end
	return rows_content(rows, own)
end

-- The room the line takes, in every agent pane, so focus never shifts a composer (the docks are matched by what
-- they are, not by the line's pane).
-- Above the hairline (Display's Above the bar, and Stacked): ROOM_PX over the composer, clear of the working row,
-- and the same above Tern's agents and jobs tray, which lifts the meter (and the line on it) above itself, right
-- under the working row. Anything else right above the line (a progress row, a widget, a panel: `other_above`)
-- would sit flush on it, not 26px tall with its text in the middle as the working row is: it keeps 12px below
-- itself, so it clears the line and its capsule. In Spine that room lies between the hairline and the input, and the
-- line goes there (see ROW_CSS), so nothing above needs to clear it.
-- Under it (Under the bar): Spine as above; elsewhere the input moves down a line instead: the composer's padding
-- above it, UNDER_PX more than each of Tern's own rules gives it (UNDER_PADS). Console's meter is in the column's flow,
-- right on its input's box, so padding the column moves the meter too: there the box's own padding grows instead,
-- and the line sits in the box over the input. Over Tern's agents tray the meter is lifted above the tray's cards;
-- the line stays in the composer (see ROW_CSS), so the tray needs no room of its own.
-- Stacked: a block of rows is taller than that room, and reaches up over the chat. What omp shows right above the
-- composer (the working row too) keeps clear of all of it: the rows past the first, and in Spine, which has no room
-- above its hairline, the first as well. Stacked's room is a box of the dock's rather than margins, so a pane too
-- short for its dock takes the room back and the composer stays whole in it.
local EDITOR = ".sf-col[data-role^='omp.editor']"
local WORKING = " > .sf-row[data-role='omp.hud.activity']"
-- Tern's padding above the input by dock (any chat style, Reader, Reader's opening composer, a folded composer),
-- later ones winning (the opening composer's, the more specific rule, names itself unfolded: folded it took the
-- folded one's place and stood 12px too tall); not Console's (see above).
local UNDER_PX = 14
local UNDER_PADS: { { dock: string, px: number } } = {
	{ dock = "", px = 11 },
	{ dock = ".sf-chat-reader", px = 14 },
	{ dock = ".sf-chat-reader.sf-fresh:not(.sf-folded)", px = 18 },
	{ dock = ".sf-folded", px = 6 },
}
-- Reader's composer padding (Tern 0.9.53) by dock: its own, the opening composer's, a folded one's.
local READER_PADS: { { dock: string, top: number, left: number, right: number } } = {
	{ dock = ":not(.sf-fresh):not(.sf-folded)", top = 14, left = 18, right = 12 },
	{ dock = ".sf-fresh:not(.sf-folded)", top = 18, left = 22, right = 14 },
	{ dock = ".sf-folded", top = 6, left = 18, right = 12 },
}
-- Console's input box: its padding above the input, Tern's `(40px - var(--sf-lh)) / 2`, and UNDER_PX more
local CONSOLE_BOX = EDITOR .. " > [data-role='omp.composer.line']"
-- (and CONSOLE_INSET more: the line keeps that far in from the box's edges, its capsule clear of the box's border)
local CONSOLE_INSET = 4
local CONSOLE_BOX_PAD = "calc((40px - var(--sf-lh, 17px)) / 2 + " .. UNDER_PX + CONSOLE_INSET .. "px)"
local CONSOLE_TRAY = ".sf-chat-console.sf-tray-ctx"
local CONSOLE_TRAY_CLEAR = 7
-- What TRAY_LIFT, TRAY_L and TRAY_R come to where Tern doesn't say (1.0.2 on), from its omp-tray.css: the tray is as
-- tall as its cards (78px, one 28px line in a short pane, nothing while they fold away) and the closer look over them
-- (152px), ends at the composer's top (Console's 10px over it) and is in the chat's column (Reader's 8px in from its
-- composer's sides, down to 4px as the pane gets narrower than `--rd-composer`, which is 736px at full width), and the
-- meter 16px in from the tray's sides.
local TRAY_CSS = ([==[
.sf-dock.sf-tray-ctx $EDITOR {
	--ou-tray-cards: 78px;
	--ou-tray-lift: calc(var(--ou-tray-cards) + var(--ou-tray-peek, 0px) + var(--ou-tray-gap, 0px));
}
.sf-dock.sf-tray-ctx:has(> .sf-col.sf-tray.tier-row) $EDITOR {
	--ou-tray-cards: 28px;
}
.sf-dock.sf-tray-ctx:has(> .sf-col.sf-tray.tier-dots) $EDITOR {
	--ou-tray-cards: 0px;
}
.sf-dock.sf-tray-ctx:has(> .sf-col.sf-tray.peek) $EDITOR {
	--ou-tray-peek: 152px;
}
.sf-dock.sf-chat-reader.sf-tray-ctx $EDITOR {
	--ou-tray-col: var(--rd-composer, 736px);
	--ou-tray-side: calc(16px + max(4px, 8px - max(0px, var(--ou-tray-col) - 100%) / 2));
	--ou-tray-end: var(--ou-tray-side);
}
.sf-dock.sf-chat-reader.sf-width-full.sf-tray-ctx $EDITOR {
	--ou-tray-col: 736px;
}
.sf-dock.sf-chat-spine.sf-tray-ctx $EDITOR {
	--ou-tray-side: calc(var(--sp-side) + 16px);
	--ou-tray-end: calc(var(--sp-side) + 16px);
}
.sf-dock.sf-chat-console.sf-tray-ctx $EDITOR {
	--ou-tray-gap: 10px;
	--ou-tray-side: calc(max(0px, (100% - 1040px) / 2) + var(--cn-gut) + 16px);
	--ou-tray-end: calc(max(0px, (100% - 1040px) / 2) + 16px);
}]==])
-- No length in a sheet says how tall a pane is (Tern, to 1.0.7, has `vh`, the window's, and none for a box), but a
-- container query can ask whether its view, the pane's body, which cuts off what leaves it, is under a height. What
-- goes by that height here only compares it with a few: the opening composer's room and a stacked block's fold
-- (`room_css`), and the glass over omp's rows (`covering_css`). So `--ou-view`, which VIEW_CSS sets, is the tallest of
-- those that the view is no shorter than, and next to any of them says what the view's own height would. A view taller
-- than all of them sets none: the window's height is as good.
local VIEW = "var(--ou-view, 100vh)"
-- How far a pane's top is over its view's.
local PANE_OVER = 3
-- Reader's opening composer (`.sf-fresh`, Tern 0.9.53) is placed by its dock's height. The dock sits in the pane's
-- middle, or under the welcome lockup where that is lower, unless its bottom then came within OPEN_BOTTOM of its
-- view's foot: it keeps that far, down to a top OPEN_TOP under its view's. The dock is what omp shows over the
-- composer, the room the line keeps there, the composer's column (OPEN_INPUT tall with one line of input) and
-- OPEN_FOOT under it. (The lockup's foot is 133px down its view with a tip of one line, a line more with a longer one:
-- nothing a sheet can tell.)
local OPEN_BOTTOM = 38
local OPEN_TOP = 10
local OPEN_INPUT = 138
local OPEN_FOOT = 10
-- Tern holds a Reader dock, that one or a conversation's, as far inside its view's foot as inside its top (OPEN_TOP),
-- and the composer's box ends OPEN_FOOT over the dock's: room nothing shows in. In a pane too short for its dock the
-- composer's block reaches into it (`room_css`), READER_REACH under the dock's box: all of it but OPEN_EDGE, which the
-- box's foot keeps over the view's.
local OPEN_EDGE = 2
local READER_REACH = OPEN_FOOT + OPEN_TOP - OPEN_EDGE
-- How much taller Tern's opening dock is with the tray's cards than with its dots (264px to 182px with one agent
-- and nothing else, Tern 0.9.53), and 4px.
local OPEN_TRAY_OVER_DOTS = 86
-- omp's job rows are rows of text (a widget's block has room of its own inside): right above the line they keep
-- clear of its capsule as over the tray. Spine's, flush on a stacked block, by SPINE_JOBS_CLEAR; Console's, a line
-- tall and 2px over the capsule, by CONSOLE_TRAY_CLEAR.
local SPINE_JOBS_CLEAR = 3
-- Where a pane is too short for the tray's cards (and on the opening screen) Tern shows the tray as dots in the
-- working row's slot, with what the tray says beside them (`1 agent in the background`): `.sf-tray-dotted`, a row
-- of text that sits lower than the working row does, so it lay on the line's capsule in Reader, and under a stacked
-- block in Spine. It keeps DOTTED_CLEAR more below itself: as clear of the line as the same text is over the tray's
-- cards. (In Spine 4px of that are the ones Tern takes back under whatever is above a tray that keeps no height,
-- `.tier-dots`: the job rows too, which a stacked block then cut into. There the tray gives them back instead.)
local DOTTED_CLEAR = 8
local SPINE_DOTS_BACK = 4
-- Tern's gap between a dock's blocks in Reader and Console (`.sf-dock`'s `gap`; Spine's is 0), and how much sooner
-- than the dock's other blocks a stacked block's room gives way in a pane too short for the dock (its `flex-shrink`
-- to their 1: all of the room goes before the composer loses a pixel), and how much sooner than that room what
-- Reader's composer reaches into does (REACH_YIELDS: nothing is covered while the pane lacks no more than that).
local DOCK_GAP = 4
local ROOM_YIELDS = 100000
local REACH_YIELDS = 1000 * ROOM_YIELDS
-- How far over its view's foot the top of omp's composer column stands (Spine's: of its dock's column, which the block
-- is placed from), with one line of input, by dock (Tern 0.9.53 to 1.0.7, omp 19.6 on): what a stacked block folds by
-- (`room_css`). Typed in, with a row of attachments (Console's line is under them), folded (a pane not typed in), and
-- Reader's opening composer (OPEN_LOW; folded, OPEN_FOLDED tall). A block reaches its pane's top with nothing over the
-- composer, or in a pane too short for its dock, where it is over the rows above it: there Reader's composer has
-- come down by READER_REACH while the line's room gives way, its opening one always (Tern holds that dock's top
-- in its pane) and a conversation's with anything over it (ROWS_ABOVE: omp's job rows, the working row, Tern's
-- dotted tray). (Shorter still, the column stays where those rows leave it and leaves the pane's foot: the block
-- folds on, as if it went on up.) FOLD_CLEAR: how far under its pane's top the block's top stays.
local FOLD_CLEAR = 2
local ATTACHED = ":has(" .. CHIPS .. SHOWN .. ")"
local OPEN_LOW = OPEN_INPUT + OPEN_EDGE
local OPEN_FOLDED = 36
local OPEN_ALONE = ":not(:has(> :not(:last-child)" .. SHOWN .. ")):not(:has(> .sf-tray-dotted))"
local OPEN_UNDER = ":not(.sf-tray-ctx):is(:has(> :not(:last-child)" .. SHOWN .. "), :has(> .sf-tray-dotted))"
local READER_TALK = ".sf-dock.sf-chat-reader:not(.sf-fresh):not(.sf-tray-ctx)"
-- (`typed`: a composer typed in, whose block also folds no further than what shows above it has room for, ABOVE)
local FOLDS: { { dock: string, px: number, typed: boolean? } } = {
	{ dock = ".sf-dock.sf-chat-console:not(.sf-tray-ctx):not(.sf-folded)", px = 76, typed = true },
	{ dock = ".sf-dock.sf-chat-console.sf-folded:not(.sf-tray-ctx)", px = 50 },
	{ dock = ".sf-dock.sf-chat-spine:not(.sf-tray-ctx):not(.sf-folded)", px = 79, typed = true },
	{ dock = ".sf-dock.sf-chat-spine:not(.sf-tray-ctx):not(.sf-folded)" .. ATTACHED, px = 129, typed = true },
	{ dock = ".sf-dock.sf-chat-spine.sf-folded:not(.sf-tray-ctx)", px = 36 },
	{ dock = READER_TALK .. ":not(.sf-folded)", px = 108, typed = true },
	{ dock = READER_TALK .. ":not(.sf-folded)" .. ATTACHED, px = 160, typed = true },
	{ dock = READER_TALK .. ".sf-folded", px = 56 },
	{ dock = READER_TALK .. ":not(.sf-folded)" .. ROWS_ABOVE, px = 108 - READER_REACH, typed = true },
	{ dock = READER_TALK .. ":not(.sf-folded)" .. ROWS_ABOVE .. ATTACHED, px = 160 - READER_REACH, typed = true },
	{ dock = READER_TALK .. ".sf-folded" .. ROWS_ABOVE, px = 56 - READER_REACH },
	{ dock = ".sf-dock.sf-chat-reader.sf-fresh:not(.sf-folded)" .. OPEN_ALONE, px = OPEN_LOW },
	{ dock = ".sf-dock.sf-chat-reader.sf-fresh:not(.sf-folded)" .. OPEN_ALONE .. ATTACHED, px = OPEN_LOW + 52 },
	{ dock = ".sf-dock.sf-chat-reader.sf-fresh:not(.sf-folded)" .. OPEN_UNDER, px = OPEN_LOW, typed = true },
	{ dock = ".sf-dock.sf-chat-reader.sf-fresh:not(.sf-folded)" .. OPEN_UNDER .. ATTACHED, px = OPEN_LOW + 52, typed = true },
	{ dock = ".sf-dock.sf-chat-reader.sf-fresh.sf-folded:not(.sf-tray-ctx)", px = OPEN_FOLDED + OPEN_EDGE },
}
-- A pane too short for its dock (shorter than the room above gives back): Tern holds the dock's top in the pane,
-- and the composer stands where what omp shows above it puts it, further down than FOLDS has it, out of the pane's
-- foot. The block is over those rows then, and folded by its view's height alone it showed its last row with
-- room for more over it. What a sheet can tell of those rows gives the least the block's origin (what FOLDS counts
-- from) is under its view's top, `--ou-above`: with omp's job rows (`job` px with one, `row` more with each
-- further; omp shows two and a row for the rest), with Tern's dotted tray alone (`dotted`), and with both, or the
-- working row over the job rows (`both`, then `row`); a block folds no further than that has room for. Measured in
-- Stacked (Tern 0.9.53, omp 19.6), in a typed composer, without Console's attachments (whose row gives way there)
-- or the tray's cards; anything else above (a widget, more rows) only puts the composer lower, and folds as before.
-- Reader's conversation dock keeps READER_DOCK_PAD over its blocks, its opening one nothing.
local READER_DOCK_PAD = 24
local ABOVE: { { dock: string, job: number, row: number, dotted: number, both: number } } = {
	{ dock = ".sf-dock.sf-chat-console:not(.sf-tray-ctx):not(.sf-folded):not(:has(" .. CHIPS .. SHOWN .. "))", job = 47.5, row = 16.5, dotted = 46.5, both = 78 },
	{ dock = ".sf-dock.sf-chat-spine:not(.sf-tray-ctx):not(.sf-folded)", job = 67, row = 22, dotted = 68, both = 95 },
	{ dock = READER_TALK .. ":not(.sf-folded)", job = 48 + READER_DOCK_PAD, row = 22, dotted = 54 + READER_DOCK_PAD, both = 78 + READER_DOCK_PAD },
	{ dock = ".sf-dock.sf-chat-reader.sf-fresh:not(.sf-tray-ctx):not(.sf-folded)", job = 48, row = 22, dotted = 54, both = 78 },
}
local JOB_ROWS = 3
-- The line's backdrop over what omp shows above the composer (ROWS_ABOVE): in a pane too short for its dock the line
-- gives up its room and lies over those rows (`room_css`). At rest the target lies under its composer's blocks (-1),
-- so those rows' text was drawn over the capsule and ran through the line's, neither readable. In such a dock the
-- target lies over them, under the line (the meter's), as Console's does over its attachments. Liquid Glass, which
-- what is behind it shows through, is the hovered capsule's opaque glass under its sheen there, in a view shorter
-- than COVER_VIEW: where a dock with a handful of omp's rows is too tall for its pane (a sheet can't tell when the
-- line really is over them; in a taller pane the glass is as ever, so the capsule looks no different while omp
-- works). Spine's target is level with its column already, over those rows: there only the glass changes, which
-- showed their text and dots through, blurred, under the line's. (Not without a backdrop, where there is no
-- capsule.)
local COVER_VIEW = 330
local function covering_css(settings: Settings): string
	local css = BACKDROP_CSS[settings.backdrop]
	if css == nil or css.rest == "" then
		return ""
	end
	local docks = ".sf-dock:not(.sf-chat-spine)" .. ROWS_ABOVE
	local glass = ""
	if settings.backdrop == "glass" then
		local tint = "rgb(from var(--ou-glass) r g b / alpha)"
		glass = string.format(
			"\n\tbackground-image:\n\t\t%s,\n\t\tlinear-gradient(%s, %s);\n\tbackground-size: auto, auto, 100%% clamp(0px, calc((%dpx - %s) * 1000), 1000px);\n\tbackground-repeat: no-repeat;",
			GLASS_SHEEN,
			tint,
			tint,
			COVER_VIEW,
			VIEW
		)
	end
	local spine = if glass == "" then "" else "\n" .. host(".sf-dock.sf-chat-spine" .. ROWS_ABOVE) .. ":not(:hover) {" .. glass .. "\n}"
	return "\n" .. meter(docks) .. " {\n\tz-index: 2;\n}\n" .. host(docks) .. ":not(:hover) {\n\tz-index: 1;" .. glass .. "\n}" .. spine
end
-- How tall a view a stacked block of `fits` rows needs, over a composer whose column's top stands `px` over the view's
-- foot (0: what the block itself takes, over that top).
local function fold_view(px: number, fits: number): number
	return FOLD_CLEAR - PANE_OVER + METER_ABOVE + 1 + LIFT_PX - 2 + px + fits * LINE_ROW
end
-- Over Reader's opening composer: how far a line `height` px tall reaches over the dock with the line's room in it, and
-- how tall a view holds that line 8px under its pane's top (`more`: a row of attachments makes the column taller).
local function open_over(height: number): number
	return METER_ABOVE + 1 + LIFT_PX + height - ROOM_PX
end
local function open_view(height: number, more: number): number
	return 8 - PANE_OVER + open_over(height) + ROOM_PX + OPEN_INPUT + OPEN_FOOT + OPEN_BOTTOM + more
end
-- `--ou-view` (see VIEW), a rule for each height anything here compares a view with, tallest first: of those the view is
-- under, the last one's holds, which names the next height down (0 under them all). Every line's, whatever its rows:
-- the sheets of a tab's panes set the same.
local VIEW_CSS = (function(): string
	local heights = { COVER_VIEW }
	for rows = 1, STACK_ROWS do
		table.insert(heights, open_view(rows * LINE_ROW - 2, 0))
		table.insert(heights, open_view(rows * LINE_ROW - 2, 52))
		for _, fold in FOLDS do
			table.insert(heights, fold_view(fold.px, rows))
		end
	end
	table.sort(heights)
	local rules = { ".tn-body:has(> .tv) {\n\tcontainer: ou-view / size;\n}" }
	for i = #heights, 1, -1 do
		if heights[i] ~= heights[i + 1] then
			local down = i - 1
			while down > 0 and heights[down] == heights[i] do
				down -= 1
			end
			table.insert(rules, string.format("@container ou-view (height < %spx) {\n\t.sf-dock {\n\t\t--ou-view: %spx;\n\t}\n}", num(heights[i]), num(heights[down] or 0)))
		end
	end
	return table.concat(rules, "\n")
end)()
-- `room_scope`: the panes the room is for (unfocused_sheet's other panes); nil, every agent pane. A dock without a line
-- keeps none: Tern's compact one (NOT_COMPACT), and any with a dialog over its composer (DIALOG).
local BARE_DOCK = ".sf-dock:not(.sf-compact, " .. DIALOG .. ")"
local room_scope: string? = nil
local function room_css(line: Line, settings: Settings): string
	local rules: { string } = {}
	local function rule(selectors: { string }, body: string)
		local all: { string } = {}
		for _, list in selectors do
			for _, any_dock in string.split(list, ",\n") do
				local selector = string.gsub(any_dock, "%.sf%-dock", BARE_DOCK, 1)
				table.insert(all, if room_scope then (room_scope :: string) .. " " .. selector else selector)
			end
		end
		table.insert(rules, table.concat(all, ",\n") .. " {\n\t" .. body .. "\n}")
	end
	-- (every pane's own, so they are named without the room's panes)
	table.insert(rules, VIEW_CSS)
	local room = "margin-top: " .. num(ROOM_PX) .. "px;"
	-- (Tern 0.9.57 gives Spine's composer a margin of its own, `--sp-context-room` above its top, which its padding
	-- gives back, in a rule more specific than any room rule here: the room comes on top of that, over it)
	local spine_room = "margin-top: calc(" .. num(SPINE_ROOM_PX) .. "px - var(--sp-context-room, 0px)) !important;"
	-- Spine (Tern 0.9.40) paints the composer column as a unit of its own (it reads its backdrop's tone) and cuts it
	-- to the column's bounds; what the column holds that is placed from the dock (the context meter with the line on
	-- it, the hover target with its card) counts in those bounds as if placed from the column: lower and further
	-- right than it is, so at rest all of it above the column's top less 13px was cut. A box nothing shows, far up
	-- and to the left, keeps the bounds over it.
	rule(
		{ ".sf-dock.sf-chat-spine " .. EDITOR .. "::after" },
		"content: '';\n\tdisplay: block;\n\tposition: absolute;\n\tleft: -100vw;\n\ttop: -100vh;\n\twidth: 1px;\n\theight: 1px;\n\tpointer-events: none;"
	)
	-- Tern raises a picker anchored at the composer (omp's @ mentions) from those same bounds, so with the box it
	-- opened a whole window above the composer, out of sight. While one is open the box reaches only as far as the
	-- picker must clear, counted the way Tern counts it: from the column's top over the room above the input (none
	-- Stacked at rest; ROOM_PX over the agents tray but Under the bar) and Tern's padding, then to the context bar's top
	-- (METER_ABOVE, its marks inside its box) and 1px more, or where the line sits over the bar (Stacked, and Above the
	-- bar over the tray) to its hover target's top and the capsule's 1px more. Over the tray the bar and the line are
	-- lifted above the tray's cards: as much higher again as Tern counts that (TRAY_LIFT).
	local over_line = METER_ABOVE + 1 + LIFT_PX + line_height(line) + 1
	local function reach(over_input: number, line_over: boolean): number
		return over_input + SPINE_PAD_TOP + (if line_over then over_line else METER_ABOVE + 1)
	end
	local at_rest = if settings.place == "stack" then reach(0, true) else reach(SPINE_ROOM_PX, false)
	local over_tray = if settings.place == "below" then reach(SPINE_ROOM_PX, false) else reach(0, true)
	-- Tern draws a picker anchored at the composer (omp's @ mentions) in the pane's layer, over the dock, so a card
	-- opened under it lost its middle rows: while one is open, the line opens no card (the picker is what's in use).
	rule({ ".tv:has(> .tv-layer .sf-picker.at-composer) " .. HOST .. ":hover::after" }, "display: none !important;")
	local picked = ".tv:has(> .tv-layer .sf-picker.at-composer) .sf-dock.sf-chat-spine"
	rule({ picked .. ":not(.sf-tray-ctx) " .. EDITOR .. "::after" }, "top: " .. num(-at_rest) .. "px;")
	rule({ picked .. ".sf-tray-ctx " .. EDITOR .. "::after" }, "top: calc(" .. num(-over_tray) .. "px - " .. TRAY_LIFT .. ");")
	-- Elsewhere Tern raises the picker 8px over the composer's own blocks: the context bar, and the line's hover
	-- target while that is the empty chips row. With attachments the target is a chip's end slot, which Tern doesn't
	-- count, so the picker's search row opened on the line where that sits over the bar. While a picker is open, a box
	-- nothing shows stands at the target's top there (the target's own, see `geometry_css`), and the picker clears the
	-- line as it does without attachments. (Console's line without a tray is under its attachments, inside the
	-- composer: nothing to clear.)
	if settings.place ~= "below" then
		local open = ".tv:has(> .tv-layer .sf-picker.at-composer) .sf-dock"
		local box = "content: '';\n\tdisplay: block;\n\tposition: absolute;\n\tleft: 0;\n\twidth: 1px;\n\theight: 1px;\n\tpointer-events: none;\n\ttop: "
		local top = num(1 - over_line) .. "px"
		rule({ open .. ":not(.sf-chat-spine):not(.sf-chat-console):not(.sf-tray-ctx) " .. EDITOR .. "::after" }, box .. top .. ";")
		rule(
			{ open .. ":not(.sf-chat-spine).sf-tray-ctx " .. EDITOR .. "::after" },
			box .. "calc(" .. top .. TRAY_TERM .. " - " .. TRAY_LIFT .. ");"
		)
	end
	table.insert(rules, fill(TRAY_CSS, { EDITOR = EDITOR }))
	local no_jobs = ":not(:has(> " .. JOBS .. SHOWN .. "))"
	if settings.place == "below" then
		-- (over the tray too: the line stays under the hairline there, in this room)
		rule({ ".sf-dock.sf-chat-spine " .. EDITOR }, spine_room)
	else
		rule({ ".sf-dock.sf-tray-ctx > .sf-col.sf-tray" }, room)
		rule({ ".sf-dock.sf-tray-ctx > .sf-col.sf-tray.under" }, "margin-top: " .. num(ROOM_PX + 4) .. "px;")
	end
	-- Console's rows over the tray: a line tall, their text from edge to edge (the other styles' working row is 26px,
	-- its text in the middle), and with Tern's own 6px below them the row right above the line (the working row too:
	-- `1 agent in the background`) sat flush on its capsule. It keeps CONSOLE_TRAY_CLEAR px clear of it instead.
	local function console_tray_clear(more: number)
		-- (named as `other_above` names Console's docks over the tray, so this rule, the later one, wins)
		local dock = ".sf-dock:not(.sf-chat-spine)" .. CONSOLE_TRAY
		rule({ other_above({ dock }, true), dock .. no_jobs .. WORKING }, "margin-bottom: " .. num(6 + CONSOLE_TRAY_CLEAR + more) .. "px;")
	end
	-- (and its job rows without the tray: of the 12px they keep below, 2 were left over the capsule)
	local function console_jobs_clear(more: number)
		local dock = ".sf-dock:not(.sf-chat-spine)" .. CONSOLE_BARE
		rule({ other_above({ dock }, true, true) }, "margin-bottom: " .. num(10 + CONSOLE_TRAY_CLEAR + more) .. "px;")
	end
	-- Tern's dotted row (see DOTTED_CLEAR), while it is what's right above the line
	local dotted = no_jobs .. WORKING .. ".sf-tray-dotted"
	local reader_dotted = ".sf-dock:not(.sf-chat-spine):not(.sf-chat-console)" .. dotted
	if settings.place == "below" then
		-- nothing of the line is above the composer here, but the context bar's labels are: the same 12px clears them
		rule({ other_above({ ".sf-dock:not(.sf-chat-spine)" }) }, "margin-bottom: 12px;")
		for _, pad in UNDER_PADS do
			rule(
				{ ".sf-dock" .. pad.dock .. ":not(.sf-chat-spine):not(.sf-chat-console) " .. EDITOR },
				"padding-top: " .. num(pad.px + UNDER_PX) .. "px;"
			)
		end
		rule({ ".sf-dock.sf-chat-console " .. CONSOLE_BOX }, "padding-top: " .. CONSOLE_BOX_PAD .. ";")
		-- CONSOLE_INSET of that makes the dock that much taller than the box's border needs, and in a pane too short
		-- for the dock put omp's bar out of it that much sooner. A box of the dock's right above the composer gives
		-- it back there: at rest it holds the gap Tern keeps over the composer (DOCK_GAP), and it gives way before
		-- anything else does, so in such a pane the composer stands that much closer to what's above it (the context
		-- bar's labels keep 8px of their 12 under omp's rows) and the dock is no taller than without the inset.
		-- (Not over the tray's cards, whose tier Tern picks by where the composer's block starts.)
		local console = ".sf-dock:has(" .. EDITOR .. ").sf-chat-console:not(.sf-tray-ctx)"
		rule({ console .. " > :last-child" }, "order: 1;\n\tmargin-top: " .. num(-CONSOLE_INSET) .. "px;")
		rule(
			{ console .. "::after" },
			"content: '';\n\tdisplay: block;\n\tflex: 0 " .. ROOM_YIELDS .. " " .. num(CONSOLE_INSET) .. "px;\n\tmin-height: 0;\n\tmargin-top: "
				.. num(-DOCK_GAP) .. "px;\n\tpointer-events: none;"
		)
	else
		local stacked = settings.place == "stack"
		local spine_bare = ".sf-dock.sf-chat-spine:not(.sf-tray-ctx)"
		local spine_tray = ".sf-dock.sf-chat-spine.sf-tray-ctx"
		-- (Spine's line Above the bar is under its hairline: nothing above needs to clear it)
		rule({ other_above({ if stacked then ".sf-dock" else ".sf-dock:not(.sf-chat-spine)" }) }, "margin-bottom: 12px;")
		console_jobs_clear(0)
		local more = if stacked then line_height(line) - 13 else 0
		if stacked then
			rule({ other_above({ spine_bare }, false, true) }, "margin-bottom: " .. num(12 + SPINE_JOBS_CLEAR) .. "px;")
			-- The working row keeps 6px over the rows' room (below) in every chat style (Tern's own differ: 4px,
			-- Spine's 10), while it is right above the line: omp 19.5's job rows come after it (`other_above`). (A
			-- block of one row is the line Above the bar; over other panes always, as the room.)
			if more > 0 or room_scope ~= nil then
				rule({ ".sf-dock:not(.sf-chat-spine)" .. no_jobs .. WORKING, spine_tray .. no_jobs .. WORKING }, "margin-bottom: 6px;")
			end
			rule({ spine_bare .. no_jobs .. WORKING }, "margin-bottom: 6px;")
		else
			-- Spine's room under its hairline, in the composer with the line
			rule({ spine_bare .. " " .. EDITOR }, spine_room)
		end
		rule({ reader_dotted }, "margin-bottom: " .. num(6 + DOTTED_CLEAR) .. "px;")
		if stacked then
			rule({ spine_bare .. " > .sf-col.sf-tray.tier-dots" }, "margin-bottom: 0;")
			rule({ spine_bare .. dotted }, "margin-bottom: " .. num(6 + DOTTED_CLEAR - SPINE_DOTS_BACK) .. "px;")
		end
		console_tray_clear(0)
		-- The line's room is a box of the dock's own, nothing in it, right above the tray and the composer (which
		-- come last: Tern orders them so over a tray). As margins (on the composer, and under the rows above it) it was
		-- room a pane too short for its dock couldn't take back: Tern holds the dock at its pane's top, so the input
		-- and omp's bar ran out of the pane's bottom. The box gives way before any of the dock's blocks does (its
		-- `flex-shrink`): in such a pane the line lies over the rows above it, and the composer is where it is
		-- without the plugin, but for the few px those rows keep clear. (Reader's and Console's docks keep DOCK_GAP
		-- between their blocks: the box takes that back.)
		-- The room is not in the composer's block, over the tray either: Tern picks the tray's tier (cards, a row,
		-- dots) by how far under its pane's top that block starts, less the tier's height, and Spine's, which had a
		-- stacked block's first row's room over the cards and none over the dots, made each tier call for the other:
		-- the tray flickered between the two in panes about 390 to 410px tall, the line jumping with it.
		-- (Only in a dock that holds omp's composer: another program's dock has no line.)
		local omp = ".sf-dock:has(" .. EDITOR .. ")"
		rule({ omp .. " > :last-child" }, "order: 1;")
		-- Before the room does, what Reader keeps empty under its composer (READER_REACH): the composer's block
		-- reaches that far under the dock's box, and a box nothing shows in, the dock's last, holds the dock's
		-- height at rest and gives way first. In a pane up to that much too short for its dock the composer comes
		-- down whole, with the line over it, and nothing is covered; 0.12.5 took those px off the composer, omp's
		-- bar hanging under its box. (Not over the tray's cards: such a pane shows the tray as dots, and on the
		-- opening screen the composer's block reaches under the dock for the tray, below.)
		local reader = omp .. ".sf-chat-reader:not(.sf-tray-ctx)"
		rule({ reader .. " > :last-child" }, "margin-bottom: " .. num(-READER_REACH) .. "px;")
		rule(
			{ reader .. "::before" },
			"content: '';\n\tdisplay: block;\n\torder: 2;\n\tflex: 0 " .. REACH_YIELDS .. " " .. num(READER_REACH)
				.. "px;\n\tmin-height: 0;\n\tmargin-top: " .. num(-DOCK_GAP) .. "px;\n\tpointer-events: none;"
		)
		local function box(height: string, gap: number): string
			return "content: '';\n\tdisplay: block;\n\tflex: 0 " .. ROOM_YIELDS .. " " .. height .. ";\n\tmin-height: 0;\n\tmargin-top: "
				.. num(-gap) .. "px;\n\tpointer-events: none;"
		end
		-- The line's own (a stacked block's first row's): always, but on Reader's opening screen while nothing shows
		-- above the composer, whose own margin is the room and the box what a short pane adds to it (below), and in
		-- Console with attachments, whose line is under them (`console_attached_room`). Over the tray's cards the
		-- tray keeps it above itself, where the line is; Spine has it under its hairline (Stacked: none).
		local rest = ":not(.sf-tray-ctx)"
		local reader_room = {
			omp .. ".sf-chat-reader:not(.sf-fresh)" .. rest,
			omp .. ".sf-chat-reader.sf-fresh" .. rest .. ":has(> :not(:last-child)" .. SHOWN .. ")",
			omp .. ".sf-chat-reader.sf-fresh" .. rest .. ":has(> .sf-tray-dotted)",
		}
		rule(
			{
				omp .. ":not(.sf-chat-spine):not(.sf-chat-reader):not(.sf-chat-console)" .. rest .. "::after",
				omp .. CONSOLE_BARE .. "::after",
				reader_room[1] .. "::after",
				reader_room[2] .. "::after",
				reader_room[3] .. "::after",
			},
			box(if stacked then "calc(" .. num(ROOM_PX) .. "px + var(--ou-rows, 0px))" else num(ROOM_PX) .. "px", DOCK_GAP)
		)
		-- Reader's composer floats over the chat, which Tern fades out towards where the dock's last block, the
		-- composer's, starts. With the line's room above that block the fade ended ROOM_PX lower than with the room
		-- in it (0.12.5's margin on the composer), and the chat behind the line was brighter, harder to read the
		-- line over. That block starts over the box, ROOM_PX higher, and keeps as much empty at its top: the
		-- composer stands where it did, the box still holds the room and gives it back, and the chat fades where it
		-- did in 0.12.5. (A stacked block's rows past the first were never in it.)
		rule(
			{ reader_room[1] .. " > :last-child", reader_room[2] .. " > :last-child", reader_room[3] .. " > :last-child" },
			"margin-top: " .. num(-ROOM_PX) .. "px;\n\tpadding-top: " .. num(ROOM_PX) .. "px;"
		)
		if stacked then
			rule({ omp .. ":not(.sf-chat-spine).sf-tray-ctx::after" }, box("var(--ou-rows, 0px)", DOCK_GAP))
			rule({ omp .. ".sf-chat-spine::after" }, box("var(--ou-rows, 0px)", 0))
			-- The rows past the first (`--ou-rows`), while anything shows above the line: what `other_above` matches
			-- (not Console's blocks over its attachments), the working row or Tern's dotted one. In Spine at rest,
			-- which has no room above its hairline, the first row too, and 2px more: the block's capsule reaches 1px
			-- further up, and its target 1px over that. (Over other panes always: the focused pane's rows may be
			-- more, and its rule reaches them too.)
			local shown_above = ":has(> :not(:first-child):not(:last-child):not(.sf-tray)" .. SHOWN .. ")"
			local function rows(docks: { string }, px: number)
				if px > 0 or room_scope ~= nil then
					rule(docks, "--ou-rows: " .. num(px) .. "px;")
				end
			end
			local dotted_above = ":has(> .sf-tray-dotted)"
			local docks: { string } = {}
			for _, dock in { ".sf-dock:not(.sf-chat-spine):not(.sf-chat-console)", ".sf-dock" .. CONSOLE_TRAY, ".sf-dock" .. CONSOLE_BARE, spine_tray } do
				table.insert(docks, dock .. shown_above)
				table.insert(docks, dock .. dotted_above)
			end
			rows(docks, more)
			rows({ spine_bare .. shown_above, spine_bare .. dotted_above }, more + ROOM_PX + 2)
			-- A pane too short for the composer and the block: the block's first rows left the pane's top. The composer
			-- can't move, so the block folds: it shows as many rows as the pane holds, its first ones and a last one
			-- that sums up the rest (the line's `folds`, see `stack_of`). `--ou-cut`: how much shorter it is, a row at a
			-- time (its target too); `--ou-skip`: how far down the line's boxes the block of that many rows starts,
			-- after the taller ones (see `line_css`). Counted from the height of the pane's view (VIEW), as the opening
			-- composer's room is: where the composer's top stands over the view's foot (FOLDS), the line's reach over
			-- that and the pane's top, a row fits or not. (Not over the tray's cards, which only show in panes far
			-- taller.)
			local count = if line.rows then #(line.rows :: { StackRow }) else 1
			if count > 1 then
				for _, fold in FOLDS do
					local cuts: { string } = {}
					local skips: { string } = {}
					for fits = count, 2, -1 do
						-- (the view too short for that many rows, and what's above the composer leaving no room for them)
						local short = if fold.typed
							then string.format(
								"calc(min(%spx - %s, %spx - var(--ou-above, 0px)) * 1000)",
								num(fold_view(fold.px, fits)),
								VIEW,
								num(fold_view(0, fits))
							)
							else string.format("calc((%spx - %s) * 1000)", num(fold_view(fold.px, fits)), VIEW)
						table.insert(cuts, string.format("clamp(0px, %s, %spx)", short, num(LINE_ROW)))
						-- (past the block of `fits` rows)
						table.insert(skips, string.format("clamp(0px, %s, %spx)", short, num(fits * LINE_ROW)))
					end
					rule(
						{ fold.dock },
						"--ou-cut: calc(" .. table.concat(cuts, " + ") .. ");\n\t--ou-skip: calc(" .. table.concat(skips, " + ") .. ");"
					)
				end
				local function above(dock: string, px: number)
					rule({ dock }, "--ou-above: " .. num(px) .. "px;")
				end
				local function jobs(rows: number): string
					return ":has(> " .. JOBS .. SHOWN .. " > :nth-child(" .. rows .. ")" .. SHOWN .. ")"
				end
				for _, at in ABOVE do
					for rows = 1, JOB_ROWS do
						above(at.dock .. jobs(rows), at.job + (rows - 1) * at.row)
					end
					above(at.dock .. ":has(> .sf-tray-dotted)", at.dotted)
					for rows = 1, JOB_ROWS do
						above(at.dock .. ":has(> [data-role='omp.hud.activity']" .. SHOWN .. ")" .. jobs(rows), at.both + (rows - 1) * at.row)
					end
				end
			end
		end
	end
	-- Reader's opening composer in a short pane: Tern holds the dock's top in the pane (OPEN_TOP), but the line reaches
	-- `over` px above the dock (its room there is ROOM_PX; the rest lies over what's above the dock), and left the pane,
	-- a stacked block by its first rows. While nothing shows above the composer and the pane is too short to hold the
	-- line's top 8px under the pane's, the dock holds all of the line: `--ou-open` more room over the composer, which
	-- comes down under the line. Tern keeps the dock's height in a pane too short for it, so as a margin that room
	-- came off the composer: its column was squashed and omp's bar hung under its box. It is a box of the dock's
	-- that gives way, as the line's room is elsewhere, once the composer has come down by all it can (READER_REACH,
	-- above): the composer keeps its height down to the panes where it does without the plugin, with omp's bar in
	-- its box. Only the line's own room (ROOM_PX, the composer's margin) stays in a pane shorter still: the line is
	-- then at its pane's top, a stacked block folded to a row (FOLDS).
	if settings.place ~= "below" then
		local height = line_height(line)
		local alone = ".sf-dock.sf-chat-reader.sf-fresh" .. OPEN_ALONE
		local function open(more: number): string
			return string.format("--ou-open: clamp(0px, calc((%spx - %s) * 1000), %spx);", num(open_view(height, more)), VIEW, num(open_over(height)))
		end
		rule({ alone }, open(0))
		-- (a row of attachments makes the column 52px taller)
		rule({ alone .. ":has(" .. CHIPS .. SHOWN .. ")" }, open(52))
		rule({ alone .. " " .. EDITOR }, "margin-top: " .. num(ROOM_PX) .. "px;")
		rule(
			{ ".sf-dock:has(" .. EDITOR .. ").sf-chat-reader.sf-fresh" .. OPEN_ALONE .. "::after" },
			"content: '';\n\tdisplay: block;\n\tflex: 0 " .. ROOM_YIELDS .. " calc(0px + var(--ou-open, 0px));\n\tmin-height: 0;\n\tmargin-top: "
				.. num(-DOCK_GAP) .. "px;\n\tpointer-events: none;"
		)
	end
	-- A session's opening composer (`.sf-fresh`) with Tern's tray: Tern (0.9.53) shows the tray's cards only while the
	-- dock is at most a third of the pane tall, and its dots otherwise, with which the dock is shorter (by
	-- OPEN_TRAY_OVER_DOTS without the plugin): it then fits again, the cards come back, and so on, the tray
	-- flickering between the two and its cards cut short, in windows 586 to 832px tall on Tern's own, and wherever
	-- the line's room moved that. While the cards show, the composer's column, the dock's last block, gives back
	-- below itself what the cards and the line's room make the dock taller than it is with the dots: the line keeps
	-- its room, the composer reaches that much under the dock's box, where nothing else is, and the dock is no
	-- shorter with the dots than with the cards, so the tray stays as it is until the window really has the room,
	-- or lacks it. (Where it is more, what the line's room adds over the cards: the tray's room, what's right
	-- above the tray keeps below itself, and a stacked block's rows, those twice, as when the working row kept them
	-- too: the cards then stay down to the windows they always did.)
	local fresh_tray = ".sf-fresh.sf-tray-ctx:not(:has(> .sf-col.sf-tray.tier-dots)) > .sf-tray-low:not(.sf-tray)"
	local more = if settings.place == "stack" then line_height(line) - 13 else 0
	local own = if settings.place == "below" then SPINE_ROOM_PX else ROOM_PX + 12 + more + (if more > 0 then 6 + more else 0)
	rule({ ".sf-dock" .. fresh_tray }, "margin-bottom: " .. num(-math.max(OPEN_TRAY_OVER_DOTS, own)) .. "px;")
	-- With attachments Tern puts its expand button in the chips row, which then (`:has(> .sf-expand)`) holds the
	-- target, the first chip's end slot, in place of the column: it sat `--sp-side` further right and as much lower as
	-- the row starts under the column's top (Tern's padding and the room above the input), on the attachment instead
	-- of under the line. A `--sp-side` of its own of 0 and that much less top put it back. (Over the agents tray the
	-- tray's cards come between too, and that height isn't known here.)
	local slot = EXPAND_SLOT
	-- Over the tray the target's place comes from the tray's sides and the lifted meter, which the row's offsets don't
	-- tell from here: there the row stays out of it (its expand button, which shows only for a row too long for the
	-- column, then sits at the column's corner rather than the row's)
	rule({ ".sf-dock.sf-chat-spine.sf-tray-ctx " .. CHIPS .. ":has(> .sf-expand)" }, "position: static !important;")
	local input_room = if settings.place == "stack" then 0 else SPINE_ROOM_PX
	for _, pad in { { dock = ":not(.sf-folded)", px = SPINE_PAD_TOP }, { dock = ".sf-folded", px = SPINE_FOLDED_PAD_TOP } } do
		rule(
			{ ".sf-dock.sf-chat-spine:not(.sf-tray-ctx)" .. pad.dock .. " " .. slot },
			"--sp-side: 0px;\n\tmargin-top: " .. num(-(pad.px + input_room)) .. "px !important;"
		)
	end
	-- Console's attachments come before its meter, and the line is under them: their row holds the line's room (see
	-- console_attached_room) as a last line of its own with nothing in it, over Tern's 20px. As a margin it was room
	-- a pane too short for its dock couldn't take back: the input and omp's bar left the pane's foot by as much. The
	-- row gives way before anything else in the composer does (its `flex-shrink`; Tern's rows there keep their
	-- height), first by that line: in such a pane the composer is where it is without the plugin, and the line lies
	-- over the attachments (`console_attached_css`). In a pane too short for omp's own composer the row goes on
	-- giving way, the input over the attachments, where omp's bar left the pane.
	local attached_room = console_attached_room(line, settings)
	if attached_room > 0 then
		-- (not over the tray, where the line goes up with the meter, away from the row; nor folded, below. The dock
		-- keeps no room of its own for a line that is under the attachments: CONSOLE_BARE, above)
		local row = ".sf-dock.sf-chat-console:not(.sf-tray-ctx):not(.sf-folded) " .. CHIPS .. SHOWN
		rule({ row }, "flex: 0 " .. ROOM_YIELDS .. " auto;\n\tflex-wrap: wrap;\n\tmin-height: 0;")
		-- (as wide as the row, so a line of its own; Tern's gap between the row's lines comes off it)
		rule(
			{ row .. "::after" },
			"content: '';\n\tdisplay: block;\n\tflex: 0 0 100%;\n\theight: " .. num(attached_room)
				.. "px;\n\tmargin-top: calc(-0.5 * var(--sf-lh, 17px));\n\tpointer-events: none;"
		)
	end
	-- A folded composer's row (a pane not typed in) has no height: under it, the line's room and Tern's 20px were an
	-- empty band over the context bar, and with the room alone the line lay on what omp shows above the composer. The
	-- row keeps nothing there, in any Position: the composer is as it is without attachments, and the line has the
	-- dock's room (CONSOLE_BARE).
	rule({ ".sf-dock.sf-chat-console.sf-folded:not(.sf-tray-ctx) " .. CHIPS .. SHOWN }, "margin-bottom: 0;")
	-- Reader (Tern 0.9.53) has the expand button too: the row starts inside the composer's padding (READER_PADS, and
	-- Under the bar the room above the input), so the target goes back out by as much, toward the edge it is placed
	-- from (its left, its right, or both halves' difference when centered); the row's width is the padding narrower,
	-- which the target's width gives back (`reader_attached_css`).
	local under = if settings.place == "below" then UNDER_PX else 0
	for _, pad in READER_PADS do
		-- (centered, `reader_attached_css` places it across the composer instead)
		local side = if settings.align == "right"
			then "margin-right: " .. num(-pad.right) .. "px !important;\n\t"
			elseif settings.align == "center" then ""
			else "margin-left: " .. num(-pad.left) .. "px !important;\n\t"
		rule(
			{ ".sf-dock.sf-chat-reader" .. pad.dock .. " " .. slot },
			side .. "margin-top: " .. num(-(pad.top + under)) .. "px !important;"
		)
	end
	return table.concat(rules, "\n")
end

-- Whether a target `host` px wide is narrower than its card (`card` px) even with what the card may pass it by: a
-- short line's, or a wrapped line's visible portion.
local function hugs(host: number, card: number): boolean
	return host + CARD_PASS < card
end

-- Breakpoints `{ at, width }` for how wide a single line draws inside a box of width `W`: below `steps[1].at`, it
-- clips at `W`; on `[steps[i].at, steps[i+1].at)`, it wraps to `steps[i].width` (text up to the mark plus DOTS_PX
-- for the three dots); from `full - 0.5` on, it draws its full `line.glyphs * GLYPH`. Stacked lines and single
-- lines with no wrap points have only the full width.
type Step = { at: number, width: number }
local function visible_steps(line: Line): { Step }
	local full = line.glyphs * GLYPH
	if line.rows ~= nil then
		return { { at = full - 0.5, width = full } }
	end
	local steps: { Step } = {}
	local short = line.short
	if short then
		local s = short :: Line
		local under = s.to :: number
		if s.marks then
			for _, mark in s.marks :: { Mark } do
				local from = fit_px(s, mark.at)
				local to = math.min(fit_px(s, mark.ends), under)
				if from < to then
					table.insert(steps, { at = from, width = mark.at * GLYPH + DOTS_PX })
				end
			end
		end
		local w_end = s.glyphs * GLYPH + DOTS_PX
		if w_end < under and (#steps == 0 or steps[#steps].at < w_end - 0.001) then
			table.insert(steps, { at = w_end, width = w_end })
		end
	end
	if line.marks then
		for _, mark in line.marks :: { Mark } do
			local from, to = fit_px(line, mark.at), fit_px(line, mark.ends)
			if line.from then
				from = math.max(from, line.from :: number)
			end
			if from < to then
				table.insert(steps, { at = from, width = mark.at * GLYPH + DOTS_PX })
			end
		end
	end
	table.insert(steps, { at = full - 0.5, width = full })
	return steps
end

-- Evaluates `visible_steps(line)` at a concrete room width `w` (px).
local function eval_visible(steps: { Step }, w: number): number
	if #steps <= 1 then
		return math.min(w, steps[1].width)
	end
	local v = steps[1].width
	for i = 2, #steps do
		if w >= steps[i].at - EDGE then
			v = steps[i].width
		end
	end
	return math.min(w, v)
end

-- The CSS length for how wide `line` visibly draws inside a room `box` wide: exact at every wrap point (including
-- `line.short`), and idempotent (`V(V(W)) == V(W)`).
local function visible_width(line: Line, box: string): string
	local steps = visible_steps(line)
	if #steps <= 1 then
		return "min(" .. num(steps[1].width) .. "px, " .. box .. ")"
	end
	local terms: { string } = { num(steps[1].width) .. "px" }
	for i = 2, #steps do
		local d = steps[i].width - steps[i - 1].width
		if math.abs(d) > 0.001 then
			local sign = if d > 0 then " + " else " - "
			table.insert(terms, string.format(
				"%sclamp(0px, calc((%s - %spx) * 1000), %spx)",
				sign,
				box,
				num(steps[i].at - EDGE),
				num(math.abs(d))
			))
		end
	end
	return "min(" .. box .. ", calc(" .. table.concat(terms) .. "))"
end

-- The one target width below `card - CARD_PASS` that a target hugging `line` can take while its pane still has room
-- for the card (`avail >= card - CARD_PASS`): the whole line's width for a short line, or the single wrap step that
-- straddles `card - CARD_PASS - 12px` for a line that wraps; nil when none can fall below it.
local function hug_width(line: Line, card: number?): number?
	if card == nil then
		return nil
	end
	local host = line.glyphs * GLYPH + 12
	local room = (card :: number) - CARD_PASS
	if hugs(host, card :: number) then
		return host
	end
	local steps = visible_steps(line)
	if #steps <= 1 then
		return nil
	end
	local w_room = room - 12
	if w_room <= 0 then
		return nil
	end
	local h = eval_visible(steps, w_room) + 12
	return if h < room - 0.001 then h else nil
end

-- The hover target's width: its line's visible width (the capsule's 12px pad included, hugging wrapped lines too),
-- or the room its pane has for it (`avail`) when the pane is narrower than the card. The card takes its width from
-- the target, the one box it can measure (it can't see the pane), so a target shorter than the card would hide from
-- it that the pane is too narrow for the card: in such a pane the target widens to `avail` instead. The card caps
-- itself there (`card_css`) and uncappedly allows the one discrete width `hug_width` can produce in a wide pane;
-- 2px go on when `avail` itself falls within 0.75px of that width while narrow, so the two never collide (on, not
-- off: the hover copy wraps by the target's width, and 2px less would cost it the part the line still shows).
local function host_width(line: Line, avail: string, card: number?): string
	local host = line.glyphs * GLYPH + 12
	local steps = visible_steps(line)
	local wraps = #steps > 1
	local w = if wraps then "calc(" .. visible_width(line, "calc(" .. avail .. " - 12px)") .. " + 12px)" else num(host) .. "px"
	local hug = hug_width(line, card)
	if card == nil or (hug == nil and not wraps) then
		return if wraps then w else "min(" .. w .. ", " .. avail .. ")"
	end
	local room = num((card :: number) - CARD_PASS - EDGE) .. "px"
	local base = string.format("min(max(%s, clamp(0px, calc((%s - %s) * 100000), %s)), %s)", w, room, avail, room, avail)
	if hug == nil then
		return base
	end
	local hp = num(hug :: number) .. "px"
	if not wraps then
		return string.format(
			"calc(%s + clamp(0px, calc((1px - max(%s - %s, %s - %s)) * 1000), 2px))",
			base, avail, hp, hp, avail
		)
	end
	return string.format(
		"calc(%s + min(clamp(0px, calc((0.75px - max(%s - %s, %s - %s)) * 1000), 2px), clamp(0px, calc((%s - %s) * 100000), 2px)))",
		base, avail, hp, hp, avail, room, avail
	)
end

-- Where a box `w` wide sits across the room whose edges are `l` from its containing block's left and `r` from its
-- right (lengths), by Display's Align: from the left edge, in the middle (or at the left, where it doesn't fit), or
-- at the right edge.
local function aligned(align: string, l: string, r: string, w: string): string
	if align == "right" then
		return "left: auto;\n\tright: " .. r .. ";"
	elseif align == "center" then
		local function length(x: string): string
			return if x == "0" then "0px" else x
		end
		return string.format("left: calc(%s + max(0px, (100%% - %s - %s - %s) / 2));\n\tright: auto;", length(l), length(l), length(r), w)
	end
	return "left: " .. l .. ";\n\tright: auto;"
end

-- A single line centered or at the right (Display's Align): the line and its tips' layer as wide as what visibly
-- fits (`visible_width`), placed across the meter, the hover target over them at the edges a stacked line takes,
-- and its copy over the line (see COPY_CSS).
local ROW_ALIGN_CSS = [==[
/* Display's Align: the line as wide as what fits, placed across the meter */
$METER::before,
$METER::after,
$METER_TRAY::before,
$METER_TRAY::after {
	--ou-w: $VIS_WIDTH;
	$METER_SIDE
	width: var(--ou-w);
	box-sizing: border-box;
}
$SPINE
$HOST {
	$HOST_SIDE
}
$HOST_READER {
	$READER_SIDE
}
$HOST_SPINE {
	$SPINE_HOST_SIDE
}
$HOST_CONSOLE {
	$CONSOLE_SIDE
}
$HOST_TRAY {
	$TRAY_SIDE
}
$COPY]==]

-- The target's copy of the line: sized to what visibly fits (`visible_width`), placed at its side inside the target
-- (needed whenever the line aligns center/right or wraps, since the target widens to the pane's room when narrower
-- than the card: see `host_width`).
local COPY_CSS = [==[
$HOST:not(.omp-usage-none)::before {
	--ou-cw: $COPY_WIDTH;
	$COPY_SIDE
	width: var(--ou-cw);
	box-sizing: border-box;
}]==]

-- Spine's meter rules for a stacked line and for a single line centered or at the right, filled into STACK_CSS's or
-- ROW_ALIGN_CSS's `$SPINE`.
local STACK_SPINE_CSS = [==[
$METER_SPINE::before,
$METER_SPINE::after {
	$SPINE_METER_SIDE
	max-width: $COL;
}]==]
local ALIGN_SPINE_CSS = [==[
$METER_SPINE::before,
$METER_SPINE::after {
	--ou-w: $SPINE_VIS_WIDTH;
	$SPINE_METER_SIDE
	width: var(--ou-w);
	box-sizing: border-box;
}]==]

-- Reader with attachments (see room_css): the target as wide as without them, its room the row's plus the padding
-- the row starts inside; centered, across the composer's width as without them (`l`, `r`: its edges' insets there,
-- Reader's or the tray's), from the row's left, which is the padding further in.
local function reader_attached_css(line: Line, card: number?, align: string): string
	local rules: { string } = {}
	local spots = {
		{ ctx = ":not(.sf-tray-ctx)", avail = READER_AVAIL, l = "22px", r = "22px" },
		{
			ctx = ".sf-tray-ctx",
			avail = TRAY_AVAIL,
			l = "calc(" .. TRAY_L .. " - 6px)",
			r = "calc(" .. TRAY_R .. " - 6px)",
		},
	}
	for _, pad in READER_PADS do
		local more = num(pad.left + pad.right) .. "px"
		for _, at in spots do
			local width = host_width(line, "calc(" .. at.avail .. " + " .. more .. ")", card)
			local body = "--ou-hw: " .. width .. ";\n\twidth: var(--ou-hw);"
			if align == "center" then
				body ..= string.format(
					"\n\tleft: calc(%s - %spx + max(0px, (100%% + %s - %s - %s - var(--ou-hw)) / 2));\n\tright: auto;",
					at.l, num(pad.left), more, at.l, at.r
				)
			end
			table.insert(rules, line_pane .. " .sf-dock.sf-chat-reader" .. pad.dock .. at.ctx .. " " .. EXPAND_SLOT .. " {\n\t" .. body .. "\n}")
		end
	end
	return table.concat(rules, "\n")
end

-- Console with attachments: its chips row comes first in its column and the meter after it, so the line goes down
-- by the row's height, which nothing but the row knows. The row (without Reader's expand button there) becomes the
-- target's containing block, and the target goes as far under it as the meter is (the row's 20px margin less the
-- meter's 13px over the input's box) plus where it sits from the meter (`top`, from the meter's 13px above the
-- column's top), across the row, whose edges are the target's (the meter's, 6px further out). Over the tray the
-- target is placed across the tray's sides from the composer (HOST_TRAY), so the row stays out of it there: the
-- meter is lifted above the tray's cards as without attachments, and the target goes up with it. `below`: Under the
-- bar, where the target stays in the input's box under the row, over the tray or not. Over the tray the meter is lifted
-- by the attachments too, which nothing on it can take back: the line there is the target's copy, at rest as well, not
-- the meter's, which lay over the attachments. The line's room above the meter
-- is the row's own last line (`room_css`), which a pane too short for its dock takes back: the row's foot stays Tern's
-- 20px over the meter, the target with it, and the line then lies over the attachments, which come before it: there
-- the meter (the line on it) and the target under it go over them, as they do over Console's input box Under the bar.
local function console_attached_css(resting: string, align: string, top: string, width: string, below: boolean): string
	local row = line_pane .. " .sf-chat-console" .. (if below then " " else ":not(.sf-tray-ctx) ") .. CHIPS .. SHOWN
	local slot = " > .sf-card:first-child > .sf-card-head > .sf-card-end:is(.sf-hidden, .sf-void)"
	-- (Under the bar, in the input's box: the capsule's pad in from its sides, see UNDER_STYLES)
	local inset = if below then "6px" else "0px"
	local css = row .. " {\n\tposition: relative;\n}\n"
		.. row .. slot .. " {\n\t--ou-hw: " .. width .. ";\n\t"
		.. aligned(align, inset, inset, "var(--ou-hw)")
		.. "\n\ttop: calc(100% + 20px + " .. top .. ");\n\twidth: var(--ou-hw);\n}"
	if not below then
		-- (not folded: that row has no height, and the target is over the composer, as without attachments)
		local live = ".sf-chat-console:not(.sf-tray-ctx):not(.sf-folded)"
		local over = line_pane .. " " .. live .. " " .. CHIPS .. SHOWN .. slot
		css ..= "\n" .. meter(live .. ATTACHED) .. " {\n\tz-index: 2;\n}\n"
			.. over .. " {\n\tz-index: 1;\n}\n"
			.. over .. ":hover {\n\tz-index: 5;\n}"
	else
		local lifted = ".sf-dock.sf-chat-console.sf-tray-ctx:not(.sf-folded)"
		local on = meter(lifted .. ATTACHED)
		css ..= "\n" .. on .. "::before,\n" .. on .. "::after {\n\tdisplay: none;\n}\n"
			.. line_pane .. " " .. lifted .. " " .. CHIPS .. SHOWN .. slot .. ":not(:hover)::before {" .. resting .. "\n}"
	end
	-- (a folded composer's row keeps nothing under it, see `room_css`: the target is where it is without attachments)
	return css
		.. "\n" .. line_pane .. " .sf-chat-console.sf-folded:not(.sf-tray-ctx) " .. CHIPS .. SHOWN .. slot
		.. " {\n\ttop: calc(100% + " .. top .. ");\n}"
end

-- The hover card opens above the line, CARD_GAP over its target (Spine's line under the hairline: SPINE_CARD_GAP,
-- as much more as the target is lower, so it opens above the hairline). A pane without that much room above the line
-- cut the card off at its top: a short window, Tern's agents tray under the line, Reader's opening composer, which
-- Tern puts in the middle of its pane, under the welcome lockup (as tall as its tip's lines) or over the pane's
-- bottom, whichever a pane's size, omp's job rows and the attachments come to. A sheet can't see where a target is
-- in its pane, but Tern can: the card lies in its target's flow, its height and the gap up from the target's top
-- (a float, as wide as its rows), and sticks CARD_VIEW_TOP under the top of the pane's view (`position: sticky`;
-- the view, `.tv`, is the nearest box that scrolls and starts 3px inside its pane). So the card sits over the line
-- wherever it fits there, and otherwise comes down over the line and the composer by just what it lacks, in any
-- pane. Tern keeps a sticky box inside the box that holds it, here the target: a bottom margin that ends far above
-- the target lets the card out. A card taller than its pane is cut at its foot.
local CARD_GAP = 8
local SPINE_CARD_GAP = CARD_GAP + SPINE_UNDER - 4
local CARD_VIEW_TOP = 5
local function card_height(rows: { Row }): number
	return #rows * CARD_ROW + 14
end

-- The card's place for its `height` in px: from its target's left end (`side`, Display's Align: its right end, or
-- `middle`, a margin that centers it), over the hover's copy, which it covers where it has come down onto the line.
local function card_place(height: number, side: string?, middle: string?): string
	return string.format(
		"position: sticky;\n\ttop: %spx;\n\tfloat: %s;\n\tmargin: calc(-%spx - var(--ou-gap, %spx)) 0 -100000px %s;\n\tz-index: 1;",
		num(CARD_VIEW_TOP),
		if side == "right" then "right" else "left",
		num(height),
		num(CARD_GAP),
		if side == "center" and middle then middle :: string else "0"
	)
end

-- Spine's line under the hairline (Under the bar, over the tray too): its card's gap.
local function card_gap_css(settings: Settings): string
	if settings.place == "stack" then
		return ""
	end
	return host(if settings.place == "below" then ".sf-chat-spine" else ".sf-chat-spine:not(.sf-tray-ctx)")
		.. " {\n\t--ou-gap: " .. num(SPINE_CARD_GAP) .. "px;\n}"
end

-- A composer with a tab on its top edge (TAB): the line there is the target's copy, at rest as well (`resting`, see
-- `resting_copy`), and the target goes where the tab leaves the line room. `--ou-tab`: how much lower that is;
-- `--bud-h`: the tab's height, which a Tern without tabs has none of.
local TAB_CLEAR = 8
local function tab_css(resting: string, settings: Settings): string
	local tabbed = ".sf-dock:has(" .. EDITOR .. " > " .. TAB .. ")"
	-- (a folded composer has its glass's text tones on the meter, but not on the row the target is in)
	local folded = string.gsub(REST_INKS, "var%(%-%-t(%d)%)", "var(--glass-t%1, var(--t%1))")
	local css = host(tabbed) .. ":not(:hover)::before {" .. resting .. "\n}\n"
		.. host(tabbed .. ".sf-folded") .. ":not(:hover)::before {" .. folded .. "\n}"
	local function lower(dock: string, by: string)
		css ..= "\n" .. host(tabbed .. dock) .. " {\n\t--ou-tab: " .. by .. ";\n}"
	end
	-- Console's tab takes its room in the column, over the input's box: the box, and the meter on it, are that much lower
	local console = ".sf-chat-console:not(.sf-tray-ctx)"
	if settings.place == "below" then
		lower(console, "var(--bud-h, 0px)")
		return css
	end
	lower(console .. ".sf-folded", "var(--bud-h, 0px)")
	-- what stands on the composer's edge, Above the bar's line (Spine's is under the hairline) and Stacked's block,
	-- keeps clear of the tab (a folded composer shows none)
	local clear = num(TAB_CLEAR) .. "px"
	lower(console .. ":not(.sf-folded)", "max(0px, var(--bud-h, 0px) - " .. clear .. ")")
	lower(
		":not(.sf-chat-console):not(.sf-tray-ctx):not(.sf-folded)" .. (if settings.place == "stack" then "" else ":not(.sf-chat-spine)"),
		"max(0px - " .. clear .. ", 0px - var(--bud-h, 0px))"
	)
	-- Tern's agents tray, and the line over it, make room for the tab (Console's tray stays)
	lower(".sf-tray-ctx:not(.sf-chat-console):not(.sf-folded)", "calc(0px - var(--bud-h, 0px))")
	return css
end

-- The geometry for Display's Position (ROW_CSS or STACK_CSS), filled for the line's pane; `card`: its card's
-- width in px (see `host_width`); `resting`: the hover's copy as the line at rest (`resting_copy`).
local function geometry_css(line: Line, settings: Settings, card: number?, resting: string): string
	local align = settings.align
	local stacked = settings.place == "stack"
	local wraps = not stacked and #visible_steps(line) > 1
	local meter_pad = if align ~= "left" and wraps then DOTS_PX - 2 else DOTS_PX
	local vars: { [string]: string } = {
		METER = meter(),
		METER_TRAY = meter(".sf-tray-ctx"),
		HOST = host(nil),
		HOST_READER = host(".sf-chat-reader"),
		HOST_SPINE = host(".sf-chat-spine"),
		HOST_CONSOLE = host(".sf-chat-console"),
		HOST_TRAY = host(".sf-tray-ctx"),
		WIDTH = host_width(line, "calc(100% - 20px)", card),
		WIDTH_READER = host_width(line, READER_AVAIL, card),
		WIDTH_SPINE = host_width(line, "calc(100% - 2 * var(--sp-side) + 12px)", card),
		WIDTH_CONSOLE = host_width(line, "calc(min(100%, 1040px) - var(--cn-gut) + 12px)", card),
		WIDTH_TRAY = host_width(line, TRAY_AVAIL, card),
		LIFT = num(LIFT_PX) .. "px",
		TRAY_LIFT = TRAY_LIFT,
		TRAY_L = TRAY_L,
	}
	-- the target's top above the hairline: the meter METER_ABOVE px above the column's top, the line LIFT_PX over
	-- the meter, `height` tall, and the target 1px above the line, so its copy lies glyph for glyph on the line and
	-- nothing moves when it's hovered
	local function above_top(height: number): string
		return num(-(METER_ABOVE + 1 + LIFT_PX + height)) .. "px"
	end
	-- the line's width, as its hover copy's, so the two lie glyph for glyph
	local line_w = num(line.glyphs * GLYPH) .. "px"
	-- Spine's rules (`template`), the line placed across the column (8px into the meter)
	local function spine(template: string): string
		return fill(template, {
			METER_SPINE = meter(SPINE_REGION),
			COL = SPINE_COL,
			SPINE_VIS_WIDTH = visible_width(line, SPINE_COL),
			SPINE_METER_SIDE = aligned(align, "8px", "8px", if stacked then line_w else "var(--ou-w)"),
			RESERVE_SPINE = reserve(line, SPINE_COL, meter_pad),
			SPINE_UNDER = num(SPINE_UNDER) .. "px",
		})
	end
	local console_l = "calc(max(0px, (100% - 1040px) / 2) + var(--cn-gut) - 12px)"
	local console_r = "max(0px, calc((100% - 1040px) / 2))"
	vars.LINE_WIDTH = line_w
	vars.VIS_WIDTH = visible_width(line, "100%")
	vars.METER_SIDE = aligned(align, "0", "0", if stacked then line_w else "var(--ou-w)")
	-- each target by the width it is drawn at (`host_width`'s), so a target widened to its pane's room stays in it
	-- the meter's edges less the capsule's 6px pad: Tern (0.9.53) draws the meter 16px in from the composer's edges,
	-- Reader's 28px
	local host_ref = if stacked then nil else "var(--ou-hw)"
	vars.HOST_SIDE = aligned(align, "10px", "10px", host_ref or vars.WIDTH)
	vars.READER_SIDE = aligned(align, "22px", "22px", host_ref or vars.WIDTH_READER)
	vars.SPINE_HOST_SIDE = aligned(align, "calc(var(--sp-side) - 6px)", "calc(var(--sp-side) - 6px)", host_ref or vars.WIDTH_SPINE)
	vars.CONSOLE_SIDE = aligned(align, console_l, console_r, host_ref or vars.WIDTH_CONSOLE)
	-- Under the bar, Console's target in the input's box, the capsule's pad in from its sides
	local console_in = host_width(line, "calc(min(100%, 1040px) - var(--cn-gut))", card)
	vars.TRAY_SIDE = aligned(align, "calc(" .. TRAY_L .. " - 6px)", "calc(" .. TRAY_R .. " - 6px)", host_ref or vars.WIDTH_TRAY)
	vars.COPY = if align == "left" and not wraps
		then ""
		else fill(COPY_CSS, {
			HOST = vars.HOST,
			COPY_WIDTH = visible_width(line, "calc(100% - 12px)"),
			COPY_SIDE = if align == "right"
				then "left: auto;\n\tright: 6px;"
				elseif align == "center" then "left: calc(50% - var(--ou-cw) / 2);\n\tright: auto;"
				else "left: 6px;\n\tright: auto;",
		})
	-- Spine's target, 1px over the line under the hairline and Tern's labels (SPINE_UNDER)
	vars.SPINE_TOP = num(SPINE_UNDER + 14 - METER_ABOVE - 1) .. "px"
	if not stacked then
		local below = settings.place == "below"
		vars.LINE_Y = if below
			then "top: calc(100% + 4px);\n\tbottom: auto;\n\tmargin-bottom: 0;"
			else "top: auto;\n\tbottom: 100%;\n\tmargin-bottom: " .. vars.LIFT .. ";"
		vars.LINE_Y_TRAY = if below
			then "top: calc(100% + 4px + " .. TRAY_LIFT .. ");\n\tbottom: auto;\n\tmargin-bottom: 0;"
			else vars.LINE_Y
		-- under the hairline: the line 4px under the meter (14px tall), and the target 1px above the line
		-- (`--ou-tab`: beside a tab, see `tab_css`)
		vars.HOST_TOP = "calc(" .. (if below then num(4 + 14 - METER_ABOVE - 1) .. "px" else above_top(line_height(line))) .. " + var(--ou-tab, 0px))"
		-- over the tray Tern lifts the meter from TRAY_METER_ABOVE over the column's top, not METER_ABOVE: the target
		-- TRAY_SHIFT lower
		vars.TRAY_HOST_TOP = if below
			then num(4 + 14 - TRAY_METER_ABOVE - 1) .. "px"
			else "calc(" .. vars.HOST_TOP .. TRAY_TERM .. " - " .. TRAY_LIFT .. ")"
		-- Under the bar, by chat style, where Tern lifts the meter over the tray from a place of its own: in Spine the
		-- line goes in its room under the hairline as without a tray, its target (the capsule's too) and card with it;
		-- in Console in the input's box. That box comes after the target and is positioned, so it would take the
		-- target's pointer: the target goes over it, and the meter (the line on it, which lets the pointer through)
		-- over the target's capsule, as everywhere else.
		local spine_tray = ".sf-chat-spine.sf-tray-ctx"
		-- Console's line in the box, as far in from the box's sides as the capsule's pad (6px in from the meter's ends,
		-- `l` and `r`: at the ends the capsule lay on the box's border and round corners), and CONSOLE_INSET down,
		-- `drop` more
		local function console_line(region: string, l: string, r: string, drop: number): string
			local box = "calc(100% - " .. l .. " - " .. r .. ")"
			return meter(region) .. "::before,\n" .. meter(region) .. "::after {\n\t"
				.. (if align == "left"
					then "left: " .. l .. ";\n\tright: " .. r .. ";"
					else "--ou-w: " .. visible_width(line, box) .. ";\n\t" .. aligned(align, l, r, "var(--ou-w)") .. "\n\twidth: var(--ou-w);\n\tbox-sizing: border-box;")
				.. "\n\tmargin-top: " .. num(CONSOLE_INSET + drop) .. "px;\n}\n"
		end
		-- Over the tray the meter runs between the tray's sides, not the box's: the same place in the box from there
		-- (the composer's width is the meter's and the tray's sides), and as far under where Tern lifts it from
		local box_side = "max(0px, (100% + " .. TRAY_L .. " + " .. TRAY_R .. " - 1040px) / 2)"
		vars.UNDER_STYLES = if below
			then meter(spine_tray) .. "::before,\n" .. meter(spine_tray)
				-- (Tern lifts the meter from TRAY_METER_ABOVE over the column's top, not METER_ABOVE: TRAY_SHIFT less
				-- under it)
				.. "::after {\n\ttop: calc(100% + " .. num(SPINE_UNDER - TRAY_SHIFT) .. "px + " .. TRAY_LIFT .. ");\n}\n"
				.. host(spine_tray) .. " {\n\ttop: " .. vars.SPINE_TOP .. ";\n}\n"
				.. meter(".sf-chat-console") .. " {\n\tz-index: 2;\n}\n"
				.. console_line(".sf-dock.sf-chat-console:not(.sf-tray-ctx)", "6px", "6px", 0)
				.. console_line(
					".sf-dock.sf-chat-console.sf-tray-ctx",
					"calc(" .. box_side .. " + var(--cn-gut) - " .. TRAY_L .. ")",
					"calc(" .. box_side .. " + 12px - " .. TRAY_R .. ")",
					-TRAY_SHIFT
				)
				.. host(".sf-chat-console") .. " {\n\tz-index: 1;\n}\n"
				-- the target in the box, placed from the composer whether Tern lifted the meter or not
				.. host(".sf-dock.sf-chat-console") .. " {\n\t--ou-hw: " .. console_in .. ";\n\t"
				.. aligned(align, "calc(" .. console_l .. " + 6px)", "calc(" .. console_r .. " + 6px)", "var(--ou-hw)")
				.. "\n\ttop: " .. vars.HOST_TOP .. ";\n\twidth: var(--ou-hw);\n\tmargin-top: " .. num(CONSOLE_INSET) .. "px;\n}\n"
				.. host(".sf-chat-console") .. ":hover {\n\tz-index: 5;\n}"
			else ""
		vars.RESERVE = reserve(line, "100%", meter_pad)
		vars.SPINE = spine(ROW_SPINE_CSS)
		local css = fill(ROW_CSS, vars)
		local attached = console_attached_css(
			resting,
			align,
			vars.HOST_TOP,
			host_width(line, if below then "calc(100% - 12px)" else "100%", card),
			below
		)
			.. "\n" .. reader_attached_css(line, card, align)
		if align == "left" then
			return css .. (if vars.COPY ~= "" then "\n" .. vars.COPY else "") .. "\n" .. attached
		end
		vars.SPINE = spine(ALIGN_SPINE_CSS)
		return css .. "\n" .. fill(ROW_ALIGN_CSS, vars) .. "\n" .. attached
	end
	local folds = line.folds
	-- (a block folded in a short pane, see `room_css`: its target starts as much lower as the block is shorter,
	-- `--ou-cut`; its boxes, as tall as all the blocks it folds to, go down by those under the one that shows)
	vars.HOST_TOP = "calc(" .. above_top(line_height(line)) .. " + var(--ou-tab, 0px)" .. (if folds then " + var(--ou-cut, 0px))" else ")")
	if folds then
		vars.LIFT = string.format(
			"calc(%spx + var(--ou-skip, 0px) - var(--ou-cut, 0px))",
			num(LIFT_PX - (line_height(folds :: Line) - line_height(line)))
		)
	end
	vars.SPINE = spine(STACK_SPINE_CSS)
	vars.TRAY_TERM = TRAY_TERM
	return fill(STACK_CSS, vars)
		.. "\n" .. console_attached_css(resting, align, vars.HOST_TOP, host_width(line, "100%", card), false)
		.. "\n" .. reader_attached_css(line, card, align)
end

local function text_layer_clips(layers: number): string
	return "text" .. string.rep(", border-box", layers - 1)
end

-- `card`: the card's width in px (see `host_width`).
local function line_css(line: Line, model: Model, settings: Settings, card: number?): string
	-- A stacked block that folds in a pane too short for it (see `room_css`) is drawn with the shorter blocks it folds
	-- to after it (`folds`), in boxes as tall as all of them, which show one block at a time: what is above it
	-- (`--ou-skip`) and under it is cut off, and the boxes go down by what is under it (`geometry_css`), so the block
	-- that shows ends where the line's own does. The target is as much shorter as that block (`--ou-cut`).
	local folded = line.folds
	local drawn = folded or line
	local paint = line_paint(drawn)
	local short = line.short
	local rest = decor(drawn, true, 0, true)
	-- hovered, the copy's two rows put its layers a row down (see below)
	local lit = decor(drawn, true, if short then LINE_ROW else 0, false)
	local resting = resting_copy(drawn, lit)
	local function more(list: { string }): string
		return if #list > 0 then ", " .. table.concat(list, ", ") else ""
	end
	local clips: { string } = {}
	for _ in lit.images do
		table.insert(clips, "border-box")
	end
	local height = num(line_height(drawn)) .. "px"
	local clip = if folded
		then string.format(
			"\n\tclip-path: inset(var(--ou-skip, 0px) 0 calc(%spx - var(--ou-skip, 0px) + var(--ou-cut, 0px)) 0);",
			num(line_height(drawn) - line_height(line))
		)
		else ""
	-- hovered, the capsule hides the tips' layer and its faint repeats: the copy has them, in its rows' colors
	local own = if folded then #(line.rows :: { StackRow }) else nil
	local hover_box = if line.ghosts then "\n\tcontent: " .. line_content(drawn, true, own) .. ";" else ""
	local hover_paint, hover_at, hover_size = paint, "0 0", "auto"
	local copy_top = if folded then "calc(1px - var(--ou-skip, 0px))" else "1px"
	local wraps = line.rows == nil and #visible_steps(line) > 1
	if line.rows == nil then
		hover_box ..= "\n\tpadding-right: " .. reserve(line, "calc(100% - 12px)", if wraps then DOTS_PX - 2 else DOTS_PX) .. ";"
	end
	-- (Ring's rings are cut out of the copy's layers as out of the tips')
	hover_box ..= mask_css(lit)
	if short then
		-- The copy is one box, and has the narrow copy too: a row above the line, each cut off as the box is one
		-- row tall at its foot. In a pane too narrow for the line's first window the rows move down one (a padding:
		-- its percentage is of the target's width, 12px more than the copy's), and the paint, which is one image
		-- with the line's colors and then the narrow copy's, moves left to those (a background position's
		-- percentage is of the box's width less the image's).
		local s = short :: Line
		local under = (s.to :: number) - EDGE
		local shift = line.glyphs + 4
		local image_px = (shift + s.glyphs + 4) * GLYPH
		local stops = paint_stops(line, 0)
		for _, stop in paint_stops(s, shift) do
			table.insert(stops, stop)
		end
		hover_box = string.format(
			'\n\tcontent: "%s\\A %s";\n\tbox-sizing: border-box;\n\theight: %spx;\n\tpadding-top: clamp(0px, calc((%spx - 100%%) * 1000), %spx);',
			string.sub(css_string(s.text), 2, -2),
			string.sub(css_string(line.text), 2, -2),
			num(LINE_ROW + 13),
			num(under + 12),
			num(LINE_ROW)
		) .. hover_box
		hover_paint = "linear-gradient(90deg, " .. table.concat(stops, ", ") .. ")"
		hover_at = string.format(
			"calc(0px - clamp(0px, calc((%spx - 100%%) * 100000), %spx)) %spx",
			num(under - image_px),
			num(shift * GLYPH),
			num(LINE_ROW)
		)
		hover_size = num(image_px) .. "px 13px"
		copy_top = num(1 - LINE_ROW) .. "px"
	end
	return fill(LINE_CSS, {
		REST_INKS = REST_INKS,
		TIP_HOVER = TIP_HOVER,
		METER = meter(),
		CHIPS = line_pane .. " " .. CHIPS,
		FOLDED_CHIPS = line_pane .. " .sf-folded " .. CHIPS .. SHOWN,
		ROOM = room_css(line, settings),
		HOST = host(nil),
		PALETTE = palette_css(model, settings),
		BACKDROP = backdrop_css(settings, host(nil), true) .. opening_glass(settings) .. covering_css(settings),
		CONTENT = line_content(drawn, false, own),
		HEIGHT = height,
		CLIP = clip,
		HOST_HEIGHT = if folded then "calc(" .. num(line_height(line) + 2) .. "px - var(--ou-cut, 0px))" else num(line_height(line) + 2) .. "px",
		WRAP = if line.rows then "pre" else "pre-wrap",
		PAINT = paint,
		-- (the line gives way to its narrow copy under the width that one shows from)
		PAINT_SIZE = if short then wide_while(line.from, nil) .. " 100%" else "auto",
		HOVER_BOX = hover_box,
		COPY_TOP = copy_top,
		HOVER_PAINT = hover_paint,
		HOVER_PAINT_AT = hover_at,
		HOVER_PAINT_SIZE = hover_size,
		TIPS_CSS = if #rest.images > 0 or line.ghosts
			then fill(TIPS_CSS, {
				REST_INKS = REST_INKS,
				METER = meter(),
				HEIGHT = height,
				CLIP = clip,
				TEXT = if short then css_string((short :: Line).text) else ghost_content(drawn, own),
				WRAP = if short then "pre-wrap" else "pre",
				-- (its text takes the first layer's paint: the narrow copy's, or the repeats')
				COLOR = if short or line.ghosts then "transparent" else "var(--t4)",
				SHORT = (if short
					then fill(SHORT_TIPS, { DOTS = num(if settings.align ~= "left" and wraps then DOTS_PX - 2 else DOTS_PX) .. "px", CLIPS = text_layer_clips(#rest.images) })
					elseif line.ghosts then "\n\tbackground-clip: " .. text_layer_clips(#rest.images) .. ";"
					else "") .. mask_css(rest),
				IMAGES = if #rest.images > 0 then table.concat(rest.images, ", ") else "none",
				POSITIONS = if #rest.images > 0 then table.concat(rest.positions, ", ") else "0 0",
				SIZES = if #rest.images > 0 then table.concat(rest.sizes, ", ") else "auto",
			})
			else "",
		GEOMETRY = geometry_css(line, settings, card, resting) .. "\n" .. tab_css(resting, settings) .. "\n" .. card_gap_css(settings) .. "\n" .. dialog_css(),
		HOVER_IMAGES = more(lit.images),
		HOVER_POSITIONS = more(lit.positions),
		HOVER_SIZES = more(lit.sizes),
		HOVER_CLIPS = more(clips),
	})
end

-- The card's rows for a model (the first is the title): clock times are worked out when a model first shows, so
-- they don't drift with every poll between the extension's 60s refreshes. With several providers each gets a
-- row of its label in its color. A saved reset's row (its expiry date, from the cache) sits under the window
-- that counts it (`+N`); without dates the line's count stands in. `hint`, last, says how to open the settings.
-- A provider with several accounts gets a row in its color per account, over that account's windows (`alice`, or
-- `Claude alice` beside other providers), and while one account is chosen the others follow it a row each, what
-- they have left at a glance: the card can't be clicked, so it shows the rest rather than tabs. The card keeps to
-- the user's limit (`limit` rows, see CARD_ROWS): past it, the accounts the line starts with keep their windows in
-- full as long as the card fits, and the rest get that one row instead, colored by their lowest window; if even
-- that is too tall, the last of those rows fold into one, `+4 more accounts · lowest 7D 5%`. Beside other
-- providers, a provider without accounts counts as one account: past the ones in full it sums up on a row too
-- (`Gemini · 5H 74% · 7D 66%`), and the last of those fold into `+3 more providers · lowest Qwen 7D 5%`. An
-- account picked in the panel always shows its windows in full: it was picked to be seen. Only when it, or a
-- provider alone on the card, outgrows the limit on its own is the card taller (the panel says so).
-- Under a window's meter, the estimates its details carry for that window (tokens and API-equivalent value
-- left), each after its icon, as the writer formatted them; a plan its account names once rides on the
-- account's heading (the title, for a provider alone on the card) as a pill. The native details view gets
-- neither: it draws both itself.

-- The hover is one string of the sheet, as wide as its longest row, and a source's or another extension's own
-- words can run long (Keeper's stale note is a sentence): past NOTE_GLYPHS such text goes on as many rows as it
-- takes, broken at spaces (a longer word keeps a row to itself). With its indent a note is then as wide as the
-- card usually is. The quota details keep the text as it came: they wrap it themselves.
local NOTE_GLYPHS = 44
local function wrapped(text: string, glyphs: number): { string }
	if cells(text) <= glyphs then
		return { text }
	end
	local rows: { string } = {}
	local current = ""
	for word in string.gmatch(text, "%S+") do
		if current ~= "" and cells(current) + 1 + cells(word) > glyphs then
			table.insert(rows, current)
			current = word
		else
			current = if current == "" then word else current .. " " .. word
		end
	end
	table.insert(rows, current)
	return rows
end

-- An account's windows on one row, each window's saved resets beside it as the line has them (`+NF` for Fable
-- resets): `alice · 7D 65% +2 · FABLE 7D 81% +1F`, each share as the model says it (left or used). The lowest
-- share left comes back too, for the row's tone.
local function account_summary(model: Model, prefix: string, windows: { Window }, provider: string?): (string, number)
	local text = prefix
	local lowest = 100
	for _, window in windows do
		text ..= " · " .. window_short(window.bare or window.label) .. " " .. share_said(model, window)
		if window.saved then
			text ..= " +" .. tostring(window.saved) .. (if is_fable(provider, window) then "F" else "")
		end
		lowest = math.min(lowest, window.pct)
	end
	return text, lowest
end

-- `fixed` bypasses fitting: "all" measures the hover in full, "least" measures its folded summary, and
-- "details" supplies every scoped fact to the scrollable native view. "widget" fits as the hover does, for the
-- widget bar's card (widget.luau), which draws no hint row and no icons (an estimate says its units in words), and
-- where a window's row, over its meter, counts as two against the limit.
-- "widget-compact" is that card with a row per window, its countdown beside its share: what goes under a window in
-- the hover card (its reset, pace, saved resets, estimates) goes nowhere, nor other statuses but the cache's trouble.
local function card(model: Model, hint: string, limit: number, fixed: string?): { Row }
	local key = model.signature .. "\n" .. hint .. "\n" .. tostring(limit) .. "\n" .. tostring(fixed)
	if key == card_for then
		return card_rows
	end
	local compact = fixed == "widget-compact"
	local native = fixed == "widget" or compact
	local now = now_ms()
	-- The plan an account's details name, if they name exactly one (`account` nil: the provider's single account).
	local function plan_of(details: { Detail }, account: string?): string?
		local plan: string? = nil
		for _, detail in details do
			if detail.kind == "plan" and detail.value and detail.window == nil and detail.account == account then
				if plan and plan ~= detail.value then return nil end
				plan = detail.value
			end
		end
		return plan
	end
	-- A window's estimates on one row, short (`633.04M`, `$533.10`): the icon names the unit, so `tokens` goes
	-- and a USD amount takes `$`. Each icon covers three blank cells (the cost's `$` glyph in its middle one).
	local function estimate_row(details: { Detail }, account: string?, window: string): Row?
		local tokens: string?, cost: string? = nil, nil
		for _, detail in details do
			if detail.window == window and detail.account == account and detail.value then
				if detail.kind == "tokens-estimate" and tokens == nil then
					tokens = (string.gsub(detail.value :: string, " tokens$", ""))
				elseif detail.kind == "cost-estimate" and cost == nil then
					cost = (string.gsub(detail.value :: string, "^USD ", "$"))
				end
			end
		end
		if tokens == nil and cost == nil then
			return nil
		end
		if native then
			local amounts: { string } = {}
			if tokens then
				table.insert(amounts, (tokens :: string) .. " tokens")
			end
			if cost then
				table.insert(amounts, cost :: string)
			end
			return { text = table.concat(amounts, " · "), color = "var(--oc-head)", kind = "estimate" }
		end
		local text = ""
		local icons: { { cell: number, kind: string } } = {}
		if tokens then
			table.insert(icons, { cell = 0, kind = "tokens" })
			text = "    " .. (tokens :: string)
		end
		if cost then
			if text ~= "" then
				text ..= "   "
			end
			table.insert(icons, { cell = glyph_count(text), kind = "cost" })
			text ..= " $  " .. (cost :: string)
		end
		return { text = text, color = "var(--oc-head)", icons = icons }
	end
	-- an account's (or provider's) rows in full, by group and run: the same in every build, so made once
	local done: { [string]: { Row } } = {}
	-- `full`: how many accounts, in the line's order, show their windows; of the rest, `keep` get a row each (the
	-- accounts not chosen beside a picked one count too) and the others fold into one row per provider. A picked
	-- account (its provider has `rest`) always shows in full. The rows also carry `runs`: how many rows each
	-- account shown in full takes, by `<group key>/<account>` (the panel measures picks with them).
	-- In the hover, when every provider with windows is dimmed (numbers older than data.luau's FRESH_MS), the
	-- title says how old the oldest are, in the warning tone; when only some are, each dimmed one says so under its
	-- heading instead, so a fresh provider isn't labelled old. The details view always puts it beside the heading.
	local timed, dimmed, oldest = 0, 0, nil :: Group?
	for _, group in model.groups do
		if #group.windows > 0 then
			timed += 1
			if group.as_of then
				dimmed += 1
				if oldest == nil or (group.age or 0) > ((oldest :: Group).age or 0) then
					oldest = group
				end
			end
		end
	end
	local title_age = if fixed ~= "details" and dimmed > 0 and dimmed == timed then (oldest :: Group).as_of else nil
	local several = #model.groups > 1
	-- The providers that count as one account each (see above): beside others, those without accounts (no window
	-- of an account's, nor a fact about one; a plan alone names no account).
	local alone: { [number]: boolean } = {}
	if several then
		for g, group in model.groups do
			local named = false
			for _, window in group.windows do
				named = named or window.account ~= nil
			end
			for _, detail in (group.details or {}) :: { Detail } do
				named = named or (detail.account ~= nil and detail.kind ~= "plan")
			end
			alone[g] = group.rest == nil and not named
		end
	end
	-- Such a provider summed up on one row, as an account is: `Gemini · 5H 74% · 7D 66%` in its colors (a low
	-- window's tone), heading what's left of it, its logo before it; without windows, what its source says first.
	local function provider_row(g: number, group: Group): Row
		local text, low = account_summary(model, group.label, group.windows, group.id)
		if #group.windows == 0 then
			for _, detail in (group.details or {}) :: { Detail } do
				if detail.kind ~= "plan" then
					local pieces = wrapped(detail.text, math.max(16, NOTE_GLYPHS - glyph_count(text) - 2))
					text ..= " · " .. pieces[1] .. (if #pieces > 1 then "…" else "")
					break
				end
			end
		end
		local tone = tone_of(low)
		local accent = group_color(g, "a")
		return {
			text = text,
			color = if tone == "ok" then accent else "var(--oc-win-" .. tone .. ")",
			rule = true,
			heading = true,
			a = accent,
			b = group_color(g, "b"),
			sum = g,
		}
	end
	local function build(full: number, keep: number): { Row }
		local shown, kept = 0, 0
		local rows: { Row } = {
			if title_age
				then { text = model.title .. " · " .. (title_age :: string), color = "var(--oc-warn)" }
				else { text = model.title, color = "var(--oc-head)" },
		}
		local runs_rows: { [string]: number } = {}
		-- the providers past `keep`, folded into the last row: how many, and the lowest window among them
		local folded_providers, lowest_left, lowest_said = 0, 101, ""
		for g, group in model.groups do
			local accent = group_color(g, "a")
			if alone[g] then
				if shown >= full then
					if kept < keep then
						kept += 1
						table.insert(rows, provider_row(g, group))
					else
						folded_providers += 1
						for _, window in group.windows do
							if left_read(window) < lowest_left then
								lowest_left = left_read(window)
								lowest_said = group.label .. " " .. window_short(window.bare or window.label) .. " " .. share_label(model, window)
							end
						end
						if #group.windows == 0 and lowest_said == "" then
							lowest_said = "details"
						end
					end
					continue
				end
				shown += 1
			end
			local first = group.windows[1]
			local hover = fixed ~= "details"
			-- In the hover a heading is ink, as the title is, so its plan pill reads the same in every mode (the
			-- card's text takes one color a row); the provider's colors go to a bar down its rows (see `bar`). The
			-- details view takes its colors from the heading.
			local head = if hover then "var(--oc-head)" else accent
			local heading_at: number? = nil
			if several and not (first and first.lead) then
				table.insert(rows, {
					text = group.label,
					color = head,
					heading = true,
					badge = if hover then plan_of(group.details or {}, nil) else nil,
					a = accent,
					b = group_color(g, "b"),
				})
				heading_at = #rows
			elseif hover and not several then
				rows[1].badge = plan_of(group.details or {}, nil)
			end
			-- dimmed while others aren't (see `title_age`), or in the details: how old, before any of its numbers
			if group.as_of and title_age == nil then
				local lead = if not several then "" elseif heading_at then CARD_INDENT else group.label .. " "
				table.insert(rows, { text = lead .. (group.as_of :: string), color = "var(--oc-warn)", kind = "as_of", account_note = true })
			end
			local resets: { data.Reset } = group.resets or {}
			-- a window's dated saved resets, a row each; how many they hold
			local function add_resets(into: { Row }, window: Window): number
				local fable = is_fable(group.id, window)
				local added = 0
				for _, reset in data.resets_for(resets, window.label) do
					local text = reset_text(reset, now, fable)
					if text then
						added += reset.count
						table.insert(into, {
							text = CARD_INDENT .. text,
							color = if reset.at - now <= RESET_WARN_MS then "var(--oc-warn)" else accent,
						})
					end
				end
				return added
			end
			local details: { Detail } = group.details or {}
			-- Full details keep every fact and its account/window boundary. The hover keeps status warnings
			-- and one opaque detail when there is no meter; quantities and metadata live in the native view.
			local function add_details(into: { Row }, account: string?, window: string?, first: boolean)
				local noted = false
				for _, detail in details do
					if detail.window == window and (detail.account == account or (detail.account == nil and first)) then
						local status = detail.kind == "stale" or detail.kind == "error"
						local opaque = #group.windows == 0 and not noted and detail.kind ~= "plan" and detail.kind ~= "observed"
						if fixed == "details" or status or opaque then
							local shared = detail.account == nil and account ~= nil and not detail.whole
							local said = (if shared then "Provider · " else "") .. detail.text
							local row: Row = {
								text = CARD_INDENT .. said,
								color = detail_view.color(detail.kind),
								kind = detail.kind, value = detail.value,
								account_note = window == nil, shared = shared,
							}
							table.insert(into, row)
							if fixed ~= "details" then
								for i, piece in wrapped(said, NOTE_GLYPHS) do
									if i == 1 then
										row.text = CARD_INDENT .. piece
									else
										table.insert(into, { text = CARD_INDENT .. piece, color = row.color, account_note = row.account_note })
									end
								end
							end
							noted = true
						end
					end
				end
			end
			-- an account's row, or (past `keep`) its share of the provider's fold
			local folded, lowest, lowest_text, fold_muted = 0, 101, "", false
			local function one_row(name: string, windows: { Window }, color: string?, rule: boolean)
				if kept < keep then
					kept += 1
					local text, low = account_summary(model, (if several then group.label .. " " else "") .. name, windows, group.id)
					if #windows == 0 then
						for _, detail in details do
							if detail.account == name and detail.kind ~= "plan" then
								-- (its first row's worth: the summary is one row)
								local pieces = wrapped(detail.text, math.max(16, NOTE_GLYPHS - glyph_count(text) - 2))
								text ..= " · " .. pieces[1] .. (if #pieces > 1 then "…" else "")
								break
							end
						end
					end
					local tone = tone_of(low)
					table.insert(rows, {
						text = text,
						color = color or (if tone == "ok" then accent else "var(--oc-win-" .. tone .. ")"),
						rule = rule,
						heading = true,
					})
					return
				end
				folded += 1
				fold_muted = fold_muted or color ~= nil
				for _, window in windows do
					if left_read(window) < lowest then
						lowest, lowest_text = left_read(window), window_short(window.bare or window.label) .. " " .. share_label(model, window)
					end
				end
				if #windows == 0 and lowest_text == "" then lowest_text = "details" end
			end
			-- the group's windows by account (one run, for a provider without accounts)
			local runs: { { name: string?, windows: { Window } } } = {}
			for _, window in group.windows do
				if #runs == 0 or (window.lead and window.account) then
					table.insert(runs, { name = window.account, windows = {} })
				end
				table.insert(runs[#runs].windows, window)
			end
			-- A source may report absolute amounts or an error without any percentage meter. A plan alone only labels
			-- an account's windows.
			for _, detail in details do
				if detail.kind == "plan" then continue end
				local found = false
				for _, run in runs do
					if run.name == detail.account or detail.account == nil then
						found = true
						break
					end
				end
				if not found then table.insert(runs, { name = detail.account, windows = {} }) end
			end
			for r, run in runs do
				if run.name and group.rest == nil and shown >= full then
					one_row(run.name :: string, run.windows, nil, r > 1)
					continue
				end
				if run.name and group.rest == nil then
					shown += 1
				end
				local made = g .. ":" .. tostring(r)
				local part = done[made]
				if part == nil then
					local new: { Row } = {}
					if run.name then
						local heading = (if several then group.label .. " " else "")
							.. ((run.windows[1] and run.windows[1].plan) or run.name :: string)
						table.insert(new, {
							text = heading,
							color = head,
							rule = r > 1,
							heading = true,
							badge = if hover then plan_of(details, run.name) else nil,
							a = accent,
							b = group_color(g, "b"),
						})
					end
					-- what the account can spend: rows after its windows, or in the place of the one that measures the same
					-- money, whose reset they keep
					local wallet = if hover and group.wallets then group.wallets[run.name or ""] else nil
					local function add_wallet(window: Window?)
						local found = wallet
						if found == nil then
							return
						end
						wallet = nil
						for r, row in credits.rows(found :: credits.Wallet, model.used, icons.image(credits.ICON, credits.TINT, 1)) do
							if window and row.share then
								row.going, row.mark = going_on(model, window, 1, row.share, 250, row.b), mark_on(model, window, 1)
							end
							if r == 1 or not compact then
								table.insert(new, row)
							end
						end
						if window and window.reset and not compact then
							table.insert(new, { text = CARD_INDENT .. (if window.ends then "expires in " else "resets in ") .. window.reset, color = "var(--oc-mute)", day = window.day })
						end
						local pace, ahead = pace_text(window and window.pace, window and window.remaining, model.used)
						if pace and not compact then
							table.insert(new, { text = CARD_INDENT .. (pace :: string), color = if ahead then "var(--oc-warn)" else "var(--oc-mute)", kind = "pace" })
						end
					end
					for _, window in run.windows do
						if wallet and wallet.window == string.lower(window.label) then
							add_wallet(window)
							continue
						end
						local tone = tone_of(window.pct)
						local a, b = window_colors(tone, g)
						local right = if window.passed then "reset" else share_label(model, window) .. " " .. share_word(model, window)
						if compact and window.reset and not window.passed then
							right ..= " · " .. (window.reset :: string)
						end
						-- none once its reset has passed: no numbers yet, so no meter, as on the line
						local share = if window.passed then nil else math.clamp(share_of(model, window.pct), 0, 100) / 100
						table.insert(new, {
							text = window_name(window.bare or window.label) .. " window",
							right = right,
							color = "var(--oc-win-" .. tone .. ")",
							share = share,
							a = a,
							b = b,
							lit = accent,
							-- its forecast on the meter, as shares of it (the card's is about 250px wide)
							going = if share then going_on(model, window, 1, share :: number, 250, b) else nil,
							mark = if share then mark_on(model, window, 1) else nil,
						})
						-- what goes under the window (compact: nowhere)
						local under = if compact then {} else new
						local estimates = if hover then estimate_row(details, run.name, window.label) else nil
						if estimates then
							table.insert(under, estimates)
						end
						if window.covers then
							table.insert(under, { text = CARD_INDENT .. (window.covers :: string), color = "var(--oc-mute)" })
						end
						-- the reset, at the time the cache gives (or its countdown counted from when it was written)
						local at = if window.resets_at then clock_of(window.resets_at :: number, window.exact == true) else nil
						if window.passed then
							table.insert(under, {
								text = CARD_INDENT .. "reset" .. (if at then " " .. (at :: string) else "") .. " · waiting for new numbers",
								color = "var(--oc-mute)",
							})
						elseif window.reset then
							local row = (if window.ends then "expires in " else "resets in ") .. (window.reset :: string)
							if at then
								row ..= " · " .. (at :: string)
							end
							table.insert(under, { text = CARD_INDENT .. row, color = "var(--oc-mute)", day = window.day })
						end
						local pace, ahead = pace_text(window.pace, window.remaining, model.used)
						if pace then
							table.insert(under, { text = CARD_INDENT .. (pace :: string), color = if ahead then "var(--oc-warn)" else "var(--oc-mute)", kind = "pace" })
						end
						-- the saved resets with no date (a source may date only some): their count, after any dated ones
						local dated = add_resets(under, window)
						if window.saved and (window.saved :: number) > dated then
							local saved = (window.saved :: number) - dated
							local kind = if is_fable(group.id, window) then "Fable reset" else "saved reset"
							local row = string.format("%d %s%s%s", saved, if dated > 0 then "more " else "", kind, if saved == 1 then "" else "s")
							local expires = if dated == 0 then window.expires else nil
							if expires then
								row ..= " · expires in " .. (expires :: string)
							end
							table.insert(under, {
								text = CARD_INDENT .. row,
								color = if expires then "var(--oc-warn)" else accent,
							})
						end
						add_details(new, run.name, window.label, false)
					end
					add_wallet(nil)
					add_details(new, run.name, nil, r == 1)
					-- An account with no windows and nothing said yet (a source that is stale or reports no limits)
					-- would be a bare heading: it says the first thing its source says about it, as the quota details
					-- do, a note about its state before when it was observed.
					if hover and run.name and #run.windows == 0 and #new == 1 then
						local said: Detail? = nil
						for _, detail in details do
							if detail.account == run.name and detail.kind ~= "plan" and (said == nil or ((said :: Detail).kind == "observed" and detail.kind ~= "observed")) then
								said = detail
							end
						end
						if said then
							local note = said :: Detail
							for i, piece in wrapped(note.text, NOTE_GLYPHS) do
								table.insert(new, {
									text = CARD_INDENT .. piece,
									color = detail_view.color(note.kind),
									kind = if i == 1 then note.kind else nil,
									value = if i == 1 then note.value else nil,
									account_note = true,
								})
							end
						end
					end
					if run.name and hover then
						new[1].bar = #new
					end
					done[made] = new
					part = new
				end
				for _, row in part :: { Row } do
					table.insert(rows, row)
				end
				if run.name then
					runs_rows[group.key .. "/" .. (run.name :: string)] = #(part :: { Row })
				end
			end
			-- the accounts not chosen: `bob · 5H 40% · 7D 17%`
			local rest: { { name: string, windows: { Window } } } = {}
			for _, window in (group.rest or {}) :: { Window } do
				if window.lead or #rest == 0 then
					table.insert(rest, { name = window.account or "", windows = {} })
				end
				table.insert(rest[#rest].windows, window)
			end
			for i, account in rest do
				one_row(account.name, account.windows, "var(--oc-mute)", i == 1)
			end
			if folded > 0 then
				local tone = tone_of(lowest)
				table.insert(rows, {
					text = string.format(
						"%s+%d more account%s · %s %s",
						if several then group.label .. " " else "",
						folded,
						if folded == 1 then "" else "s",
						if model.used then "most used" else "lowest",
						lowest_text
					),
					color = if fold_muted then "var(--oc-mute)" elseif tone == "ok" then accent else "var(--oc-win-" .. tone .. ")",
				})
			end
			if heading_at and hover then
				rows[heading_at :: number].bar = #rows - (heading_at :: number) + 1
			end
		end
		if folded_providers > 0 then
			local tone = tone_of(lowest_left)
			table.insert(rows, {
				text = string.format(
					"+%d more provider%s · %s %s",
					folded_providers,
					if folded_providers == 1 then "" else "s",
					if model.used then "most used" else "lowest",
					lowest_said
				),
				color = if tone == "ok" then "var(--oc-mute)" else "var(--oc-win-" .. tone .. ")",
				rule = true,
			})
		end
		for _, other in model.others do
			if compact and other ~= model.trouble then
				continue
			end
			local pieces: { string } = if fixed == "details" then { other } else wrapped(other, NOTE_GLYPHS + 2)
			for _, piece in pieces do
				table.insert(rows, { text = piece, color = "var(--oc-soft)", account_note = true })
			end
		end
		if fixed ~= "details" and not native then
			table.insert(rows, { text = hint, color = "var(--oc-hint)", rule = true })
		end
		card_runs = runs_rows
		return rows
	end
	-- the accounts that can show in full (a provider that counts as one too), and those that can only get a row (the
	-- ones beside a picked account)
	local accounts, others = 0, 0
	for g, group in model.groups do
		local names: { [string]: boolean } = {}
		for _, window in group.windows do
			if window.account then names[window.account] = true end
		end
		for _, detail in (group.details or {}) :: { Detail } do
			if detail.account then names[detail.account] = true end
		end
		if alone[g] then
			accounts += 1
		elseif group.rest == nil then
			for _ in names do accounts += 1 end
		end
		for i, window in (group.rest or {}) :: { Window } do
			if window.lead or i == 1 then
				others += 1
			end
		end
	end
	local every = accounts + others
	if fixed and not native then
		card_for, card_rows = key, if fixed == "least" then build(0, 0) else build(accounts, every)
		return card_rows
	end
	-- How tall rows are, against the limit: a row each, but in Tern's card (`native`), where a window's row draws its
	-- meter under its share, as tall as about two rows of text, such a row counts as two.
	local function size(list: { Row }): number
		if not native then
			return #list
		end
		local n = 0
		for _, row in list do
			n += if row.share ~= nil then 2 else 1
		end
		return n
	end
	-- every account in full, unless that outgrows the limit: then as many as fit, the first accounts first; with
	-- none in full still too tall, as many summary rows as fit. Fewer of either only shrinks the card, so halve.
	local rows = build(accounts, every)
	if size(rows) > limit then
		rows = build(0, every)
		if size(rows) <= limit then
			local low, high = 1, accounts - 1
			while low <= high do
				local mid = (low + high) // 2
				local trial = build(mid, every)
				if size(trial) <= limit then
					rows, low = trial, mid + 1
				else
					high = mid - 1
				end
			end
		else
			rows = build(0, 0)
			local low, high = 1, every - 1
			while low <= high do
				local mid = (low + high) // 2
				local trial = build(0, mid)
				if size(trial) <= limit then
					rows, low = trial, mid + 1
				else
					high = mid - 1
				end
			end
		end
	end
	card_for = key
	card_rows = rows
	return rows
end

-- The hover card's rows with each provider's logo before its name, while Display's Provider logo part is on, where
-- the card heads it: the title, for a provider alone on the card, else its heading and its accounts' (the rows in
-- its colors). In the provider's color, over CARD_LOGO_CELLS blank cells: a copy of `rows` (card's memo keeps its
-- own).
local CARD_LOGO_CELLS = 3
local function card_logos(rows: { Row }, model: Model, settings: Settings): { Row }
	if not settings.parts.logo then
		return rows
	end
	local images: { [string]: string } = {}
	for g, group in model.groups do
		local logo, _, color = logo_on(settings, group, true)
		local image = if logo then icons.image(logo :: string, color, 1) else nil
		if image then
			images[group_color(g, "a")] = image :: string
		end
	end
	if next(images) == nil then
		return rows
	end
	local out = table.clone(rows)
	local function mark(i: number, image: string)
		local row = table.clone(out[i])
		row.text = string.rep(NBSP, CARD_LOGO_CELLS) .. row.text
		local marks: { { cell: number, kind: string, image: string? } } = { { cell = 0, kind = "logo", image = image } }
		for _, icon in (row.icons or {}) :: { { cell: number, kind: string, image: string? } } do
			table.insert(marks, { cell = icon.cell + CARD_LOGO_CELLS, kind = icon.kind, image = icon.image })
		end
		row.icons = marks
		out[i] = row
	end
	if #model.groups == 1 then
		local image = images[group_color(1, "a")]
		if image and out[1] then
			mark(1, image)
		end
		return out
	end
	for i, row in out do
		local image = if row.heading and row.a then images[row.a :: string] else nil
		if image then
			mark(i, image)
		end
	end
	return out
end

local CARD_CSS = [==[
/* the card: the line's facts spelled out over it, a row each, in a glass panel with a title bar; one gradient,
   row by row, colors the text, and each window's row sits on a meter with a lit tip */
$TARGET {
	content: "$CONTENT";
	$PLACE$FIT
	padding: 5px 12px 9px;
	border-radius: 12px;
	white-space: pre;
	font: 500 11px/18px var(--mono);
	font-variant-numeric: tabular-nums;
	color: transparent;
	background-color: var(--ou-card);
	backdrop-filter: var(--ou-card-filter);
	background-image: $IMAGES;
	background-position: $POSITIONS;
	background-size: $SIZES;
	background-repeat: no-repeat;
	background-origin: $ORIGINS;
	background-clip: $CLIPS;
	box-shadow:
		0 0 0 1px var(--l2),$SHADOWS
		inset 0 1px 0 var(--glass-hi);
	-stencil-vibrancy: none;
	pointer-events: none;
	$MOTION
	--oc-head: var(--ou-t1, var(--t1));
	--oc-win-ok: var(--ou-t1, var(--t1));
	--oc-win-warn: var(--warn);
	--oc-win-bad: var(--bad);
	--oc-mute: var(--ou-t3, var(--t3));
	--oc-soft: var(--ou-t2, var(--t2));
	--oc-warn: var(--warn);
	--oc-track: color-mix(in srgb, var(--ou-t1, var(--t1)) 10%, transparent);
	--oc-hint: var(--ou-hint, light-dark(var(--t3), color-mix(in srgb, var(--t3) 60%, var(--t4))));
}
$CAST$KEYFRAMES]==]

-- The card's drop shadows. Over the line the card is drawn over the hover's copy (it covers the copy where it has
-- come down onto the line), and shadows of its own fell on the copy under it and dimmed the shares there: the
-- hovered target casts one instead, for its capsule and its card as one, behind both.
local CARD_SHADOWS = [==[

		0 22px 44px -18px light-dark(rgba(0, 0, 0, 0.3), rgba(0, 0, 0, 0.85)),
		0 6px 14px -8px light-dark(rgba(0, 0, 0, 0.12), rgba(0, 0, 0, 0.55)),]==]
local CARD_CAST = [==[
$HOST:hover {
	filter: drop-shadow(0 6px 8px light-dark(rgba(0, 0, 0, 0.16), rgba(0, 0, 0, 0.5)));
}
]==]

-- The card's rise and fill. Keyframe names are global, so only the composer's card brings them: the preview's
-- own (its meters) would replace the composer's. The fill's is per sheet (`fill_keyframes`, see `unfocused_sheet`):
-- each card fills its own meters. It fills from empty and then lets go (`backwards`): the sizes are the card's own
-- again. Held (`both`), Tern kept the finished fill's sizes over a new sheet's while the card stayed open, so when
-- the numbers changed under the pointer (rows added, a meter's level) each layer was drawn at its old place's
-- size: bands across the card, icons blown up, a bar left at its old level.
local fill_keyframes = "omp-usage-fill"
local CARD_KEYFRAMES = [==[
@keyframes omp-usage-card {
	from { opacity: 0; transform: translateY(5px) scale(0.97); }
	to { opacity: 1; transform: none; }
}
@keyframes $FILL {
	from { background-size: $FROM_SIZES; }
	to { background-size: $SIZES; }
}
]==]

-- How many of its glyphs (11px mono: 6.6px each) the card's longest row takes, a window's share or a heading's plan
-- at its right end included; and the card's width in px with its 12px of padding either side.
local CARD_GLYPH = 6.6
local function card_glyphs(rows: { Row }): number
	local width = 28
	for _, row in rows do
		local n = cells(row.text)
		if row.right then
			n += 4 + cells(row.right :: string)
		end
		if row.badge then
			n += 4 + cells(row.badge :: string)
		end
		if row.day then
			n += 2 + cells(row.day :: string)
		end
		-- (whole glyphs: the rows are padded out to it with spaces)
		width = math.max(width, math.ceil(n))
	end
	return width
end

local function card_px(rows: { Row }): number
	return card_glyphs(rows) * CARD_GLYPH + 24
end

-- The card's sheet for its rows. By default it is the hover target's `::after` over the line, rising into place
-- after a beat, from its left end (`side`, Display's Align: from its right end over a line at the composer's right,
-- from its middle over a centered one); `target` (the settings panel's preview) draws the same card, still, on
-- another element.
-- Over the line the card is never wider than its pane has room for: at most CARD_PASS past the target's far end
-- (`host_px`: the target's width while the pane has room, see `host_width`), and in a pane narrower than that its
-- text shrinks to fit, every row alike (`text-fit`), instead of running out of the pane; so it does in a narrow
-- settings panel. What is drawn over the text (a plan's pill, the estimates' icons) is placed as a share of the row,
-- so it stays on its glyphs then.
local function card_css(rows: { Row }, target: string?, side: string?, host_px: number?): string
	local GLYPH_W = CARD_GLYPH
	-- the estimate icons' colors (tokens, API-equivalent value)
	local TOKENS_ICON, COST_ICON = "light-dark(#4f5bd5, #8b95ff)", "var(--ok)"
	local width = card_glyphs(rows)
	-- a layer `w` px wide, its middle `dx` px from cell `cell` of the row: a background-position percentage places
	-- the layer's own share of the slack, which the px part makes up for
	local function across(cell: number, w: number, dx: number): string
		local share = cell / width
		return string.format("calc(%s%% + %spx)", num(share * 100, 4), num(share * w - w / 2 + dx, 3))
	end
	-- how wide the card may be: in the panel its box, over the line its target's width and CARD_PASS (but a short
	-- line's target says nothing of its pane's room)
	local cap = "100%"
	if target == nil then
		cap ..= " + " .. num(CARD_PASS) .. "px"
		local host = host_px or 0
		if host > 0 and hugs(host, card_px(rows)) then
			-- its target is as wide as its short or wrapped line, not as its pane's room: no cap
			cap ..= string.format(" + clamp(0px, calc((0.5px - max(100%% - %spx, %spx - 100%%)) * 100000), 100000px)", num(host), num(host))
		end
	end
	local fit = "\n\tmax-width: calc(" .. cap .. ");\n\toverflow: hidden;\n\ttext-fit: shrink consistent;"
	local lines: { string } = {}
	local paint: { string } = {}
	-- Tern draws one text-clipped layer. The remaining layers are the compact meters, pills, icons and title band.
	local images: { string } = { "" }
	local positions: { string } = { "0 0" }
	local sizes: { string } = { "100% 100%" }
	local from_sizes: { string } = { "100% 100%" }
	local origins: { string } = { "content-box" }
	local clips: { string } = { "text" }
	local function layer(image: string, position: string, size: string, from: string, origin: string)
		table.insert(images, image)
		table.insert(positions, position)
		table.insert(sizes, size)
		table.insert(from_sizes, from)
		table.insert(origins, origin)
		table.insert(clips, "padding-box")
	end
	for i, row in rows do
		local y = (i - 1) * CARD_ROW
		local text = row.text
		if row.right then
			local right = row.right :: string
			text ..= string.rep(" ", math.floor(width - cells(row.text) - cells(right))) .. right
		end
		if row.badge then
			local badge = row.badge :: string
			text ..= string.rep(" ", math.floor(width - cells(row.text) - cells(badge) - 1)) .. badge .. " "
		end
		if row.day then
			local day = row.day :: string
			text ..= string.rep(" ", math.floor(width - cells(row.text) - cells(day))) .. day
		end
		if row.share then
			local a = row.a or "var(--accent)"
			local b = row.b or a
			local share = row.share :: number
			local meter = y + CARD_ROW - 1
			-- its forecast (see details.luau's Going), as the line's bars draw it: with shares left the fill is
			-- strong only up to what stays at the reset
			local going = row.going
			local kept = if going and not going.over then going.from else share
			-- where its time stands: a line across the meter, 2px past it on either side (3 would touch the text)
			if row.mark then
				local at = row.mark :: number
				layer(
					string.format("linear-gradient(%s, %s)", solid("var(--oc-head)"), solid("var(--oc-head)")),
					string.format("calc(%s%% + %spx) %spx", num(at * 100), num(at * 2 - 1), num(meter - 2)),
					"2px 6px",
					"2px 6px",
					"content-box"
				)
			end
			-- a background-position percentage places the layer's own share of the slack: this centers the tip on it
			layer(
				tip_image(b, "70%"),
				string.format(
					"calc(%s%% + %spx) %spx",
					num(share * 100),
					num(share * TIP_W - TIP_W / 2),
					num(meter - 2)
				),
				string.format("%spx %spx", num(TIP_W), num(TIP_H)),
				string.format("%spx %spx", num(TIP_W), num(TIP_H)),
				"content-box"
			)
			-- What goes by the reset, paler, over the track. (A layer as wide as that share of the meter: the
			-- percentage places its own share of the rest.)
			if going then
				local wide = going.to - going.from
				local size = string.format("calc(100%% * %s) 2px", num(wide, 4))
				layer(
					string.format("linear-gradient(%s, %s)", faded(going.ink, going.pale), faded(going.ink, going.pale)),
					string.format("%s%% %spx", num(if wide < 1 then going.from / (1 - wide) * 100 else 0, 3), num(meter)),
					size,
					if going.from > 0 then size else "0px 2px",
					"content-box"
				)
			end
			layer(
				string.format("linear-gradient(90deg, %s, %s)", faded(a, if going then SOLID else 40), solid(b)),
				string.format("0 %spx", num(meter)),
				string.format("calc(100%% * %s) 2px", num(kept, 4)),
				"0px 2px",
				"content-box"
			)
			layer(
				string.format("linear-gradient(%s, %s)", solid("var(--oc-track)"), solid("var(--oc-track)")),
				string.format("0 %spx", num(meter)),
				"100% 2px",
				"100% 2px",
				"content-box"
			)
		end
		-- a heading's bar: 2px in its provider's colors down the left margin, beside its rows, fading out at the end
		if row.bar and row.a then
			local a = row.a :: string
			local b = row.b or a
			local size = string.format("2px %spx", num((row.bar :: number) * CARD_ROW - 8))
			layer(
				string.format("linear-gradient(180deg, %s, %s 70%%, %s)", solid(a), solid(b), faded(b, 0)),
				string.format("-7px %spx", num(y + 4)),
				size,
				size,
				"content-box"
			)
		end
		if row.rule then
			layer(
				string.format("linear-gradient(90deg, %s, %s)", solid("var(--l2)"), faded("var(--l2)", 0)),
				string.format("0 %spx", num(y + 1)),
				"100% 1px",
				"100% 1px",
				"content-box"
			)
		end
		-- the plan pill: the badge's text and a cell either side, ringed in gold with a glow, around the row's last
		-- cells (the text's last cell ends at the right edge)
		if row.badge then
			local cells = glyph_count(row.badge :: string) + 2
			local r = 7
			-- (a whole number of pixels between its round ends, so that the pieces land on the same ones: a fraction left
			-- a gap in the ring. The right end stays where the text ends)
			local inner = math.ceil(cells * GLYPH_W - 2 * r)
			local shift = (cells * GLYPH_W - inner) / 2 - r
			local top = y + 2
			local function at(part: number, dx: number, down: number): string
				return across(width - cells / 2, part, dx + shift) .. " " .. num(top + down) .. "px"
			end
			local edge = string.format("linear-gradient(90deg, %s, %s)", faded(PLAN_A, 80), faded(PLAN_B, 80))
			local rim = string.format("%spx 1px", num(inner))
			layer(edge, at(inner, 0, 0), rim, rim, "content-box")
			layer(edge, at(inner, 0, 2 * r - 1), rim, rim, "content-box")
			for _, cap in { { color = PLAN_A, side = "100%", dx = -(inner + r) / 2 }, { color = PLAN_B, side = "0%", dx = (inner + r) / 2 } } do
				local half = string.format("%spx %spx", num(r), num(2 * r))
				layer(
					string.format(
						"radial-gradient(%spx %spx at %s 50%%, %s 0%%, %s 76%%, %s 84%%, %s 94%%, %s 100%%)",
						num(r), num(r), cap.side,
						faded(cap.color, 30), faded(cap.color, 30), faded(cap.color, 80), faded(cap.color, 80), faded(cap.color, 0)
					),
					at(r, cap.dx, 0), half, half, "content-box"
				)
			end
			local body = string.format("%spx %spx", num(inner), num(2 * r))
			layer(string.format("linear-gradient(90deg, %s, %s)", faded(PLAN_A, 30), faded(PLAN_B, 30)), at(inner, 0, 0), body, body, "content-box")
			local lit = inner + 2 * r + 16
			local glow = string.format("%spx %spx", num(lit), num(2 * r + 14))
			layer(string.format("radial-gradient(closest-side, %s, %s)", faded(PLAN_A, 22), faded(PLAN_A, 0)), at(lit, 0, -7), glow, glow, "content-box")
		end
		-- an estimate's icon: a tinted disc ringed in its color over the icon's middle cell; the tokens icon
		-- draws its lines in the text's color (the cost icon's `$` is a glyph of the row)
		for _, icon in (row.icons or {}) :: { { cell: number, kind: string, image: string? } } do
			local cy = y + CARD_ROW / 2
			if icon.kind == "logo" then
				-- a provider's logo, 10px square over its blank cells (see `card_logos`): 2px in from the text's edge
				-- and clear of the row above, so it doesn't crowd the provider's bar or the title band
				layer(icon.image :: string, across(icon.cell + 1, 10, 2) .. " " .. num(cy - 5) .. "px", "10px 10px", "10px 10px", "content-box")
				continue
			end
			local color = if icon.kind == "tokens" then TOKENS_ICON else COST_ICON
			local mid = icon.cell + 1.5
			if icon.kind == "tokens" then
				for k, length in { 5, 5, 3 } do
					local size = string.format("%spx 1px", num(length))
					layer(
						string.format("linear-gradient(%s, %s)", solid("var(--oc-head)"), solid("var(--oc-head)")),
						across(mid, length, length / 2 - 2.5) .. " " .. num(cy + (k - 2) * 2.5 - 0.5) .. "px",
						size, size, "content-box"
					)
				end
			end
			layer(
				string.format(
					"radial-gradient(closest-side, %s 0%%, %s 72%%, %s 80%%, %s 92%%, %s 100%%)",
					faded(color, 22), faded(color, 22), solid(color), solid(color), faded(color, 0)
				),
				across(mid, 13, 0) .. " " .. num(cy - 6.5) .. "px",
				"13px 13px", "13px 13px", "content-box"
			)
		end
		table.insert(lines, string.sub(css_string(text), 2, -2))
		table.insert(paint, string.format("%s %spx %spx", solid(row.color), num(y), num(y + CARD_ROW)))
	end
	images[1] = "linear-gradient(180deg, " .. table.concat(paint, ", ") .. ")"
	-- the title bar: a lighter band down to a hairline under the title, and a glow of the provider's color (with
	-- several, the theme accent) from its corner
	local band = string.format("%spx", num(5 + CARD_ROW - 1))
	layer(
		string.format("linear-gradient(90deg, %s, %s)", solid("var(--l3)"), solid("var(--l1)")),
		"0 " .. band,
		"100% 1px",
		"100% 1px",
		"padding-box"
	)
	layer(
		string.format("linear-gradient(%s, %s)", solid("var(--l1)"), solid("var(--l1)")),
		"0 0",
		"100% " .. band,
		"100% " .. band,
		"padding-box"
	)
	layer(
		string.format("radial-gradient(130%% 150%% at 0%% 0%%, %s, transparent 60%%)", faded("var(--ou-glow)", 14)),
		"0 0",
		"100% 100%",
		"100% 100%",
		"padding-box"
	)
	local sizes_css = table.concat(sizes, ", ")
	return fill(CARD_CSS, {
		TARGET = target or host(nil) .. ":hover::after",
		PLACE = if target
			then "display: block;"
			else card_place(card_height(rows), side, "calc(50% - min(" .. num(card_px(rows)) .. "px, calc(" .. cap .. ")) / 2)"),
		SHADOWS = if target then CARD_SHADOWS else "",
		CAST = if target then "" else fill(CARD_CAST, { HOST = host(nil) }),
		FIT = fit,
		MOTION = if target
			then ""
			else "transform-origin: "
				.. (if side == "right" then "calc(100% - 16px)" elseif side == "center" then "50%" else "16px")
				.. " 100%;\n\t/* after a beat: it rises into place and its meters fill */\n\tanimation:\n\t\tomp-usage-card 0.28s var(--out) 0.35s both,\n\t\t"
				.. fill_keyframes
				.. " 0.7s var(--out) 0.4s backwards;",
		KEYFRAMES = if target then "" else fill(CARD_KEYFRAMES, { FILL = fill_keyframes, FROM_SIZES = table.concat(from_sizes, ", "), SIZES = sizes_css }),
		CONTENT = table.concat(lines, "\\A "),
		IMAGES = table.concat(images, ", "),
		POSITIONS = table.concat(positions, ", "),
		SIZES = sizes_css,
		ORIGINS = table.concat(origins, ", "),
		CLIPS = table.concat(clips, ", "),
	})
end

-- Filled per sheet (sheet), so it follows the line's pane as the rest of the line does. With Display's Motion
-- Reduced it holds the line still whatever Tern says; with Full, while Tern's Reduce Motion is on, where Tern still
-- says so (`.sf-still` on the regions, the media query: Tern 0.9.40 does neither).
local STILL_CSS = [==[
/* Reduce Motion: no fades, no rise, no fill, no change sweep; the card still waits its beat, then
   shows at once */
$HOST_STILL,
$HOST_STILL::before {
	transition: none;
}
$HOST_STILL:hover::after {
	animation: omp-usage-card-still 0s 0.35s both !important;
}
$METER_STILL::before,
$METER_STILL::after {
	animation: none !important;
}
@media (prefers-reduced-motion: reduce) {
	$HOST,
	$HOST::before {
		transition: none;
	}
	$HOST:hover::after {
		animation: omp-usage-card-still 0s 0.35s both !important;
	}
	$METER::before,
	$METER::after {
		animation: none !important;
	}
}
@keyframes omp-usage-card-still {
	from { opacity: 0; }
	to { opacity: 1; }
}
]==]

-- A line without bars (Dial, Ring, Compact, the bar switched off) prints again and has no comets to run.
local PULSE_CSS = [==[
/* the change: the line prints again, left to right, while a comet runs each changed bar to its new level,
   flares and settles into its tip */
$METER::before {
	-stencil-text-effect: reveal;
	-stencil-text-offset: 0 3px;
	-stencil-text-blur: 2px;
	-stencil-text-stagger: 0.008;
	animation: $REVEAL 700ms var(--out) 1 both;
}
@keyframes $REVEAL {
	from { -stencil-progress: 0; }
	to { -stencil-progress: 1; }
}
$COMETS]==]

local COMETS_CSS = [==[
$METER::after {
	animation: $RUN $DURATION linear 1 both;$CLIP
}
@keyframes $RUN {
$FRAMES
}
]==]

local function eased(u: number): number
	return if u < 0.5 then 4 * u * u * u else 1 - ((2 - 2 * u) ^ 3) / 2
end

-- The comets, as keyframes over the tips' layers (a head and a trail per bar; a bar that didn't move keeps its
-- tip; what doesn't move stays under them): the head appears at the bar's start, runs to the share, flares and
-- shrinks into the tip, the trail behind it; in the bar's color when quota went down, `--ok` when it came back.
-- Blocks have no tip: the head shrinks to nothing where the fill ends, into the light that block has at rest.
local function pulse_css(top: Line, p: Pulse): string
	-- (a block that folds is drawn with the blocks it folds to, whose bars run too: see `line_css`)
	local line = top.folds or top
	local frames: { string } = {}
	local still = rest_layers(line)
	-- (Blocks' bars are among what doesn't move: the comets go over them, after the layer's text)
	local over = if line.bars[1] and line.bars[1].blocks then (if line.short or line.ghosts then 2 else 1) else nil
	for _, at in RUN_STOPS do
		local images: { string } = table.clone(still.images)
		local positions: { string } = table.clone(still.positions)
		local sizes: { string } = table.clone(still.sizes)
		for _, bar in line.bars do
			local y = bar.row * LINE_ROW + BAR_Y
			local from = bar.at * GLYPH
			local to, tip_w = tip_x(bar)
			local tip_h = if tip_w > 0 then TIP_H else 0
			-- (old numbers' tips stay as faint as they rest)
			local x, w, h, trail, ink, strength = to, tip_w, tip_h, 0, bar.b, if bar.dim then 27 else 55
			local way = p.moved[bar.key]
			if way then
				local u = if at <= RUN_SET then 0 elseif at >= RUN_ARRIVE then 1 else (at - RUN_SET) / (RUN_ARRIVE - RUN_SET)
				-- (the head is wide: it lands 4px inside a full bar, clear of the share after it, and settles onto the tip)
				local land = math.min(to, (bar.at + bar.glyphs) * GLYPH - 4)
				x = from + (land - from) * eased(u)
				if at <= RUN_SET then
					w, h = HEAD_W * at / RUN_SET, HEAD_H * at / RUN_SET
				elseif at <= RUN_ARRIVE then
					w, h = HEAD_W, HEAD_H
				elseif at <= RUN_FLARE then
					local k = 1 + 0.3 * (at - RUN_ARRIVE) / (RUN_FLARE - RUN_ARRIVE)
					w, h = HEAD_W * k, HEAD_H * k
				else
					local k = (at - RUN_FLARE) / (1 - RUN_FLARE)
					x = land + (to - land) * k
					w = HEAD_W * 1.3 + (tip_w - HEAD_W * 1.3) * k
					h = HEAD_H * 1.3 + (tip_h - HEAD_H * 1.3) * k
				end
				trail = math.min(TRAIL_W, x - from)
				if at > RUN_ARRIVE then
					trail *= math.max(0, 1 - (at - RUN_ARRIVE) / (RUN_FLARE - RUN_ARRIVE))
				end
				ink = if at < 0.9 and way == "up" then PULSE_UP else bar.b
				strength = 80
			end
			local k = over or #images + 1
			table.insert(images, k, tip_image(ink, strength .. "%"))
			table.insert(images, k + 1, trail_image(ink))
			table.insert(positions, k, string.format("%spx %spx", num(x - w / 2), num(y - h / 2)))
			table.insert(positions, k + 1, string.format("%spx %spx", num(x - trail), num(y - TRAIL_H / 2)))
			table.insert(sizes, k, string.format("%s %spx", fits(line, bar.ends, w), num(h)))
			table.insert(sizes, k + 1, string.format("%s %spx", fits(line, bar.ends, trail), num(TRAIL_H)))
		end
		table.insert(
			frames,
			string.format(
				"\t%s%% { background-image: %s; background-position: %s; background-size: %s; }",
				num(at * 100),
				table.concat(images, ", "),
				table.concat(positions, ", "),
				table.concat(sizes, ", ")
			)
		)
	end
	return fill(PULSE_CSS, {
		METER = meter(),
		REVEAL = "omp-usage-reveal-" .. tostring(p.seq), -- a new name per change restarts the animation
		COMETS = if #line.bars > 0
			then fill(COMETS_CSS, {
				METER = meter(),
				RUN = "omp-usage-run-" .. tostring(p.seq),
				DURATION = tostring(PULSE_MS) .. "ms",
				-- (a narrow pane's copy, or a stacked line's repeats, is this layer's text: its paint stays the one layer
				-- clipped to it)
				CLIP = if line.short or line.ghosts then "\n\tbackground-clip: " .. text_layer_clips(#still.images + 2 * #line.bars) .. ";" else "",
				FRAMES = table.concat(frames, "\n"),
			})
			else "",
	})
end

local function sheet(model: Model, settings: Settings, p: Pulse?, hint: string): string
	local line = line_of(model, settings)
	-- nothing to draw (no usage, and no other status, or none the line shows)
	if line.text == "" then
		return ""
	end
	local reduced = settings.motion == "reduced"
	local still = fill(STILL_CSS, {
		HOST = host(nil),
		HOST_STILL = host(if reduced then nil else ".sf-still"),
		METER = meter(),
		METER_STILL = meter(if reduced then nil else ".sf-still"),
	})
	local rows = card_logos(card(model, hint, settings.card_rows), model, settings)
	local card_w = card_px(rows)
	local css = line_css(line, model, settings, card_w) .. card_css(rows, nil, settings.align, hug_width(line, card_w)) .. still
	-- Only while it runs: a sheet rewritten later (a countdown tick) must not replay it.
	if p and not reduced and tern.now() < p.until_ms then
		css ..= pulse_css(line, p)
	end
	return css
end

-- The line in the unfocused agent panes (Tern folds an unfocused omp composer to one row and keeps its context bar
-- over it), in a sheet of its own: `model`, the one line all of them show (window.luau's `refresh` passes nil when
-- they would show different ones: a pane can't be told apart in CSS), drawn as the focused pane's is, without a
-- change's comets. The card's memo is the focused line's, and stays so.
local UNFOCUSED_PANE = ".tn-pane.agent:not(.on)"
local UNFOCUSED_SHEET = "usage-unfocused"
local unfocused_css = ""
local function unfocused_sheet(model: Model?, settings: Settings?, hint: string)
	local css = ""
	if model and settings then
		local pane, memo, runs = line_pane, { card_for, card_rows }, card_runs
		-- its room only over the other panes (their line's rows may differ), and its card's fill its own
		line_pane, room_scope, fill_keyframes = UNFOCUSED_PANE, UNFOCUSED_PANE, "omp-usage-fill-other"
		local ok, drawn = pcall(sheet, model :: Model, settings :: Settings, nil, hint)
		line_pane, card_for, card_rows, card_runs = pane, memo[1] :: string?, memo[2] :: { Row }, runs
		room_scope, fill_keyframes = nil, "omp-usage-fill"
		if not ok then
			error(drawn, 0)
		end
		css = drawn
	end
	if css ~= unfocused_css then
		unfocused_css = css
		tern.css(UNFOCUSED_SHEET, css)
	end
end

-- Hides the status facts the line redraws from the focused pane's bar (or, `scope`, other panes'), by their exact
-- ids: `hook-N` numbers depend on which statuses a session has set, so another pane's `hook-1` may be another
-- extension's. (Not where there is no line: NOT_COMPACT.)
local function hide_css(ids: { string }, scope: string?): string
	if #ids == 0 then
		return ""
	end
	local selectors: { string } = {}
	for _, id in ids do
		table.insert(selectors, (scope or line_pane) .. " [data-role='omp.composer.bar'] [data-id=" .. css_string(id) .. "]" .. NOT_COMPACT)
	end
	return table.concat(selectors, ",\n") .. " {\n\tdisplay: none !important;\n}\n"
end

local function install(css: string)
	if css ~= last_css then
		last_css = css
		tern.css(SHEET, css)
	end
end

-- The extension's usage status in every agent pane's bar, not only the focused one's: hidden wherever the line
-- reads that pane's numbers from the cache (see data.luau's `facts_pass`), checked every few seconds, in a sheet
-- of its own. A surface that can't be read keeps the last answer. A pass reads panes for FACTS_SLICE_MS a call, well
-- inside a timer's 50 ms, and goes on FACTS_GAP_MS later until every pane is read.
local FACTS_SHEET = "usage-facts"
local FACTS_POLL_MS = 5000
local FACTS_SLICE_MS = 20
local FACTS_GAP_MS = 100
local facts_css: string? = nil
local facts_pass: data.FactsPass? = nil
local function sync_facts(cx: WindowCx?)
	-- the next call first, so a call cut off still keeps the poll going
	local next_call = tern.timer(FACTS_POLL_MS, sync_facts)
	if cx == nil then
		return
	end
	local pass = facts_pass or data.facts_pass(cx :: WindowCx)
	if pass == nil then
		return
	end
	facts_pass = pass
	local ids = data.facts_step(cx :: WindowCx, pass, data.load_settings(), data.read_cache(now_ms()), tern.now() + FACTS_SLICE_MS)
	if ids == nil then
		-- (the gap's timer first: a call cut off between the two still leaves one)
		tern.timer(FACTS_GAP_MS, sync_facts)
		next_call:cancel()
		return
	end
	facts_pass = nil
	if ids == false then
		return
	end
	local css = hide_css(ids :: { string }, ".tn-pane.agent")
	if css ~= facts_css then
		facts_css = css
		tern.css(FACTS_SHEET, css)
	end
end
tern.timer(FACTS_POLL_MS, sync_facts)


-- The pane the line is drawn in (see `line_pane`), as window.luau's `refresh` reads and sets it.
local function current_line_pane(): string
	return line_pane
end

local function set_line_pane(scope: string)
	line_pane = scope
end

-- The settings panel's action (the `panel` command) and its default shortcut; the quota details' action.
local PANEL_ACTION = "plugin." .. tern.plugin.id .. ".panel"
-- (Tern 0.9.53 took Ctrl+Alt+U, the panel's shortcut before 0.12.6, for its Peek next waiting.)
local PANEL_KEYS = "ctrl+alt+o"
local DETAILS_ACTION = "plugin." .. tern.plugin.id .. ".details"

-- A chord as the keymap spells it (`ctrl+alt+o`) for people (`Ctrl+Alt+O`); a sequence's steps are spaced.
local function chord_label(chord: string): string
	local steps: { string } = {}
	for step in string.gmatch(chord, "[^>]+") do
		local keys: { string } = {}
		for key in string.gmatch(step, "[^+]+") do
			table.insert(keys, string.upper(string.sub(key, 1, 1)) .. string.sub(key, 2))
		end
		table.insert(steps, table.concat(keys, "+"))
	end
	return table.concat(steps, " ")
end

-- The panel's and the details' shortcuts as the keymap has them now (the user may rebind or unbind them): the
-- shortest chord bound to each, read at most every 30s (every 2s while the panel has none: the keymap takes the
-- plugin's binds a moment after a reload). `cx.actions:describe` doesn't know plugin commands, so they come from
-- the chords. `shortcut` returns the panel's; the same read leaves the details' in `details_keys`.
local SHORTCUT_TTL_MS = 30000
local SHORTCUT_RETRY_MS = 2000
local shortcut_text: string? = nil
local shortcut_read_at: number? = nil
local details_keys: string? = nil

local function shortcut(cx: WindowCx): string?
	local now = tern.now()
	local ttl = if shortcut_text then SHORTCUT_TTL_MS else SHORTCUT_RETRY_MS
	if shortcut_read_at == nil or now - (shortcut_read_at :: number) >= ttl then
		shortcut_read_at = now
		local ok, keymap = pcall(function(): any
			return cx.actions:keys()
		end)
		local best: { [string]: string } = {}
		if ok and type(keymap) == "table" then
			for chord, actions in keymap do
				if type(chord) == "string" and type(actions) == "table" then
					for _, action in { PANEL_ACTION, DETAILS_ACTION } do
						local had = best[action]
						if table.find(actions, action) and (had == nil or #chord < #had or (#chord == #had and chord < had)) then
							best[action] = chord
						end
					end
				end
			end
		end
		shortcut_text = if best[PANEL_ACTION] then chord_label(best[PANEL_ACTION]) else nil
		details_keys = if best[DETAILS_ACTION] then chord_label(best[DETAILS_ACTION]) else nil
	end
	return shortcut_text
end

-- The card's last row: how to open the details and the settings (the line itself takes no clicks).
local function settings_hint(keys: string?): string
	local parts: { string } = {}
	if details_keys then
		table.insert(parts, "details " .. details_keys)
	end
	if keys then
		table.insert(parts, "settings " .. keys)
	end
	return if #parts > 0 then table.concat(parts, " · ") else "details & settings · omp Usage in the palette"
end

-- The details' shortcut, as `shortcut` last read it.
local function details_shortcut(): string?
	return details_keys
end

return {
	PULSE_MS = PULSE_MS,
	CARD_ROW = CARD_ROW,
	card_memo = card_memo,
	set_card_memo = set_card_memo,
	last_card_runs = last_card_runs,
	fill = fill,
	line_of = line_of,
	reserve = reserve,
	line_paint = line_paint,
	line_height = line_height,
	ghost_content = ghost_content,
	tips = tips,
	mask_css = mask_css,
	FOCUSED_PANE = FOCUSED_PANE,
	line_pane = current_line_pane,
	set_line_pane = set_line_pane,
	palette_css = palette_css,
	logo_rules = logo_rules,
	card_logos = card_logos,
	backdrop_css = backdrop_css,
	card = card,
	card_css = card_css,
	sheet = sheet,
	unfocused_sheet = unfocused_sheet,
	UNFOCUSED_PANE = UNFOCUSED_PANE,
	BARE_DOCK = BARE_DOCK,
	NOT_COMPACT = NOT_COMPACT,
	ON_METER = ON_METER,
	hide_css = hide_css,
	install = install,
	PANEL_KEYS = PANEL_KEYS,
	PANEL_ACTION = PANEL_ACTION,
	DETAILS_ACTION = DETAILS_ACTION,
	shortcut = shortcut,
	settings_hint = settings_hint,
	details_shortcut = details_shortcut,
}
