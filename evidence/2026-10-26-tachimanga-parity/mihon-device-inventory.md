# Mihon 0.21.3 — real UI inventory (Android reference for the iOS clone)

Device: RMX3081, Android 13, 1080 × 2400 px, density 480 (360 × 800 dp), adb serial `bf948460`.
App: `app.mihon`, `versionName=0.21.3`, `versionCode=39`. Built 26/10/2026 03:03 (stable).
Capture: `adb exec-out screencap -p` + `adb shell uiautomator dump`. All shots and dumps live in `/tmp/ref/mihon/` (same base name, `.png` + `.xml`).

Read-only run. Final state matches the initial state. One mis-tap and its restore are in "State check" at the end.

---

## 1. Cold launch

`adb shell am force-stop app.mihon`, then `am start -W -n app.mihon/eu.kanade.tachiyomi.ui.main.MainActivity`.
`LaunchState: COLD` for all three runs.

| Run | TotalTime (ms) | WaitTime (ms) |
|---|---|---|
| 1 | 1572 | 1587 |
| 2 | 1071 | 1082 |
| 3 | 1137 | 1148 |

Launcher activity name differs from the package: `app.mihon/eu.kanade.tachiyomi.ui.main.MainActivity`.

---

## 2. Shell and navigation model

- One activity (`MainActivity`) hosts five bottom destinations: **Library, Updates, History, Browse, More**.
- Bottom bar: five items, 24 dp icon above a 12 sp label; the selected item gets a soft rounded pill behind the icon.
- Every screen has a large leading toolbar title (20 sp, 16 dp from the left) and trailing 48 dp touch targets with 24 dp glyphs.
- Top app bar scrolls with content on Library / Updates / History.
- Updates shows a badge with the count of new chapters. Browse shows a badge with the number of extension updates. The Updates badge clears when the Updates tab is opened (app behaviour, not a setting).

---

## 3. Screen inventory

### 3.1 Library (`01-library-initial`, `06-library-restored`, `32-library-tabs-scrolled`, `33-library-final`)
- Toolbar: title `Library`; icons `Search`, `Filter`, `More options`.
- Category tab row directly below the toolbar, horizontally scrollable, one tab per category, selected tab carries a 2 dp underline. Visible tabs in this state: `catch up`, `ech`, `hanga`, `gallery` (selected = `gallery`, scrolled to its end).
- Categories: settings says `6 categories` (`18-settings-library-1`). The Updates filter lists `Default` (the uncategorized bucket) plus those six: `up to date`, `binge`, `catch up`, `ech`, `hanga`, `gallery`.
- Grid: `Comfortable grid`, 4 columns, landscape cover with a dark gradient footer and a 2-line title. Cell overlays: top-left badge stack = downloaded-chapter count then unread count, top-right play glyph when a resume point exists. Long titles ellipsize with `…`.

### 3.2 Library search (`02-library-search`)
- Same screen with the toolbar replaced by: back arrow (`Navigate up`), inline field with hint `Search…`, plus `Filter` and `More options` icons. Keyboard opens immediately. Category tabs stay visible and the grid stays behind.

### 3.3 Library filter sheet (`03-library-filter`, `03b-library-filter-scrolled`, `03c-library-sort`, `03d-library-display`)
Bottom sheet, three text tabs, no apply button (values apply live on change).
- Tab `Filter`: checkbox rows `Downloaded`, `Unread`, `Started`, `Bookmarked`, `Completed`. All unchecked in this state. No fifth row and no scroll.
- Tab `Sort`: radio rows `Alphabetically`, `Total chapters`, `Last read`, `Last update check`, `Unread count`, `Latest chapter`, `Chapter fetch date`, `Date added`, `Random`. Selected = `Last read`, direction arrow `↓` (descending). Tapping the selected row flips the arrow. Tapping another row selects it at once.
- Tab `Display`: `Display mode` = `Compact grid` / `Comfortable grid` (selected) / `Cover-only grid` / `List`; `Items per row` = `4` with a stepper; `Overlay` = `Downloaded chapters` (on), `Unread chapters` (on), `Local source` (on), `Language` (off), `Continue reading button` (on); `Tabs` = `Show category tabs` (on), `Show number of items` (off).

### 3.4 Library overflow (`04-library-overflow`)
Popup menu, top-right: `Update library`, `Update category`, `Open random entry`.

