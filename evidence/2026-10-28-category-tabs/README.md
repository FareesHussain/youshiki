# Category hide/unhide and tab swipes, 28 Oct 2026

Device: iPhone 11, UDID 00008030-001524113E51402E. Debug build, team JVVUN7BSSF.

## Root cause of "Hide does nothing"

The **Default** tab has no category id. `setCategory` returns early on an empty id, so the tab
menu offered "Hide from library tabs" for Default and the action did nothing. Default is the
leftmost pill, so this was the first one to press.

Fix: the menu offers Hide only for a real category. Default shows "Edit categories" only, because
Default is the implicit "all entries" tab and has no hidden state.

The eye in Edit categories lists real categories only, which is why a Default-only test looked
like the eye did nothing too.

## Second fix: the row after the eye

The eye wrote `yk.hidden_categories`, but the library tab row did not rebuild. `viewWillAppear`
reloads only when `needsReload` is set. Fix: `YKLibraryViewController` keeps `tabsHiddenIDs` and
rebuilds the row when the stored set differs.

## Fourth fix: the tab row itself swipes

A horizontal drag on the tab row now changes the category, also when the row is wider than the
screen. Before, that drag only scrolled the row, so a finger on the tabs did nothing visible. The
row still scrolls to the selected pill, so every tab stays reachable.

## Third fix: a fallback path

The Library More menu now carries "Edit categories" after Mihon's three update rows, so the eye is
reachable without a long press.

## Device proof on the current build

| Action | Result |
|---|---|
| Long press `Default` | menu shows `Edit categories` only |
| Long press `binge` -> Hide from library tabs | `binge` leaves the row |
| Long press -> Edit categories -> `binge, Show in library` -> eye -> Back | `binge` returns at once |
| Swipe left on the grid, 800 ms pan, 220 pt | `Default` -> `up to date`, content swaps |
| Swipe left on the tab row, 800 ms pan, 160 pt | `Default` -> `up to date`, content swaps |
| Swipe right on the tab row | back to `Default` |
| Swipe left on the Browse pill row | `Sources` -> `Extensions · 31` |
| Swipe right, 800 ms pan, 220 pt | back to `Default` |
| Hide, kill the app, launch | the hidden tab stays hidden; MMKV holds the ids |

The hidden set lives in `Library/Application Support/Youshiki/Preferences/preferences` as
`yk.hidden_categories`, a JSON array of category ids.

## Tool note

A pan whose end point leaves the 414 x 896 viewport is rejected with
`GESTURE_TRAJECTORY_OUT_OF_BOUNDS`. That is the tool, not the app. An earlier note here called it a
product failure.

## Not re-proved

The mid-drag frame where both pages follow the finger. The 27 Oct run holds it for both screens.

## Self-check row

Settings -> Advanced -> Debug information now shows:

```
Hidden library tabs: 2
55F1D099-..., 1BCABD87-...
```

That line reads `yk.hidden_categories` directly. A tap on Hide that does not change this count did
not reach the store. A count that changes but leaves the tab in the row is a row-rebuild fault.

## CPU stress run

Three cycles of Browse -> source -> Latest -> back -> Library on the DEBUG build, with a trace line
for every engine call. 81 lines, no call without a return, app alive at the end. The 03:28 CPU kill
did not reproduce. `engineSlowCallSeconds` (30 s) logs the method if it does.
