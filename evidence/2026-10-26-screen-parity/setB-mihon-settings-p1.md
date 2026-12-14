# Mihon 0.21.3 — set B, pass 1: More root, Settings groups, Statistics

Device RMX3081, serial `bf948460`, `app.mihon` 0.21.3. App window 1080 × 2158 px, screenshots 1080 × 2400, 480 dpi.
Tool: `uiautomator dump` + `exec-out screencap`. Evidence `/tmp/ref/p1s/*.png|*.xml` (visit 1 `m02…ab03`, visit 2 `li20…m41`). Two visits per screen, 14:4x and 15:0x…15:3x.
Kind: `S` switch, `V` value dialog, `M` multi-select dialog, `N` push screen, `A` action row, `C` card row, `Sl` slider, `Seg` segmented, `Btn` button. Every `S` flips at once on tap, no toast, no confirm. Every `V` is a radio dialog that marks the current value and has one `Cancel`. Every `M` is a checkbox dialog with `OK` / `Cancel`.
Verdicts: `new` = first record, `confirmed` = seen in both visits, `missing` = absent, `unknown` = not observable read-only. No purchase, login, install, download, backup, delete or read.

## 1. More root (m02, m03, m04, m41)

- `Downloaded only` S **off** → filters the library; a grey strip `Downloaded only` shows at the top of every screen (+68 px). `Incognito mode` S **off** → pauses history; a strip `Incognito mode` shows, and **screenshots return 0 bytes while it is on** (FLAG_SECURE).
- `Download queue` N → the empty queue (face + `No downloads`, set A §8). `Categories` N → the manager (set A §6). `Statistics` N → §12. `Data and storage` N → the same screen as Settings → Data and storage. `Settings` N → §2. `Support Us` N → an in-app screen with 2 paragraphs, `Patreon (preferred)`, `OpenCollective`, `Discord`. `About` N → §11. `Help` N → the external browser at `mihon.app/docs/guides/troubleshooting/`.
- No toolbar title; the logo fills 0…300. Rows at 545 / 761 / 980 / 1152 / 1324 / 1496 / 1671 / 1843 / 2015, icons 24 dp at x 96, text at x 192. `About` and `Help` clip at the window edge on the first frame; one 265 px scroll shows both (`m03`). No indicator, no overscroll.
- The switch is custom: 156 × 92 px track, white fill when on, 60 px thumb. From pixels: thumb at 902…946 = off; fill 0.53 to x 1030 = on.

## 2. Settings root (s01, s08)

- Toolbar: back 48…120,170…242 (`Navigate up`), `Settings` 168,167, `Search` 960…1032,170…242.
- 10 rows, each `N`: `Appearance` 350 (`Theme, date & time format`) · `Library` 566 (`Categories, global update, chapter swipe`) · `Reader` 782 · `Downloads` 998 (`Automatic download, download ahead`) · `Tracking` 1214 (`One-way progress sync, enhanced sync`) · `Browse` 1430 (`Sources, extensions, global search`) · `Data and storage` 1646 (`Manual & automatic backups, storage space`) · `Security and privacy` 1862 (`App lock, secure screen`) · `Advanced` 2078 (`Dump crash logs, battery optimizations`) · `About` footer.
- **`missing`: no `General` row and no General screen.** Settings search `general` gives the face `(；￣Д￣)` and `No results found` (`sr_general`). The task list names General; 0.21.3 has none.
- `Advanced` clips on entry; one scroll puts it at 1884…2004 and the list stops. The `About` footer holds bounds `[0,0]` on every visit: it never lays out.
- Settings search (`s04`, `sr01…sr03`): a blank field shows an empty body, no hint, no empty state. `general` → `No results found`; `render images` → `Render images in manga descriptions` / `Appearance > Display`; `missing chapter` → `Hide missing chapter indicators` / `Library > Behavior`; `revoke` → `Revoke trusted unknown extensions` / `Advanced > Extensions`. Every hit has a breadcrumb. A tap pushes the group and stops at the section, **not at the row**, with no highlight, so the 3 unreachable rows stay unreachable.

## 3. Appearance (ap01…ap14, ap40…ap62)

