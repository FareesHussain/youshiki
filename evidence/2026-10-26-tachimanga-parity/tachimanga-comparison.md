# Tachimanga vs Youshiki — device comparison

Device: iPhone 11 (iPhone12,1), UDID `00008030-001524113E51402E`, iOS 26.x, unlocked, physical.
Tool: agent-device 0.21.12 (the brief said 0.16.8; the installed binary is 0.21.12).
Evidence: `/tmp/ref/tachimanga/` (52 PNG + 52 text/JSON dumps), `/tmp/ref/youshiki/` (18 PNG + dumps), `/tmp/ref/timings/` (screen recordings + gesture telemetry).
App versions observed: Tachimanga `v5.2(525)`, Youshiki `1.0 (1)` (Mihon v0.21.2 parity).

No setting, toggle, account, library entry, chapter state or download was changed in either app.
Nothing was installed, purchased or added. Sheets were opened and cancelled.

---

## 1. App state found on the device (measured, not assumed)

| Fact | Tachimanga | Youshiki |
|---|---|---|
| Library entries | **0** — "Your library is empty. Add manga from the browse tab." | Many (Baki The Grappler, Goodnight Punpun, Nana & Kaoru, …) |
| Reading history | 2 entries: "Byoru - Nami - Mitaku / Page 4 / Today", "Byoru - Cinderella Crystal Wave (NIKKE) - Mitaku / Page 3 / Today" | Many, grouped by day ("3 DAYS AGO", "4 DAYS AGO") |
| Downloads | 0.00 B; "No Downloads" | Download settings exist; queue reachable |
| Sync | Not logged in — "Log in to Enable Sync" | Not present |
| Tracking | 6 services, all "Log in" (MAL, AniList, Bangumi, MangaUpdates, MangaBaka, Comick) | Tracking settings screen present |
| Premium | Subscribed ("auto-renews on Nov 26, 2026") | Not present |
| Installed sources | Kiutaku 1.6.0, Kemono 1.6.1, Local source | 3 extensions, sources grouped by language |

Consequence: Tachimanga has **no library entry**, so the manga-detail path from the library, the long-press selection, and the reader are unreachable without changing state. A detail screen was still reached read-only from Browse → Kiutaku → a title.

---

## 2. Method for every number

| Tag | Method | Resolution |
|---|---|---|
| **V** | `agent-device record start --fps 10` (828×1792) + `.gesture-telemetry.json` tap timestamps; `ffmpeg` scene detection (`scene>0.02`) gives the first changed frame. Number = first destination frame − tap timestamp. | 0.10 s |
| **C** | Cold start: `xcrun devicectl device process launch --terminate-existing` while recording whole-screen video; clip origin from the telemetry `generatedAt` and clip duration; number = first destination frame − launch-call timestamp. | 0.10 s |
| **N** | No measurement. Reason given in the row. | — |

**Warm** = app process already running, screen already visited in this session.
**Cold** = process not running; `--terminate-existing` used.
Every number below is on the iPhone 11. No simulator values are mixed in.

---

## 3. Feature comparison

Legend: same / different / missing / blocked / partial.

