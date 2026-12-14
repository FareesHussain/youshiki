# History, Updates and Feed against the Android app

Documents the 28 Oct comparison pass. The Android Komikku is the reference; the iOS app is the
target.

## Compared

| Screen | Result |
|---|---|
| Updates | matches: filter, calendar and refresh actions; "Library last updated"; day sections; check button |
| History | top bar had search and remove, no filter; the row had no page; the remove icon did not match |
| More | the last item was a row; the Android app shows a centred bordered "Sponsor Me" button |
| Browse Feed | the card row drew the title over the cover; the Android app prints it under the cover |
| Manga detail | matches: download, chapter filter and overflow actions; the four action buttons |

## Code changes in this pass (built, lint clean, device pass pending)

1. History row prints "Page: n" when the chapter has progress.
2. History gains the funnel: `YKHistoryFilterSheet` with Unfinished manga, Unfinished chapter and
   Non-library entries, stored under `pref_filter_history_*`.
3. History remove action uses the checklist symbol, as the Android bar does.
4. `YKGlobalCarouselCell` draws the title under the cover with 34 pt more height, so the Feed and
   Global search cards match the Android card row.
5. More ends with a centred bordered "Sponsor Me" button instead of a "Support Us" row.

## Why the device pass is missing

The iPhone 11 locked during the pass. `devicectl` installs and launches, but the UI automation runner
refuses to start on a locked device. Unlock the phone and re-run the four checks: History page line,
History funnel, Feed card titles, More sponsor button.

## Settings list diff (captured, not yet changed)

Android Komikku Stable 1.14.1: Appearance, Library, Reader, Downloads, Tracking, **Connections**,
Browse, Data and storage, Security and privacy, Advanced, About (with the version under it).

The iOS app: General, Appearance, Library, Reader, Downloads, Tracking, Browse, Data and storage,
Security and privacy, Advanced, About.

- Missing: **Connections** (Discord RPC in the Android fork). That is an external Discord client
  integration; it is not started.
- Extra: **General**. It keeps the language and the app-wide date options that the Android app folds
  into Appearance. Kept for now: removing it would move live settings.

## Manga detail and Extensions search diff (captured, not yet changed)

Manga detail, scrolled (`reference-android-detail-chapters.png`): the iOS screen already has the
genre row, Suggestions with titles under the covers, the chapter count and the per-row download
button. Two items are absent:

- **See Recommendations** and its screen. Komikku builds it from local library metadata through its
  own pseudo-sources (`exh/recs`); it is a separate browse engine, not a network service.
- The genre row's own thin scrollbar. The house rule forbids scroll indicators, so this conflict
  resolves in favour of the house rule.

Search screen (`reference-android-extensions-search.png`): the field, a checklist action and the
**All** and **Has results** pills. The Komikku source shows those pills come from
`GlobalSearchToolbar.kt`, so this is the global search screen, and the iOS global search already
carries both pills.

## Reader settings diff (captured, code change made)

Android Reader screen: Default reading mode, Double tap animation speed, Show reading mode, Show tap
zones overlay, Smaller tap zones, Force horizontal seekbar, Show vertical seekbar in landscape,
Left-handed vertical seekbar, then a Display section.

The iOS Reader screen groups the same areas into seven screens (Reading mode, Page layout, Tap zones,
Bottom toolbar, Background color, Side padding, Advanced) plus reader-sheet cards. Two Android rows
had no control at all and are now on **Advanced**:

- **Show reading mode** toggle, key `pref_show_reading_mode` (already read by the reader).
- **Double tap animation speed** slider, key `pref_double_tap_anim_speed`, 0–1000 ms in 50 ms steps,
  shown in seconds.

The three seekbar rows have no iOS counterpart: this reader draws no vertical seekbar, so the
settings would do nothing. They are not added.

## Feed bar and card size (code change made)

Android Feed: three top actions (add, order, checklist selection) and cards about 104 pt wide with
two-line titles. The iOS Feed gains the checklist action (starts selection with nothing chosen) and
the shared card cell drops to 104 pt.

## Pending device checks (phone locked)

1. History "Page: n".
2. History funnel and its three rules.
3. History checklist remove icon.
4. Feed and Global search titles under the covers.
5. More "Sponsor Me" button.
6. Feed third action and the 104 pt cards.
7. Reader Advanced: Show reading mode and Double tap animation speed.