- `Theme` Seg **System** ✓ (check glyph on the picked segment); `Light` / `Dark` switch at once.
- `App theme` C **Monochrome** ✓ with a `Selected` badge at the card's top right. 15 cards in one scroll row: Default, Dynamic, Catppuccin, Green Apple, Lavender, Midnight Dusk, Nord, Strawberry Daiquiri, Tako, Teal & Turquoise, Tidal Wave, Yin & Yang, Yotsuba, Tokyo Night, Monochrome. A tap applies at once.
- `Pure black dark mode` S **off**, redraws, and **a long press flips it too**. `App language` N, no summary → `App language`: `Default` ✓ with a trailing check, then native + English name pairs, pitch 216, 7 rows per screen.
- `Tablet UI` V **Auto** (`Auto` ✓, Always, Landscape, Never; Cancel). `Date format` V **Default (26/10/2026)**: 6 rows with live examples (`MM/dd/yy (10/26/26)` … `MMM dd, yyyy (Oct 26, 2026)`); Cancel. `Time format` V **Follow language (14:47)** (Follow system, 24-hour, 12-hour; Cancel).
- `Relative timestamps` S **on**. `Render images in manga descriptions` S **`unknown`**, unreachable (§13).
- Confirmed on both visits: System, Monochrome, off, Auto, Default (26/10/2026), Follow language, on. Accent measured: Monochrome pill `#565656`, Default pill `#698FCB` on a `#1B1B1F` surface. The card tap ran and was reverted (§14).

## 4. Library settings (li01…li17, li20)

- `Categories`: `Edit categories` N **6 categories** (pushes the manager, set A §6) · `Default category` V **Always ask** (`Always ask` ✓, `Default`, 6 categories; Cancel) · `Per-category settings for sort` S **off**.
- `Global update`: `Automatic updates` V **Off** (Off ✓, Every 12 hours, Daily, Every 2 days, Every 3 days, Weekly; Cancel) · `Categories` M **Include: All / Exclude: None** (note + 7 boxes all `Not selected`; OK / Cancel) · `Automatically refresh metadata` S **off**, desc `Check for new cover and details when updating library` · `Smart update` M **4 of 4 on** (`Skip entries with unread chapter(s)`, `Skip unstarted entries`, `Skip entries with "Completed" status`, `Predict next release time`; OK / Cancel) · `Show unread count on Updates icon` S **on**.
- `Behavior`: `Chapter on swipe to left` V **Bookmark chapter** (Disabled, Bookmark chapter ✓, Mark as read, Download; Cancel) · `Chapter on swipe to right` V **Mark as read** (same 4 rows; Cancel) · `Mark duplicate read chapter as read` M **None** (`After reading a chapter`, `After fetching new chapter`, both off; OK / Cancel) · `Hide missing chapter indicators` S **`unknown`**, unreachable (§13).
- Every row and y is identical on both visits (empty `diff` of the dumps). The `Smart update` and duplicate-read dialogs expose **no checkbox state** (28 nodes, empty `content-desc`); the `Categories` dialogs do (`Not selected`).

## 5. Downloads settings (dl01…dl13, dl20)

- `Only on Wi-Fi` S **on** · `Save as CBZ archive` S **on** · `Concurrent source downloads` Sl **5** (value box 991…1014) · `Concurrent page downloads` Sl **5**, desc `Pages downloaded simultaneously per source`. Neither slider was dragged, so the range is `unknown`; each draws 10 step ticks.
- `Delete chapters`: `After manually marked as read` S **off** · `After reading automatically delete` V **Disabled** (Disabled ✓, Last read chapter, Second … Fifth to last read chapter; Cancel) · `Allow deleting bookmarked chapters` S **on** · `Excluded categories` M **None** (7 boxes unchecked; OK / Cancel).
- `Auto-download`: `Download new chapters` S **on** · `Skip downloading duplicate read chapters` S **on** · `Categories` M **Include: All / Exclude: None** (the same 7-box dialog as Library).
- `Download ahead`: `Auto download while reading` V **Next 3 unread chapters** (Disabled, Next 2 / 3 / 5 / 10 unread chapters; Cancel) · info `Only works if the current chapter + the next one are already downloaded.`, clipped by the window edge (§13).
- No row is disabled. `missing`: no `Split tall images` row, though the source inventory lists `split_tall_images`.

