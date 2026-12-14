# Mihon 0.21.3 — Extensions (set A, screen 5)

Device RMX3081, serial `bf948460`. Content window 1080 × 2158 px. Visits: 13:36 and 13:41.
Shots and dumps: `/tmp/ref/screenparity/mihon/E*.png|.xml`.

## 1. Route and entry

1. Browse tab → text tab `Extensions` (502,374).
2. Leave: `Sources` / `Migrate` tab, another bottom tab, or Back → Library.
3. Pushed: extension filter, extension stores, extension info (details).

## 2. Element table

| Element | Position (px) | Type | Label / content-desc | State | Tap | Long press | Swipe | Result |
|---|---|---|---|---|---|---|---|---|
| Title | 112,206 | text | `Browse` | title does not change on this tab | — | — | — | — |
| Search | 852,206 | icon | `Search` | on | filters the installed list in place (same toolbar field pattern as Library) | — | — | not retyped after the filter check: see 8 |
| More options | 996,206 | icon | `More options` | on | popup `Filter`, `Extension stores` | — | — | E02 |
| — `Filter` | 569,240 | popup row | `Filter` | — | pushes the language filter | — | — | E03 |
| — `Extension stores` | 664,384 | popup row | `Extension stores` | — | pushes the store list | — | — | E04 |
| Banner | 379,542 | text + pill | `Updates pending` with `Update all` (871,542) | shown only when updates exist | `Update all` installs updates | — | — | **not tapped**: installing an extension is out of bounds |
| Row | 1080 × 202 | clickable + long-clickable | — | — | opens Extension info | none observed | scroll | — |
| Row icon | 114,665 | 96 px | — | — | — | — | — | — |
| Row name | 307,665 | text | `8Muses` | — | opens info | — | — | — |
| Row repo | 313,714 | text | `Keiyoushi` | — | opens info | — | — | — |
| Row meta | 346,764 | text | `English • 1.4.2` | — | opens info | — | — | — |
| Warning chip | 514,764 | pill | `18+` | — | opens info | — | — | — |
| Settings | 792,715 | icon | `Settings` | on | opens Extension info at the per-source section | — | — | E05 |
| Update | 960,715 | icon | `Update` | shown when a newer version exists | installs that update | — | — | **not tapped** |
| Bottom nav | as Library | 5 tabs | `Browse` selected, badge `12` | — | — | — | — | the badge is the count of pending extension updates |

A row for an extension with no update shows no `Update` button (rows below the fold in E01 follow the same layout).

### Extension filter screen (E03)

| Element | Position | Type | Label | State | Tap result |
|---|---|---|---|---|---|
| Back | 84,206 | icon | `Navigate up` | — | pops |
| Title | 95,388 | text | `Extensions` | — | — |
| Language row | 1080 × 172 | switch row + switch at 620,388 | `Multi` | on | enables that language |
| Language row | 116,560 | switch row | `English` | on | — |
| Language row | 150,732 | switch row | `Abkhazian` … `Chuvash` | off | — |

The list is alphabetical and starts with the pseudo-languages `Multi` and `English` on top.

### Extension stores (E04)

| Element | Position | Type | Label | Tap result |
|---|---|---|---|---|
| Back | 84,206 | icon | `Navigate up` | pops |
| Title | 381,206 | text | `Extension stores` | — |
| Refresh | 996,206 | icon | `Refresh` | re-fetches the store index |
| Store row | 314,410 | text | `Keiyoushi` | — |
| Open in browser | 528,518 | icon | `Open in browser` | leaves the app (not tapped) |
| second action | 672,518 | icon | (download/refresh glyph) | not tapped |
| Copy to clipboard | 816,518 | icon | `Copy to clipboard` | copies the index URL |
| Delete | 960,518 | icon | `Delete` | removes the store (not tapped) |
| FAB | 894,2105 | FAB | add store | opens the add-store dialog (not tapped) |

### Extension info (E05, E06)

