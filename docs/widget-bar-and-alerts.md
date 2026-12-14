# Widget bar and alerts

## Widget bar

Tern has its own AI usage widgets, and they already show each provider's share and when it resets. So omp Usage's
segment in the widget bar only says what they don't: whether you're using a window up too fast.

Most of the time it's just a gauge. While a window in the focused omp pane runs ahead of its [pace](the-line.md#pace) (1.1× or
more), it turns amber and names the provider and the rate:

<img src="images/widget-bar.png" alt="Tern's widget bar under an omp composer on Opus 5.5: omp Usage's segment, a gauge icon and Claude 1.3× pace, in amber" width="400">

With several windows ahead, it names the one furthest ahead, and when two read the same, the one that would run out
first. It follows **Show pace**: set to Off, it never warns. While every window keeps pace, the gauge sits there
alone:

<img src="images/widget-bar-quiet.png" alt="The same widget bar under a composer on GPT-6 Luna, whose weekly window keeps pace: the segment is its gauge icon alone" width="400">

Clicking it opens the settings panel, or the quota details if you set it to (**Widget bar** in the panel).

Tern only shows plugin segments in its **Plugin segments** widget, which you have to place yourself (palette › **Edit
widgets…**), and the gauge shows there while an omp pane has focus.

## Alerts

Off until you turn them on: **Alerts** in the panel, or **omp Usage: Settings… › Alerts…**. Then a toast says when a
window falls to 25%, 10% or 0% left, once for each in a reset period, and as a saved reset's expiry comes near: 3 days,
1 day and 2 hours before it expires, once each. A toast is a warning, and red (an error) at 10% left, used up, or
2 hours before a saved reset expires. Warning toasts need Tern 0.9.54 or later; on 0.9.53 and older they may not show.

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
