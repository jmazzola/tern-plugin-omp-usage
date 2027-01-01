# The line and its card

<img src="images/line-current.png" alt="The usage line above the omp composer in a new session, on its strip of Liquid Glass over omp's opening art: Claude's 7-day window at 75% left with a 2d 6h countdown, then the Fable 7-day window at 60% left" width="760">

Each provider gets its label, then each window gets its label (`5H` for 5 hours, `7D` for 7 days, `1M` for a month), a
bar filled to the share left, the share, and a countdown to its reset. Saved resets come after as `+N` (`+NF` for
Claude's Fable resets). While omp shows extension statuses in its bar (it does unless you turned them off), any other
statuses omp's extensions set go last. That's the line as it comes: [Display](display.md) changes its style, where it
sits, which parts show, and whether shares say what's left or what's used.

In the Spine chat style it sits just under the bar and its `2%`/`1M` labels instead, on the composer's column, out
of the way of omp's working status:

<img src="images/line-spine.png" alt="Spine chat style: the context bar's hairline with Tern's 2% and 1M labels under it, and under those the usage line on its glass strip, lined up with the composer's input: Claude's 7-day window at 90% left with a saved reset (+1) and the Fable 7-day window at 87% left" width="600">

Windows go shortest first, except while a Fable or Mythos model is active: then the Fable weekly window it draws on
leads, on the line and in the card:

<img src="images/line-fable.png" alt="With Fable 5.2 picked in the composer, the usage line starts with Claude's Fable 7-day window, amber at 25% left, then the 7-day window at 38% left with a saved reset" width="748">

Cursor has two quotas: one for its own models (Grok, Composer and Auto) and one for every other maker's, such as Claude
and GPT. The first shows as a plain window (`1M`, or `7D` on a weekly plan), the second as `OTHER 1M` or `OTHER 7D`, and
the one your model draws on leads. Here's a Claude model through Cursor, then Grok:

<img src="images/line-cursor.png" alt="The usage line twice. On top, on a Claude model through Cursor: Cursor, then its OTHER 1M window, amber at 19% left with a 5d 2h countdown, then its 1M window at 63% left. Below, on Grok: the 1M window at 63% left leads and OTHER 1M at 19% left follows" width="748">

On the X Subscription, other makers' models run on prepaid credit, so the second is `OTHER PREPAID`. An account with no
credit shows it, at 0% left, only while you're on one of those models. On-demand usage, if you turned it on, has a
window of its own (`ON-DEMAND 1M`).

Kiro spends your plan's credits first (`1M`), then trial credits and packs you bought (`BONUS`, `ADD-ON`), and paid
overage last, if it's on (`OVERAGE 1M`). Trial and add-on credits expire instead of resetting, which the card says, and
they leave the line once they're spent.

Z.ai's older plans count web search and page reading apart from the models. That's `TOOLS 1M`: when it runs out, the
models still work.

Stencil plans with a budget of their own for images, speech and video show it as `MEDIA 1M`. When it runs out, the
models still work there too.

Copilot's `1M` is its premium requests or AI credits, or on Copilot Free, its chats. A plan that limits chats as well as
premium requests shows them as `CHAT 1M`. GitHub also counts the completions an editor suggests as you type. omp never
uses those, so they're only in the [quota details](quota-details.md).

Devin's windows are its daily and weekly quotas. Once one runs out, Devin goes on with your extra usage balance if you
have one: [Credits](display.md#credits) shows it. Enterprise plans count by the plan's month instead (`1M`): ACUs or
dollars, or the older ones credits. If a plan caps both ACUs and dollars, `1M` is the one with less left.

A window at 25% left or less turns amber, and at 10% or less, red. When a share actually changes, the line prints
again while a comet runs the bar to its new level: in the provider's color when quota went down, green when it came
back. Set [Motion](display.md#motion) to Reduced and nothing moves. Once a window's reset time has passed, it reads
`reset` (`5H reset`) until omp fetches its new numbers. A window that comes back bit by bit instead of all at once
(Synthetic's week, Umans's rolling 5 hours) has no countdown and no [pace](#pace).

Some plans let you go on for a while past a limit. Such a window reads `107% used` instead of `0% left`, in red, on
the line, in the card, the quota details and the widget, as omp's `/usage` has it. Stencil's plan does this; for
Claude, Codex and most others omp stops counting at 100%.

A window nothing has started yet is full: Claude's weekly window right after you use a limit reset reads
`7D 100% left`, with no countdown until your next request starts it.

A provider omp reports without any windows still shows up, as `Gemini details` on the line and "No usage windows
reported right now" in the card. One with nothing to take a percentage of, such as a Venice balance or an unlimited
Copilot plan, reads `Venice details`, and its card says what it has. An account omp can't read usage for, or turned off,
shows up too, with why in the card and the quota details, in the warning color: "Usage unavailable: the provider refused
omp's sign-in (403). Log in again with /login", or "Turned off in omp: …". Another account of the same provider keeps its
windows beside it.

The other omp panes in the tab show the line too, over their composers (Tern folds a composer to one row while you
aren't typing in it), so a glance at any of them says the same. That holds while they'd all show the same line: Tern
gives plugins no way to tell two panes apart, so omp panes on different models (with **Current model**) show none
until you click into one. Their line catches up with a model switch or a countdown within a few seconds.

<img src="images/line-unfocused.png" alt="Two omp panes side by side: the focused one on the right with its full composer and the usage line above its context bar, and the one on the left folded to a single row with the same line, Claude's weekly window at 90% left with a saved reset and its Fable weekly window at 87% left, above its context bar" width="1096">

While omp has something open over the composer (a `/live` call, a question, a tool approval), Tern puts its context bar
away, and the line goes with it. Both are back as soon as it closes. Tern's quick terminal in its Summon style has a
composer too small for the line: there's none in it. Until the chat starts, omp's own usage status shows there instead,
if it fits.

Tern's chats scroll under the composer, so the line sits on a strip of Liquid Glass: a faint tint with a lit rim and a
sheen, which softens the chat behind it without hiding it. **Line background** in the panel makes it Solid (opaque),
or Clear (no background at all). Here's the same moment Clear, then Glass:

<img src="images/line-background.png" alt="The usage line over command output scrolling under the composer: on top, Clear, the line's text tangled with the output's; below, Glass, the line on a faintly tinted strip with a lit rim, the output behind it dimmed and softened but still there" width="748">

Hover the line and after a beat the card opens: a row and a meter per window, its reset countdown and clock time (from
a week away, the date), its pace, then when each saved reset expires, and the other statuses. The last row names the
shortcuts for the quota details and the settings:

<img src="images/card-current.png" alt="The hover card over a chat: Claude usage with a gold Ultra pill, the weekly window at 35% left over an amber bar, resetting in 3d 7h, an amber row 1.2× pace · empty ~2d under it, a saved reset expiring Dec 31, and the Fable weekly window at 0% left in red" width="748">

The card opens above the line. Where the pane has less room there than the card is tall (a short window, the lower
of two panes, Tern's agents tray open under the line, Reader's opening screen), it comes down over the line and the
composer by just as much as it lacks, so its title and first rows always show.

The card can take up to the number of rows you set in the panel (26 by default). Past that, accounts sum up to a row
each, and then the last few fold into one (`+4 more accounts · lowest 7D 5%`). Beside other providers, a provider
without accounts counts as one: past the ones in full, it sums up to a row too (`Gemini · 5H 74% · 7D 66%`), and the
last of those fold into `+3 more providers · lowest Qwen 7D 5%`. With several providers or accounts, each gets a
heading in the title's color, and a bar in its provider's colors down the card's edge beside its rows (there's a
picture under [Settings](settings.md)). A window whose reset has passed says so: `reset 1:41 AM · waiting for new
numbers`.

Each account's heading carries its plan as a gold pill (the title does, when the card shows a single account),
whenever its provider says which plan it's on. omp reports it for Claude (since omp 19), Codex, Z.ai, Kiro, Gemini
CLI, Muse Code and Copilot, and [CLIProxyAPI and Keeper](quota-sources.md) report it for their accounts.
Plans read the way they're sold today: what omp calls Claude's `Max 5x` and `Max 20x` show as Max and Ultra, and
Codex's three Pro tiers as Pro 100, Pro 200 and Pro 500.

Where Keeper has an estimate, the tokens and API-equivalent value left go under the window's bar:

<img src="images/hover-summary.png" alt="Quota hover summary over the usage line: Codex@dashboard usage with a gold Pro 200 pill, the weekly window at 71% left, under its bar a tokens icon with 633.03M and a dollar icon with $533.09, then the reset time, one saved reset and a last row naming the details and settings shortcuts" width="312">

Clicking the line does nothing - it's drawn over omp's composer, and Tern doesn't give plugins clicks there. Use the
shortcuts, or the [omp Usage widget](widget-bar-and-alerts.md#the-omp-usage-widget) or the gauge in the widget bar.

## Card background

**Card background** in the panel (or **omp Usage: Settings… › Card background…**) picks what fills the card:

| Card background | What you see |
| --- | --- |
| Popover (default) | Tern's popover color, solid |
| Deep | Tern's card color, a shade deeper, solid |
| Tinted | The popover color with a tint of your model's provider color (with several providers on the line, the one you're using; the theme's accent when it isn't among them) |
| Glass | Tern's Liquid Glass, tinted enough to keep the text readable: the chat behind shows through, dimmed |
| Custom | Your own hex color (`#2a1d3a`), or one for the light theme and one for the dark (`#f4f1ea, #1e1e24`), at 100% (default), 90, 80, 70 or 60% opacity. Below 100% the chat behind shows through, dimmed, as with Glass. The text turns light on a dark color and dark on a light one |

The capsule the line lifts into when you hover it takes the same color, but always solid, so the line under it never
shows through. Here are Popover, Deep, Tinted, Glass, and Custom at 80%, over command output:

<img src="images/card-backgrounds.png" alt="The hover card five times over white command output scrolling behind the composer, each with Claude usage, a gold Ultra pill, the weekly window at 99% left and the Fable weekly window at 100% left, both resetting in 6d 10h on Mon 5:00 AM. Popover: solid dark gray. Deep: a shade darker. Tinted: dark gray with a warm clay tint. Glass: the output behind shows through, dimmed. Custom at 80%: plum, the output showing through faintly, and the hovered line's capsule below it plum too" width="964">

## Pace

A window you're using up faster than its time runs out gets a pace row in the card and the quota details:
`1.2× pace · empty ~2d` means you've used it 1.2 times as fast as would last until its reset, and at that rate it runs
out in about two days, before it resets. It shows from 1.1× on. When, at that rate, it would already have run out
(the numbers are old), it says the rate alone (`1.5× pace`). In the first tenth of a window, or once a window is used
up, there's nothing. The [bars](#pace-on-the-bars) draw it, too, and the
[widget bar](widget-bar-and-alerts.md#widget-bar) warns about it.

It's worked out from when omp observed the numbers, so old numbers don't skew it. A monthly window is measured by the
days its month has, 28 to 31.

**Show pace** in the panel (or **omp Usage: Settings… › Show pace…**) picks which windows show it:

| Show pace | What you see |
| --- | --- |
| **Off** | No pace anywhere, and no warning in the widget bar |
| **When ahead** (default) | Only a window at 1.1× or more, in the warning color. A window that keeps pace says nothing |
| **Always** | Every window. One that will outlast its time says what will be left then, `0.4× pace · ~60% left at reset` (with **Shares** on Used, `~40% used at reset`), in the same quiet tone as its reset time. One you've hardly used says `<0.1× pace`. Between 1× and 1.1× it says when it would run out, still quiet; from 1.1× on it turns to the warning color |

### Pace on the bars

A bar can also show where its window is heading: on the line, in the card, in the quota details and in the widget's
card. On **When ahead** only a window at 1.1× or more is marked, with an amber bar; a plain bar says nothing about its
pace. Here with **Show pace** on Always, where every window is:

<img src="images/pace-bars.png" alt="Claude with Show pace on Always, as a hover card over the line in Instrument, then the line in Blocks and in Ring. The 5-hour window at 38% left has an amber bar and says 2.0× pace · empty ~57m. The weekly window at 61% left has a bar that's strong for its first quarter and paler up to its light, and says 0.8× pace · ~24% left at reset. The Fable weekly window at 86% left has a bar that's strong nearly to its light, and says 0.3× pace · ~73% left at reset" width="748">

- **Strong** is what will still be there at the reset if you go on like this, **paler** is what will be gone by then,
  and the light is where the window stands now. A bar that's strong most of the way has plenty to spare.
- **Amber** with more than 25% left means it won't make it to its reset (1.1× or more), so nothing of the bar stays
  strong. At 25% left or less a bar is amber anyway, and at 10% red: there the card's pace row says if it makes it.
- With **Shares** on Used it runs the other way: past what's used, a paler stretch reaches as far as you'll have got by
  the reset.

On the line, Instrument, Blocks and Ring draw it; Dial and Compact leave it to the card. Numbers over 10 minutes old
only keep the amber. Accounts averaged together (**Combined**, or several of one plan) have no pace, in words or on the
bars, since each has its own. **Pace on bars**, under Show pace (or **omp Usage: Settings… › Pace on bars…**), turns it
off: the bars go back to showing the share alone, and the card still says the pace.

### Time on the bars

A bar can also mark how much of its window's time is left, to hold the share against. It's off by default: switch on
**Time on bars**, under Pace on bars (or **omp Usage: Settings… › Time on bars…**). Here are the same windows with both
on:

<img src="images/time-bars.png" alt="Claude with Time on bars on and Show pace on Always, as a hover card over the line in Instrument, then the line in Blocks. A thin white mark crosses each bar. The 5-hour window at 38% left ends well before its mark, in amber, and says hour 2 of 5 beside its reset. The weekly window at 61% left reaches past its mark at the middle of the bar, and so does the Fable weekly window at 86% left; both say day 4 of 7" width="748">

- **What's left reaches past the mark:** the window lasts until its reset if you go on like this. **It ends before the
  mark:** the window runs out first. What's left is the bar up to its light, the paler part included.
- With **Shares** on Used, the mark is the time that's gone. A window lasts while what's used stops short of it, even
  where the paler part after that runs past it.
- Beside its reset, a window says how far along it is: `day 4 of 7`, or `hour 2 of 5` for one shorter than two days.
- The mark stands where the time was when omp read the numbers, as pace does, so it always belongs to the share it's
  held against. The words follow the clock.

The mark and Pace on bars are switched on their own, and fit on one bar: the paler part is what you'll use up before
the reset, the mark is the clock. **Show pace** makes no difference to it. You see it in the card, in the quota details,
in the widget's card and, with Instrument and Blocks, on the line. A window's first percent has no mark yet, and
neither does one without a length or a reset time, or an average of several accounts.

## How old the numbers are

omp checks usage every few minutes, so numbers up to about 7 minutes old are normal. Past 10 minutes since omp
fetched them, they fade on the line and in the card, and say how old they are: in the card's title when everything it
shows is old, else under the provider that is, and in the quota details beside its heading.

<img src="images/card-age.png" alt="The hover card with 21-minute-old numbers: its title reads Claude usage · as of 21m ago in amber over the weekly and Fable weekly windows, and the line under it is faded" width="748">

Past 30 minutes they're not shown at all, and the line falls back to the session's own status in omp's bar. Numbers
stay old when `omp usage` keeps failing (offline, an expired login), even while omp sessions keep running.
