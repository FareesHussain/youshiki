# Mihon 0.21.3 — History (set A, screen 3)

Device RMX3081, serial `bf948460`. Content window 1080 × 2158 px. Two visits: 13:20 and 13:27.
Shots and dumps: `/tmp/ref/screenparity/mihon/C*.png|.xml`.

## 1. Route and entry

1. Bottom tab `History` (index 2), at 540,2129.
2. Leave: another tab, or Back. Back from History returns to the **Library** tab (observed: two Backs from a manga detail landed on Library, not History).
3. A tap on a row opens the **reader**; a tap on the row cover opens the **manga detail**.

## 2. Element table

| Element | Position (px) | Type | Label / content-desc | State | Tap | Long press | Swipe | Result |
|---|---|---|---|---|---|---|---|---|
| Title | 142,206 | text 20 sp | `History` | — | — | — | — | — |
| Search | 852,206 | icon | `Search` | on | opens search mode | — | — | toolbar swaps to field + `Reset` + `Clear history`; keyboard up |
| Clear history | 996,206 | icon | `Clear history` | on | opens confirm dialog | — | — | `Remove everything` / `Are you sure? All history will be lost.` / `Cancel` `OK` (C20); dialog cancelled |
| Search field | 468,206 | EditText | hint `Search…` | — | focuses | — | — | filters rows as you type |
| `Reset` | 852,206 in search | icon | `Reset` | — | clears the query | — | — | list shows all rows again |
| Back (search) | 84,206 | icon | `Navigate up` | — | leaves search | — | — | query is kept for the next search open (C18) |
| Day header | 101,353 | text, sticky-ish | `Today`, `19/07/2026`, `04/07/2026` | — | — | — | — | not clickable |
| Row | 1080 × 288 | clickable container | — | — | opens the reader at that chapter | same as tap (observed: reader opened) | swipe on the row = scroll | — |
| Row cover | 128,548 | Button | `Cover` | — | opens the manga detail | — | — | C15 |
| Row title | 511,515 | text | title, 1–2 lines | — | opens the reader | — | — | — |
| Row subtitle | 356,581 | text | `Ch. N - HH:MM`, or only `HH:MM` when the chapter has no number | — | opens the reader | — | — | `Tokon Shimai` shows `04:57` alone |
| Delete (per row) | 960,548 | icon | `Delete` | shown on every row | opens the remove dialog | — | — | dialog: `Remove`, `This will remove the read date of this chapter`, checkbox `Reset all chapters for this entry`, `Cancel` / `Remove` (C04) |
| Add to library | 816,548 | icon | `Add to library` | only when the entry is **not** in the library | adds to library + `Edit categories` dialog | — | — | not tapped: it changes the owner library |
| Incognito banner | 12,122 → 1068,166 | banner strip | `Incognito mode` | shown while incognito is on | — | — | — | pushes the toolbar down 29 px (C21) |
| Bottom nav | as Library | 5 tabs | `History` selected | — | switches | — | — | `Browse` badge `12` |

Row anatomy: cover 160 × 240 px (48 × 80 dp) at the left, title, then subtitle, then 0–2 trailing 48 dp icon buttons. Rows are grouped under a day header; the header is a plain text row.

## 3. Gesture table

| Gesture | Where | Result |
|---|---|---|
| Tap | row body | opens the reader at that chapter (writes a history row) |
| Long press | row body | no separate action: the reader opens, same as tap |
| Tap | row cover | opens the manga detail |
| Tap | heart | adds to library, then the category dialog |
| Swipe up / down | list | scrolls; the list keeps its offset when you come back to the tab |
| Swipe down from the top | list | no refresh indicator; the app has no refresh on History |
| Back | search | leaves search, keeps the query |

## 4. State matrix

| State | What shows |
|---|---|
| Content | day headers + rows; a row with no chapter number shows the time only |
| Search, results | flat filtered list, day headers stay; `Reset` appears |
| Search, no result | face `˙ᯅ˙)` then `( ˙ ᴗ ˙ )` (random face) and `No results found` (C06, C07) |
| Incognito on | banner `Incognito mode` above the toolbar; **screenshots are blocked** (FLAG_SECURE, `screencap` returns 0 bytes) |
| Empty | not reached: needs the whole history removed; `Clear history` was not confirmed |
| Loading | no spinner seen; the list paints with the tab |
| Disabled | none seen |

## 5. Timing

`not measured` for every action on this screen. Reason: this ROM has no `/system/bin/screenrecord`, and one `uiautomator dump` costs ≈ 1.5 s, which is coarser than the transition. App cold start for reference: 1099 / 1435 / 1085 ms (3 runs, `am start -W`, TotalTime).

Read delay: the reader opened within 2 s of the row tap in both observed runs (screenshot taken 2 s after the tap shows page 1 of the chapter).

## 6. Requirements for Youshiki

1. The History screen MUST group rows under day headers, newest day first.
2. A row MUST show cover, title, and `Ch. N - HH:MM`. It MUST show only `HH:MM` when the chapter has no number.
3. A tap on the row MUST open the reader at that chapter. A tap on the cover MUST open the detail.
4. Delete MUST ask for confirmation and MUST name what is lost ("read date of this chapter").
5. The confirm dialog MUST offer `Reset all chapters for this entry` as an unchecked option.
6. A row MUST show `Add to library` only when the title is not in the library.
7. Search MUST filter by title and MUST keep the query when the field is reopened.
8. Search with no hit MUST show a face and `No results found`.
9. `Clear history` MUST ask `Are you sure? All history will be lost.` and MUST NOT act without confirmation.
10. Incognito MUST show a banner on this screen and MUST stop writes to history.
11. Incognito MUST block screen capture of the app window (FLAG_SECURE equivalent: iOS needs its own treatment, e.g. a blur overlay in the app switcher).
12. Back from History MUST go to the Library tab, not to the system.

## 7. Evidence

- `C01-history.png` rows + `Today`; `C02-history-longpress.png` reader from a long press
- `C04-history-deleted.png` remove dialog; `C05-history-removed.png` row gone
- `C06-history-search.png` no result; `C07-history-search-results.png`; `C25-history-search-cla.png` filtered rows
- `C11` (0 bytes, incognito on, proof that capture is blocked), `C21-incognito-history.xml` banner node, `C22-history-restored.png`
- `C20-history-clear-dialog.png`; `C23-history-top.png` mid-list rows with a heart
- Restored: `C26-history-final.png` (Today / 19/07/2026 / 04/07/2026, no search, incognito off)

## 8. Restore notes

- One History row was created by an accidental reader open (`Claire's Career [Fenris Comix]`, `Ch. 2 - 13:01`, later `13:21`). It was removed with the row `Delete` action, without `Reset all chapters for this entry`. The March 2026 `Ch. 1` record of the same title stayed and is proof that only the new record was removed (C25).
- Incognito was turned on and off; the banner node and the blocked screenshot are the evidence. Final state: off (C13, C22).
- The `Add to library` heart was not tapped. `Clear history` was opened and cancelled. No row was opened again after the second accidental read.