## 6. Tracking settings (tr01…tr12, tr20)

- `Update progress after reading` S **on** · `Update progress when marked as read` V **Always** (`Always` ✓, Always ask, Never; Cancel).
- `Trackers`: 9 rows, pitch 192, icon button 144² at x 48 whose `content-desc` is the tracker name: MangaBaka, MyAnimeList, AniList, Kitsu, MangaUpdates, Shikimori, Bangumi, Hikka, Comick. No subtitle, no login state, no score.
- A tap on `MangaBaka` opens the **external browser** at `mangabaka.org/auth?response_type=code&client_id=…`; nothing was entered and the browser was closed. The other 8 use the same OAuth component and are `unknown` (not tapped).
- Then a note `One-way sync to update the chapter progress in external…`, the header `Enhanced trackers` (not a toggle) and its note, clipped (§13). `missing`: no `Available but source not installed: Komga, Kavita, Suwayomi` line is reachable. Toolbar action `Tracking guide` 960…1032,170…242, not tapped.

## 7. Browse settings (br01, br10, br11, br20)

- `Hide entries already in library` S **off**.
- `Extension stores` N, subtitle **1 store** → `Extension stores`: `Refresh` 960…1032,170; one row `Keiyoushi` 314,410 with `Open in browser` 528, `Copy to clipboard` 816, `Delete` 960 at y 518. No `Add store` action on the screen.
- `Allowed content warnings` M **Safe, Mixed, 18+** (3 of 3 checked) → 3 boxes; OK / Cancel. `Also apply to installed extensions` S **on**, desc `When off, extensions you already installed keep loading…`. Then the long note `Installed extensions that aren't loaded stay listed without their sources…` at 1654…1830, fully visible.
- Correction to set A §5: the second store action **does** carry the label `Copy to clipboard`. No unlabelled icon is left on that screen.

## 8. Data and storage (ds01…ds11, ds20)

- `Storage location` N `/storage/emulated/0/Tachiyomi`, desc `Used for automatic backups, chapter downloads, and local source.`
- `Backup and restore`: `Create backup` Btn → the `Create backup` screen (6 library boxes: Library entries, Chapters, Tracking, History, Categories, All read entries, all on; 4 settings boxes: App settings, Extension stores, Source settings on, `Include sensitive settings (e.g., tracker login tokens)` off; a full-width `Create` button clipped at the bottom edge). `Restore backup` Btn → system file picker, `unknown`.
- `Automatic backup frequency` V **Every 12 hours** (Off, Every 6 hours, Every 12 hours ✓, Daily, Every 2 days, Weekly; Cancel), then the note `You should keep copies of backups in other places as well…`.
- `Storage usage`: `/storage/emulated/0`, a bar, `Available: 14.95 GB / Total: 116 GB`; `Clear chapter cache` A **Used: 105 MB** (not run); `Clear chapter cache on app launch` S **off**. `Export` header at 2018, its `Library List` row clipped (§13).
- `missing`: no `Last automatically backed up` line; the note runs straight into `Storage usage`. The toolbar action at 960,170 is labelled **`Tracking guide`** on this screen, a wrong label copied from Tracking; its own action is unknown.

## 9. Security and privacy (se01, se10, se20)

- `Require unlock` S **off** (`unknown`: the flip starts a biometric prompt, not run) · `Hide notification content` S **off**.
- `Secure screen` V **Incognito mode** (`Always`, Incognito mode ✓, `Never`; Cancel), note `Secure screen hides app contents when switching apps and block screenshots`.
- `Send crash logs` S **on** (`Send anonymized crash logs to the developers.`) · `Allow analytics` S **on** (`Send anonymized usage data to improve app features.`), then the note at 2086, tail clipped (§13).
- The `Secure screen = Incognito mode` behaviour was proved by accident: with Incognito mode on, `screencap` wrote 0 bytes and only the dump worked; off restored capture. `missing`: no `Lock when idle` row while `Require unlock` is off.

## 10. Advanced (adv01…adv30)

