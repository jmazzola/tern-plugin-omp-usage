# Display

**Display**, on the panel's **Line** tab, changes how the line looks and where it sits (from the palette: **Line
style…**, **Line position…**, **Line alignment…**, **What the line shows…**, **Shares…**, **Credits…** and **Motion…**
under **omp Usage: Settings…**). Until you pick something there, you get the line as
[The line and its card](the-line.md) shows it.

## Style

How each window is drawn. Top to bottom, Instrument, Blocks (Slanted, then Vertical), Dial, Ring and Compact:

<img src="images/display-styles.png" alt="The same usage line in the five styles, one under the other, Blocks twice, each above the composer's context bar: Instrument with slim bars and lit tips, Blocks with a row of slanted blocks whose last filled one is lit, Blocks on Vertical with the same blocks upright, Dial with a small half-filled circle before each window, Ring with a ring before each window filled to the exact share, a light at its end, and Compact with text only" width="748">

| Style | A window reads |
| --- | --- |
| **Instrument** (default) | `7D ━━━━━━━━ 40% left`: a slim bar filled to the share, with a lit tip |
| **Blocks** | `7D ▰▰▰▱▱▱▱▱ 40% left`: eight blocks (six with two providers on the line, four with three or more), slanted or upright, filled to the share. The block it ends in fills part way, and lights up there |
| **Dial** | `◑ 7D 40% left`: a small dial before the window, in quarter steps (`○ ◔ ◑ ◕ ●`), whichever is nearest |
| **Ring** | `7D 40% left` behind a ring that fills clockwise to the exact share, with a light where it stands |
| **Compact** | `7D 40%`: text only, without the bar or the word `left`. With Shares on Used it keeps the word (`7D 60% used`), so a bare share always means what's left |

While the style is Blocks, a **Blocks** row under the styles (or **omp Usage: Settings… › Blocks…**) picks how its
blocks stand: **Slanted** (default), or **Vertical**, upright like a battery's charge.

