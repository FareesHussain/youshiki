# Set B — Tachimanga v5.2 (525), pass 1 — More root and settings groups

Device: iPhone 11, UDID `00008030-001524113E51402E`, `com.mangacrush.ios`. Tool: agent-device 0.21.12.
Evidence: `/tmp/setB_settings/` — `m-*` More root, `g-*` General and Advanced, `a-*` Appearance, plus `*.ax.txt` AX dumps.
Coverage: 3 screens walked twice (More root, General, Appearance) and 6 sub-screens opened and cancelled. **The run stopped on a request budget after Appearance.** Library, Reader, Downloads, Security, Tracking, Backup & Restore, Reading Insights, Help, About, Share, Sync and Extensions were not walked; §5 lists them as `unknown` with the reason.

## 1. Element table

### 1.1 More root (`m-000`, `m-004`, visit 2 `m-002`, `m-003`)

| Row | Sub-label | Control | Value / state | Tap result |
|---|---|---|---|---|
| Title "More" | — | centred nav title | — | No large leading title here |
| Premium Subscribed 👑 | none | row + chevron | subscription active | Not tapped (it opens a store surface) |
| General | none | row + chevron | — | Pushes General (`g-001`) |
| Appearance | none | row + chevron | — | Pushes Appearance (`a-001`) |
| Library, Reader, Sync 👑, Tracking 👑, Extensions, Backup & Restore, Security, Reading Insights, Downloads, Share, Help, About | none | row + chevron | — | `unknown`, not opened (§4.6) |
| Tab bar | 5 tabs, labels on | tab bar | More selected | Library, Updates, Browse, History stay live |

- Groups: a separate top block (Premium Subscribed), a hairline, then 12 settings rows, then Share / Help / About.
- The list scrolls under the floating tab bar: "Share", "Help" and "About" sit behind it until the user scrolls (`m-000` shows Help cut).
- Visit 2 after an app restart: same 14 rows, same order, More selected, list back at the top (`m-002`).

### 1.2 General (`g-001`, visit 2 `g-045`)

| Row | Sub-label | Control | Value | Tap result |
|---|---|---|---|---|
| App Language | English | row + chevron | English | Dialog `g-002`: 22 radio rows, native and English name per row, one row selected with a filled dot, `Cancel`; scrolls; the top row clips under the title |
| Customize Tabs 👑 | "Arrange and customize your navigation tabs" | row + chevron | — | Screen `g-006` |
| Default tab | "Last opened tab" | row + chevron | Last opened tab | Dialog `g-014`: Last opened tab, Library, Updates, Browse, History, More, `Cancel`; a tap applies at once |
| Storage | "View & Manage Storage" | row + chevron | — | Screen `g-015` |
| Advanced | "Clear cache, cookies, and export logs." | row + chevron | — | Screen `g-021` |

Visit 2: same 5 rows and the same values. Back button is a bare chevron at the left edge.

### 1.3 Customize Tabs (`g-006`)

| Element | Control | Value | Action |
|---|---|---|---|
| Live tab-bar preview | capsule with icons and labels | 5 tabs | Redraws on every change |
| Labels | switch + sub-label "Show or hide labels under icons." | on | Off removes the labels and the preview shrinks |
| Library / Updates / Browse / History | row with a blue check circle and a drag handle | all on | A tap removes or adds the tab |
| More | row with a **grey** check circle | on, fixed | A tap does nothing |
| Downloads | row with an empty circle, no handle | off | A tap adds a 6th tab |
| Reset | text pill, top right | — | Returns the default order and removes Downloads; Labels stay as the user set it |

- No Save and no Cancel: every change applies at once and holds across the app.
- The drag handle does not reorder: a 500 ms hold plus a 1.2 s pan and a drag to another row both left the order unchanged.

### 1.4 Storage (`g-015`)

| Row | Value | Control | Action |
|---|---|---|---|
| Tachimanga Data | 75.23 MB | header + 3-segment bar | Legend: Tachimanga Data, Used by other apps, Remaining storage |
| Cache | 37.52 MB | text + paragraph + `Clear Cache` filled pill | Pushes the Clear Cache screen; no confirm |
| Local source | 895.07 KB | row + `Manage` outline pill, enabled | Screen `g-018` |
| Downloads | 0.00 B | row + `Manage` **disabled** | None |
| Backups | 0.00 B | row + `Manage` **disabled** | None |
| Other Data | 36.81 MB | text | "Essential files … must not be deleted." |

- Clear Cache screen (`g-016`): 3 check rows (Images 37.52 MB checked, Covers 0.00 B unchecked, Others 0.00 B checked), "Estimated: 37.52 MB", the same paragraph, one `Clear Cache` commit. Not pressed: it would force a re-download.
- Local source manager (`g-018`): back, title, search; 3 rows (Top to bottom 443.52 KB, Right to left 237.23 KB, Left to right 214.31 KB), each with a checkbox, a cover, a size and an eye button; footer Select all / `Remove` (disabled) / Deselect. The eye opens the normal detail (`g-019`), which has a trash and an overflow in one pill.

