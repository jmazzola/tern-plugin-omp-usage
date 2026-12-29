# Quota details

Every account and window in full, in a view of its own, with no row limit. Open it with:

- Alt+Shift+U (rebind `plugin.omp-usage.details`)
- the gauge in the widget bar, if you set it to open the quota details (see [Settings](settings.md))
- **Details** on the omp Usage widget's card, in the widget bar, or a click on the widget if you set it to (see
  [Setting it up](widget-bar-and-alerts.md#setting-it-up))
- **Quota details** at the end of the settings panel's bottom bar
- **omp Usage: Quota details** in the palette

It opens over the tab and takes the keyboard. To close it, click outside it, click **Close**, or press Ctrl+Shift+W
(Tern's **Close block**). Esc doesn't close it, though Tern's footer under it says so (see
[Troubleshooting](troubleshooting.md)). Drag its header to keep it around. **Settings** swaps it for the settings panel
(and the panel's **Quota details** swaps right back).

Each provider or account gets a heading in its own color, led by the provider's logo where it has one (else a swatch
of its colors), then a box per window, side by side while they fit: the share, a bar in the line's colors (with where
it's [heading](the-line.md#pace-on-the-bars) and, if you turn it on, [its time](the-line.md#time-on-the-bars)), and its
resets, pace and notes. A window running low is ringed amber, and red when it's nearly empty. Numbers older than 10
minutes get their age beside the heading. It always shows the same providers, accounts and windows as the hover
card: with one account picked, that account in full and each of the others on one summary row.

Each account's heading also gets its plan as a chip when its provider names one. Here are Stencil, Claude and Codex
with All providers:

<img src="images/details-plans.png" alt="Quota details for Stencil, Claude and Codex: Stencil's heading with its cyan logo and Max chip, its 5-hour window at 90% left beside its weekly window at 96% left; Claude's heading with its clay logo and Ultra chip, its weekly window at 88% left with a saved reset beside its Fable weekly window at 87% left; Codex's heading with its blue OpenAI logo and Pro 200 chip, its weekly window at 100% left with two saved resets" width="800">

With a [CLIProxyAPI or Keeper](quota-sources.md) source, the heading also says when the account's numbers
were observed, notes call out a stale or failing source, and windows Keeper has usage for get **Observed usage** and
**Estimated remaining** under the bar. Here it is with sample data shaped like a Keeper and a CLIProxyAPI source's:

<img src="images/card-summary.png" alt="Quota details with sample data: Claude@dashboard alice under Claude's logo with a Max chip and its observation time, a 5-hour window at 64% left with 1.21M tokens observed (USD 18.40) and 2.15M estimated remaining (USD 32.71), and a weekly window at 41% left with 18.60M tokens observed and 12.93M estimated remaining; Claude@dashboard bob with a Pro chip and a stale Keeper snapshot note; Codex@proxy seat-a under OpenAI's logo with a Pro 100 chip, 81% and 66% left; Codex@proxy seat-b with a Team Business chip, its windows ringed amber at 23% and 12% left with a 1.2× pace row; the estimate disclaimer at the end" width="831">
