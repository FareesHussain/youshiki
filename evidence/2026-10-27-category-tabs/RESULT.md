# Category tabs: swipe, scroll, hide and unhide, 27 Oct 2026

Device: iPhone 11, UDID `00008030-001524113E51402E`.

## Result

| Check | Result |
|---|---|
| Category swipe | A right swipe on the grid moved gallery → hanga |
| Pill row scrolls when it overflows | A drag on the row revealed gallery at the right edge |
| Pill tap | Selects the category |
| Long press on a tab | Opens Hide from library tabs and Edit categories (screenshot `01`) |
| Hide the open category | The tab leaves the row and the library selects Default |
| Unhide | The tab returns to the row after the next appearance |
| Browse swipe | A left swipe moved Sources → Extensions · 30 (screenshot `02`) |

## Defect found and fixed

1. The long press on a tab never opened the menu. Each pill carried its own recognizer, and the
   row is a scroll view, which cancels a subview's press once it decides not to scroll. `YKPills`
   now holds one recognizer on the row and resolves the pill from the touch point.
2. Hiding the open category jumped to the last tab, whatever it was. The rebuild now falls back to
   the Default tab, which always holds every entry, and stores that index.

## Owner data

`hanga` and `gallery` were hidden and shown again during the test. Both are visible now.
