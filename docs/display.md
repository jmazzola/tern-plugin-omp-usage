# Display

**Display** in the panel changes how the line looks and where it sits (from the palette: **Line style…**, **Line
position…**, **Line alignment…**, **What the line shows…**, **Shares…** and **Motion…** under **omp Usage:
Settings…**). Until you pick something there, the line is drawn as it always was.

## Style

How each window is drawn. Top to bottom, Instrument, Blocks, Ring and Compact:

<img src="images/display-styles.png" alt="The same usage line in the four styles, one under the other, each above the composer's context bar: Instrument with slim bars and lit tips, Blocks with rows of filled and empty blocks, Ring with a small dial before each window, and Compact with text only" width="748">

| Style | A window reads |
| --- | --- |
| **Instrument** (default) | `7D ━━━━━━━━ 40% left`: a slim bar filled to the share, with a lit tip |
| **Blocks** | `7D ▰▰▰▱▱▱▱▱ 40% left`: eight blocks (six with several providers on the line), filled one by one. One stays filled while anything is left |
| **Ring** | `◑ 7D 40% left`: a dial before the window, in quarter steps (`○ ◔ ◑ ◕ ●`), whichever is nearest |
| **Compact** | `7D 40%`: text only, without the bar or the word `left`. With Shares on Used it keeps the word (`7D 60% used`), so a bare share always means what's left |

Colors, warnings (amber at 25% left, red at 10%) and fading work the same in every style. When a share changes, the
comets run on Instrument's and Blocks' bars; Ring and Compact print the line again without them.

## Position

- **Above the bar** (default): over the context bar, where it has always been (in Spine, just under it).
- **Under the bar**: in the composer, over the input, in every chat style. The input moves down a line to make
  room (in Console, inside its box), in every omp pane, so nothing jumps when focus moves. While Tern's agents tray
  is open, the context bar moves up above the tray, but the line stays in the composer, where it is without one.
- **Stacked**: a block over the end of the chat, with a row per window and the columns lined up. It shows up to 4
  rows; with more, the last row sums up the rest (`+2 more · lowest 7D 58%`).

<img src="images/display-stacked.png" alt="Stacked, at the composer's right edge: a block of three rows over the end of a chat, Claude's weekly window, its Fable weekly window in amber at 18% left with Claude repeated faintly before it, and Codex's weekly window, each with its bar, share, countdown and saved resets in lined-up columns" width="748">

A provider with several windows is named on its first row and repeated, faintly, on the others, so every row starts
at the same column (an account, too). A stacked row takes one color (its window's warning tone), so the provider's
colors go to the bars. Whatever omp shows right above the composer (its working status, a progress row, an
extension's widget) moves up to stay clear of the block, so only the chat itself scrolls under it. In a pane
narrower than its longest row, the rows are cut off at the right (see [Troubleshooting](troubleshooting.md)).

Above and Under the bar keep to one line. In a pane too narrow for it, the windows that don't fit are left out
whole, and three dots after the last one that fits say there are more (the card has them all). A pane too narrow
even for the first window's share gets a shorter line instead: the shares alone, without bars, countdowns or
names (`5H 62% · 7D 41% +1…`), so a share is the last thing a narrow pane loses.

The hover card never leaves its pane: where the pane has less room than the card needs, the card's text shrinks to
fit. A source's long note (a stale Keeper snapshot, a failed refresh) takes as many rows of the card as it needs.

## Align

Where the line sits across the composer, in every position: **Left**, **Center** or **Right**. Until you pick one,
a single line starts at the left and a stacked block sits at the right (or where 0.9's **Stacked at** put it). The
hover card opens from the same side, or from the middle. A line wider than its pane fills it from the left, as it
always did.

<img src="images/display-align.png" alt="The usage line above the composer's context bar twice, centered over the composer, then at its right edge: Claude's weekly window at 98% left with a saved reset and its Fable weekly window at 98% left, on its strip of glass" width="748">

## On the line

Switch any part of the line on or off: **Provider logo** (off by default), **Provider**, **Window** (`5H`, `7D`),
**Bar**, **Share** (`40%`), **Countdown**, **Saved resets** (`+1`), **Plan** and **Other statuses**.

- **Provider logo** puts the provider's logo before its name, in the provider's color, the one its name has. Switch
  **Provider** off for the logo alone. A provider without a logo keeps its name, and an account or an external
  source keeps what follows it (the logo, then `alice` or `@dashboard`). Logos come from LobeHub's
  [lobe-icons](https://github.com/lobehub/lobe-icons) (MIT): Claude, OpenAI (also for Codex), Gemini, Antigravity,
  Kimi, MiniMax, Qwen, Grok, Copilot, Cursor, Devin, Z.ai, Muse (Meta's) and OpenCode Go.

  <img src="images/line-logos.png" alt="The usage line twice with All providers: on top, Provider logo and Provider on, Claude's clay starburst logo before Claude and its weekly window at 88% left with a saved reset and its Fable weekly window at 87% left, then OpenAI's blue logo before Codex and its weekly window at 100% left with two saved resets; below, Provider off, the same line with the logos alone" width="748">

- A window always keeps its bar or its share: the last of the two can't be switched off. Compact has no bar, so
  there it's the share.
- **Plan** is off until you turn it on. It puts each account's plan after its provider or account as a gold pill,
  like the card's.
- With **Other statuses** off, what omp's other extensions set stays in omp's own bar instead of moving up to the
  line.
- omp's own usage segment (part of omp's `full` and `nerd` status line presets since 19.4.1) says what the line
  does, so it leaves omp's bar while the line shows numbers, whatever **Other statuses** says. When the line has
  none to show, it's back.

The card and the quota details show everything either way. With **Provider logo** on, the card puts each
provider's logo before its name too; the quota details always do.

## Shares

**Left** (default) says what's left of each window (`40% left`), **Used** what's gone (`60% used`): on the line, in
the card and in the quota details, and bars and dials fill to match. Used is always 100 minus what Left would show,
so the two add up: `>99% used` where Left reads `<1%`, and `100% used` at `0% left`. Warning colors, alerts and the
widget bar still go by what's left.

## Motion

**Full** (default): when a share changes, the line prints again while comets run its bars to their new levels, and
the capsule and the card fade and rise into place. **Reduced**: all of that shows at once, nothing moves. Tern 0.9.40
stopped telling plugins when its own Reduce Motion is on, so this is the setting to use; where a Tern still says so,
Full follows it.
