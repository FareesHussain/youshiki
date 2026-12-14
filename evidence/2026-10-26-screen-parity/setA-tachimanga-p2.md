# Set A — Tachimanga v5.2 (525), pass 2

Device: iPhone 11, UDID `00008030-001524113E51402E`, `com.mangacrush.ios`. Tool: agent-device 0.21.12.
Evidence: `/tmp/ref/screenparity/tachimanga/p2-001…p2-066` (PNG + AX dumps `/tmp/p2r*.txt`, `/tmp/p2s*.txt`).
Verdicts: `confirmed`, `corrected`, `filled` (pass 1 `unknown`), `new`, `not re-walked`. The second visit per screen is the state check at the end of each section.

## 1. Verdicts by pass 1 file

### 01-library.md

| Pass 1 row | Verdict |
|---|---|
| Title "Library", large leading | confirmed (`p2-014`) |
| Sync status cloud, right of title | confirmed; not opened |
| Filter button, opens sheet | confirmed (`p2-019`) |
| Search button | corrected: opens a **full-screen search** (field + Clear + Close + Filter), hides the tab bar (`p2-018`). It does not only swap the title |
| More menu, 5 rows | not re-walked in pass 2 |
| Empty art, empty text, Browse link | confirmed (`p2-065`) |
| Tab bar, 5 tabs | corrected detail: floating capsule, 5 items, selected item has a tinted rounded pill and a filled icon. The app restores the last tab |
| Filter / Sort / Display tabs | confirmed; AX reads "Filter\nTab 1 of 3" (`p2-019`) |
| Filter: Unread, Completed, Downloaded | confirmed |
| Filter: Sources row | filled: opens a dialog with one toggle row per source ("Kiutaku (ALL)"), `Clear` (disabled until a choice) and `OK` (`p2-020`) |
| Sort keys (7, incl. Unread) | confirmed, all 7 present |
| Set as default / Reset to default | confirmed disabled |
| Display: Grid / List / Descriptive List | confirmed with one real entry (`p2-014`, `p2-023`, `p2-024`) |
| Items per row 1…10 | not re-walked; new: the row hides in List and Descriptive List |
| Badges legend X/Y, 2 switches | confirmed (X blue, Y grey) |
| Tabs → Show number of items | confirmed; the same switch also sits in More → Library settings |
| More rows: Select, Category Update, Global Update, Updates Summary, Open random entry | not re-walked |
| Selection: Close, "N Selected", Options, 4 toolbar actions | confirmed with one entry (`p2-015`) |
| Long-press selection | filled: works on a real cell; selected cell = 2 pt tinted border, no checkmark (`p2-015`) |
| Options: Select all / Invert / Select between | confirmed (`p2-017`) |
| Scrim tap closes the sheet | confirmed. A tap in the dim area closes it; a press on the AX "Scrim" node centre does not |
| Pan down from the sheet body | not re-tested |
| Search: "Search for "<q>" globally" row | confirmed, above the result grid (`p2-018`) |
| States empty / selected / disabled | confirmed; `content` corrected to yes (1 cell captured) |

### 02-updates.md

| Pass 1 row | Verdict |
|---|---|
| Title, Sync, Settings gear, More | confirmed (`p2-057`) |
| Empty art, "No recent chapters", Refresh | confirmed |
| Overflow: Select / Global Update / Updates Summary | not tapped; still unknown |
| Settings card: 3 rows + Close | confirmed |
| Row "Skip updating titles" | filled: dialog with the line "Recommend enabling all options…", 3 switches (all on) and Cancel / OK (`p2-060`) |
| Row "Excluded categories" | filled: dialog lists the categories with Cancel / OK (`p2-061`) |
| Row "Updates continue in background" | not opened; still unknown |
| States | empty confirmed; content still not reachable (library empty) |

### 03-history.md

| Pass 1 row | Verdict |
|---|---|
| Title, Sync, Incognito, Search, Remove pill | confirmed (`p2-056`, `p2-066`) |
| Row cover, title, chapter, clock + "Today" | confirmed |
| Row meta | corrected: the row also shows a reading time ("2 m") when it is not zero. Rows merge per title+chapter and add the time |
| Row trash, "Clear This Entry?" dialog | not re-walked in pass 2; the 2 rows at the end show the owner's data intact |
| Remove popover rows, selection mode, swipe = no action | not re-walked |
| States | content confirmed (2 rows); empty still not reachable |

### 04-browse.md

