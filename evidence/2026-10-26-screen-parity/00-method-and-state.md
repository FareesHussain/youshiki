# Set A — method, device and state ledger

Device: iPhone 11 (iPhone12,1), UDID `00008030-001524113E51402E`, physical, unlocked.
App: Tachimanga v5.2 (525), bundle `com.mangacrush.ios`.
Tool: agent-device 0.21.12.
Evidence root: `/tmp/ref/screenparity/tachimanga/` (PNG + `.txt` AX dumps). Nothing was copied into the repo.

## 1. Method per screen

1. Reach the screen, then save `screenshot` + `snapshot -i` to a numbered pair.
2. Walk every visible control with `press <ref>` (refs preferred; coordinate taps only when AX was unreadable).
3. Record the settled diff, then re-snapshot. Repeat for each gesture class (tap, long press, swipe, pan).
4. Second visit: re-walk the same screen after a state change and compare (scroll position, selection, filter).
5. Restore every changed state before leaving the screen (see §3).

## 2. Tool limits seen in this pass

| Limit | Effect | Workaround used |
|---|---|---|
| Snapshot timeout on Global Search and the Files picker ("regular iOS snapshot presentation requires a valid viewport") | No refs on those surfaces | Screenshot as truth; the diff from the opening action still listed the rows |
| "Fell back to the tree snapshot backend" warning on several screens | Extra nodes, slow | Ignored; refs stayed usable |
| Ref expiry after any device action | `COMMAND_FAILED: ref ... expired` | Fresh `snapshot -i` before each press |
| Coordinate taps in points, not pixels | Two misplaced taps (opened a detail and a reader) | Switched to refs only |
| `--hold-ms` is not a `longpress` flag | One failed call | `longpress <x> <y>` default hold |

## 3. State ledger (opened and closed)

| Change | Where | Restored | Proof |
|---|---|---|---|
| Library entry added (Kemono "bluethebone") by a misplaced tap | Detail | Yes — "In library" pressed, label returned to "Add to Library" | `22-detail-accidental.png`, `23-detail-in-library-tap.png` |
| History row created (reader opened by a misplaced tap) | Reader → History | Yes — row trash → "Clear This Entry?" → Remove | `34-history-row.png`, `37-history-row-menu.png`, `38-history-restored.png` |
| Incognito mode on | History | Yes — toggled back off | `45-history-incognito.png`, `46-history-incognito-off.png` |
| Library sort direction toggled | Filter sheet | Yes — "Reset to default" | `04-library-sort-toggled.png`, `05-library-display.png` |
| Items per row 2 → 10 → 1 → 2 | Display tab | Yes — value reads 2 | `09-items.txt`, `10-items-max.txt` |
| Source display mode Grid → List | Kiutaku source | Yes — Grid re-selected | `76-source-list-mode.png`, `78-state.txt` |
| Chapter sort direction toggled | Chapter sort tab | Yes — "Reset to default" | `86-chapter-sort.png`, `88-state.txt` |
| One chapter downloaded (Page 1) | Detail → Downloads | Yes — "Remove download?" → Remove; Downloaded list empty | `95-download-started.png`, `99-recently-downloaded.png`, `101-download-removed.png` |

Final state: Library empty ("Your library is empty. Add manga from the browse tab.", `120-final-library-empty.png`). History holds the owner's 2 rows only. Downloaded list empty. No setting left changed.

## 4. Timings

Not measured. `agent-device record` was not started in this pass because the request budget ran out before the timing runs. No value is estimated or copied. Every screen file says `not measured` for this reason.

## 5. File map

| File | Screens |
|---|---|
| `01-library.md` | Library root, empty, search, filter sheet (3 tabs), overflow, selection mode |
| `02-updates.md` | Updates root, empty, refresh, overflow, settings dialog |
| `03-history.md` | History rows, search, incognito, remove menu, per-row dialog, selection |
| `04-browse.md` | Browse segments, source rows, Kiutaku source screen, global search |
| `05-extensions.md` | Installed list, catalogue, extension info, install menu, Help/Changelogs |
| `06-detail.md` | Manga detail, chapter list, filter/sort, tracking, web view, overflow |
| `07-categories.md` | Add to Library / Edit Category with 0 categories |
| `08-downloads.md` | Detail download menu, Downloads screen, settings, progress, delete |
