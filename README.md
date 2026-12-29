# tern-plugin-omp-usage

Your omp usage limits, near your omp composer's context bar in [Tern](https://github.com/stencil-hq/tern):

<img src="docs/images/line-overview.png" alt="The usage line above the omp composer with All providers and Provider logo on: Stencil's cyan logo and name with its 5-hour window at 90% left and weekly window at 96% left, Claude's clay logo and name with its weekly window at 88% left with a saved reset and its Fable weekly window at 87% left, then OpenAI's blue logo for Codex at 100% left with two saved resets; above it the hover card, Usage, with a heading per provider led by its plan pill (Max, Ultra, Pro 200), each window's share, bar, reset time and saved resets, and the shortcuts for the details and settings" width="748">

## Quick start

1. In a terminal (or Tern's Preferences › Plugins › Install):

   ```sh
   tern plugin install github.com/jmazzola/tern-plugin-omp-usage
   ```

2. **Restart your omp sessions** when the toast says it's installed, or type `/reload keep` in them (omp 19.8.15 or
   later).
3. Click into an omp pane. Within a few seconds the line shows above the context bar (`2% ──── 1M`). Hover it for
   the card, press Alt+Shift+U for the quota details and Ctrl+Alt+O for the settings.

You need Tern with plugins on, and omp signed in to an account with limits (`omp usage` should list them) or an
[external quota source](docs/quota-sources.md). [Install](docs/install.md) has the details and what to do when it
can't set itself up.

## What it does

Tern's widget bar can show stats too, but it lives at the edge of the window. This sits right where you're already
looking while you work: above the composer, every time you glance down, without leaving the session.

- [follows your model](docs/settings.md): the active model's provider (anything `omp usage` reports - Claude, Codex,
  Kimi, Gemini, Grok, Muse Code, …), switching within ~2 s of Alt+P, or a subagent's model while you're viewing its
  transcript. New providers and windows just show up. Or it shows every provider, or only the ones you pick, in your
  order.
- [several accounts on one provider](docs/settings.md#several-accounts): all of them, only the one you pick, or
  combined into one set of windows (all in one, or by plan). Switch any of them off to leave it out.
- [reads at a glance](docs/the-line.md): a bar per window in its provider's colors, amber at 25% left, red at 10%.
  When a share changes, a comet runs the bar to its new level. Saved resets show as `+N` (`+NF` for Claude's Fable
  resets). The window your model draws on leads: Fable's weekly one on a Fable or Mythos model, Cursor's second quota
  on Claude or GPT through Cursor.
- [pace](docs/the-line.md#pace): when you're using a window up faster than its time runs out, its bar turns amber and
  the card says when it would run dry (`1.2× pace · empty ~2d`). Set to Always, every bar shows what will be left at
  its reset if you go on like this.
- [time](docs/the-line.md#time-on-the-bars), if you turn it on: a thin mark on every bar shows how much of its
  window's time is left, and the card says how far along it is (`day 4 of 7`).
- [honest about old numbers](docs/the-line.md#how-old-the-numbers-are): numbers older than 10 minutes fade and say
  how old they are (`as of 21m ago`), and after 30 minutes the line goes back to omp's own status.
- [says what you can still spend](docs/display.md#credits), if you turn it on: when a window runs out, your Codex
  credits, Claude extra usage and the like take its place on the line (`7D 48,200 credits`), or they always do
- [looks how you want](docs/display.md): five styles (Instrument, Blocks `▰▰▰▱` slanted or upright, Dial `◔`, Ring,
  Compact text), above the context bar, under it, or stacked a row per window, at the composer's left, middle or
  right. You pick which parts show (a provider's logo, its name or both), whether shares say what's left or what's
  used, and whether it moves
- [stays readable](docs/settings.md): the line sits on a strip of Liquid Glass (or a solid one, or none), so the
  chat scrolling under the composer only shows through it softened
- [a hover card that fits](docs/settings.md): you set how many rows it can take, and past that, providers and
  accounts sum up instead of running off the screen. [Its background](docs/the-line.md#card-background) is Tern's
  popover color, a deeper one, one tinted in the provider's color, Liquid Glass, or a color of your own
- [quota details](docs/quota-details.md) (Alt+Shift+U): every account and window in full, in a view of its own
- [a settings panel](docs/settings.md) (Ctrl+Alt+O), in four tabs, for all of the above, each provider's windows and
  colors, and each account's plan (`Ultra`, `Pro 200`)
- [the widget bar](docs/widget-bar-and-alerts.md#widget-bar): an omp Usage widget with the lead window of the
  provider you're using (`Claude 5H 62%`) or the one with the least left, and a card of every window, in full or a
  row each, a tab per provider (Tern 0.9.61 or later), set up in the panel; and a gauge that stays quiet until a
  window in the focused omp pane runs ahead of its pace, then warns (`Claude 1.4× pace`)
- [alerts](docs/widget-bar-and-alerts.md#alerts), if you turn them on: one toast when a window falls to 25%, 10% or
  0% left, and 3 days, 1 day and 2 hours before a saved reset expires
- [CLIProxyAPI and CPA Usage Keeper](docs/quota-sources.md), if you use them: their accounts next to omp's own, and
  from Keeper, the tokens and API-equivalent cost each window has used and roughly what's left
- [the same numbers in every pane](docs/the-line.md), even though every omp session checks usage on its own clock,
  and the line over the omp panes beside the one you're in too
- [installs from Tern](docs/install.md) and sets up its own omp extension
- [updates itself](docs/updates.md) like Tern does: an **Update omp Usage** pill in the widget bar, one click to see
  what's new and install it. Nothing pops up over your work.

## How it checks your usage

omp Usage is an unofficial plugin. It has omp check your limits every few minutes, with the logins you already use in
omp. Hiding a provider takes it off the line, but its checks go on. With [Credits](docs/display.md#credits) on and an
omp before 19.8.16, omp Usage also reads your Codex balance itself, under its own name.

Neither Anthropic nor OpenAI clearly allows automated checks like these, so there may be some risk to your account.
Claude is the stricter one: its [terms](https://www.anthropic.com/legal/consumer-terms) limit automated access and
[rule out](https://support.claude.com/en/articles/13189465-log-in-to-your-claude-account) tools that misrepresent what
they are, and omp's Claude check identifies itself as Claude Code. With
[CLIProxyAPI](docs/quota-sources.md#cliproxyapi), omp Usage's own checks identify themselves as the official apps too.

## More

- [Install](docs/install.md): installing, linking a clone, turning it off or removing it
- [The line and its card](docs/the-line.md): what they show, pace, and how old the numbers are
- [Display](docs/display.md): style, position, align, what's on the line, shares, credits and motion
- [Settings](docs/settings.md): the panel, the palette's menus, and several accounts
- [Quota details](docs/quota-details.md)
- [Widget bar and alerts](docs/widget-bar-and-alerts.md)
- [External quota sources](docs/quota-sources.md): CLIProxyAPI and CPA Usage Keeper
- [Updates](docs/updates.md): how it updates and what each status means
- [Troubleshooting](docs/troubleshooting.md)
- [How it works](docs/development.md): the parts, the cache every pane reads, the tests

Provider logos are LobeHub's [lobe-icons](https://github.com/lobehub/lobe-icons) (MIT), Stencil's from
[a pull request there](https://github.com/lobehub/lobe-icons/pull/506).