| Pass 1 row | Verdict |
|---|---|
| Nav pill: Search, Global Search, Languages | confirmed (`p2-009` pre-walk dump) |
| Sources / Extensions segments | confirmed |
| Section headers Last used / Multi / Local source | confirmed |
| Source row: name + language, row push | confirmed |
| Pin icon, warning badge | confirmed present as 2 separate unlabelled buttons per row; not opened |
| Gear icon on the Kemono row | corrected: the gear button is the third icon. Source settings are reached from the **source screen → More → Settings** (`p2-005`) |
| Source screen: Back, Search, More, title, URL, Popular, Latest, Filter, grid | confirmed (`p2-009`) |
| Source More menu | new: Open in Web View / Display Mode / Settings (`p2-005`) |
| Source settings screen | filled: title "Kemono (ALL)"; row "Maximum posts to load – 1 pages (50 posts)" opens a 1…75 page picker with Cancel; switch "Use low resolution images" with a description. No Save button (`p2-006`, `p2-007`) |
| Source filter sheet with 0 filters | not re-walked |
| Display mode dialog | not re-walked |
| Source search | not re-walked |
| Global search rows and carousels | not re-walked |
| States | corrected: `error` = yes. A source can show "Request timeout. Please refresh or check website in WebView" with Retry / Web View / Help and a help paragraph (`p2-008`) |

### 05-extensions.md, 06-detail.md, 07-categories.md, 08-downloads.md

| Pass 1 row | Verdict |
|---|---|
| 05 Extensions: every row (installed, catalogue, Add, info screen, install menu) | not re-walked in pass 2. The install confirmation is still not captured |
| 06 Back / Download / More | confirmed (`p2-025`) |
| 06 Banner, cover, title, author, URL | confirmed |
| 06 Status line | corrected: "✓✓ Completed · Kiutaku (ALL)". A **reading time row** ("2 m" with a book icon) sits between the status and the URL; pass 1 missed it |
| 06 Global Search row | confirmed present (magnifier + label), not tapped |
| 06 Add to Library | corrected: with ≥1 category it opens the "Add manga to..." dialog; with 0 categories it adds at once (pass 1 row). The dialog appears when a category exists or the default is "Always ask" |
| 06 In library | confirmed: removes at once, no confirm (`p2-055`) |
| 06 Tracking, Web View, tag chips, Continue reading | confirmed present; screens carried from pass 1 |
| 06 Chapter header "3 Chapters" + 3 icons | confirmed |
| 06 Chapter row | confirmed; row = title + "Today", the in-progress row adds "• Page: 17", read rows are dimmed |
| 06 Row download control | confirmed: idle arrow → 0 % dot → growing arc → filled check. The AX label carries the percentage (50 %, 80 %, 100 % captured) |
| 06 Download menu (6 scopes) | confirmed (`p2-033`) |
| 06 Overflow (7 rows), filter/sort sheet, chapter search, tracking screen | not re-walked |
| 06 Chapter row long press and swipe | still unknown |
| 07 Add to Library with 0 categories | carried from pass 1 |
| 07 Dialog title, gear, empty body, Cancel | title + gear + Cancel confirmed; the empty body was seen in pass 1 only |
| 07 Category list with ≥1 category | filled: see §2.1 |
| 08 Detail menu 6 rows | confirmed |
| 08 Downloads screen Back / Settings / More | confirmed; the gear sits **inside** the same pill as the overflow |
| 08 Info banner with X | confirmed dismissible |
| 08 Recently Downloaded row | confirmed (`p2-035`) |
| 08 Resume pill | confirmed; new: the label flips to **Pause** while a download runs (`p2-047`) |
| 08 "Concurrent downloads: 1" pill | confirmed; the text wraps to two lines inside the pill |
| 08 Empty art / "No Downloads" | corrected: the face **varies per render** — `(˘･_･˘)`, `ಥ_ಥ`, `Σ(ಠ_ಠ)` all seen. The text is "No Downloads" |
| 08 Download settings (3 rows) | not re-walked |
| 08 Downloaded list row | confirmed: cover, title, "Unknown Author", "✓✓ Completed", trash |
| 08 Downloaded empty state | corrected: "No recently downloaded." **plus a Refresh button**; the face varies (`p2-038`, `p2-040`, `p2-052`) |
| 08 "Remove download?" dialog | confirmed, Cancel / Remove (`p2-037`); new: the same dialog opens from a chapter row's check button, and there it clears the whole title |
| 08 Progress walk steps 1–6 | confirmed and extended: see §2.2 |

## 2. New elements and gestures

### 2.1 Add to Library / categories — the real shape

