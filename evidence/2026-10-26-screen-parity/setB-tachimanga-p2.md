# Set B — Tachimanga v5.2 (525), pass 2 — settings groups and reader settings

Device: iPhone 11, UDID `00008030-001524113E51402E`, `com.mangacrush.ios`, unlocked from cold start. Tool: agent-device 0.21.12, coordinates in **points** (414 × 896).
Evidence: `/tmp/p2b/p2-001…p2-064` (PNG). Verdicts: `confirmed`, `corrected`, `filled` (a pass 1 `unknown`), `new`, `not re-walked`.
Visits: More root 2, Library settings 2, Reader settings 2. Every other screen opened once — the run hit its request budget. §6 lists the gaps.

## 1. Verdicts — setB-tachimanga-p1.md

| Pass 1 row | Verdict |
|---|---|
| Reader chrome, top bar, bottom two rows, capsule, slider, chapter arrows, RTL mirror | not re-walked (reader not opened in pass 2) |
| Chapter pill list, overflow 2 rows, bookmark, status bar visible | not re-walked |
| Reader settings sheet, 73 pt rows, crown, live apply, theme lag | not re-walked; the **global** Reader screen in §2 holds 6 of the same rows with different shapes |
| Sub-screens Reading Mode / Page Layout / Rotation / Background color / Tap zones / Bottom Toolbar / Advanced | filled and **corrected** — see §2.2 |
| Gestures, tap zones Default, swipe, double tap, auto scroll | not re-walked |
| Unknowns: markers, pinch, presets, Advanced Reset | Advanced Reset `filled`: it commits at once, no dialog, no toast (§2.2) |
| Restored state, requirements 1–19 | carried; requirements renumbered in §5 |

## 2. Verdicts — setB-tachimanga-settings-p1.md

| Pass 1 row | Verdict |
|---|---|
| More root: title centred, 14 rows, 3 premium badges, list under the tab bar | confirmed (`p2-001`, `p2-058`). New: a second hairline sits above Share |
| General: 5 rows, App Language 22 rows, Default tab card, Storage, Advanced | not re-walked |
| Customize Tabs, Storage, Clear Cache, Local source, View Dump Files | not re-walked |
| Advanced: 14 rows, Clear Cookies, User Agent, Repair Database, Logs, Reset | not re-walked |
| Appearance: theme cards, Liquid glass, Pure black, Color blend, App Icon | not re-walked. **App Theme, Rotation, Date format stay `unknown`** |
| More rows Library, Reader, Downloads, Security, Tracking, Backup & Restore, Reading Insights, Help, About, Share, Sync, Extensions | `filled` — see §2.1 |
| Dismiss an alert → list jumps to the top | confirmed in Library settings: after a scroll the list never returns to the true top |
| Dialog dim-area tap does not close | confirmed: pressing the AX `Dismiss` node centre left the card open |
| Radio row: tap applies at once, one `Cancel` | confirmed on 8 cards. Correction: `Cancel` + `OK` on the two switch cards, `Cancel` + `Confirm` on Concurrent downloads |

### 2.1 The 12 groups, filled