### 3.5 Updates (`07-updates`)
- Toolbar: `Updates`; icons `Filter`, `View Upcoming Updates`, `Update library`.
- Sub-header centered: `Library last updated: 10 minutes ago`.
- Sticky date header `Today`, then per-chapter rows: cover thumb, entry title, `Unread` dot + `Chapter N`, trailing circular `Download` button.
- Empty / long-press states not captured.
- Filter sheet (`07b`, `07c`, `07d`) has two tabs. `Filter`: `Downloaded`, `Unread`, `Started`, `Bookmarked`, toggle `Filter excluded scanlators` (on). `Categories`: note `Updates in excluded categories will not be shown even if they are also in any included categories.`, then exclusion checkboxes `Default`, `up to date`, `binge`, `catch up`, `ech`, `hanga`, `gallery` (all off).

### 3.6 History (`08-history`)
- Toolbar: `History`; icons `Search`, `Clear history`.
- Grouped by day with headers `19/07/2026`, `04/07/2026`. Row: cover, title, `Ch. 1 - 14:35` (chapter + clock time), trailing `Add to library` (heart) and `Delete` (trash). Rows without a chapter number show only the time (`19:57`).

### 3.7 Browse (`09-browse`)
- Toolbar: `Browse`; icons `Global search`, `Filter`.
- Text tabs: `Sources`, `Extensions` (with count badge `12`), `Migrate`.
- `Sources` tab: section headers `Last used` then grouped by language (`Multi`). Row: source icon, name, language, sort (`Latest`), trailing `Pin` icon.

### 3.8 Extensions (`10-browse-extensions`)
- Toolbar: `Search`, `More options`.
- Banner row: `Updates pending` + `Update all` (outlined pill).
- Row: icon, name, repo (`Keiyoushi`), `English • 1.4.2`, `18+` badge, trailing `Settings` (gear) and `Update` (down arrow) buttons. Loaded extensions show no Update button.

### 3.9 Migrate (`11-browse-migrate`)
- Toolbar: `Source migration guide` (question mark).
- Header row: `Select a source to migrate from`, A→Z sort toggle, jump-to-top button.
- Row: source icon (or a warning triangle for a source that is not installed), name, language, `Not installed` label, trailing count badge.

### 3.10 More (`12-more`)
Top: app logo. Rows in order:
| Row | Subtitle | Control | Value |
|---|---|---|---|
| `Downloaded only` | `Filters all entries in your library` | switch | off |
| `Incognito mode` | `Pauses reading history` | switch | off |
| `Download queue` | — | nav | — |
| `Categories` | — | nav | — |
| `Statistics` | — | nav | — |
| `Data and storage` | — | nav | — |
| `Settings` | — | nav | — |
| `Support Us` | — | nav | — |
| `About` | `Mihon Stable v0.21.3` | nav | — |

### 3.11 Statistics (`13-statistics`)
Section `Overview`: `214` `In library`, `1d 6h` `Read duration`, `39` `Completed entries`.
Section `Entries`: `5` `In global update`, `90` `Started`, `0` `Local`.
Section `Chapters`: `19739` `Total`, `4558` `Read`, `3304` `Downloaded`.
Section `Trackers`: `0` `Tracked entries`, `N/A` `Mean score`, `0` `Used`.

### 3.12 Download queue (`14-download-queue`)
Empty state: face `(¬_¬)`, text `No downloads`. No progress rows exist right now.

### 3.13 About (`15-about`)
`Version` / `Stable v0.21.3 (26/10/2026 03:03)`; rows `Check for updates`, `What's new`, `Open source licenses`, `Privacy policy`; icon row `Website`, `Discord`, `X`, `Facebook`, `Reddit`, `GitHub`.

### 3.14 Settings root (`16-settings-root`)
Toolbar: `Settings` + `Search`.
| Row | Subtitle |
|---|---|
| `Appearance` | `Theme, date & time format` |
| `Library` | `Categories, global update, chapter swipe` |
| `Reader` | `Reading mode, display, navigation` |
| `Downloads` | `Automatic download, download ahead` |
| `Tracking` | `One-way progress sync, enhanced sync` |
| `Browse` | `Sources, extensions, global search` |
| `Data and storage` | `Manual & automatic backups, storage space` |
| `Security and privacy` | `App lock, secure screen` |
| `Advanced` | `Dump crash logs, battery optimizations` |
| `About` | `Mihon Stable v0.21.3` (footer) |

**No `General` screen exists in 0.21.3.** Settings search for `general` returns `No results found` (`27d-settings-search-general`).

