# Mihon 0.21.3 — Add-to-library category dialog and chapter download control (set A, screens 7 and 8)

Device RMX3081, serial `bf948460`. Content window 1080 × 2158 px.
Shots and dumps: `/tmp/ref/screenparity/mihon/D08-source-item-longpress.png|.xml`, `D09-after-cancel-add.png`, `B12-download-queue.png`, `B01-updates.png`.

## Screen 7 — Add to Library categories

### 1. Route and entry

1. Long press a title that is **not** in the library, on a source listing. Observed on `Kiutaku` (Browse → Sources → Kiutaku → long press a cover).
2. The dialog opens directly; there is no intermediate "Add to library?" step.
3. Leave: `Cancel` (also Back) aborts the add; `OK` adds the entry with the checked categories.

### 2. Element table

| Element | Position (px) | Type | Label / content-desc | State | Tap | Result |
|---|---|---|---|---|---|---|
| Scrim | full screen | dim layer | — | — | aborts | not tapped |
| Card | 60,509 → 1020,1868 | rounded dialog, not full width | — | — | — | — |
| Title | 335,624 | text, large | `Set categories` | — | — | — |
| Row `up to date` | 540,788 | clickable row + CheckBox at 204,788 | `up to date` | unchecked | toggles the checkbox | logged by the dump as `CheckBox`, `checked=false` |
| Row `binge` | 540,932 | same | `binge` | unchecked | toggles | — |
| Row `catch up` | 540,1076 | same | `catch up` | unchecked | toggles | — |
| Row `ech` | 540,1220 | same | `ech` | unchecked | toggles | — |
| Row `hanga` | 540,1364 | same | `hanga` | **checked** in the bulk variant (two `hanga` entries selected); unchecked in the source long-press run | toggles | — |
| Row `gallery` | 540,1508 | same | `gallery` | unchecked | toggles | — |
| `Edit` | 219,1724 | text button | `Edit` | — | opens the category editor (create / rename / reorder / delete) | `unknown`: not tapped |
| `Cancel` | 679,1724 | text button | `Cancel` | — | aborts the add | verified: no entry added |
| `OK` | 861,1724 | text button | `OK` | — | adds the entry with the checked categories | `unknown`: not tapped (would change the library) |

The dialog lists the **user categories only**; the built-in `Default` bucket is not offered. There is **no `New category` row**: creation goes through `Edit`.

The same component appears as the bulk action from Library selection (A17) with the identical title, rows and three buttons.

### 3. Gesture table

| Gesture | Where | Result |
|---|---|---|
| Tap | row | toggles that category checkbox |
| Tap | scrim / Back | aborts the add |
| Scroll | card, when more than 6 categories | `unknown`: 6 categories fit without scroll here |

### 4. State matrix

| State | What shows |
|---|---|
| Open, nothing checked | all boxes empty, `OK` still enabled |
| Open, some checked | filled boxes; `OK` applies them |
| Bulk variant | `hanga` pre-checked because the selected entries are in it |
| Empty (no categories) | `unknown`: the app always has at least the `Default` bucket |
| Long list | `unknown` |

### 5. Timing

`not measured`. Reason: no `/system/bin/screenrecord`; the dialog painted inside the 1.5 s of one dump cycle.

### 6. Requirements for Youshiki

1. A long press on a source item MUST open the category dialog for the add, not the detail.
2. The dialog MUST list every user category with a checkbox and MUST NOT list the `Default` bucket.
3. The dialog MUST offer `Edit` (category editor), `Cancel` and `OK`. It MUST NOT offer a separate `New category` row.
4. `Cancel` and Back MUST abort the add and MUST leave the library unchanged.
5. The same dialog MUST serve the bulk library selection.

### 7. Evidence

- `D08-source-item-longpress.png` + `.xml` dialog with 6 unchecked boxes and `Edit` / `Cancel` / `OK`
- `A17-bulk-set-categories.png` + `.xml` same dialog from Library selection, `hanga` checked
- `D09-after-cancel-add.png` after `Cancel`
- `D10-statistics.png` `214 In library`, the same value as before the press

### 8. Restore notes

- `Cancel` was pressed. Statistics then read `214 In library` and `19739` chapters, the pre-run values, so the cancel did not leave a library entry.

---

## Screen 8 — Chapter download control

Coverage warning: no download was started. The budget ended the walk before the chapter download button, the progress ring, the chapter row during a download and the queue actions were exercised. What follows is what was observed, with each gap named.

### 1. Route and entry

1. Chapter row download ring: `Download` at 1033,2140 on the detail (A00) — `48 dp` ring icon.
2. Update row download button: `Download` at 972,580 on Updates (B01).
3. Download queue: More → `Download queue` (358,1018), or re-tap the Updates tab.

### 2. Element table

| Element | Position (px) | Type | Label / content-desc | State | Tap | Result |
|---|---|---|---|---|---|---|
| Chapter download ring | 1033,2140 | icon 48 dp | `Download` | idle: thin circle | `unknown`: **not tapped** (would start a real download of owner content) | — |
| Update row download | 972,580 | icon 48 dp | `Download` | idle: circle with a down arrow | `unknown`: not tapped | — |
| Selection bulk `Download` | 747,2141 (Library), 884,2141 (Updates) | bottom action | `Download` | — | `unknown`: opens the 1 / 5 / 10 / 25 / all / bookmarked menu per the shell inventory | — |
| Queue entry | More → `Download queue` | row | `Download queue` | — | opens the queue | verified |
| Queue empty face | 540,1243 | text | `˙ᯅ˙)` | empty state | — | — |
| Queue empty text | 540,1383 | text | `No downloads` | empty state | — | B12 |
| Queue back | 84,206 | icon | `Navigate up` | — | pops | — |
| Queue title | 393,206 | text | `Download queue` | — | — | — |

### 3. Gesture table

| Gesture | Where | Result |
|---|---|---|
| Tap | ring | `unknown` (starts or opens the 3-action menu: Start / Start now / Cancel) |
| Long press | ring | `unknown` |
| Swipe | queue row | `unknown` |

### 4. State matrix

| State | What shows |
|---|---|
| Queue empty | face `˙ᯅ˙)` + `No downloads` |
| Queued | `unknown`: the queue never held a row during this run |
| Downloading | `unknown` |
| Error | `unknown` |
| Downloaded | chapter rows carry a filled ring and chapters with a download show a check in the row (seen on the library badges, not on a ring) |

### 5. Timing

`not measured` — no download ran.

### 6. Requirements for Youshiki

1. A chapter row MUST carry a download control of 44 pt with a distinct idle, queued, downloading and downloaded look.
2. The control MUST open the three actions `Start`, `Start now`, `Cancel` (Mihon wording) rather than starting at once.
3. The download queue MUST be reachable from More and from the Updates tab.
4. The empty queue MUST show a face and `No downloads`.
5. Progress MUST be visible on the row while the download runs.
6. `Download all`/bulk MUST offer the counts 1, 5, 10, 25, all unread, bookmarked.

### 7. Evidence

- `B12-download-queue.png` empty queue with `No downloads`
- `B01-updates.png` update row download buttons
- `A00-baseline.png` detail chapter rows with the download ring at 1033,2140
- `/Users/farees/dev/indie/youshiki/evidence/2026-10-26-tachimanga-parity/mihon-device-inventory.md` §3.12 for the earlier empty queue capture

### 8. Restore notes

- No download was started, so nothing had to be cancelled. The queue was empty at 13:18 and again nothing was queued at the end (`No downloads`).
- The download icon and every bulk download action were left untouched on purpose: a download writes owner data and needs the owner's Wi-Fi allowance.