| Group | Shape |
|---|---|
| **Library** | Title "Library". Sections Categories / Display / Update, 11 rows: Edit Category (0 categories), Default category (Always ask), Display Mode (Grid), Items per row, Badges, Skip updating titles, Excluded categories (None), Updates continue in background (Disable), Automatic refresh (switch, off), Automatically refresh metadata (switch, off), Refresh library covers. No Save |
| **Reader** | Title "Reader", 10 rows: Reading Mode (Webtoon), Page Layout 👑 (Single Page), Tap zones (Disabled), Bottom Toolbar (Classic), Background color 👑 (Black), Auto Webtoon Mode (switch, off, `?`), Side padding (no value), Skip duplicate chapters 👑, Image saved and shared with watermark 👑 (switch, off), Advanced. No Rotation, Crop borders or Autoscroll here |
| **Sync** | Title "Sync", `?` button. Hero card: SYNC / LIVE badges, a 4-device diagram (iPhone, cloud, iPad, Mac) whose counts **animate** ("6/24" → "13/24"), heading, paragraph, `Log in to Enable Sync`. Then FAQ: 6 accordion rows, chevron flips to `^`, answer opens under the row |
| **Tracking** | Title, `?`. "Tracking services": MyAnimeList, AniList, Bangumi, MangaUpdates, MangaBaka, each with a `Log in` text button. Paragraph. "Enhanced tracking": Komga, Kavita, Suwayomi — dimmed name, `Install the Komga source to enable this tracker.`, **disabled** switch. Kavita and Suwayomi add a `Setup guide` link, Komga does not |
| **Extensions** | Title, `?`. 3 rows: Extension repositories (1 repository), Show NSFW extensions and sources (switch **on**, `18` icon, paragraph), Source Settings. Repos screen: title truncates to "Extension repo…" beside a `+` `?` capsule; one row Keiyoushi + full URL + `…` (Homepage, Remove); `Copy`, `Discord`; `Add repository`, `Find repository`. Source Settings is a **source list** (Last used / Multi / Local source) with a chevron only on Kemono |
| **Backup & Restore** | Title, `?`. Create Backup, Restore Backup; Create Mihon-compatible backup 👑, Import Mihon backup; Automatic backups → Backup frequency 👑 / Off → 6 radios + Cancel; iCloud → Backup to iCloud Drive 👑 (switch on). No backup created |
| **Security** | Title, **no `?`**. Require unlock 👑 / Off → Off, FaceID/TouchID, Passcode, Cancel. Incognito mode 👑 (switch off). Secure screen 👑 / Off → Off, Incognito mode, Always, Cancel, plus an info line. A large empty lower half |
| **Reading Insights** | Title, no `?`. "29 m", `ⓘ` "Reading time calculated since December 2024.", a Tolstoy quote, then **one** row: cover renders as a grey block with a sliver, "Byoru - Cinderella Cry…", "29 m". A "Tachimanga" watermark sits bottom right. History holds 2 titles, the screen lists 1 |
| **Downloads** | Not a group: the More row opens the Downloads screen itself. Its gear → "Download settings": Concurrent downloads 👑 (1), Background Download 👑 (Disable), Delete download after reading 👑 (switch off) |
| **Share** | One tap opens the **system share sheet** with a text item "Tachimanga on the App Store. https://app…" and no app surface |
| **Help** | An in-app Safari view of `tachimanga.app` FAQ: Select Language, Google Translate, 5 section headings with `here` links, a trailing App Store promo line. A floating back circle draws over the page text ("…mium" cut) |
| **About** | Logo "コク", hairline, Client version / v5.2 (525) with no chevron, Changelogs, Help, Contact Us, Help translate, Licenses |

### 2.2 Reader settings, filled and corrected

| Row | Finding |
|---|---|
| Reading Mode | Card of **7** radios — the global list has **no "Default" row**; the in-reader list adds it (pass 1 `b60`). Each row carries a trailing mode glyph. Cancel only |
| Page Layout 👑 | Help line "Page Layout only takes effect in paging reading mode.", 3 radios, 2 disabled switches, Cancel |
| Tap zones | A **pushed screen**, not a sheet: `Paged | Webtoon` segment, then a carousel of **5** cards — Disabled ✓, L Shaped, Right And Left, Edge, Kindle-ish — then **3** switches: Animate page transitions (off, disabled), Invert tap zones (off, disabled), Show tap zones when starting reading. (**on**, enabled). Pass 1's "Default" card does not exist; the sheet's "Default" value and this screen's "Disabled" are one state with two names. One selection serves both segments |
| Bottom Toolbar | Pushed screen: Classic ✓ / Compact / Custom, then a preview on a **light grey plate inside the dark app**, reading "3 … 12" and "25 %" — placeholder data. Custom: 6 filled slots + 3 dashed, "This is a Premium-only feature.", a Toolbar buttons list; Settings has no Remove; Rotation, Tap zones, Background color, Side padding have no Add |
| Background color 👑 | 3 radios + `?`; `?` stacks a help card "Automatic" + 1 sentence + OK on top of the card |
| Side padding | Card: `Portrait | Landscape` segment, then 2 sliders **Webtoon** and **Paged**, each with a separate reset circle. 0 % default, **40 % max**. AX: `other "Webtoon\n40%"`, role is not `slider`, reset is an unlabelled button |
| Skip duplicate chapters 👑 | A chevron that opens a **help card** only ("How to enable skip duplicate chapters?"), no control |
| Advanced | Pushed screen with a `Reset` pill; Gestures 5 rows, Display 4, General 2. `Reset` commits at once with **no dialog and no toast** — proved by turning Show status bar on, pressing Reset, and reading it off again. Mouse wheel speed 0.50…10.00, default 1.00, reset returns 1.00. Swipe right to go back = 3 radios + Cancel. After any scroll the blurred header covers row 1 (confirmed twice) |

