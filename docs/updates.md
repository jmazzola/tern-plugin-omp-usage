# Updates

The plugin checks its repo every 6 hours (or Hourly, Daily, Weekly, or Off in the panel): a clone checks its remote,
and an installed copy checks a copy of the repo it keeps in its data folder. When there's a new version, a toast says
so once, and an **Update omp Usage** pill sits in the widget bar until you deal with it:

<img src="images/update-status.png" alt="The settings panel's Updates section: omp Usage 0.12.6 is available, You have 0.12.5, with Download Update and What's New, the Check automatically pills on Every 6 hours, the panel's bottom bar with Ctrl Alt O opens this panel, and in the widget bar below, the Update omp Usage pill beside omp Usage's gauge" width="527">

The pill and the gauge are plugin segments, so they only show while the widget bar has its **Plugin segments** widget
(palette › Edit widgets…).

Click the pill (or **What's New**, or **Check for Updates**) for the update card: the version that's out, the one you
have, and every new commit in full, newest first: its subject, hash, age, author and web link, then its message with
git's line wraps joined. Only past 256 KB of notes does it stop, after a whole commit (the newest always shows), and
end with how many older commits it left out (a link to them, for a repo on the web).

<img src="images/update-card.png" alt="The update card: omp Usage 0.8.0 is available, You have 0.7.10 · 1 new commit, and under What's new the commit 0.8.0: Show pace, fade old numbers and update safely, with its list of changes (pace in the hover card and quota details, shown when you're ahead, for every window or not at all; the widget bar's warning when a window runs ahead of its pace; opt-in alerts; fading old numbers; reset times; the line no longer running into omp's own rows above the composer; safe updates; fewer omp usage runs; no extension statuses to turn on) and Restart your omp sessions after updating, then Download Update, Skip This Version and Not Now" width="926">

| Button | What it does |
| --- | --- |
| **Download Update** | Brings the plugin (and an installed copy's omp extension) up to date and reloads it. The toast says if omp sessions need a restart |
| **Skip This Version** | Hides the pill until the next plugin change |
| **Not Now** | Closes the card. The pill stays |

A click outside the card closes it too, and so does Ctrl+Shift+W (Tern's **Close block**). Esc doesn't, though Tern's
footer under the card says so (see [Troubleshooting](troubleshooting.md)). The card takes the keyboard while it's open,
so nothing you type reaches the omp pane behind it.

**Restart your omp sessions after an update** that changes the omp extension. A running session keeps the extension
it started with, so what the update changed in the extension isn't there until you do. From 1.0.2 on, old sessions keep
the numbers coming until an updated one takes over; sessions started on 1.0.1 or earlier stop writing them at the
update, so the line fades and then falls back to omp's own status. When only those are open, a toast says
**Restart your omp sessions** every 15 minutes until you do; one restarted session is enough. A restart means the omp
process ends: close the pane and resume the session, or quit omp and start it again. From omp 19.8.15 on, typing
`/reload keep` in the session does it too: omp loads the new extension and the session goes on.

Open settings panels step aside while the update lands, so nothing flashes half-drawn:

<img src="images/update-landing.png" alt="Updating omp Usage to 0.3.0, Downloading the update and reloading the plugin, then the toast omp Usage updated to 0.3.0" width="778">

When omp's link to the extension has to change, it tells you. That's the first time 0.7.0 or later loads after an
update (which also deletes the `~/.omp/agent/extensions/usage-remaining.js` loader that 0.5.2 to 0.6.x wrote), or
after the plugin's folder moved:

<img src="images/toast-extension-updated.png" alt="The toast omp Usage updated its omp extension, Restart omp sessions to use it" width="549">

The panel's Updates section, on its **Alerts & updates** tab, says where things stand:

| It says | Meaning |
| --- | --- |
| **omp Usage 0.8.0 is up to date** · Checked 5m ago | The last check worked and found nothing new. It only says up to date after a check that worked |
| **omp Usage 0.8.1 is available** · You have 0.8.0 | An update is waiting: **Download Update** or **What's New** |
| **Skipped 0.8.1** | You skipped that version. **Check for Updates** offers it again |
| **Couldn't check for updates**, with the reason | The last check failed: offline, no git, no upstream. Try again in a moment |
| **This clone has commits of its own** | Your clone has commits the repo doesn't. Merge by hand: `git pull` |
| **Finishing the update to 0.8.1** | An installed copy whose update was cut short (Tern closed, a reload) finishes it as soon as it can |

And the toasts an update can bring: **omp Usage updated to X** when it's done, **omp Usage didn't update** with the
reason when nothing changed, **omp Usage finished updating to X** when an update that was cut short finishes on the
next load, and **omp Usage couldn't finish updating to X** with the reason when that fails (the next load or check
tries again). **omp Usage is up to date** answers a check you asked for.

A few things to know:

- commits that only touch the README, `docs/`, `.omp/`, `.github/`, `tests/` or `package.json` don't count. They
  don't light the pill, and come along with the next real update.
- a merged pull request shows up as one entry (its merge), not every commit in it
- it never merges or rebases your work in a clone. With local commits, or edits in the way, update by hand:
  `git pull`, then `tern plugin reload`.
- an installed copy updates safely: it writes the new files beside the old ones first and `plugin.toml` last, so a
  copy cut short still says its old version and finishes the update on its next load. It only copies the plugin's
  own files, deletes the ones the update removed, and doesn't download the whole repo again after `git gc`.
- updates need git on your `PATH`, installed copies included
- an installed copy updates from whatever repo its `upstream` file names, read on every check. A fork puts its own
  URL there, and updates leave that file alone.