| Element | Position | Type | Label | State | Tap result |
|---|---|---|---|---|---|
| Back | 84,206 | icon | `Navigate up` | — | pops |
| Title | 393,206 | text | `Extension info` | — | — |
| More options | 996,206 | icon | — | — | popup `Enable all`, `Disable all`, `Clear cookies` (E06) |
| Header | 540,616 | card | icon, name `8Muses`, package `eu.kanade.tachiyomi.extension.en.eightmuses`, repo `Keiyoushi` | — | — |
| Stat | 195,958 | text | `1.4.2` / `Version` | — | — |
| Stat | 540,958 | text | `English` / `Language` | — | — |
| Stat | 885,958 | text | `18+` / `Warning ⓘ` | — | — |
| Uninstall | 282,1149 | outlined button | `Uninstall` | — | removes the extension (not tapped) |
| App info | 798,1149 | filled button | `App info` | — | opens the system app screen (not tapped) |
| Incognito mode | 368,1307 | switch row | `Incognito mode`, `Pause reading history for extension` | off | pauses history for this extension |
| Source switch | 116,1526 | switch row | source name / language | on | enables or disables that source |

## 3. Gesture table

| Gesture | Where | Result |
|---|---|---|
| Tap | row | opens Extension info |
| Tap | gear | opens Extension info |
| Tap | Update arrow | starts an install (not performed) |
| Tap | `Update all` | starts all installs (not performed) |
| Long press | row | no dialog observed |
| Swipe up / down | list | scrolls |
| Back | pushed screen | pops |

## 4. State matrix

| State | What shows |
|---|---|
| Content, updates pending | banner with `Update all`, `Update` arrow on every row that has an update |
| Content, no updates | no banner; no update arrows (not reached: 12 updates pending) |
| Installing | not reached (install refused) |
| Empty (no extensions) | not reached: would need to uninstall |
| Filter with a language off | list hides that language (not applied; would need a switch) |
| Error | none observed |

## 5. Timing

`not measured`. Reason: no `/system/bin/screenrecord`, dump cost ≈ 1.5 s. Observed: the store list and the info screen painted within 2 s of the tap.

## 5b. Install flow — not measured

The store/catalogue rows and the install path (`Update`, `Update all`, store add) were **not** exercised: the task forbids installing an extension. The catalogue itself (available extensions not installed) is not visible on this device because the Extensions tab lists only installed ones; the available list lives behind the store, and the app hides not-installed extensions when their content warning is filtered (`Allowed content warnings` = `Safe, Mixed, 18+`).

## 6. Requirements for Youshiki

1. The Extensions tab MUST list installed extensions with icon, name, repo, `Language • version` and a content-warning chip.
2. A row MUST offer a settings action and, only when an update exists, an update action.
3. A banner with `Update all` MUST appear only while updates are pending.
4. The overflow MUST offer `Filter` and `Extension stores`.
5. The extension filter MUST be a per-language switch list with the installed languages on top.
6. Extension stores MUST list one row per store with open, copy, refresh and delete actions, and an add action.
7. Extension info MUST show icon, name, package id, repo, three stats (version, language, warning), `Uninstall` and `App info`.
8. Extension info MUST offer a per-extension incognito switch and one switch per source.
9. The info overflow MUST offer `Enable all`, `Disable all` and `Clear cookies`.
10. The Extensions tab badge MUST equal the number of extensions with a pending update.

## 7. Evidence

- `E01-extensions.png` installed list + `Updates pending` banner
- `E02-extensions-more.png` overflow; `E03-extension-filter.png` language switches
- `E04-extension-stores.png`; `E05-extension-details.png`; `E06-extension-details-overflow.png`
- `E08-source-allporn.png` per-source entry from a source page

## 8. Restore notes

- Nothing installed, updated, uninstalled, enabled, disabled or cleared. No store added or deleted.
- `Update all`, `Update`, `Uninstall`, `App info`, `Open in browser`, `Delete`, `Clear cookies`, `Enable all`, `Disable all` and every switch were left untouched; the final state matches the entry state (12 updates pending, one store `Keiyoushi`).
- The extension list still shows `12` pending updates at the end of the run.
