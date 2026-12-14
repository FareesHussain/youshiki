# Updates — Tachimanga v5.2 (525)

Evidence: `/tmp/ref/screenparity/tachimanga/110-updates.png`, `111-updates-refresh.png`, `112-updates-more.png`, `113-updates-settings.png`.

## 1. Route and entry

Tab bar, second tab. Back: none (tab root). Returns to the last scroll position on re-entry (not measured).

## 2. Element table

| Element | Position | Type | Label | State | Tap result | Long press | Swipe |
|---|---|---|---|---|---|---|---|
| Title | top left | large title | "Updates" | — | none | none | — |
| Sync status | right of title | icon | "Sync Settings" (AX) | cloud glyph | unknown — not opened | — | — |
| Settings | top right pill, left | gear button | "Settings" | enabled | opens a centred "Settings" dialog card | none | — |
| More | top right pill, right | button | "More" (…) | enabled | popover: Select / Global Update / Updates Summary | none | — |
| Empty art | centre | text | "(˘･_･˘)" | empty only | none | none | — |
| Empty text | centre | text | "No recent chapters" | empty only | none | none | — |
| Refresh | below text | text button | "Refresh" | enabled | re-runs the update check; empty face changed to "(ಥ_ಥ)" during the run | none | — |
| Tab bar | bottom | 5 tabs | Updates selected | — | switches tab | — | — |

### 2a. Overflow (`112-updates-more.png`)

| Row | Tap result |
|---|---|
| Select | enters selection mode (not walked: 0 rows) |
| Global Update | unknown — not tapped (runs a library update) |
| Updates Summary | unknown — not tapped |

### 2b. Settings dialog (`113-updates-settings.png`)

A centred card, not a sheet. Title "Settings", three pushed rows and a Close text button.

| Row | Sub-label | Chevron | Tap result |
|---|---|---|---|
| Skip updating titles | "With unread chapters, That haven't been read, With completed status" | yes | unknown — not opened |
| Excluded categories | "None" | yes | unknown — not opened |
| Updates continue in background | "Disable" | yes | unknown — not opened |
| Close | — | — | closes the card |

## 3. Gesture table

| Gesture | Where | Result |
|---|---|---|
| Tap | Refresh | reloads; the empty face changes during the reload |
| Tap | gear | settings card |
| Tap | … | popover menu |
| Swipe | body | nothing to scroll in the empty state |
| Long press | empty state | nothing |

## 4. State matrix

| State | Observed | Note |
|---|---|---|
| loading | partial | no skeleton; the empty face swaps to "(ಥ_ಥ)" while the refresh runs |
| empty | yes | face + "No recent chapters" + Refresh |
| error | no | none shown (network was up) |
| content | no | not reachable: no library entry, so no chapter feed exists in this account |
| selected | no | not walked (0 rows) |
| disabled | no | — |

Filter and Upcoming entries do not exist on this build. The nav holds the gear and the overflow only. A previous survey listed Filter and Upcoming here; that is no longer true.

## 5. Timing

Not measured. Reason: `agent-device record` was not started in this pass (request budget). No estimate.

## 6. Requirements for Youshiki

1. The Updates root shows a large leading title with a trailing gear and a trailing overflow, in one pill.
2. The empty state shows a face, the sentence "No recent chapters", and one text button "Refresh".
3. Refresh re-runs the check and shows a visible busy state. It must not leave the empty text stale.
4. The overflow holds Select, Global Update, Updates Summary.
5. The gear opens a settings card with Skip updating titles, Excluded categories, Updates continue in background, and Close.
6. Each settings row shows its current value as a sub-label and a chevron.
7. The card closes with a text button, and a scrim tap also closes it.

## 7. Evidence

`110-updates.png` (first visit, empty), `111-updates-refresh.png` (after Refresh), `112-updates-more.png` (overflow), `113-updates-settings.png` (settings card).
Second visit: the tab was re-entered after the Browse pass; the same empty state and the same nav came back (`110-updates.i.txt` re-read after the refresh).
Not captured: content rows, selection mode, the three settings sub-screens.