Colors, warnings (amber at 25% left, red at 10%) and fading work the same in every style. Instrument, Blocks and Ring
also draw where a window is heading (see [Pace on the bars](the-line.md#pace-on-the-bars)), and Instrument and Blocks
can mark how much of its time is left (see [Time on the bars](the-line.md#time-on-the-bars)). When a share changes, the
comets run on Instrument's and Blocks' bars; Dial, Ring and Compact print the line again without them.

## Position

- **Above the bar** (default): over the context bar, where it has always been (in Spine, just under it).
- **Under the bar**: in the composer, over the input. The input moves down a line to make room (in Console, inside
  its box), in every omp pane, so nothing jumps when focus moves. In Spine, where Above the bar already puts the line
  under the context bar, the two look the same. While Tern's agents tray is open, the context bar moves up above the
  tray, but the line stays in the composer, where it is without one (in Spine too: there Above the bar goes up with
  the context bar).
- **Stacked**: a block over the end of the chat, with a row per window and the columns lined up. It shows up to 4
  rows; with more, the last row sums up the rest (`+2 more · lowest 7D 58%`), and fades with old numbers as the
  rows it stands for would.

<img src="images/display-stacked.png" alt="Stacked, at the composer's right edge: a block of four rows over the composer, Stencil's 5-hour window at 90% left and weekly window at 96% left with Stencil repeated faintly before it, Claude's Fable weekly window in amber at 18% left, and Codex's weekly window at 100% left with two saved resets, each with its bar, share, countdown and saved resets in lined-up columns" width="748">

A provider with several windows is named on its first row and repeated, faintly, on the others, so every row starts
at the same column (an account, too; a name in East Asian characters or with an emoji keeps the columns lined up
like any other). A stacked row takes one color (its window's warning tone), so the provider's
colors go to the bars. Whatever omp shows right above the composer (its working status, its job rows, a progress
row, an extension's widget, the agents tray's `1 agent in the background` in a short pane) moves up to stay clear of
the block, so only the chat itself scrolls under it. On Reader's opening screen, in a pane too short to hold the
line over the composer, the composer comes down under it instead, whole, as far as its pane's foot, so the line
stays in the pane (with omp's job rows or the agents tray's row above the composer, the block lies over those and
then folds, see below). In a window too short for omp's own opening composer (about 215px and under), the composer
is squeezed as it is without the plugin, and the line's top edge is at the pane's top. In a pane narrower than its
longest row, the rows are cut off at the right (see [Troubleshooting](troubleshooting.md)).

The composer always wins the room. In a pane too short for the block, those rows and the composer together (around
300px tall and under), the block gives its room back and lies over the rows above it, and omp's input and bottom
bar stay in the pane as they do without the plugin. Above the bar does the same with its one line (in panes around
220px tall and under, 275px with omp's job rows above the composer). Reader keeps 20px free under its composer:
there the composer comes down into them first, so a pane up to 18px too short covers nothing. Where the line does
lie over omp's rows, its capsule covers them, so their text doesn't run through the line's: Liquid Glass, which
otherwise lets what is behind it show through, is opaque while anything shows above the composer in a pane under
about 330px tall. (With **Line background** on Clear there is no capsule, and the two texts overlap.) In Console,
where the line sits under a draft's attachments, it lies over the attachments instead (and in a pane too short
even for omp's own composer, the input moves up over them, where omp's bottom bar would leave the pane). Under the
bar the line is part of the composer, which is a line taller for it: in a pane that short, omp's bottom bar leaves
the pane about 20px sooner than it does without the plugin.

In a pane too short for the composer and the whole block, the block folds: it shows as many rows as fit, its
first ones and a last row that sums up the rest (`+2 more · lowest 7D 99%`), down to that row alone, which then
counts every row (`4 rows · lowest FABLE 7D 32%`). Hovering still opens the card with all of them. In Tern's Tiles
layout, four rows start to fold in windows under about 200px tall in Console and Spine, 230px in Reader and 260px
on Reader's opening screen (50px more with attachments in Spine's or Reader's draft), a row for every 15px less.
What Tern keeps of the window around the pane counts too: the block folds 30px sooner under a pane header and 26px
sooner while the widget bar shows, 20px sooner in the Dock layout, whose bar under the panes takes more than Tiles'
tab bar does, and 46px later in Rail, which has no bar over its panes. In a pane too short even for the last row,
45px under that, it runs past the pane's top.

While omp's job rows or the agents tray's row show above the composer, the block lies over them before it folds,
and it never folds further than they leave it room for, however short the pane: over two job rows it keeps at
least three of its rows, all four in Spine and in Reader's conversations. The plugin can tell those rows; it can't
tell how tall anything else above the composer is (an extension's widget, a progress row, omp's working status on
its own) or, in Console, a draft's attachments. With one of those, in a pane too short even for omp's own composer
(where omp's bottom bar is out of the pane without the plugin too), the block goes on folding by the window's
height and can show fewer rows than would fit, down to its last row alone. In Console with an attachment in the
draft, two job rows, the agents tray's row and the widget bar, four rows fit: a window 220px tall shows three of
them, one 200px tall two, and one 185px tall only the last. It is never cut off for it.

<img src="images/display-stacked-folded.png" alt="Stacked in a Console window 190px tall: the block folded to three rows right under the tab bar, Claude's weekly window, its Fable weekly window with Claude repeated faintly before it, and +2 more · lowest 7D 99% where its last two rows would be" width="760">

Tern tells a plugin how tall the window is, not a pane, so the block folds by the window's height, less what
Tern's layout takes of it. That is right for an omp pane as tall as its window lets it be (alone in its tab, or
beside other panes, with or without pane headers). In the upper or lower of two panes, one above the other, the
block keeps its rows, and its first ones can run past the pane's top.

Above and Under the bar keep to one line. In a pane too narrow for it, the windows that don't fit are left out
whole, and three dots after the last one that fits say there are more (the card has them all). Another extension's
status goes the same way: all of it, or the dots. East Asian text and emoji count as wide as Tern draws them
(kana and half-width forms included), and an emoji made of several (`👩‍💻`, a flag, a skin tone) stays one symbol,
as in the card. So does a character spelled with its mark apart, as macOS has file names: `き` and a voicing mark
count as the `ぎ` they draw as. A pane too narrow
even for the first window's share gets a shorter line instead: the shares alone, without bars, countdowns or
names (`5H 62% · 7D 41% +1…`), so a share is the last thing a narrow pane loses.

The hover card never leaves its pane: where the pane has less room than the card needs, the card's text shrinks to
fit. A source's long note (a stale Keeper snapshot, a failed refresh) takes as many rows of the card as it needs.

## Align

Where the line sits across the composer, in every position: **Left**, **Center** or **Right**. Until you pick one,
a single line starts at the left and a stacked block sits at the right (or where 0.9's **Stacked at** put it). The
hover card opens from the same side, or from the middle. A line that wraps to fit its pane keeps its backdrop tight
around the part that shows and stays aligned there.

<img src="images/display-align.png" alt="The usage line above the composer's context bar twice, centered over the composer, then at its right edge: Claude's weekly window at 98% left with a saved reset and its Fable weekly window at 98% left, on its strip of glass" width="748">

## On the line

Switch any part of the line on or off: **Provider logo** (off by default), **Provider**, **Window** (`5H`, `7D`),
**Bar**, **Share** (`40%`), **Countdown**, **Saved resets** (`+1`), **Plan** and **Other statuses**.

- **Provider logo** puts the provider's logo before its name, in the provider's color, the one its name has. Switch
  **Provider** off for the logo alone. A provider without a logo keeps its name, and an account or an external
  source keeps what follows it (the logo, then `alice` or `@dashboard`). Logos come from LobeHub's
  [lobe-icons](https://github.com/lobehub/lobe-icons) (MIT): Claude, OpenAI (also for Codex), Gemini, Antigravity,
  Kimi, MiniMax, Qwen, Grok, Copilot, Cursor, Devin, Z.ai, Muse (Meta's), OpenCode Go and Stencil, whose logo is from
  [a pull request there](https://github.com/lobehub/lobe-icons/pull/506).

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
the card and in the quota details, and bars, dials and rings fill to match. Used is always 100 minus what Left would
show, so the two add up: `>99% used` where Left reads `<1%`, and `100% used` at `0% left`. Where the line drops the word
`left` (Compact, several providers, a narrow pane), it keeps `used`, so a bare share always means what's left.
A window you've gone past the limit of says how far with either setting: `107% used`, in red.
Warning colors, alerts and the widget bar still go by what's left.

## Credits

Some accounts keep working once a limit runs out, on credits or on money you pay per use. **Credits** shows that on the
line instead of a window, as two coins and the amount in a color of its own:

<img src="images/line-credits.png" alt="The usage line three times. On top, Credits on When used up: Codex's 5-hour window at 91% left, then its weekly window with two cyan coins and 48,200 credits where its bar and share were, its 5d countdown and a saved reset (+1) still after it. In the middle, Credits on Always: Codex, the coins and 48,200 credits, no windows. Below, All providers with Credits on When used up: Claude's 5-hour window with the coins and $87.60, its other windows as bars, and Codex's weekly window with the coins and 48.2K" width="748">

| Credits | What you see |
| --- | --- |
| **Off** (default) | Windows only, even once one has run out |
| **When used up** | A window at 0% left (100% used) gives its bar and share to the amount. Its name, countdown and saved resets stay, since they say when the plan is back. The other windows stay as they are |
| **Always** | An account with something to spend shows that alone instead of its windows, except one that has run out, which stays with its countdown |

The card keeps every window either way, and adds the amount under them, over a bar when there's a cap to measure it by:

<img src="images/card-credits.png" alt="The hover card for Claude with Credits on: a gold Ultra pill, the 5-hour window at 0% left in red, the weekly window at 88% left with a saved reset and the Fable weekly window at 87% left, then a cyan row led by two coins, Pay-per-use, $87.60 left, over a bar filled to 87%, and $12.40 spent of $100 under it" width="748">

What counts:

| Provider | What shows | omp's own logins | [CLIProxyAPI](quota-sources.md#cliproxyapi) |
| --- | --- | --- | --- |
| Codex | The credit balance. It covers the plan's own windows, not Codex Spark's | yes | yes |
| Claude | Extra usage: what's left of the monthly cap, or what's spent when there's no cap | in US dollars only: omp leaves other currencies out | in the currency Claude bills it in |
| Grok | Pay-as-you-go, up to its cap | yes | yes |
| Cursor | On-demand usage, up to its limit; on the X Subscription, the prepaid credit | yes | |
| Kiro | Trial and add-on credits while there are any, then overage, up to its cap | yes | |
| Devin | The extra usage balance, or on older Enterprise plans the add-on credits | yes | |
| Gemini, Antigravity | Google AI credits | no: omp doesn't report them | yes |
| A quota plugin's provider | The first amount in money or credits that the plugin calls a balance, or says is left or available | | yes |
| Kimi | Nothing: the usage it reports has no credits or money that omp Usage knows of | | |

- An account that can't spend any now (nothing left, extra usage switched off, its cap reached) shows its windows as
  usual.
- Amounts are never rounded in your favor: what's left is rounded down, what's spent up. With several providers on the
  line, or in a narrow pane, they shorten (`48.2K`).
- With **Shares** on Used, an amount with a cap says what's spent (`$12.40 spent`). One without has no total to measure
  against, so it always says what's left, and never gets a bar.
- An amount with a cap turns amber at 25% of it left and red at 10%, as windows do. One without doesn't warn.
- If several windows of an account have run out, the first has the amount and the others the coins alone.
- Accounts shown [combined](settings.md#several-accounts) show no amounts: a sum wouldn't say what any one of them can
  spend.
- An amount more than 10 minutes old fades and says so in the card, and after 30 minutes the windows are back.
- The [omp Usage widget](widget-bar-and-alerts.md#the-omp-usage-widget) goes on naming its window's share. Its card adds
  the amount as the hover card does.

omp's own report leaves the Codex balance out. While Credits is on, omp Usage's extension asks Codex for it with the
login omp already has (`omp token`), read-only, about every 5 minutes for all your omp sessions together. The login is
never saved or sent anywhere else. With Credits off, it doesn't ask.

## Motion

**Full** (default): when a share changes, the line prints again while comets run its bars to their new levels, and
the capsule and the card fade and rise into place. **Reduced**: all of that shows at once, nothing moves. Tern 0.9.40
stopped telling plugins when its own Reduce Motion is on, so this is the setting to use; where a Tern still says so,
Full follows it.
