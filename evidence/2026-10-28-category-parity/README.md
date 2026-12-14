# Library and Browse tabs against Mihon on the Android phone, 28 Oct 2026

Android: Realme RMX3081, `app.mihon` (Mihon Stable v0.21.2), screen 1080 x 2400.
iPhone: 11, UDID 00008030-001524113E51402E, Debug build.

## What Mihon does, observed on the phone

| Action | Mihon result | Files |
|---|---|---|
| Tab row, six categories | the row is wider than the screen and shows cut labels at both edges | `mihon-library-android.png` |
| Long press a tab | the tab is **selected**. No menu appears | `mihon-tab-longpress-android.png` |
| Drag the tab row | the row **scrolls**; the category does not change | second capture, row moved to `ault / up to date / binge / catch up` |
| Drag the manga grid | the category does **not** change | capture after a 460 px swipe, still `binge` |
| Browse: drag the pill row | **nothing happens**, still Sources | `mihon-browse-sources-android.png` |
| Browse: drag the source list | the tab moves Sources -> **Extensions** | `mihon-browse-extensions-android.png` |
| Hide or show a category | **no such action**. The category dialog has name, order and delete only. Source: `CategoryDialogs.kt`, `CategoryListItem.kt` | — |

## What Youshiki does now

| Action | Result |
|---|---|
| Long press a tab | selects the tab. No menu, as in Mihon |
| Drag a tab row wider than the screen | scrolls the row, as in Mihon |
| Drag a tab row that fits | nothing happens, as in Mihon |
| Drag the grid | nothing happens, as in Mihon |
| Browse: drag the pill row | nothing happens, as in Mihon |
| Browse: drag the content | the tab moves, as in Mihon |
| Hide or show | the eye in Edit categories only, reached from Settings > Library > Edit categories or the Library More menu. Kept as the Tachimanga extra |

The Default tab offers no Hide row, because it has no category id.

## Checks

- `ui-lint` exit 0, BUILD SUCCEEDED.
- Hidden set: Settings > Advanced > Debug information shows `Hidden library tabs: N` and the ids.

## More screen, compared row for row

Mihon and Youshiki both show, in this order:

1. Downloaded only, "Filters all entries in your library"
2. Incognito mode, "Pauses reading history"
3. Download queue
4. Categories
5. Statistics
6. Data and storage
7. Settings
8. Support Us
9. About
10. Help

`mihon-more-android.png`, `youshiki-more-ios.png`. Mihon edits categories from this row, so a user
does not need a tab long press. Youshiki opens the same screen from there, and its eye hides and
shows a category.

## Library gestures, final state on the iPhone 11

- Tab tap: selects.
- Tab long press: selects, no menu.
- Grid drag: nothing.
- Fitted row drag: nothing.
- Wide row drag: scrolls the row.
- `binge` hidden with the eye: the row drops it. Eye again: it returns.