- Switches **off**: `Verbose logging` (desc `Print verbose logs to system log (reduces app performance)`), `Update library manga titles to match source` (desc starts `Warning: if a manga is renamed…`), `Disallow non-ASCII filenames` (4-line desc). Switches **on**: `Redact sensitive headers`, `Enable chapter name hash suffix` (4-line desc). `Revoke trusted unknown extensions` S **`unknown`**, unreachable (§13).
- Action rows with **no switch** (the earlier inventory calls both toggles): `Share crash logs` (not run: writes a log file, opens the share sheet) · `Disable battery optimization` (not run: system ignore-optimisation prompt) · `Reindex downloads` · `Clear cookies` · `Clear WebView data` · `Refresh library covers` (not run: starts a worker) · `Reset per-series reader settings`.
- Value rows: `DNS over HTTPS (DoH)` V **Disabled** — 13 rows, Disabled ✓ … Shecan, full height, scrolls, **no Cancel**; back dismissed it · `Default user agent string` V **Chrome 149 mobile UA** — one text field with the full UA, `OK` / `Cancel` · `Custom hardware bitmap threshold` V **Default (16384)** — Default (16384) ✓, 15360, 14336, 13312, 12288, 11264, 10240, 9216, 8192, 7168, 6144, …, full height, **no Cancel**; back dismissed it · `Installer` V **PackageInstaller** (Legacy, PackageInstaller ✓, Shizuku; Cancel).
- Pushes: `Debug info` → `Worker info`, `Backup file schema`, `App info` (Version `Stable v0.21.3`, Build time `26/10/2026 03:03`, Installation ID, Profile compilation status `Pending compilation`, WebView `Android System WebView 150.0.7871.124`), `Device info` (Model, Android `13 (RMX3081_11_F.10)`); `Worker info` → `Enqueued` / `Finished` / `Running` groups with worker ids and tags · `Onboarding guide` (not run: a first-run flow that cannot be backed out of) · `Manage notifications` (system) · `Don't kill my app!` (external browser, not run) · `Custom display profile` → **system file picker** (SAF), nothing picked · `Clear database` → source picker with `Select all`, `Select inverse`, one row per source with `N non-library entries in database` (NHentai 5296, AllPornComic 1663, Kiutaku 1438, Mitaku 1277, 8Muses 1092, Coomer 528, HentaiXDickgirl 353, Kemono 222, MangaDex 222, Junmeitu 27, Collected Curios 3) and `Delete`; nothing selected.

## 11. About (ab01…ab03, ab10)

- No toolbar action. A logo block fills 300…800, then `Version` `Stable v0.21.3 (26/10/2026 03:03)` (A; not tapped, it copies debug info).
- `Check for updates` A, not run (network) · `What's new` A → **external browser** `github.com/mihonapp/mihon/releases/tag/v0.21.3` · `Open source licenses` N → an AboutLibraries list of name / version / author / license (e.g. `AboutLibraries Compose Material 3 Library` 15.3.0, Mike Penz, Apache License 2.0) · `Privacy policy` A, not run (external browser).
- 6 social buttons at 1809…1881 — Website, Discord, X, Facebook, Reddit, GitHub — all with a `content-desc`. Not tapped.

## 12. Statistics (st01, st10)

- 4 sections × 3 cells, one screen, no scroll, no actions: Overview `214` In library · `1d 7h` Read duration · `40` Completed entries. Entries `5` In global update · `91` Started · `0` Local. Chapters `19739` Total · `4559` Read · `3304` Downloaded. Trackers `0` Tracked entries · `N/A` Mean score · `0` Used.
- A tap on a cell does nothing (`st02` equals `st01`). Values follow the DB: set A read `39` / `90` / `4558`, this pass `40` / `91` / `4559`.

## 13. The clipped last item — one defect on 7 of 9 screens