### 2.3 Defects found in pass 2

1. A settings list cannot scroll back to its true top: Library settings and Reader Advanced both leave row 1 under the blurred header.
2. Steppers expose one `other` node ("Items per row\n2") — no `adjustable` action, and `−` / `+` are absent from the tree.
3. Two cards name their controls with the state, not the label: the Badges checkboxes and the Skip updating titles switches announce "1"/"0"; "Unread"/"Downloaded" are separate `text` nodes.
4. Two More rows (Extension repositories, Create Backup) expose as `[button] [same label as parent]` with no own name.
5. A chevron that leads to a screen whose only control repeats the row switch, titled the generic "Settings" (Updates continue in background, Background Download).
6. Two More rows (Share, Help) sit under the floating tab bar at rest, and About sits below the fold.
7. Sync animates invented per-device counts; Bottom Toolbar previews "3 … 12" and "25 %".
8. The Bottom Toolbar preview ignores the theme: a white plate in a dark app.
9. Reading Insights row: the cover fails to fill its box, the title truncates, and 2 history titles produce 1 row.
10. Extension repositories title truncates to "Extension repo…" because two trailing buttons share the bar.
11. The Add Category alert has Save enabled with an empty field, and the field placeholder repeats the title.
12. Help draws a floating back circle over the web page text.
13. One commit model per card is missing: 8 cards apply on tap with Cancel, 2 need OK, 1 needs Confirm.

## 3. Restored state (re-read in this pass)

| Change | Restored | Proof |
|---|---|---|
| Library · Items per row Portrait 2 → 10 → 1 → 2 | Yes, 2 | AX "Portrait 2" |
| Library · Items per row Landscape 4 → 10 → 1 → 4 | Yes, 4 | AX "Landscape 4" |
| Library · Automatic refresh on (stray tap past the viewport) | Yes, off | AX value `0` |
| Reader · Show status bar on, then `Reset` | Yes, off — `Reset` did the restore | `p2-035` → `p2-036` |
| Reader · Mouse wheel speed 1.00 → 10.00 → 0.50, then reset | Yes, 1.00 | AX "Mouse wheel speed\n1.00" |
| Reader · Side padding Webtoon 0 → 40 %, then reset | Yes, 0 % | AX "Webtoon\n0%" |
| Reader · Bottom Toolbar Custom → Classic | Yes, Classic | `p2-040` |
| Cards cancelled: Reading Mode, Page Layout, Background color, Swipe right to go back, Default category, Display Mode, Skip updating titles, Excluded categories, Backup frequency, Require unlock, Secure screen, Concurrent downloads | Never changed | one `Cancel` each |
| Tap zones, Badges, Extension repos menu, Sync FAQ, Share sheet | Viewed and closed | no value moved |
| Library · Badges Unread on / Downloaded off; Automatic refresh and metadata off | Never changed | re-read after each card |
| Output preferences (Appearance, General, Advanced, Storage) | Untouched — not re-walked | — |

No owner row deleted, no chapter downloaded, no purchase, no login. `Refresh library covers`, `Create Backup`, `Restore Backup`, `Import Mihon backup`, repo `Remove`, and `Repair Database` were not pressed.

## 4. Timings
`not measured`. Reason: `agent-device record` is reported unreliable, and each CLI call adds 2–10 s of harness overhead that cannot be separated from the app. No value is estimated.

## 5. Final requirements for Youshiki

