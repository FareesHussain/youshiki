# Source menu and bulk category dialog, 27 Oct 2026

Device: iPhone 11. Screen: Browse → Sources → Weeb Central → Popular.

## Defect found

The More button on a source screen never opened a menu. `showMenu()` waited for
`YKExtensionEngine.sourceConfiguration`, an engine round trip that constructs the source in the JVM;
while it ran, the button did nothing. Bulk selection, source settings, display mode and the web view
were all unreachable.

Fix: the menu is built at once. The settings entry is always present and the settings screen shows its
own "This source has no settings." state.

## Bulk add asks for categories

`YKSourceSearchViewController` now opens `YKLibraryCategorySheet` when Add to library runs; the chosen
categories are written to the new entries. Before, the app wrote the default category only.

| Check | Result |
|---|---|
| More opens the menu | `Bulk selection mode`, `Source settings`, display modes (screenshot `01`) |
| Bulk selection mode | enters selection, `1 selected` |
| Add to library | the Set categories sheet lists up to date, binge, catch up, ech, hanga, gallery (screenshot `02`) |
| Cancel | returns to the selection with the count kept |

## Owner data

The test selected One Piece and Blue Lock, both already in the library, so no entry was written.