- Dialog: floating card, title "Add manga to...", gear top right, one row per category, footer Cancel + 1 commit button.
- A category row is a **switch**, not a checkbox (AX role `switch`); visually a square outline box (`p2-011`).
- Unticked: the commit button reads **"Add to default category"**. Ticked: it reads **"Add to <category name>"** (`p2-012`). There is no OK button.
- From library selection mode the commit button reads **"Keep in <category name>"** when the entries are already there (`p2-016`).
- Category management: More → Library → Edit Category. Empty: face + "You don't have any Categories." + "New category". New category = alert with a text field, Cancel, Save. A row has an edit (pencil) and a delete (trash) button. Delete asks "Are you sure?" / "This will merge all Mangas in this Category to Default!" with Cancel and Delete (`p2-003`, `p2-062`).
- Library settings reports the count live: "Edit Category / 0 categories" → "1 category" (`p2-004`, `p2-064`).

### 2.2 Download states
- Row control order: idle arrow → 0 % dot → partial arc (screenshots show ~0 % and ~25 %) → filled check.
- AX label on the running control: "0 %", "50 %", "80 %", "100 %". Complete: no label.
- Queue while running: nav title "Downloading 12 of 12" with a speed under it ("4.7MB/s"); row "title / chapter / 0 %"; the row image label is "0 %"; the pill reads Pause (`p2-047`).
- Queue while idle: Resume pill, "No Downloads", face varies.
- Stale state: removing a download from the Downloaded list does **not** refresh the check marks of the detail screen behind it. After the detail is rebuilt the rows show idle arrows (`p2-050` → `p2-053` → `p2-054`).
- Deleting from a row's check button opens the same "Remove download?" dialog and clears every downloaded chapter of that title (`p2-046`).
- The queue never lists finished items. Completed work appears only in Recently Downloaded.

### 2.3 Other new observations

- Library grid cell: cover with a bottom title overlay; a corner badge shows the unread count ("1") (`p2-014`).
- Library List mode: 50 pt square thumb, 2-line title, badge pill at the trailing edge. Descriptive List: 100 pt thumb, title, author, "✓✓ Completed", badge (`p2-023`, `p2-024`).
- Detail status line uses a double check ("✓✓ Completed") and adds a reading-time row.
- Source error state with Retry / Web View / Help (`p2-008`).
- Tool limit (new): the reader and the Global Search screen break the AX snapshot ("regular iOS snapshot presentation requires a valid viewport"). Screenshot plus coordinate taps only. Refs expire between CLI calls, so a ref needs a fresh snapshot in the same call.

## 3. Timings
`not measured`. Reason: `agent-device record` is reported unreliable and was not used, and each CLI command adds 2–4 s of tool overhead, so no per-screen wall clock can be isolated. No value is estimated. The only timing facts are the observed speed line in the queue (4.7 MB/s) and that one 17-page chapter finished between two captures.

## 4. Restored state (verified in this pass)

| Change | Restored | Proof |
|---|---|---|
| Library entry "Byoru - Cinderella Crystal Wave (NIKKE)" added to category P2 Test | Yes — "In library" pressed, label returned to "Add to Library" | `p2-013` → `p2-055`, `p2-065` ("Your library is empty.") |
| Test category "P2 Test" created | Yes — trash → "Are you sure?" → Delete | `p2-003` → `p2-063`, `p2-064` ("0 categories") |
| 3 chapters downloaded (several runs) | Yes — every row back to the idle arrow; Downloaded list empty | `p2-046`, `p2-052`, `p2-053`, `p2-054` |
| Reader opened twice by a misplaced tap | No new row. The owner's existing "Cinderella / Page 3" row stays and now shows a reading time "2 m" | `p2-066` vs pass 1 `38-history-restored.png` |
| Display mode List / Descriptive List | Yes — Grid restored | `p2-064` ("Display Mode Grid") |
| Source settings picker opened | Yes — Cancel; value still "1 pages (50 posts)" | `p2-007` |
| Updates settings dialogs opened | Yes — Cancel on both; switches untouched (all on) | `p2-060`, `p2-061` |
| Library sort, badges, items per row, incognito, tab counters | Never changed | `p2-064`; "Set as default" and "Reset to default" stayed disabled |

Owner history holds 2 rows ("Byoru - Nami / Page 4 / Today" and "Cinderella / Page 3 / 2 m / Today"). The only unrestorable delta is the 2 m reading time on the second row. Deleting the row would delete owner content, so it stays.

## 5. Final requirements for Youshiki

