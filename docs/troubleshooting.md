# Troubleshooting

| Symptom | Check |
| --- | --- |
| `tern plugin list` isn't `ready` | It prints the error. Tern's log is at `%LOCALAPPDATA%\Tern\Logs\tern.log` |
| No line | The focused pane is omp; its provider has limits; your omp sessions were restarted after installing or updating; `omp plugin list` shows `omp-usage` enabled (if not, run **omp Usage: Set up omp extension** from the palette), or `extensions:` in `config.yml` names it on a line that isn't commented out |
| No line over an omp pane you aren't typing in | The other omp panes in the tab show the line only while they'd all show the same one: Tern gives plugins no way to tell two panes apart. With **Current model** and panes on different models, click into one, or show **All providers** or **Selected providers** |
| The line still moves with Tern's Reduce Motion on | Tern 0.9.40 no longer tells plugins about it. Set **Motion** (Display) to Reduced |
| The line faded and says `as of 25m ago`, or went back to omp's own status | omp hasn't fetched new numbers: run `omp usage` to see why (offline, an expired login). Right after an update, restart your omp sessions: sessions started before it stop writing the numbers |
| `omp Usage couldn't set up its omp extension` | Tern couldn't run `omp plugin`: omp has to be on the `PATH` Tern started with, or be the omp Tern manages. Tern's log has omp's reason and the `omp plugin link …` command to run yourself |
| All/Selected only show the current model, or panes show different numbers | No omp session has written the numbers for 30 minutes. Start or restart an omp session |
| An omp pane over SSH or in WSL shows different numbers, or no line | That's on purpose: the numbers omp Usage reads are this computer's, so those panes show their own omp's status instead. Set the extension up in the omp there (`omp plugin link ./omp` in a clone) and keep omp's extension statuses on (`statusLine.showHookStatus`, on by default) |
| The line says `usage cache too big to read` | The file the extension writes is over 1 MiB (very many accounts and models). Restart your omp sessions: an up-to-date extension writes it much smaller |
| The hover card is cut off at the top of a short pane | It opens above the line, and Tern doesn't tell plugins how tall a pane is. Open the quota details (Alt+Shift+U), or pick a smaller **Card height** |
| A stacked line's rows are cut off, ending in `…` | The pane is narrower than the block's longest row. Tern doesn't tell plugins how wide a pane is, so Stacked can't fall back to one line there. Widen the pane, switch some parts off (**On the line**), pick **Compact**, or pick another **Position** |
| The line ends in three dots and some windows are missing | The pane is narrower than the line, so the windows that don't fit are left out (see [Position](display.md#position)). Hover for the card, widen the pane, pick **Compact**, or switch some parts off (**On the line**) |
| The line shows only shares (`5H 62% · 7D 41%…`), no bars or names | The pane is too narrow for the first window with its bar, so the line shows its short form (see [Position](display.md#position)). Widen the pane, or hover for the card |
| The hover card's text is small | The pane has less room than the card needs, so the card shrinks to stay inside it. Widen the pane, or open the quota details (Alt+Shift+U) |
| A stale or failed source's long note isn't in its warning color in the hover card | An omp session started before this update wrote the note in two parts, without saying what it is. The card joins the parts again; restart your omp sessions for the color |
| The stacked block covers the end of the chat | That's where Stacked sits: over the chat, at the composer's edge. Pick another **Align**, or **Above the bar** or **Under the bar**, which take a line of their own |
| Other extensions' statuses are back in omp's bar | **Other statuses** (Display › On the line) is off: the line doesn't draw them, so omp does |
| omp's usage text shows in other omp panes' bars | omp shows extension statuses in every pane, and omp Usage hides its own there, since the line shows it better. Tern's styles can't tell panes apart, so while any omp pane needs that text as its fallback (over SSH, in WSL, a model with no numbers), it shows in every pane |
| The session cost stays in omp's bar while other segments drop out | That's omp Usage's `bar.css`: Tern cuts the session cost before any status segment, so with a long status line (the `full` preset) it would never show. Keeping it makes Tern drop the lowest-priority segments instead. The same sheet styles the Update omp Usage pill and centers the gauge in its chip |
| The line stopped after an omp or Tern update | omp may have renamed something the plugin reads. Ask omp to fix `omp-usage` |
| No plan on Claude's heading | omp reports Claude's plan since 19.0. Update omp and restart your omp sessions |
| On a Fable model, the Fable window doesn't lead | An omp session started before you updated omp Usage still runs the old extension. Restart your omp sessions |
| Claude's line vanished right after a limit reset | Update to 0.11.1 or later and restart your omp sessions: the weekly window then shows full (`7D 100% left`) until your next request starts it |
| A provider shows only `Gemini details`, and its card says "No usage windows reported right now" | omp reported the provider without any windows. Run `omp usage` to see what omp has for it |
| A provider's card says "Usage unavailable: the provider refused omp's sign-in" or "Turned off in omp" | omp can't read that account's usage, or turned the account off. Log in to it again with `/login` in omp; `omp usage` says the same |
| omp's own usage segment left omp's bar | omp Usage hides it while the line shows numbers, since the line says the same. It's back whenever the line has none |
| No pace in the card | With **Show pace** on **When ahead**, a window under 1.1× has nothing to say: pick **Always** to see every window's pace. Either way there's none in the first tenth of a window, once it's used up, or when omp gives no length or reset time for it. Or **Show pace** is **Off** |
| No alert toasts | Alerts are off by default (**Alerts** in the panel). They toast only crossings, not what was already low when you turned them on (a saved reset within 3 days of expiring is still said), and only numbers less than 30 minutes old |
| Clicking the line does nothing | That's expected: Tern doesn't give plugins clicks on omp's composer. Use the shortcuts, or the gauge in the widget bar |
| Alt+Shift+U or Ctrl+Alt+O does nothing | Another binding took it. Bind `plugin.omp-usage.details` or `plugin.omp-usage.panel` to something else |
| Ctrl+Alt+U brings up a waiting pane instead of the settings | Tern 0.9.53 took Ctrl+Alt+U for **Peek next waiting**. Update to 0.12.6 or later: the panel is on Ctrl+Alt+O |
| Esc doesn't close the quota details or the update card | Tern's footer under them says `press esc to close`, but Tern passes no keys to a plugin's view and keeps Esc for itself, so the plugin can't act on it. Click outside, use **Close** or **Not Now**, or press Ctrl+Shift+W (Tern's **Close block**, or whatever you bound `close_pane` to) |
| No update pill, or no gauge | Add the **Plugin segments** widget to Tern's widget bar (palette › Edit widgets…), or use the panel's Updates section. Checks might also be Off. The gauge only shows while an omp pane has focus |
| The gauge in the widget bar never warns | It only warns while a window in the focused omp pane is at 1.1× its [pace](the-line.md#pace) or more, and never while **Show pace** is Off |
| `omp Usage can't check for updates` | It needs git on `PATH`; a clone needs a branch tracking a remote, and an installed copy needs its `upstream` file naming the repo (`https://github.com/jmazzola/tern-plugin-omp-usage.git`). The toast gives the reason |
| `omp Usage can't tell which version it is` | The repo its `upstream` file names has no commit at the installed version. A fork has to put its own URL in `upstream` |
| A clone stopped loading after an update | It's still linked to the old `omp-usage` folder, which is gone. Run `tern plugin link .` in the repo folder |
| Edits to the plugin's `.luau` files don't show | `tern plugin reload` |

Don't edit Tern's `settings.json` from PowerShell: it adds a BOM, and Tern falls back to its defaults. For external
quota sources, see [their troubleshooting](quota-sources.md#troubleshooting).