- Settings root: last reachable `Advanced` 2078 on entry, lost `About` footer. Appearance: `Relative timestamps` (subtitle ends 2048), lost `Render images in manga descriptions`. Library: `Mark duplicate read chapter as read` (`None` at 2048), lost `Hide missing chapter indicators`. Downloads: `Auto download while reading` (`Next 3…` at 1916), lost the info note, cut mid-character at 2158. Tracking: `Enhanced trackers` header at 1798, lost its note and the `Available but source not installed` line. Data and storage: `Export` header at 2018, lost the `Library List` row. Security: `Allow analytics` note at 2086, lost its tail. Advanced: `Installer` / `PackageInstaller` at 2048, lost `Revoke trusted unknown extensions`. Browse: the note fits, nothing lost.
- One shape on every screen: the list reaches its end, the last item still sits under the gesture bar, and more swipes move nothing (3 identical dumps on Advanced, 2 on Appearance). There is no bottom content padding.
- The three lost switch values are `unknown`, but settings search proves they exist (§2). The search jump does not reach them either.

## 14. Gestures and state changes

| Gesture | Where | Result |
|---|---|---|
| Swipe up / down | any list screen | Scrolls; stops with the last item clipped, no overscroll, no indicator |
| Swipe left ×4 | App theme card row | Scrolls the 15 cards; the theme does not change |
| Tap | a switch row | Flips at once |
| Long press 0.9 s | `Pure black dark mode` | **Same as a tap**: it flipped on |
| System back | a dialog with Cancel | Dismisses, value unchanged |
| System back | `DoH` / bitmap threshold | The only dismiss, since both have no Cancel |
| System back | settings screen, then the More tab | Pops to the group list, then to the Library tab |
| Tap outside a dialog | any | `unknown`, not tested |

- Toggles run and restored, each verified on the pixels: `Downloaded only` off→on→off (`m11` strip + 0.52, `m12` no strip + 0.35); `Incognito mode` off→on→off (`m21` strip + all screenshots 0 bytes, `m22` strip gone + 143 KB shots); `Relative timestamps` on→off→on (`ap42` 0.35, `ap43` 0.53); `Pure black dark mode` off→on→off (`ap45` 0.53, `ap46` 0.35, one flip from a long press); `App theme` Monochrome→Default→Monochrome (pill `#565656` → `#698FCB` → `#565656`, `Selected` badge moved and returned).
- 21 dialogs opened, none committed. 19 carry `Cancel` and were cancelled: Tablet UI, Date format, Time format, Default category, Automatic updates, Library Categories, Smart update, Swipe left, Swipe right, Duplicate read, Auto-delete, Excluded categories, Download Categories, Auto download while reading, Allowed content warnings, mark-read tracking, Secure screen, Installer, Backup frequency. `DoH` and the bitmap threshold ship no action at all and were closed with back.

## 15. Restored owner state

- More: both switches off, no strip (`m41`). Appearance: System, Monochrome, pure black off, Auto, Default (26/10/2026), Follow language, relative timestamps on.
- Library: 6 categories, Always ask, per-category off, updates Off, Include: All / Exclude: None, refresh metadata off, 4 smart-update boxes on, unread count on, Bookmark chapter / Mark as read, duplicate read None. Downloads: Wi-Fi only, CBZ, 5 / 5, read-delete off, Disabled, bookmarks kept, no excluded category, new chapters on, skip duplicates on, Next 3 unread chapters.
- Tracking: after reading on, Always, 9 trackers with no login, enhanced off. Browse: hide-in-library off, 1 store (`Keiyoushi`, untouched), Safe + Mixed + 18+, apply-to-installed on.
- Data: `/storage/emulated/0/Tachiyomi`, Every 12 hours, cache 105 MB (not cleared), auto-clear off. Security: unlock off, hide notification off, Incognito mode, crash logs on, analytics on. Advanced: verbose off, redact on, DoH Disabled, UA default, update titles off, non-ASCII off, hash suffix on, bitmap Default (16384), PackageInstaller.
- Statistics `214 In library`, `19739` total, `4559` read, `3304` downloaded, `0` tracked, the same on both visits. No download, backup, delete, cookie clear, reindex or login ran. Library category `gallery` and sort `Last read ↓` untouched.

## 16. Requirements for Youshiki