### 1.5 Advanced (`g-021`, `g-022`, `g-047`)

| Section | Row | Control | Value | Tap result |
|---|---|---|---|---|
| Data usage | Clear Cache | row + chevron | — | Pushes the Clear Cache screen |
| Network | Clear Cookies | row + chevron | — | Alert "Cookies Cleared" + `Got it`; no confirm |
| Network | Bypassing Cloudflare automatically | switch | **on** | Live toggle; **Clear Cookies sets it back to off** |
| Network | Clear Cloudflare pop-up mutes | row + chevron | — | Alert "Cloudflare pop-up mutes cleared." + `Got it` only |
| Network | User Agent | row, value `Default` | Default | Dialog: 2 radio rows with the full UA string (Default, Mobile Safari), `Cancel` |
| Network | Receive timeout interval | row, value `20s` | 20s | Dialog: 20s / 30s / 40s, one help line, `Cancel` |
| Tabs | Keep tab state | switch + 3-line sub-label | **on** | Live; the AX name of this switch is `"1"`, it has no label |
| Tabs | Keep category scroll position | switch + sub-label | off | Live |
| Troubleshoot | Repair Database | row + sub-label | — | Dialog "This is a dangerous operation…", a text field showing `repair database` in hint grey, a **checked** "Backup before repair" checkbox, Cancel, and an **enabled** "Repair Database" button. Cancelled |
| Logs | Enable log | switch | off | On raises an alert "Log enabled successfully. Changes will take effect after restarting the app." with **only** `Restart App`, and no way to dismiss. Off gives no alert |
| Logs | Export log | row + chevron | — | Native share sheet, `log_2026-10-26.zip` (ZIP Archive, 5 KB) |
| Logs | View Dump Files | row + chevron | — | Screen "HTTP Request Du…" (title cut): 3 nav icons and "No dump files yet" |
| Logs | HTTP Request Dump | switch + sub-label "Disabled" | off | Not toggled |
| Top | Reset | text pill | — | No dialog and no visible change |

- Scroll bug: the blurred title header covers the first visible row on every scrolled position, and the status-bar clock draws over it.
- Dismissing any alert resets the list scroll to the top. A tap that lands during that shift hits a different row: this toggled "Keep tab state" and "Bypassing Cloudflare" by accident, and both were restored.

### 1.6 Appearance (`a-001`, `a-004`, `a-008`)

| Section | Row | Control | Value | Tap result |
|---|---|---|---|---|
| Theme | App Theme | row + chevron | System | `unknown`: 3 taps at its frame either scrolled or hit the Apple card |
| Theme | theme cards (horizontal) | 5 cards: Default, Green Apple 👑, Lavender, Midnight Dusk, Strawberry Daiquiri | Default selected with a check badge | A tap **applies at once** with no dialog and moves the check |
| Theme | Liquid glass | switch | **on** | Off removes the glass circles and the blur: the back button becomes a bare chevron and the header turns solid |
| Theme | Pure black dark mode 👑 | switch | off | On turns the background to #000 and **hides the Color blend level row** |
| Theme | Color blend level | slider + reset circle | 10 | Drag changes the value (10 → 23); the reset circle returns 10, not 0 |
| Icon | App Icon 👑 | row + chevron | Default | Dialog: 7+ icon rows with a preview, a name and a credit line ("Designed by @mlyn"), a `?` help glyph, `Cancel` |
| Display | Customize Tabs 👑 | row + chevron | — | Same screen as General |
| Display | Items per row | − / 2 / + and a chevron | 2 | Stepper; not stepped |
| Display | Rotation | row, value `Follow Device` | Follow Device | Not opened |
| Display | Date format | row, value `Oct 26, 2026` | Oct 26, 2026 | Not opened |

## 2. Gesture table

| Gesture | Screen | Result |
|---|---|---|
| Tap a row | More root, General | Pushes the screen; long press does nothing |
| Long press a row | More root | No context menu, no change |
| Tap a radio row | App Language, Default tab, User Agent, timeout | Applies at once and the card stays open until `Cancel`. Cancel keeps the old value |
| Tap a theme card | Appearance | Applies at once, no dialog, no Cancel |
| Drag the slider thumb | Appearance, Color blend | Live value; needs the exact thumb point (a pan on the row title does nothing) |
| Drag a tab row / handle | Customize Tabs | No reorder |
| Tap the dim area | Any dialog | No close. Only `Cancel` or a commit closes |
| Scroll under the blurred header | Advanced, Appearance | The first row stays covered by the header |
| Dismiss an alert | Advanced | The list jumps back to the top |

## 3. State matrix