1. One settings row shape everywhere: 28 pt leading icon, 17 pt title, a 15 pt grey sub-label, one trailing chevron, 64 pt tall, 20 pt inset, hairline separators.
2. A premium row wears exactly one crown, after the title, in the same place on every screen.
3. Every settings screen shows a back button, a centred title, and at most one trailing action. A screen must never be titled "Settings".
4. A pushed settings screen hides the tab bar. The More root keeps it, and its last row must clear the bar with no scroll.
5. A value row shows its value as the sub-label. A row with no value shows no sub-label.
6. A choice row opens one card of radio rows with one commit model. Pick **apply on tap plus Cancel** for a value that takes effect live, or **Cancel plus one commit button** for a value that needs several inputs. Never both in one app.
7. A stepper shows `−`, the value and `+`, is exposed as one adjustable element with the label "Items per row", and announces "Portrait 2, Landscape 4" when it holds two axes.
8. A disclosure chevron expands in place or pushes a screen. It must not open a card that holds a help paragraph only (Skip duplicate chapters today).
9. A row must not push a screen whose only control repeats that row's switch. Toggle in place.
10. Every switch, checkbox, slider and stepper carries its own name and its state in the accessibility tree. Today the Badges checkboxes announce "1" and "0".
11. A slider shows its value as text, exposes the `adjustable` action, and has a reset control with its own accessibility label.
12. A reset control returns the documented default, never zero, and says so: Side padding 0 %, Mouse wheel speed 1.00, Color blend 10.
13. A settings screen states its bounds: Items per row 1…10 (portrait default 2, landscape 4), Side padding 0…40 % (default 0), Mouse wheel speed 0.50…10.00 (default 1.00), Concurrent downloads 1…5 (default 1).
14. A `Reset` action asks once, names what it will overwrite, and confirms. Tachimanga resets silently with no feedback.
15. No settings list may hide its first row under the title header at any scroll offset, and the list must return to the true top.
16. No scroll indicator and no overscroll on any settings list.
17. A settings list must not jump its offset when a card closes.
18. A tapping card dismisses on a scrim tap and on a drag down. Tachimanga ignores a scrim tap on every card.
19. An empty settings collection shows a face, one sentence and one action, and the face may vary per render.
20. A confirm that creates data stays disabled until the input is valid. The Add Category alert must disable Save on an empty field, and the field must not repeat the title as its placeholder.
21. A text field must not show its title twice, and a destructive alert must name the loss.
22. Reader settings holds one source of truth per value. The global screen and the in-reader sheet must show the same Reading Mode, Page Layout, Tap zones, Background color and Side padding. Today Tap zones reads "Disabled" globally and "Default" in the sheet.
23. Reading Mode offers the 7 fixed modes. Only the in-reader card adds "Default" with its resolved mode as the sub-label.
24. Tap zones is one screen: a `Paged | Webtoon` segment, a carousel of 5 named cards (Disabled, L Shaped, Right And Left, Edge, Kindle-ish) each with a text name and a diagram, and 3 switches. Animate page transitions and Invert tap zones enable only where they apply. The card name and the row value use the same word.
25. Side padding offers 4 values (portrait and landscape × webtoon and paged) as 2 labelled sliders with a reset each.
26. Bottom Toolbar offers Classic, Compact and Custom with a live preview on the app background, never a light plate. The preview binds to the reader's real page, never a placeholder "3 … 12" or "25 %". Custom lists every button with Add or Remove, and Settings never has Remove.
27. Reader Advanced groups Gestures, Display and General with a sticky header and a `Reset` pill. Swipe right to go back offers Always, Disable, Disable in horizontal mode.
28. Library settings groups Categories, Display and Update, and it is the single home of Items per row, Badges and the refresh switches.
29. Downloads is one screen, reached from More and from the nav bar. Its gear opens Download settings. Do not add a second settings group.
30. A source's own settings are reached from the source screen. The "Source Settings" list must not repeat Browse, or it must say why it differs.
31. A group that needs a login says so once with one commit button, and never shows invented live numbers. The Sync hero must not animate counts that do not exist.
32. Tracking lists each service with one action. Enhanced trackers stay disabled until their source is installed, and every row has the same set of links.
33. Security holds Require unlock (Off / FaceID-TouchID / Passcode), Incognito mode and Secure screen (Off / Incognito mode / Always), each with one line of plain help.
34. Reading Insights shows one honest number, the period it covers, and one row per title read, with the cover clipped inside its box.
35. Share uses the system share sheet and names what it shares. Help uses an in-app web view with a flush close button and no floating control over the text.
36. About shows the app name, the client version, then Changelogs, Help, Contact Us, Help translate and Licenses.

## 6. Not covered in this pass

- Appearance: **App Theme card, Rotation row, Date format row**. Pass 1 left them open; the budget stopped the run before them.
- General, Storage, Advanced (global), Customize Tabs: not re-walked, carried from pass 1.
- The in-reader chrome, the in-reader settings sheet, its tap-zone presets, gestures, auto scroll, bookmark, chapter list: not re-walked, carried from pass 1.
- Second visit: only the More root, Library settings and Reader settings had one. Every other screen in §2.1 had a single visit.
- Pressed and left alone by rule: `Refresh library covers`, `Create Backup`, `Restore Backup`, `Import Mihon backup`, repo `Remove`, `Repair Database`, `Clear Cache`, every `Log in`, `Log in to Enable Sync`.