| Feature | Tachimanga (UI/UX notes) | Youshiki (UI/UX notes) | Tachimanga time | Youshiki time | Gap |
|---|---|---|---|---|---|
| Cold launch → first tab content | Restores the last tab (Browse), spinner then rows | Not measured (see §5) | **C, cold: 5.96 s** from launch call; 2.73 s to app window, 2.30 s window→content | N — recorder crashed before a cold run | same (structure), Youshiki time unmeasured |
| Library grid | 2-column grid of covers, empty in this account | 4-column dense grid, unread badge top-left, glass "play" pill per cover, 2-line title | — | — | **different** (density 2 vs 4; Tachimanga has no per-cover read button) |
| Library layout options | 3: Grid / List / Descriptive List; Items per row 2 | 4: Grid / Comfortable grid / Cover only grid / List; Items per row 4 | — | — | **different** (Youshiki gives one more layout and a per-row count) |
| Library search | Separate full screen: field + Close, keyboard, own nav stack | Inline field under the title; grid stays visible, live filter with "N Library entries · M Unread" | — | **V, warm: ~1.2 s** keystroke→filtered (7 chars; no tap event, so ±0.3 s) | **different** (modal screen vs inline) |
| Library filter | Bottom sheet, 3 tabs (Filter / Sort / Display), pill tabs, chip rows | Bottom sheet, 2 pills (Display / Filter), square checkboxes, Reset + Apply footer | — | — | **different** (3 tabs vs 2; Tachimanga applies live, Youshiki has Apply) |
| Library sort | Alphabetical, Total chapters, Last Read, Unread, Latest chapter, Chapter fetch date, Date Added, "Set as default" (disabled) | Sort by + Direction inside the Display sheet | — | — | **different** (Tachimanga has more keys; Youshiki has a direction toggle) |
| Library settings | Edit Category (0 categories), Default category "Always ask", Display Mode Grid, Items per row 2, Badges, Skip updating titles, Excluded categories None, Updates continue in background "Disable", Automatic refresh, Automatically refresh metadata, Refresh library covers | Categories: Edit categories, Default category, Categorized display settings. Global update: Update interval "Never", Categories, Refresh metadata, Smart update, Show updates count badge, Update library now | — | — | **different** (Tachimanga puts display mode here; Youshiki puts it in the filter sheet and keeps this screen to categories + auto-update) |
| Library overflow | Select, Category Update, Global Update, Updates Summary, Open random entry | Update library, Update category, Open random entry, Display | — | — | **different** |
| Long-press selection | Not reachable — empty library | Not tested | N | N | **blocked** |
| Library → manga detail | Not reachable from the library (0 entries) | Cover tap → detail | **partial:** source listing → detail **V, warm: 0.46 s** | N — recorder dead | **blocked** for the library path |
| Manga detail layout | Cover, unknown author, "Completed", title + URL, Global Search + source chip, 3 buttons (Add to Library / Tracking / Web View), tag chips, "Continue reading Page 3", chapter list | Cover, title, author, "Completed · Weeb Central", 4 round actions (In library / 5 days / Tracking / WebView), description + More, Add notes, genre pills, "371 chapters" + sort/filter, chapter rows, "MISSING 129 CHAPTERS", floating Start pill | — | — | **different** (Tachimanga: 3 flat buttons, no description block; Youshiki: icon actions, description, genre pills, floating Start) |
| Chapter list | Rows "Page 3 / Today / • Page: 17"; header "3 Chapters" with 3 icon buttons | Rows "# 105 / 2 yr ago · Official" with unread dot and per-row download; header "371 chapters" | **V, warm: 0.46 s** (chapter rows already in the settled tree) | N | **different** (Tachimanga shows page position, Youshiki shows age + download affordance) |
| Chapter filter / sort | Sheet: Filter (Unread, Bookmarked, Downloaded) + Sort (By Source, By Upload Date, By Name) + "Show menu" | Sheet reached by the header sort/filter buttons; content not captured | — | — | **partial** |
| Detail overflow | Select, Share, Edit Category, Notes, Refresh, Reset reading progress, Open in Web View | Overflow present in the nav bar; not captured | — | — | **partial** |
| Reader first page / page turn | Not opened — would write reading progress | Not opened — would write reading progress | N (reason: state change) | N (same) | **blocked** (use Mihon on Android for this number) |
| Reader settings | 10 rows + Advanced; modes: Webtoon, Page Layout Single Page, Tap zones Disabled, Bottom Toolbar Classic, Background Black; tap zones: Disabled / L Shaped / Right And Left / Edge / Kindle-ish; 3 gesture switches | 17+ rows: Reading mode Right to left, Double tap animation Normal, Page transitions on, Show navigation overlay off, Navigation layout Default, Invert tapping None, Skip read/filtered/duplicate chapters, E-ink flash | — | — | **different** (both deep; Tachimanga groups tap zones in a sub-screen, Youshiki keeps them as rows) |
| Tap zones / gestures | Own screen with Paged/Webtoon tabs; 5 layouts; Animate transitions, Invert tap zones, Show tap zones on open (all disabled because zones are Disabled) | "Navigation layout" row + "Invert tapping" row inside Reader settings | — | — | **different** (dedicated screen vs 2 rows) |
| Updates | Empty: "Σ(ಠ_ಠ) No recent chapters" + Refresh; nav Settings + More | Empty: "No updates" + explanation + "Check now"; nav Filter, Upcoming, Update library | — | — | **same** (both honest empty states) |
| History | Per-page rows ("Page 4 / Today"), Incognito + Search + Remove in nav | Per-chapter rows grouped by day, heart + trash per row, search + clear all | — | — | **different** (page-level vs chapter-level; Tachimanga has Incognito in nav) |
| Browse / sources | Segmented Sources / Extensions; flat list Kiutaku, Kemono, Kiutaku, Local source; Global Search + Languages | Pills Sources / Extensions · 3 / Migrate; grouped by language (LAST USED, MULTI, ENGLISH), per-source "Latest" + pin | **V, warm: 0.43 s** first change, 0.73 s settled | N | **different** (Youshiki groups by language and pins; Tachimanga offers Global Search on the same bar) |
| Extensions | Installed list with version + 18+ tag, Settings per extension, long catalogue below, "Install extension" | Extensions · 3 pill; "Add extension — Choose an APK file that you own"; note "no repository is preloaded" | — | — | **different** (Tachimanga ships a browsable catalogue; Youshiki requires an APK) |
| Migrate | Not surfaced anywhere; gated behind a selection in an empty library | Own pill on Browse | N | N | **missing** in Tachimanga (not reachable here) |
| Global search | Own screen: field + "Only include pinned sources". Entered a query; **0 results after 15 s, no spinner** | Global search button on Browse (screen not captured); library search is inline live filter | N — no result state observed | N | **blocked** for Tachimanga |
| More root | 15 rows: Premium Subscribed, General, Appearance, Library, Reader, Sync, Tracking, Extensions, Backup & Restore, Security, Reading Insights, Downloads, Share, Help, About | 9 items: app card (version + "Mihon v0.21.2 parity"), Downloaded only, Incognito mode, Download queue, Categories, Statistics, Data and storage, Settings, Support Us | — | — | **different** (Tachimanga puts every settings group on the root; Youshiki puts them behind one Settings row) |
| More → settings screen | One tap to each group | Two taps (More → Settings → group) | **V, warm: 0.40 s** (More → Security) | N | **different** (one level shallower in Tachimanga) |
| Downloads screen | Empty "ಥ_ಥ No Downloads", concurrent = 1, background-download banner, Settings + More | "Download queue" entry on More; queue screen not captured | **V, warm: 0.39 s** | N | **partial** |
| Download settings | Concurrent downloads 1, Background Download Disable, Delete download after reading | Wi-Fi only On, Save as CBZ, concurrent source/page downloads, remove after read, remove bookmarked, excluded categories | — | — | **different** (Youshiki has CBZ + per-source concurrency; Tachimanga has background downloads) |
| Statistics / Reading Insights | "Reading Insights": empty "(˘･_･˘) Nothing read recently" + Refresh | "Statistics" entry on More (screen not captured) | **V, warm: 0.39 s** | N | **different** (Tachimanga's screen shows only recent activity, not totals) |
| Backup screen | Backup & Restore: Create Backup, Restore Backup, Create Mihon-compatible backup, Import Mihon backup, Backup frequency Off, Backup to iCloud Drive | Data and storage: "Real gzip Mihon .tachibk files with merge restore", Automatic backup interval, Last automatic backup, Local source, Storage usage, Clear/Auto clear chapter cache, Export library as CSV | **V, warm: 0.48 s** | N | **different** (Tachimanga: iCloud + frequency; Youshiki: .tachibk + CSV export, no iCloud row) |
| Security | Require unlock Off, Incognito mode, Secure screen Off | App lock Off, Lock type (iOS Settings), Secure screen, Hide notification content, Telemetry Off | — | — | **different** (Youshiki adds notification content + telemetry rows) |
| Appearance | App Theme System + 5 palettes, Liquid glass, Pure black, Color blend 10, App Icon, Items per row, Rotation, Date format | Theme Catppuccin, Theme mode Dark, Pure black, App language System, Tablet UI Auto, Date format Default (26/10/26), Relative timestamps, Images in description | — | — | **different** (Tachimanga exposes palettes inline + icon + rotation here; Youshiki splits language/tablet/date into Display) |
| General settings | App Language, Customize Tabs, Default tab, Storage (56.86 MB total, cache 34.05 MB), Advanced | No General group; equivalents split across Appearance / Advanced | — | — | **different** (no 1:1 General in Youshiki) |
| Customize tabs | Own screen: Labels switch + tab list + Reset | Not present | — | — | **missing** in Youshiki |
| Help | In-app Safari sheet → FAQ site (Tachimanga FAQ) | "Onboarding guide" row in Advanced; no help browser | — | — | **different** |
| About | Client version v5.2(525), Changelogs, Help, Contact Us, Help translate, Licenses | About row on Settings root ("Youshiki 1.0 (1)"); screen not captured | — | — | **partial** |
| Share app | System share sheet with App Store link | Not present | — | — | **missing** in Youshiki |
| Sync | "LIVE" hero, "Log in to Enable Sync", 6 FAQ rows | Not present | — | — | **missing** in Youshiki |
| Premium / paywall | Full paywall: 37 features, ₹199 / ₹999 / ₹2,499, FAQ, Terms, Privacy | Not present | — | — | **missing** in Youshiki |
| Localisation completeness | All rows rendered in English | 3 raw keys shown as labels: `settings.group.appearance`, `settings.data.backup`, `settings.advanced.exportLogs` | — | — | **different** (Youshiki ships untranslated keys) |
| Bottom bar | 5 tabs: Library, Updates, Browse, History, More | 5 tabs: Library, Updates, History, Browse, More | — | — | **same** (order of the last three differs) |

---

## 4. Tachimanga-only features found

1. **Premium** — paywall with 37 listed features, three prices (₹199 monthly, ₹999 yearly, ₹2,499 lifetime), "Premium Subscribed" state, Restore Purchase, FAQ. Youshiki has none.
2. **Sync** — real-time cross-device sync, iPhone/iPad/Mac, currently "Log in to Enable Sync" with 6 FAQ entries.
3. **Tracking** — 6 services (MyAnimeList, AniList, Bangumi, MangaUpdates, MangaBaka, Comick) plus enhanced tracking for Komga, Kavita, Suwayomi.
4. **Reading Insights** — recent-activity screen with an empty state.
5. **Help** — in-app Safari sheet to the FAQ site; About has Changelogs, Contact Us, Help translate, Licenses.
6. **Share** — system share sheet with the App Store link.
7. **Extension catalogue** — browsable store with install, version and 18+ tags.
8. **iCloud backup** toggle and backup frequency.
9. **Theme palettes inline** (Default, Green Apple, Lavender, Midnight Dusk, Strawberry Daiquiri) and **Liquid glass** toggle.
10. **Customize Tabs** (labels + tab set) and **Default tab**.
11. **Storage** breakdown screen (data, cache, local source, downloads, backups, other).
12. **Incognito mode** as a History nav action.

Youshiki-only, for balance: inline live library search, 4-column grid with per-cover read pill, Migrate on Browse, language-grouped sources with pinning, CBZ download archive, CSV export, disposable-phone privacy rows (Telemetry, Hide notification content), Onboarding guide, "Mihon v0.21.2 parity" claim on the More card.

---

## 5. Blocked or unmeasured, with the reason

| Item | Status | Reason |
|---|---|---|
| Tachimanga library long-press selection | blocked | Library has 0 entries; nothing to long-press |
| Tachimanga detail from Library | blocked | Same; detail was reached read-only from Browse → Kiutaku instead |
| Tachimanga reader first page / page turn | blocked | No download exists and every chapter open writes reading progress |
| Tachimanga global search results | blocked | Query accepted, 0 results after 15 s, no spinner |
| Migrate in Tachimanga | not found | No Migrate entry on Browse, the library overflow or the detail overflow |
| Youshiki timings (launch, detail, More→Settings, Downloads, Statistics, backup) | not measured | `agent-device record` crashed the runner ("iOS runner session exited during recording") and did not recover in the Youshiki session. Two `--settle` probes returned "0 changes", so they were discarded instead of reported |
| Youshiki Statistics, Download queue, Categories, Support Us, About, Tracking, Browse-settings, chapter sort/filter sheets | captured as screenshots for Downloads / Tracking / Browse / Data / Security / Advanced; the rest not captured | Request budget |
| Youshiki reader | blocked | Opening a chapter writes reading progress |

Youshiki numbers that exist: **one** (library search ≈1.2 s, method V). Everything else for Youshiki is unmeasured and marked N. No Youshiki time was estimated or copied from Tachimanga.

---

## 6. Defects seen in the UI

1. **Youshiki**: raw localisation keys rendered as user-visible labels — `settings.group.appearance` (Settings root), `settings.data.backup` (Data and storage), `settings.advanced.exportLogs` (Advanced). The AX label of the Appearance row is the key, so VoiceOver reads the key too.
2. **agent-device, not the apps**: on a scrolled Tachimanga list, AX rects for rows hidden under the large title are returned clipped (General reported at y = 22). Coordinate taps must come from `screenshot --overlay-refs`.

---

## 7. File map

| Path | Content |
|---|---|
| `tachimanga/01-more.png`, `01b-more-scrolled.*` | More root, both scroll positions (15 entries) |
| `tachimanga/02-general.*` … `07-general-default-tab.*` | General + Customize Tabs, Storage, Advanced, App Language, Default tab |
| `tachimanga/08-appearance.*`, `08b-*` | Appearance + theme picker |
| `tachimanga/09-premium.*` | Premium paywall (37 features) |
| `tachimanga/10-library-settings.*` | Library settings (13 rows) |
| `tachimanga/11`…`18-*` | Reader settings, Advanced, Tap zones (both modes), Reading Mode, Page Layout, Bottom Toolbar, Background colour, Side padding |
| `tachimanga/19-sync.*` … `28-about.*` | Sync, Tracking, Extensions (+Source Settings), Backup & Restore, Security, Reading Insights, Downloads (+settings), Help, Share, About |
| `tachimanga/30-37*` | Library empty state, filter (3 tabs), overflow, search, Updates, Browse, Browse Extensions, History |
| `tachimanga/38-40c*` | Manga detail, detail overflow, chapter filter/sort |
| `tachimanga/41*` | Global search |
| `youshiki/01-launch.*` … `06-browse.*` | Library, More, Settings root, Updates, History, Browse |
| `youshiki/07`…`11*` | Library overflow, filter, display, search, filtered results |
| `youshiki/12-14d*` | Appearance, Library, Reader (4 screens) |
| `youshiki/ys-16`…`ys-21` | Downloads, Tracking, Browse, Data and storage, Security, Advanced |
| `youshiki/22-manga-detail.png` | Detail of Baki The Grappler (snapshot failed on this screen; PNG is the evidence) |
| `timings/*.mp4`, `*.gesture-telemetry.json` | Raw clips and tap timestamps behind every method-V/C number |