1. The Library root shows one large leading title with a cloud sync icon, then a round Filter button and a pill holding Search and overflow.
2. Search opens a full-screen search: field, Clear, Close, the Filter button stays, the tab bar hides, and a "Search for "<q>" globally" row sits above the results.
3. The filter sheet has 3 tabs (Filter, Sort, Display) in one row, applies live, and has no Apply or Cancel. A tap in the dim area closes it. A drag down on the sheet body does not.
4. The filter tab has Unread, Completed, Downloaded, and a Sources row that opens a dialog of per-source toggles with Clear and OK.
5. Sort offers Alphabetical, Total chapters, Last Read, Unread, Latest chapter, Chapter fetch date, Date Added. A tap on the active key flips the arrow.
6. "Set as default" and "Reset to default" stay disabled until the sort differs from the default.
7. Display mode offers Grid, List, Descriptive List. Items per row accepts 1 to 10 and only shows in Grid.
8. Grid cells show a cover with a title overlay and an unread-count badge. List rows show a small thumb and a badge pill. Descriptive rows add the author and the status.
9. A long press on a cell starts selection with that cell selected: "N Selected", Close, Options (Select all, Invert, Select between), and a toolbar with Categories, Mark as read, Mark as unread, More. The tab bar hides.
10. Empty states show a face, one sentence and one action. **The face glyph changes per render; do not fix it in the spec.**
11. Updates: large title, gear, overflow. Empty state = face + "No recent chapters" + Refresh.
12. The Updates gear opens a settings card. Its rows push sub-dialogs: "Skip updating titles" (3 switches, Cancel, OK), "Excluded categories" (category list, Cancel, OK), "Updates continue in background" (value row). The card closes with a text button.
13. History rows show cover, title, chapter, a clock with the relative day, and the reading time when it is not zero. Rows merge per title and chapter and add the time.
14. History keeps incognito, search and a remove popover (Select, The last hour, Today, Today and yesterday, All time).
15. A history row has a trailing trash button. The dialog is titled "Clear This Entry?", explains the loss, offers "Reset all chapters for this entry", and has Cancel and Remove.
16. Browse shows Sources and Extensions segments. The trailing pill holds Search, Global Search and Languages on Sources, and the install action on Extensions.
17. Source rows group under Last used, language groups and Local source. Each row has a pin toggle and a warning badge. A source with settings shows a gear.
18. A source screen shows the name, the URL, and Popular / Latest / Filter pills, then the feed grid. Its overflow holds Open in Web View, Display Mode, Settings.
19. Source settings apply live with no Save button and hold the extension's own preferences (number input, switches).
20. A failing source shows an error state: face, "Request timeout…", Retry, Web View, Help, and a troubleshooting sentence. It must never look like an empty result.
21. A source with no filters shows the filter sheet with both commit buttons disabled.
22. Global Search groups one section per source with a ">" header and a horizontal carousel, plus "Only include pinned sources". A source with no hits says "No results found".
23. The detail shows the banner, the cover, the title, the author, the status line "✓✓ <status> · <source> (ALL)", the reading time, and the URL.
24. Three flat buttons: Add to Library / In library, Tracking, Web View. The first toggles in place with no confirm.
25. With zero categories, Add to Library adds the entry at once. With at least one category it opens "Add manga to...".
26. The category dialog shows one switch row per category and one commit button. Unticked it reads "Add to default category"; ticked it reads "Add to <name>". There is no OK button and no checkbox list.
27. The category dialog has a gear that leads to category management, and Cancel.
28. Category management lists rows with an edit button and a delete button. New category is an alert with a text field. Delete warns that the mangas merge into Default.
29. Tag chips wrap under the buttons. A full-width button reads "Continue reading Page N" or "Start reading".
30. The chapter header shows the count and three icon actions: search, download, filter/sort. Chapter search replaces the whole header with a field.
31. Each chapter row has a trailing download control with four states: idle arrow, 0 % dot, growing arc with a percentage label, filled check. A tap on the check opens "Remove download?" and clears the whole title.
32. The download control exposes the percentage to accessibility ("50 %").
33. The nav download menu lists Next chapter, Next 5 chapters, Next 10 chapters, All unread chapters, All chapters, Download queue. A queue action shows a toast "Added N chapters to the download queue."
34. The Downloads screen shows the background banner with a close X, a Recently Downloaded row, and a pill that reads Resume when idle and Pause while a download runs, next to "Concurrent downloads: N".
35. The running queue shows "Downloading N of N", the speed, and one row per item with title, chapter and percentage. Finished items leave the queue.
36. The Downloaded list groups by title with a trash that asks "Remove download?". Its empty state reads "No recently downloaded." and has a Refresh button.
37. A download removal must refresh every open chapter list. Tachimanga leaves stale check marks until the detail is rebuilt; do not copy that.
38. Download settings holds Concurrent downloads, Background Download and Delete download after reading.