| Screen | Empty | Content | Disabled | Premium |
|---|---|---|---|---|
| More root | — | yes, 14 rows | — | 3 badges: Premium Subscribed, Sync, Tracking |
| General | — | yes, 5 rows | — | Customize Tabs |
| Customize Tabs | — | yes, 6 rows | More check is grey and fixed | — |
| Storage | — | yes, 5 blocks | Downloads and Backups `Manage` | — |
| Clear Cache | — | yes, 3 check rows | — | — |
| Local source | — | yes, 3 files | `Remove` until a selection | — |
| View Dump Files | "No dump files yet", no face, no action | — | — | — |
| Advanced | — | yes, 14 rows | — | — |
| Appearance | — | yes, 11 rows + 5 cards | — | App Icon, Pure black, Customize Tabs, Green Apple |

## 4. Unknowns

1. App Theme picker: 3 taps at its frame hit the header or the Apple card. `unknown`.
2. Items per row bounds, Rotation rows, Date format rows: not opened, the budget stopped the run.
3. Tab row reorder: no drag worked; the handle may need a different long-press timing. `unknown`.
4. Advanced Reset: no dialog appeared and the 3 switches kept their values. A silent reset to the same defaults cannot be told apart. `unknown`.
5. HTTP Request Dump: not toggled. It writes files and adds a row set.
6. Premium Subscribed, and every row of Library, Reader, Downloads, Security, Tracking, Backup & Restore, Reading Insights, Help, About, Share, Sync, Extensions: not opened. `unknown`.

## 5. Restored state (verified in this pass)

| Change | Restored | Proof |
|---|---|---|
| Customize Tabs: Labels off, then on | Yes, on | `get attrs` value `1` |
| Customize Tabs: Downloads tab added | Yes, `Reset` | `a-012`; preview back to 5 tabs |
| Appearance: theme Green Apple | Yes, Default | `a-004` check on Default |
| Appearance: Liquid glass off, then on | Yes, on | `get attrs` value `1` |
| Appearance: Pure black dark mode on, then off | Yes, off | `get attrs` value `0`; the Color blend row is back |
| Appearance: Color blend 10 → 23 | Yes, 10 | Reset circle, AX reads 10 |
| Advanced: Keep tab state on → off (accidental) | Yes, on | `get attrs` value `1`; `g-028` |
| Advanced: Bypassing Cloudflare off (set by Clear Cookies) | Yes, on | `get attrs` value `1`; `g-034` |
| Advanced: Enable log on, app restarted | Yes, off | `get attrs` value `0`; no restart alert on the way back |
| Language, Default tab, User Agent, timeout, App Icon | Never changed | `Cancel` each time |
| Clear Cache, Repair Database, Local source Remove | Never pressed | — |

App restarted once by the log alert. After it the app opens on the More root, default theme, 5 tabs, labels on (`m-004`).

## 6. Requirements for Youshiki

1. A settings group row holds one icon, a title, an optional grey sub-label and one trailing chevron, and is 64 pt tall.
2. A premium row wears one crown after the title, in the same place on every screen.
3. The More root and every group use the same row, the same separators and the same 20 pt inset.
4. A settings screen shows a back button, a centred title and at most one trailing text action.
5. Show the value of a choice row as its sub-label ("System", "Last opened tab", "20s", "Oct 26, 2026").
6. A choice row opens a card of radio rows with one commit path and `Cancel`. The card scrolls and never clips a row under the title.
7. A theme card applies on one tap with no dialog. Mark the selected card with a check badge and a border.
8. A switch applies at once and needs no Save. Its accessibility name and its on/off state both reach the tree: Tachimanga exposes "1" for "Keep tab state".
9. A slider shows its value beside the track and has a reset control with its own accessibility label. Reset returns the default, not zero.
10. Hide a row when its parent option makes it inactive (Color blend under Pure black dark mode), and keep its value.
11. Customize Tabs edits the real bar live: one row per tab, a check, an optional handle, and a fixed tab that cannot be removed.
12. A reorder handle must reorder, or it must not be drawn.
13. A destructive action asks first and names the loss: Clear Cookies and Clear Cloudflare pop-up mutes commit on one tap today.
14. A confirm that asks the user to type a phrase must keep its commit button disabled until the typed text matches exactly. Tachimanga shows the phrase as a grey hint and enables the button.
15. An alert with one consequence offers one commit and one cancel. "Log enabled" offers only `Restart App`.
16. Clearing cookies must not silently change another setting ("Bypassing Cloudflare automatically").
17. A settings list must not jump to the top when an alert closes.
18. No scroll indicator, no overscroll and no row hidden under the title header.
19. Every pushed settings screen hides the tab bar. The More root keeps it.
20. Storage groups by owner: Cache, Local source, Downloads, Backups, Other Data, each with a size, and `Manage` is disabled on an empty group.
21. Export log uses the system share sheet. Do not build one.
