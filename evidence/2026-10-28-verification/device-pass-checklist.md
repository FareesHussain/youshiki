# Device pass checklist, iPhone 11

Run after the restart, with the phone unlocked and awake. One line per check: what to open, what to do,
what counts as a pass. Record a screenshot per row under `evidence/2026-10-28-device-pass/`.

## Before the screens

1. `xcrun devicectl list devices` answers in about a second.
2. `scripts/install-device.sh plain` builds, signs, installs and launches.
3. The app reaches the library without a crash.

## Screens

| # | Open | Do | Pass looks like |
|---|---|---|---|
| 1 | Library | Long-press a cover, choose Select, check the count | Selection bar replaces the pills, count matches |
| 2 | History | Scroll one row | Row shows cover, title and "Page: n"; the funnel filters |
| 3 | History | Tap the checklist icon in the top bar | Selection mode starts, no reload of the list |
| 4 | Browse → Feed | Look at the third top-bar action | Three actions, the third acts on the feed |
| 5 | Library | Long-press empty space | Cards measure 104 pt wide in the phone layout |
| 6 | Reader | Open a chapter, tap the top bar | "Show reading mode" and the double-tap speed control appear in Settings → Reader → Advanced |
| 7 | Library | Swipe left over the grid | The next category follows the finger and commits past 30 % |
| 8 | Browse | Swipe left over the Sources list | The Feed tab follows the finger and commits past 30 % |
| 9 | Settings → Advanced → Data | Read the two new rows | "Clear database" and "Reindex downloads" appear with their summaries |
| 10 | Settings → Advanced → Data | Tap Clear database, confirm | Banner "Database cleared." and the library count unchanged |
| 11 | Settings → Advanced → Data | Tap Reindex downloads | Banner with a count; a second tap adds 0 |
| 12 | More → Statistics | Scroll to Tracking | Tracked titles, mean score (or "—"), titles in global update |
| 13 | Downloads | Drag one queued row | The order changes and survives a relaunch |
| 14 | Settings → Reader | Read the new rows | Skip read, skip filtered, load ahead on Wi-Fi, crop borders, crop borders in Webtoon, rotate wide pages, invert rotation, default orientation |
| 15 | Settings → Reader | Change default orientation, open a chapter | The reader asks for that rotation |

## After the screens

- Re-apply the VoiceOver patch from `PLAN.md` (move up and move down on a queued row), then build,
  `ui-lint` and the 26 checks again.
- Save one screenshot per row, and append the result to `AUDIT.md` with the date and build.
