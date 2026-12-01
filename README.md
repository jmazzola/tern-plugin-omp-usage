# tern-plugin-omp-usage

Your omp usage limits, right above the omp composer's context bar in [Tern](https://stencil.so/tern): every window's
share, its reset and its saved resets where you're already looking, and a card with the rest on hover.

<img src="docs/images/line-hero.png" alt="The usage line above the omp composer with All providers and Provider logo on: Claude's clay logo and name, its weekly window at 88% left with a saved reset and its Fable weekly window at 87% left, then OpenAI's blue logo for Codex at 100% left with two saved resets; above it the hover card, Usage, with a heading per provider led by its logo and plan pill (Ultra, Pro 200), each window's share, bar, reset time and saved resets, and the shortcuts for the details and settings" width="748">

## Quick start

1. In a terminal (or Tern's Preferences › Plugins › Install):

   ```sh
   tern plugin install github.com/jmazzola/tern-plugin-omp-usage
   ```

2. **Restart your omp sessions** when the toast says it's installed.
3. Click into an omp pane. Within a few seconds the line shows above the context bar (`2% ──── 1M`). Hover it for
   the card, press Alt+Shift+U for the quota details and Ctrl+Alt+U for the settings.

You need Tern with plugins on, and omp signed in to an account with limits (`omp usage` should list them) or an
[external quota source](docs/quota-sources.md). [Install](docs/install.md) has the details and what to do when it
can't set itself up.

## What it does

Tern's widget bar can show stats too, but it lives at the edge of the window. This sits where you look while you
work: above the composer, every time you glance down.

- **Follows your model.** The active model's provider (anything `omp usage` reports: Claude, Codex, Kimi, Gemini,
  Grok, Muse Code, …), within ~2 s of Alt+P, or a subagent's while you view its transcript. Or every provider, or
  the ones you pick, in your order. On a Fable or Mythos model, the Fable weekly window leads.
- **Reads at a glance.** A bar per window in its provider's colors, amber at 25% left, red at 10%, with a comet when
  a share changes. Saved resets show as `+N`. Numbers older than 10 minutes fade and say how old they are.
  [The line and its card](docs/the-line.md)
- **Looks how you want.** Four styles, above the context bar, under it or stacked, at the composer's left, middle or
  right; each provider by its logo, its name or both; shares as what's left or what's used; motion or none.
  [Display](docs/display.md)
- **Several accounts.** All of them, the one you pick, or combined (all in one, or by plan), each with its plan as a
  pill. [Settings › Several accounts](docs/settings.md#several-accounts)
- **Pace.** When you're using a window up faster than its time runs out, the card says how fast and when it would run
  dry (`1.2× pace · empty ~2d`). [Pace](docs/the-line.md#pace)
- **Quota details** (Alt+Shift+U): every account and window in full, in a view of its own.
  [Quota details](docs/quota-details.md)
- **A widget bar gauge and alerts.** A gauge that warns when a window runs ahead of its pace, and if you want them,
  toasts at 25%, 10% and 0% left. [Widget bar and alerts](docs/widget-bar-and-alerts.md)
- **External quota sources.** CLIProxyAPI and CPA Usage Keeper accounts next to omp's own, with Keeper's tokens,
  cost and estimates. [External quota sources](docs/quota-sources.md)
- **Every omp pane.** The same numbers in every pane, and the line over the omp panes beside the one you're in.
- **Looks after itself.** Installs from Tern, sets up its own omp extension, and updates like Tern does: an
  **Update omp Usage** pill, one click to see what's new and install it. [Updates](docs/updates.md)

## Documentation

| Page | What's in it |
| --- | --- |
| [Install](docs/install.md) | Installing, linking a clone, and turning it off or removing it |
| [The line and its card](docs/the-line.md) | What the line and the hover card show, pace, and how old the numbers are |
| [Display](docs/display.md) | Style, position, alignment, what shows on the line (provider logos too), shares and motion |
| [Settings](docs/settings.md) | The settings panel and the palette's menus, several accounts, combining them |
| [Quota details](docs/quota-details.md) | The full view of every account and window |
| [Widget bar and alerts](docs/widget-bar-and-alerts.md) | The gauge in Tern's widget bar, and alert toasts |
| [External quota sources](docs/quota-sources.md) | CLIProxyAPI and CPA Usage Keeper |
| [Updates](docs/updates.md) | How it updates, the update card, and what each status means |
| [Troubleshooting](docs/troubleshooting.md) | When something's missing or looks wrong |
| [How it works](docs/development.md) | The parts, the cache every pane reads, the tests |

Provider logos are LobeHub's [lobe-icons](https://github.com/lobehub/lobe-icons) (MIT).