### 3.15 Appearance (`17-appearance-1..3`, `17b..17g` theme row)
| Row | Value |
|---|---|
| `Theme` segmented control | `System` (selected) / `Light` / `Dark` |
| `App theme` cards (horizontal scroll, 15 cards) | `Default`, `Dynamic`, `Catppuccin`, `Green Apple`, `Lavender`, `Midnight Dusk`, `Nord`, `Strawberry Daiquiri`, `Tako`, `Teal & Turquoise`, `Tidal Wave`, `Yin & Yang`, `Yotsuba`, `Tokyo Night`, `Monochrome` (selected — check badge at the card's top right, `Selected` content-desc) |
| `Pure black dark mode` | off |
| Section `Display` | — |
| `App language` | no summary (follows system) |
| `Tablet UI` | `Auto` (options `Auto`, `Always`, `Landscape`, `Never`) |
| `Date format` | `Default (26/10/2026)` |
| `Time format` | `Follow language (11:09)` |
| `Relative timestamps` | on, `"Today" instead of "26/10/2026"` |
| `Render images in manga descriptions` | on |

### 3.16 Library settings (`18-settings-library-1..2`)
| Row | Value |
|---|---|
| Section `Categories` | — |
| `Edit categories` | `6 categories` |
| `Default category` | `Always ask` |
| `Per-category settings for sort` | off |
| Section `Global update` | — |
| `Automatic updates` | `Off` |
| `Categories` | `Include: All` / `Exclude: None` |
| `Automatically refresh metadata` | off, `Check for new cover and details when updating library` |
| `Smart update` | summary list `Skip entries with unread chapter(s), Skip entries with "Completed" status, Skip unstarted entries, Predict next release time` |
| `Show unread count on Updates icon` | on |
| Section `Behavior` | — |
| `Chapter on swipe to left` | `Bookmark chapter` |
| `Chapter on swipe to right` | `Mark as read` |
| `Mark duplicate read chapter as read` | `None` |
| `Hide missing chapter indicators` | off |

### 3.17 Reader settings (`19-settings-reader-1..7`, top in `19h-reader-top`)
Row order, top to bottom, with values as captured:

| Row | Value |
|---|---|
| `Default reading mode` | `Paged (right to left)` |
| `Double tap animation speed` | `Normal` |
| `Show reading mode` | on, `Briefly show current mode when reader is opened` |
| `Show tap zones overlay` | off, `Briefly show when reader is opened` |
| `Animate page transitions` | on |
| `Load ahead only on Wi-Fi` | on, `Saves mobile data by loading only the pages near the one you're reading` |
| Section `Display` | — |
| `Default rotation` | `Free` |
| `Background color` | `Black` |
| `Fullscreen` | on |
| `Show content in cutout area` | on |
| `Keep screen on` | off |
| `Show page number` | on |
| Section `E-Ink` | — |
| `Flash on page change` | off, `Reduces ghosting on e-ink displays` |
| Section `Reading` | — |
| `Skip chapters marked read` | off |
| `Skip filtered chapters` | on |
| `Skip duplicate chapters` | off |
| `Always show chapter transition` | on |
| Section `Paged` | — |
| `Tap zones` | `Default` |
| `Invert tap zones` | `None` |
| `Scale type` | `Fit screen` |
| `Zoom start position` | `Automatic` |
| `Crop borders` | off |
| `Automatically zoom into wide images` | on |
| `Pan wide images` | on |
| `Split wide pages` | off |
| `Rotate wide pages to fit` | off |
| Section `Long strip` | — |
| `Tap zones` | `Default` |
| `Invert tap zones` | `None` |
| `Side padding` | `0%` (slider) |
| `Sensitivity for hiding menu on scroll` | `Low` |
| `Crop borders` | off |
| `Split wide pages` | off |
| `Rotate wide pages to fit` | off |
| `Double tap to zoom` | on |
| `Disable zoom out` | off |
| Section `Navigation` | — |
| `Volume keys` | on |
| `Invert volume keys` | on |
| `Use vertical chapter navigator in` | `None` |
| Section `Actions` | — |
| `Show actions on long tap` | on |
| `Save pages into separate folders` | off, `Creates folders according to entries' title` |

**Tap zones dialog (`20-reader-tapzones`)**: title `Tap zones`, single-choice list `Default` (selected), `L shaped`, `Kindle-ish`, `Edge`, `Right and Left`, `Disabled`, action `Cancel`. Opened from the `Paged` row. The `Long strip` section shows its own `Tap zones` row with the same value; that dialog was not opened.

### 3.18 Downloads settings (`21-settings-downloads-1..2`)
| Row | Value |
|---|---|
| `Only on Wi-Fi` | on |
| `Save as CBZ archive` | on |
| `Concurrent source downloads` | `5` (slider 1–?) |
| `Concurrent page downloads` | `5`, `Pages downloaded simultaneously per source` |
| Section `Delete chapters` | — |
| `After manually marked as read` | off |
| `After reading automatically delete` | `Disabled` |
| `Allow deleting bookmarked chapters` | on |
| `Excluded categories` | `None` |
| Section `Auto-download` | — |
| `Download new chapters` | on |
| `Skip downloading duplicate read chapters` | on |
| `Categories` | `Include: All` / `Exclude: None` |
| Section `Download ahead` | — |
| `Auto download while reading` | `Next 3 unread chapters` |
| info | `Only works if the current chapter + the next one are already downloaded.` |

### 3.19 Tracking settings (`22-settings-tracking-1..2`)
`Update progress after reading` on; `Update progress when marked as read` = `Always`; `Trackers` list `MangaBaka`, `MyAnimeList`, `AniList`, `Kitsu`, `MangaUpdates`, `Shikimori`, `Bangumi`, `Hikka`, `Comick`; toolbar help icon `Tracking guide`; `Enhanced trackers` off with note `Provides enhanced features for specific sources. Entries are automatically tracked when added to your library.` and `Available but source not installed: Komga, Kavita, Suwayomi`.

### 3.20 Browse settings (`23-settings-browse-1`)
Section `Sources`: `Hide entries already in library` off.
Section `Extension stores`: `1 store`.
Section `Extensions`: `Allowed content warnings` = `Safe, Mixed, 18+`; `Also apply to installed extensions` on, `When off, extensions you already installed keep loading and updating regardless of their warning`; note `Installed extensions that aren't loaded stay listed without their sources; ones you haven't installed are hidden. This does not prevent unofficial or potentially incorrectly flagged extensions from surfacing 18+ content within the app.`

### 3.21 Data and storage (`24-settings-data-1..2`)
| Row | Value |
|---|---|
| `Storage location` | `/storage/emulated/0/Tachiyomi`, `Used for automatic backups, chapter downloads, and local source.` |
| Section `Backup and restore` | — |
| buttons | `Create backup` / `Restore backup` |
| `Automatic backup frequency` | `Every 12 hours` |
| note | `You should keep copies of backups in other places as well. Backups may contain sensitive data including any stored passwords; be careful if sharing.` |
| status | `Last automatically backed up: 26 minutes ago` |
| Section `Storage usage` | — |
| path | `/storage/emulated/0`, bar, `Available: 14.79 GB / Total: 116 GB` |
| `Clear chapter cache` | `Used: 105 MB` |
| `Clear chapter cache on app launch` | off |
| Section `Export` | — |
| `Library List` | row |

### 3.22 Security and privacy (`25-settings-security-1`)
Section `Security`: `Require unlock` off; `Hide notification content` off; note `Secure screen hides app contents when switching apps and block screenshots`.
Section `Secure screen`: `Incognito mode` off.
Section `Analytics and Crash logs`: `Send crash logs` on, `Send anonymized crash logs to the developers.`; `Allow analytics` on, `Send anonymized usage data to improve app features.`; note `Sending crash logs and analytics will allow us to identify and fix issues, improve performance, and make future updates more relevant to your needs`.

### 3.23 Advanced (`26-settings-advanced-1..6`)
| Row | Value |
|---|---|
| `Share crash logs` | on, `Saves error logs to a file for sharing with the developers` |
| `Verbose logging` | off, `Print verbose logs to system log (reduces app performance)` |
| `Redact sensitive headers` | on, `Redacts certain sensitive values in the logs. Keep enabled for your security when sharing logs with other people.` |
| `Debug info` | row |
| `Onboarding guide` | row |
| `Manage notifications` | row |
| Section `Background activity` | — |
| `Disable battery optimization` | off, `Helps with background library updates and backups` |
| `Don't kill my app!` | row, `Some manufacturers have additional app restrictions that kill background services. This website has more info on how to fix it.` |
| Section `Data` | — |
| `Reindex downloads` | row, `Force app to recheck downloaded chapters` |
| `Clear database` | row, `Delete history for entries that are not saved in your library` |
| Section `Networking` | — |
| `Clear cookies` | row |
| `Clear WebView data` | row |
| `DNS over HTTPS (DoH)` | `Disabled` |
| `Default user agent string` | `Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Mobile Safari/537.36` |
| Section `Library` | — |
| `Refresh library covers` | row |
| `Reset per-series reader settings` | row, `Resets reading mode and orientation of all series` |
| `Update library manga titles to match source` | row, `Warning: if a manga is renamed, it will be removed from the download queue (if present).` |
| `Disallow non-ASCII filenames` | off, `Ensures compatibility with certain storage media that don't support Unicode. …` |
| `Enable chapter name hash suffix` | on, `Ensures a unique hash suffix is added to chapter names to prevent naming conflicts. If disabled, chapters with identical names cannot be downloaded.` |
| Section `Reader` | — |
| `Custom hardware bitmap threshold` | `Selected: Default (16384)`, note `If reader loads a blank image incrementally reduce the threshold.` |
| `Custom display profile` | row |
| Section `Extensions` | — |
| `Installer` | `PackageInstaller` |
| `Revoke trusted unknown extensions` | switch clipped by the bottom screen edge; value not readable on this device |

### 3.24 Settings search (`27-settings-search`, `27b`, `27c`, `27d`)
Toolbar `Search settings` + back. Empty state face `(¬_¬)` with `No results found`.
`gesture` → `No results found` (proves there is no Gestures screen).
`transition` → results `Animate page transitions` (`Reader`), `Always show chapter transition` (`Reader > Reading`) — proves there is no Page transitions screen; transitions are two switches only.
`general` → `No results found`.

### 3.25 Manga detail / chapter list (`28-manga-detail`)
Opened entry: `Patreon Collection (Various) [Aroma Sensei]`, source `AllPornComic`, status `Completed`.
- Toolbar: back, `Download`, `Filter`, `More options`.
- Cover 112 dp wide; title 3 lines max (`Patreon Collection (Various) [Aroma Sensei]`).
- Meta rows with icons: `Unknown author` (person), `Aroma Sensei` (brush), `Completed • AllPornComic` (double check).
- Action strip, four equal columns: `In library` (filled heart), `N/A` (hourglass; tracking score), `Tracking` (sync), `WebView` (globe). Disabled items render at 38% opacity.
- Description, 3 lines with a `More` chevron when it overflows.
- Genre pills, horizontally scrollable, outlined: `Anime`, `Artbook`, `Cartoon`, `Futanari`, `Game`, …
- Count block: `188 chapters` (title style) and `Missing 25 chapters` (secondary).
- Chapter row: unread dot (`Unread`), title, date `21/01/2022`, trailing `Download` circle.
- Floating action button bottom-right: white pill `▶ Resume`.

### 3.26 Chapter list sheets and menus
- Filter sheet (`29-chapter-filter`): tabs `Filter` / `Sort` / `Display`, plus a `⋮` in the sheet header.
  - `Filter`: `Downloaded`, `Unread`, `Bookmarked`, `Scanlator` (opens a scanlator picker). All off.
  - `Sort` (`29b`): `By source` (selected, `↓`), `By chapter number`, `By upload date`, `Alphabetically`.
  - `Display` (`29c`): `Source title` (selected), `Chapter number` (secondary title choice).
- Overflow menu (`30-chapter-overflow`): `Refresh`, `Edit categories`, `Migrate`, `Share`, `Notes`.
- Long press a chapter (`31-chapter-longpress`) starts selection mode: toolbar becomes `✕`, count `1`, actions `Select all` (dashed square), `Select inverse`; bottom action bar `Bookmark chapter`, `Mark as read`, `Mark previous as read`, `Download`. `Cancel` closes it.

---

## 4. Gesture and tap-zone options (complete list found in the UI)

- Tap zone presets: `Default`, `L shaped`, `Kindle-ish`, `Edge`, `Right and Left`, `Disabled`. Separate preset per reading mode (`Paged`, `Long strip`).
- `Invert tap zones`: `None` in both modes (dialog offers inverted variants; the current value is `None`).
- `Show tap zones overlay`: off.
- `Show actions on long tap`: on.
- `Double tap to zoom`: on. `Disable zoom out`: off.
- `Double tap animation speed`: `Normal`.
- `Volume keys`: on. `Invert volume keys`: on.
- `Use vertical chapter navigator in`: `None`.
- `Sensitivity for hiding menu on scroll`: `Low`.
- `Crop borders`, `Split wide pages`, `Rotate wide pages to fit`: all off in both modes.
- Library chapter swipes: left = `Bookmark chapter`, right = `Mark as read`.

---

## 5. Feature list with exact UI wording

Bottom bar: `Library`, `Updates`, `History`, `Browse`, `More`.
Library: `Search`, `Filter`, `More options`, `Update library`, `Update category`, `Open random entry`, `Search…`, `Downloaded`, `Unread`, `Started`, `Bookmarked`, `Completed`, `Alphabetically`, `Total chapters`, `Last read`, `Last update check`, `Unread count`, `Latest chapter`, `Chapter fetch date`, `Date added`, `Random`, `Display mode`, `Compact grid`, `Comfortable grid`, `Cover-only grid`, `List`, `Items per row`, `Overlay`, `Downloaded chapters`, `Unread chapters`, `Local source`, `Language`, `Continue reading button`, `Tabs`, `Show category tabs`, `Show number of items`.
Updates: `Library last updated: …`, `Today`, `View Upcoming Updates`, `Update library`, `Filter excluded scanlators`.
History: `Clear history`, `Add to library`, `Delete`, `Ch. N - HH:MM`.
Browse: `Sources`, `Extensions`, `Migrate`, `Global search`, `Last used`, `Pin`, `Updates pending`, `Update all`, `Not installed`, `Select a source to migrate from`, `Source migration guide`.
More: `Downloaded only`, `Incognito mode`, `Download queue`, `Categories`, `Statistics`, `Data and storage`, `Settings`, `Support Us`, `About`.
Manga: `In library`, `N/A`, `Tracking`, `WebView`, `More`, `N chapters`, `Missing N chapters`, `Resume`, `Refresh`, `Edit categories`, `Migrate`, `Share`, `Notes`, `Select all`, `Select inverse`, `Bookmark chapter`, `Mark as read`, `Mark previous as read`, `Download`, `Cancel`, `By source`, `By chapter number`, `By upload date`, `Alphabetically`, `Source title`, `Chapter number`.
Settings: all row strings above. Empty states: `No downloads` with `(¬_¬)`; search miss `No results found` with `(¬_¬)` and `(˘･_･˘)`.

---

## 6. Not captured, and why

1. **`General` settings screen** — does not exist in 0.21.3. Settings search for `general` returns `No results found` (`27d`). The closest screens are `Appearance` and `Data and storage`.
2. **A separate `Gestures` screen** — does not exist. Settings search for `gesture` returns `No results found` (`27b`). The gesture options are rows inside `Reader` (section list in 3.17).
3. **A separate `Page transitions` screen** — does not exist. `transition` returns only `Animate page transitions` and `Always show chapter transition` (`27c`).
4. **Per-manga reader options screen** — in 0.21.3 it is reachable only from inside the reader (reader menu → per-manga overrides). Opening a chapter writes a History entry and a last-read page, so the read-only rule excludes it. Evidence of the feature: Advanced → `Reset per-series reader settings` — `Resets reading mode and orientation of all series`.
5. **`Revoke trusted unknown extensions` value** — the switch sits under the bottom screen edge and the list cannot scroll further (`26-settings-advanced-6`).
6. **Reader screen itself, chapter content, tracking dialogs, category editor, source browse grid** — out of scope or state-changing.

---

## 7. State check (read-only proof)

- `01-library-initial.png` vs `33-library-final.png` and `34-library-verify.png`: same category (`gallery`, underlined), same sort order (16 entries in the same positions, `Patreon Collection (Various) [Aroma Sensei]` last with badge `187`), same 4-column `Comfortable grid`.
- Text diff of the two uiautomator dumps: every title in the initial dump is present in the final dump. The only missing string is `27` — the Updates badge, which Mihon clears when the Updates tab is opened (visible in `07-updates`, already gone there; the `12` Browse badge stays).
- The extra strings in the final dump are the per-cell overlay badges (`1`, `1 1`) that render after the first database query; they were still loading 2 s after cold start.
- No switch, radio, checkbox, category, chapter flag, bookmark or download was tapped. One mis-tap selected sort `Last update check`; it was restored to `Last read` (`06-library-restored`, order identical to `01`).
- App left on the Library screen with the bottom bar visible (`34-library-verify`).
