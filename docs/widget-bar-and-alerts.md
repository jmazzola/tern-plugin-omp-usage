# Widget bar and alerts

## Widget bar

omp Usage puts two things in Tern's widget bar, along the window's foot: a widget of its own, and a gauge among the
**Plugin segments**. Place either from the palette's **Edit widgets…**, or the widget from the settings panel's
**Widget** tab.

### The omp Usage widget

The lead window of the provider you're using, wherever your focus is: the provider of the omp pane you're in (or,
when what it shows leaves that one out or there's no omp pane, the first provider it shows) and its first window
that hasn't reset, like `Claude 5H 62%`, as a ring, a bar or text (pick one in the bar's editor). With several
accounts, the window's account comes first: `Claude alice 5H 55%`. Its share is what's left or what's used, as
**Shares** says, and it turns amber at 25% left and red at 10%, as the line does. It can name the window with the
least left instead, and say less (see [Setting it up](#setting-it-up)).

Rest the pointer on it, or click it, for its card: the hover card's rows, drawn by Tern. Each provider or account
gets a heading with its logo and plan, each window its share over a bar in its provider's colors (with where it's
[heading](the-line.md#pace-on-the-bars) and, if you turn it on, [its time](the-line.md#time-on-the-bars)), and under it,
as in the hover card, when it resets, its pace and its saved resets. While the line shows two to five providers whose
names fit across the card, tabs show one at a time. The last row says what it shows, and **Details** and **Settings**
open the quota details and the settings panel.

<img src="images/widget-card.png" alt="The omp Usage widget's card over the widget bar, with All providers: All, Stencil, Claude and Codex tabs, All picked; Stencil's heading with its logo and Max, its 5-hour window at 90% left and weekly window at 96% left over cyan bars with when each resets under it; Claude's heading with its logo and Ultra, its weekly window at 88% left with a saved reset in Claude's color and its Fable weekly window at 87% left over clay bars; Codex's heading with its logo and Pro 200, its weekly window at 100% left over a blue bar with two saved resets; the last row says All providers beside the Details and Settings buttons; under the card, the widget reads Claude 7D 88% beside its ring" width="320">

Unless you give it a Show of its own, it shows what the line and its hover card show: the same providers, accounts
and windows, with **Card height** limiting it too, where a window's row, over its bar, counts as two. Past it, the
providers and accounts the line starts with keep their windows in full, and the others sum up on a row each: a
provider on its heading, its windows' shares at its right in its colors (in amber or red when one runs low). With
even more, the last of those fold into one row. Should a provider alone on the card, or a picked account, still
outgrow the 32 rows Tern keeps of a card, its last row before the buttons says `More in the quota details`. Without
an omp pane in the window, it still shows All or Selected providers; with Current model there's no model to follow
there, and the card says so.

<img src="images/widget-card-providers.png" alt="The omp Usage widget's card with ten providers: Stencil's heading with its logo and Max and its 5-hour and weekly windows, then Claude's heading with its logo and Ultra and its weekly and Fable weekly windows over clay bars; then a row each for Codex, Kimi, Gemini, Antigravity, MiniMax, Go, Qwen and Synthetic, with its logo, name and shares in its colors, Synthetic's 5H 84% · 7D 18% in amber; the last row says All providers beside the Details and Settings buttons" width="320">

It needs Tern 0.9.61 or later. Older ones draw its card as plain rows of text, without headings, tabs or bars.

#### Setting it up

The settings panel's **Widget** tab sets it up, beside a preview of the widget and its card drawn as Tern draws them
(under it, in a narrow panel), which follows each change (faded while the widget isn't in the bar). **omp Usage:
Settings… › omp Usage widget…** in the palette has the same settings:

| Setting | What it does |
| --- | --- |
| In the widget bar | **On** puts it in the widget bar, just before the Plugin segments (else at the bar's end), in the style it had when Off took it out; **Off** takes it out. It's the same as adding or removing it in the bar's editor, so it goes for every window |
| Shows | **Same as the line** (default), or a Show of its own: **Current model**, **All providers** or **Selected providers**. So the line can follow the model you're using while the widget keeps an eye on every provider |
| Names | **Lead window** (default): the lead window of the provider you're using, as above. **Lowest window**: of every window it shows that hasn't reset, the one with the least left |
| Its text | **Provider**, **Window** and **Share**, each on or off: `Claude 5H 62%`, `5H 62%`, `62%`. With all three off, it's its ring or bar alone; as text, which has neither, it keeps the share |
| Card | **Full** (default): the hover card's rows. **Compact**: a row per window, its share and countdown over its bar, and nothing under it, so more accounts fit before they sum up |
| Tabs | **On** (default): a tab per provider, while two to five fit. **Off**: every provider on one card |
| A click | **Its card** (default), or it opens the **Settings panel** or the **Quota details**. Resting the pointer on it shows its card either way |

Here it shows All providers in a Compact card, while the line shows the current model:

<img src="images/widget-card-compact.png" alt="The omp Usage widget's Compact card over the widget bar: All, Stencil, Claude and Codex tabs, All picked; Stencil's heading with its logo and Max, its 5-hour window at 90% left with 4h 17m to go and weekly window at 96% left; Claude's heading with its logo and Ultra, its weekly window at 88% left and Fable weekly window at 87% left over clay bars; Codex's heading with its logo and Pro 200, its weekly window at 100% left over a blue bar; the last row says All providers beside the Details and Settings buttons; under the card, the widget reads Claude 7D 88% beside its ring" width="320">

### The gauge

Tern has its own AI usage widgets, and they already show each provider's share and when it resets. Whether you're
using a window up too fast, they say only in their cards (from Tern 1.0.3 on). So that's what omp Usage's segment
among the Plugin segments says.

Most of the time it's just a gauge. While a window in the focused omp pane runs ahead of its [pace](the-line.md#pace) (1.1× or
more), it turns amber and names the provider and the rate, and also the meter when that isn't one of the plan's own
windows (`Claude Fable 1.3× pace`, `Stencil Media 1.3× pace`):

<img src="images/widget-bar.png" alt="Tern's widget bar under an omp composer on Opus 5.5: omp Usage's segment, a gauge icon and Claude 1.3× pace, in amber" width="400">

With several windows ahead, it names the one furthest ahead, and when two read the same, the one that would run out
first. It follows **Show pace**: set to Off, it never warns. While every window keeps pace, the gauge sits there
alone:

<img src="images/widget-bar-quiet.png" alt="The same widget bar under a composer on GPT-6 Luna, whose weekly window keeps pace: the segment is its gauge icon alone" width="400">

Clicking it opens the settings panel, or the quota details if you set it to (**Gauge**, on the panel's **Widget**
tab).

Tern only shows plugin segments in its **Plugin segments** widget, which you have to place yourself (palette › **Edit
widgets…**), and the gauge shows there while an omp pane has focus.

## Alerts

Off until you turn them on: **Alerts**, on the panel's **Alerts & updates** tab, or **omp Usage: Settings… ›
Alerts…**. Then a toast says when a window falls to 25%, 10% or 0% left, once for each in a reset period, and as a
saved reset's expiry comes near: 3 days, 1 day and 2 hours before it expires, once each. A toast is a warning, and red
(an error) at 10% left, used up, or 2 hours before a saved reset expires. Warning toasts need Tern 0.9.54 or later; on
0.9.53 and older they may not show.

<img src="images/toast-alert.png" alt="The error toast Claude Fable 7d is used up, Resets in 2h 14m, at 5:42 AM" width="454">

- Turning them on doesn't toast what's already low, only what crosses a threshold from then on. Saved resets are
  the exception: one already within 3 days of expiring is still said, about half a minute after you turn them on.
- One toast for each, however many Tern windows are open. Several at once take turns, the most pressing first:
  anything red, then the further threshold, the lower share or the sooner expiry. Each toast says one of them, with
  its own second line, and counts the toasts still to come (`Resets in 1h 24m, at 5:30 PM. 4 more to follow`); the
  next comes about 15 seconds later, so nothing is skipped or cut off. A pool of hundreds of accounts crossing at once
  still gets its first toast at once, leading with the most pressing (`299 more to follow`).
- A saved reset's toast says how many there are and when they expire
  (`Your 4 saved Claude 7d resets expire in 1h 30m`). Resets of one window that expire together are said together
  (`Your 2 saved Claude 7d resets expire in 57m`); those expiring at other times get toasts of their own.
- They watch every provider and account omp Usage has numbers for, shown on the line or not, as long as the numbers
  are less than 30 minutes old.