1. Settings MUST be one root list of 9 groups, each with a one-line subtitle: Appearance, Library, Reader, Downloads, Tracking, Browse, Data and storage, Security and privacy, Advanced. There MUST be no `General` group, and the root MUST pin a version footer that is always visible. Mihon's footer never lays out.
2. No settings screen MUST clip its last item. Every list MUST have bottom padding of the bar inset plus 16 pt so the last row clears the gesture bar. Mihon fails on 7 of 9 screens.
3. A settings search MUST show a breadcrumb (`Group > Section`) on every hit, and a tap MUST scroll the target row into view **and highlight it**. Mihon stops at the section, so 3 rows stay unreachable.
4. A search field with no query MUST show a hint and an honest empty state. Mihon shows a blank body.
5. A toggle MUST flip on tap and MUST NOT flip on a long press. A long press MUST open the description or do nothing. Mihon flips.
6. Every switch and checkbox MUST expose its state to a screen reader. Mihon's `Smart update` and duplicate-read dialogs expose none, while its category dialogs do.
7. The theme picker MUST be a scroll row of cards with an unmistakable `Selected` badge inside the card edge, and a tap MUST apply at once with no confirm. Mihon gets this right.
8. The `Theme` segmented control MUST mark the active segment with a check glyph, and the accent MUST follow the app theme.
9. `Pure black dark mode` MUST state that it acts on the dark theme only, and MUST hide while the theme is Light.
10. A value row MUST open a picker that marks the current value and offers one cancel. Mihon does this on 19 dialogs.
11. A picker taller than the screen MUST keep its action row reachable. Mihon's `DNS over HTTPS` and `Custom hardware bitmap threshold` ship no cancel and no OK, so a button cannot close them.
12. A multi-select dialog MUST use checkboxes with `OK` / `Cancel` and MUST show its state in the row subtitle. Mihon does, except the state is invisible to VoiceOver.
13. `Settings → Library` MUST group rows under `Categories`, `Global update` and `Behavior`, and MUST show `N categories` on the manager row. The two `Categories` dialogs (updates, downloads) MUST be one component. Its subtitle `Include: All / Exclude: None` contradicts the exclude-only dialog: show the real excluded count.
14. Swipe actions MUST offer exactly `Disabled`, `Bookmark chapter`, `Mark as read`, `Download` per direction, with the current value in the subtitle.
15. `Downloads` MUST show Wi-Fi only, CBZ, both concurrency sliders with the value at the right, the delete group, the auto-download group, and `Download ahead` with its note always visible. Divergence: 0.21.3 has no `Split tall images` row; Youshiki MAY show it, since the preference exists.
16. `Tracking` MUST list 9 trackers as rows with a login state per row, and a tap MUST start OAuth in the system browser. Mihon's rows show no state at all.
17. `Browse` MUST expose the content-warning picker (`Safe`, `Mixed`, `18+`) and `Also apply to installed`. The stores screen MUST carry `Refresh`, open, copy and delete per store, each labelled. Correction: Mihon labels all three row actions; set A's unlabelled-action finding does not hold.
18. `Data and storage` MUST show the storage path, a usage bar with available and total, the cache size and the backup interval. It MUST hide `Last automatically backed up` until a backup exists, and its toolbar action MUST carry its own label. Mihon shows `Tracking guide`.
19. `Security and privacy` MUST show `Require unlock`, `Hide notification content`, `Secure screen` (`Always` / `Incognito mode` / `Never`) and the crash-log switches. `Incognito mode` MUST block screenshots while on, and MUST show a strip that says it is on.
20. `Advanced` MUST split into `Background activity`, `Data`, `Networking`, `Library`, `Reader` and `Extensions`. A row MUST be either a switch with a value or an action without one. Mihon mixes them: `Share crash logs` and `Disable battery optimization` read as switches but draw no switch.
21. Every action that clears, deletes or rewrites data MUST confirm first and MUST state the count. `Clear database` MUST show the non-library count per source, with `Select all` and `Select inverse`.
22. `Statistics` MUST be one screen with 4 sections × 3 cells, read-only, no scroll, and MUST not react to a tap. Mihon gets this right.
23. `About` MUST show the version and build, then `Check for updates`, `What's new`, `Open source licenses`, `Privacy policy` and the 6 labelled social links. A row that leaves the app MUST open the system browser.
24. The More root MUST hold the two global switches, the queue, categories, statistics, data, settings, support, about and help. A strip MUST state each global switch that is on, and the strip MUST NOT shift the list. Mihon shifts every row by 68 px.
