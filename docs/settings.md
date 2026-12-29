# Settings

Open the panel with:

- Ctrl+Alt+O (rebind `plugin.omp-usage.panel`; before 0.12.6 it was Ctrl+Alt+U, which Tern 0.9.53 took for **Peek
  next waiting**)
- the gauge in the widget bar, unless you set it to open the quota details instead (**Gauge** below)
- **Settings** on the omp Usage widget's card, in the widget bar, which opens the **Widget** tab, or a click on the
  widget if you set it to
- **Settings** in the quota details
- **omp Usage: Settings panel** in the palette

It has four tabs: **Line**, **Providers**, **Widget**, and **Alerts & updates**, and it opens on the one you used
last. Changes apply right away, in every window. **Close**, at the end of the panel's bottom bar, closes it; **Quota
details** beside it swaps it for the quota details.

| Tab | Section | What it does |
| --- | --- | --- |
| **Line** | Preview | The line and its card, drawn for the last omp pane you used, the line on the background you picked. Under it, **Card height**: 16 to 50 rows, 26 by default, for the omp Usage widget's card too (where a window's row, over its bar, counts as two; Tern keeps 32 rows of a card). An estimate under a bar takes a row; everything else Keeper reports goes in the quota details. Then **Line background**: Glass (default), Solid, or Clear, which the preview's line takes as you click. Then **Card background**: Popover (default), Deep, Tinted, Glass or Custom, with Custom's **Color…** and opacity (see [Card background](the-line.md#card-background)). Then **Show pace**: Off, When ahead (default), or Always, **Pace on bars**: On (default) or Off (see [Pace](the-line.md#pace)), and **Time on bars**: On or Off (default), which marks how much of each window's time is left (see [Time on the bars](the-line.md#time-on-the-bars)) |
| | Display | How the line looks and where it sits (see [Display](display.md)). **Style**: Instrument (default), Blocks, Dial, Ring or Compact. **Blocks**, there while that's the style: Slanted (default) or Vertical. **Position**: Above the bar (default; in Spine, under it), Under the bar, or Stacked (a block over the chat, a row per window, up to 4; past that the last row sums up the rest, and a window too short for them shows fewer). **Align**: Left, Center or Right (a single line starts at the left and a stacked one sits at the right until you pick). **On the line**: provider logo (off by default), provider, window, bar, share, countdown, saved resets, plan (a gold pill, off by default) and other statuses; a window keeps its bar or its share. **Shares**: Left (default) or Used, on the line, the card and the quota details. **Credits**: Off (default), When used up or Always, for credits and pay-per-use money in place of windows (see [Credits](display.md#credits)). **Motion**: Full (default) or Reduced |
| | Show | **Current model** (default), **All providers** (countdowns move to the card), or **Selected providers**. When there's no quota data for them, the line falls back to the focused session's own status |
| **Providers** | Preview | The same preview, so what you change below shows at once |
| | Providers | Pick a row up by its grip, then click where it goes. Click a window to hide or show it everywhere. The switch adds the provider to Selected. A provider or account whose plan is known shows it as a gold pill beside its switch: click the pill to leave that plan out of the card and the quota details (it fades and is struck through), again to show it. With several accounts, each one gets its own row: grip, name (click it to show only that account, again for all), windows, plan, and a switch that takes it off the line, the card and the quota details. A chip next to the provider says what's showing, with a button for the next option: `all 8 accounts` with **combine**, `combined · 10 accounts ✕` with **by plan**, `by plan · 2 Max, 4 Pro, 4 Ultra ✕` (or `by plan · 6 with 5H, 4 without ✕`) with **all in one**, or `only dev.ops ✕`. Grouped by windows, each account's row is tagged with its group (`5H`, `no 5H`) |
| | Colors | A preset, a named alternative (Ember, Sunset, Moss, Ocean, Orchid, Slate, Theme accent), or **Custom…** hex colors (`#d97757`, or two: `#9aa7b4, #5b8def`). A custom color that's nearly white gets a darker shade in the light theme, and one that's nearly black a lighter one in the dark theme, so it never vanishes into the card |
| **Widget** | Widget | The omp Usage widget in the widget bar (see [Setting it up](widget-bar-and-alerts.md#setting-it-up)): **In the widget bar** On or Off; what it **Shows**: Same as the line (default) or a Show of its own; which window it **Names**: Lead window (default) or Lowest window; what **Its text** says: provider, window and share; its **Card**: Full (default) or Compact, a row per window; **Tabs** On (default) or Off; and what **A click** does: shows Its card (default), or opens the Settings panel or the Quota details. Beside them, a preview of the widget and its card, drawn as Tern draws them, that follows each change (faded while the widget isn't in the bar) |
| | Gauge | What a click on the gauge in the widget bar opens: **Settings panel** (default) or **Quota details** (see [The gauge](widget-bar-and-alerts.md#the-gauge)) |
| **Alerts & updates** | Alerts | **Toast when a window runs low**: Off (default) or On (see [Alerts](widget-bar-and-alerts.md#alerts)). While an update is waiting, the tab has a dot |
| | Updates | Status, **Check for Updates** or **Download Update**, and how often to check (see [Updates](updates.md)) |

External quota sources are set up in a file, not the panel (see [External quota sources](quota-sources.md)).
Their accounts show up under Providers like omp's own.

The **Line** tab:

<img src="images/settings-panel.png" alt="The settings panel on its Line tab, the tabs Line (picked), Providers, Widget, and Alerts &amp; updates across its top: a preview of the line on its strip of Liquid Glass with its card open, Claude's 5-hour window at 62% left, its weekly window at 88% left with a saved reset in 10 days and its Fable weekly window at 87% left, then a cyan Pay-per-use row at $87.60 left, under an Ultra pill; the Card height pills on 26, the Line background pills with Glass picked, the Card background pills, Popover, Deep, Tinted, Glass and Custom, with Popover picked, Show pace with three pills, Off, When ahead (picked) and Always, Pace on bars with On picked, and Time on bars with Off picked, each with a sentence on what it does; the Display section with its five styles, Instrument picked, its three positions, Above the bar picked, the Align pills on Left, the On the line pills, all on but Provider logo and Plan, Shares on Left, Credits on When used up and Motion on Full; the Show choices with Current model picked; and the bottom bar: Changes apply at once, Ctrl Alt O opens this panel, Quota details and Close" width="720">

The **Widget** tab, here with the widget in the bar, showing All providers in a Compact card:

<img src="images/settings-widget.png" alt="The settings panel's Widget tab. On the left, its settings in a column: In the widget bar switched On; Shows with four pills, Same as the line, Current model, All providers (picked) and Selected providers; Names with Lead window (picked) and Lowest window; Its text with Provider, Window and Share all on; Card with Full and Compact (picked); Tabs On; A click on Its card, beside Settings panel and Quota details. On the right, a preview of the widget's card as Tern draws it: All, Stencil, Claude and Codex tabs, All picked, then Stencil under its logo and Max, Claude under its logo and Ultra, and Codex under its logo and Pro 200, a row per window with its share and countdown over a bar in the provider's colors, and the Details and Settings buttons; under the card, the widget reads Claude 7D 88% beside its ring. Below, the Gauge section, where a click on the gauge opens the Settings panel (picked) or the Quota details" width="756">

The **Alerts & updates** tab, here with alerts on:

<img src="images/settings-alerts.png" alt="The settings panel's Alerts &amp; updates tab: Toast when a window runs low switched On, and what it toasts: 25%, 10% and 0% left, and 3 days, 1 day and 2 hours before a saved reset expires; then Updates: omp Usage 0.14.0 with Check for Updates, and Check automatically on Every 6 hours" width="726">

Prefer the keyboard? **omp Usage: Settings…** in the palette has all the same options as menus. **Blocks…** only
shows while the style is Blocks, **Provider accounts…** with several accounts on a provider, and **Plans…** and
**Reorder providers…** when there's something to pick or reorder.

## Show and Colors

**All providers**, one after another. Each provider's heading carries its plan, with a bar in its colors beside its
rows:

<img src="images/card-all.png" alt="All providers: Stencil, Claude and Codex on one line, and a card with a white heading per provider, each with its plan pill (Max, Ultra, Pro 200) and a bar in its colors down the card's edge beside its windows and saved resets" width="722">

**Selected providers**, here Codex and Muse while an Opus model is in use:

<img src="images/line-selected.png" alt="Selected providers: Codex's weekly window with two saved resets, then Muse's 5-hour window in amber at 18% and its weekly window at 100%, on the line's glass strip above the composer" width="720">

**Colors**, with Stencil on a custom `#10b981, #38bdf8`, Claude on Sunset and Codex on a custom `#22d3ee, #a78bfa`:

<img src="images/card-colors.png" alt="Custom colors: Stencil in emerald to cyan, Claude in a red-orange Sunset gradient, and Codex in cyan to violet, on the line and in the card, each heading with its bar in its colors" width="722">

## Several accounts

Accounts go by the part of their email before the `@`. Seats that share one add their domain (`claude-team@lumen`,
`claude-team@pinegg`).

Here are ten Claude accounts, two of them switched off. The line starts with the first account. The card shows the
first accounts' windows in full for as long as they fit your card height, each under its heading with its plan and a
bar in Claude's colors, then sums up each of the others in a row, and with even more, folds the last of those rows
into one:

<img src="images/card-accounts.png" alt="Eight Claude accounts on: the card shows dev.ops and claude-team@lumen.dev in full, each under a white heading with a Max pill and an orange bar beside its 5-hour, weekly and Fable weekly windows, then a row for each other account with its windows' shares and saved resets; the line shows Claude dev.ops 5H and 7D, then … where the rest doesn't fit" width="720">

On the panel's **Providers** tab, click an account's name to show only that one (click it again, or the chip next to
the provider, to go back to all of them). The switches take accounts off the line and the card:

<img src="images/settings-accounts.png" alt="The settings panel's Providers tab with ten Claude accounts: the preview shows only dev.ops on the line, on its strip of Liquid Glass, and in its card, its weekly window at 30% left over an amber bar, with an amber 1.3× pace row and a saved reset under it, and the others summed up a row each; then the chip only dev.ops beside Claude and a row per account with its grip, name, windows, plan and switch, dev.ops tagged only, claude-team@pinegg and max-plan-2 switched off, the rest faded; Codex's two accounts below; and the bottom bar" width="726">

That gives the line its room for that account's windows alone, and the card sums up the others in a row each:

<img src="images/card-account-one.png" alt="Only dev.ops: the line shows its 5-hour and weekly windows, then … where its Fable weekly window doesn't fit; the card lists all three under dev.ops and its Max pill, then a row for each other account that is on" width="720">

**Combine** shows all of a provider's accounts as one: each window's share is the average of the accounts that have
it, its reset is the soonest one, and its saved resets are all of theirs added up. A window only some of the accounts
have says how many. An account with no current numbers (a source that went stale, say) is left out of the averages,
and a note names it. So is an account whose window has reset and has no new numbers yet: that window's share is the
others' average, never a guess of 100%, and the card says so (`1 of the 2 accounts · 1 has reset, no new numbers
yet`). When every account's window has reset, it reads `reset` with no meter, on the line, in the card and in the
quota details, until new numbers come:

<img src="images/card-combined.png" alt="Ten Claude accounts combined, one of them without current numbers: the line shows Claude 9 accounts 5H 64%, 7D 56% +6; the card has 9 accounts with a 5-hour window (6 of the 9 accounts), a weekly window with 6 saved resets, a Fable weekly window with 4 Fable resets, and an amber note: 9 of 10 accounts · no current numbers for max-plan-2" width="748">

**By plan** groups the accounts by the plan their provider says they're on. Here, 2 accounts are on Max, 4 on Pro and
4 on Ultra, which has no 5-hour window:

<img src="images/card-combined-plans.png" alt="Ten Claude accounts combined by plan: the line shows Claude 2 Max accounts 5H 70%, 7D 65% +2; the card has 2 Max accounts and 4 Pro accounts, each with 5-hour, weekly and Fable weekly windows, then 4 Ultra accounts with weekly and Fable weekly windows and 4 Fable resets, each group with its saved resets and its own bar" width="720">

When any account doesn't name its plan (Kimi and Antigravity never do, nor Claude before omp 19), the accounts with
the same windows go together instead (`6 accounts with a 5-hour window`, `4 accounts without a 5-hour window`).

In the panel, the chip says how they split, and each account's row keeps its plan beside its switch (a row whose
plan is off, or that was grouped by windows, gets a tag with its group instead):

<img src="images/settings-combined.png" alt="The settings panel with ten Claude accounts combined by plan: the chip by plan · 2 Max, 4 Pro, 4 Ultra beside an all in one button, and each account's row with its plan, Max, Pro or Ultra, beside its switch" width="598">

Combining only averages shares. Tokens, costs and estimates are never averaged or added up across accounts (that
would be meaningless across different plans), so they only show with All accounts or a single account picked.

Several providers can each have several accounts. With All providers, every account shown in full gets a heading
naming its provider, its plan, and a bar in its provider's colors; here Codex's second account no longer fits the
card height, so it sums up to one row:

<img src="images/card-providers-accounts.png" alt="All providers with two Claude and two Codex accounts: Claude dev.ops with a Max pill, Claude a.k.chen with an Ultra pill, and Codex dev.ops with a Pro 200 pill, each under a white heading with a bar in its provider's colors beside its windows and saved resets, then Codex a.k.chen summed up in one amber row; the line shows the accounts' windows from Claude dev.ops on, then … where the rest doesn't fit" width="720">

To reorder, pick an account (or a provider) up by its grip. It lifts, every spot it can go opens up, and a click drops
it there. Its grip turns into a cross, which puts it back:

<img src="images/settings-move.png" alt="Moving a.k.chen: its row is ringed with a cross for a grip, and an a.k.chen here line sits in every gap between the other accounts, the one under the pointer lit" width="598">

**omp Usage: Settings… › Provider accounts…** does the same thing from the palette, as menus:

<img src="images/menu-accounts.png" alt="The palette's Claude accounts menu: All accounts (8 accounts, one after another), Combined (one set of windows, shares averaged), Combined by plan (same plan together, shares averaged), then each account that is on with what it has left" width="560">
