# Youshiki screen inventory — 2026-10-26

Read-only audit. Paths are relative to `Youshiki/`. A range cites the block that holds the element.
`unknown` means the code was not read. `no-op` means an empty closure or a decorative view.

## 1. Library root — Product/Library/YKLibraryViewController.swift

- Top bar — :719-756. Search (:736-749) toggles the field (:125-128) and focuses it; clear button :1853-1856.
- Filter button — :750-751 — opens `YKLibrarySettingsSheet` on the Filter tab (:1030-1059).
- More button — :752-754 — Update library :788, Update category :791, Open random entry :794, Display :797, Filter :802 (only with trackers).
- Category pills — :129-137 — set the active tab, save `lastUsedCategory`, rebuild the grid and the top bar.
- Summary label — :139-154, text :689-692 — count and unread count per tab.
- Selection hint — :158-171 — shown while selecting (:602-604).
- Selection top bar — :719-727, actions :760-779 — Select all, Set categories, Download (hidden when all local), More.
- Selection More menu — :811-836 — Select inverse, Mark read/unread, Bookmark/unbookmark, Download, Migrate, Remove.
- Download menu — :840-860 — next 1/5/10/25, Unread, Bookmarked. A local-only set shows an alert (:844).
- Row tap — :1649-1658 — opens detail, or toggles selection while selecting.
- Long press, 0.35 s — :186-188, :1563-1569 — range select.
- Empty states — :617-620 Browse sources, :656-658 Search all sources, :662-665 Remove filter, :670-672 Show all titles.
- Sheet tabs — :90-96. Apply — :52, :106. Display page — mode pills :125-135, Items per row :139-155, Sort by :158-175, Direction :177-194, badges :198-213, tabs :215-223.
- Filter page — Downloaded :229-235, Unread :236, Started :240, Bookmarked :244, Completed :248, Custom update frequency :253, trackers :264, Reset :269-275.
- Categories — YKCategoriesViewController.swift:52-56 add, :112-118 default and add cells, :123-137 tap/menu, :278-282 delete confirm, :138-140 move up and down.

## 2. Updates root — Product/Updates/YKUpdatesViewController.swift

- Top bar — :57, :386-421 — Filter :392, Upcoming :394 (push :496-498), Update library or Cancel :401-403 (:508-511).
- Selection top bar — :407-420 — Select all, Invert selection, Close.
- Status header — :82-84, :319-354 — progress or last report; tap opens the report sheet (:501-503). Chevron hidden without a report (YKUpdatesSupport.swift:400-406).
- Selection bar — :32, :100-104 — Bookmark :636-640, Read/unread :642-646, Download :647, Delete :648; delete confirm :708-716.
- Row — :454-465 — cover tap opens detail (:461-463); download button :826, disabled while selecting (:915); delete confirm :736-741.
- Row tap — :472-480 — opens the reader, or toggles selection.
- Empty states — :266-269 No updates + Check now, :271-273 No match + Clear filters, :195-198 load failure.
- Row bookmark — :792 — `UIImageView`, not a control: no-op.

## 3. History root — Product/History/YKHistoryViewController.swift

- Top bar — :38-43 — Search history :39 (:225-235), Remove all history :40 (:486-496 confirm).
- Search header — :238-284 — filters on edit (:308-310), clears on close (:231-235).
- Rows — :349-357; day sections :328-330; cover :354 opens detail, favorite :355 adds to library (:378-393), delete :356 confirms (:446).
- Row buttons — cover :554, favorite :575, delete :580; handlers :713-715.
- Row tap — :360-362 — resumes the stored chapter (:367-370).
- Root re-tap — :78-85 — reopens the newest entry.
- Empty states — search miss and empty history are in `render()`; exact lines: unknown.
- Incognito — no control on this screen. The switch is in More (Product/Settings/YKMoreViewController.swift:63-74). The reader skips writes (Product/Reader/YKReaderSettings+App.swift:174-180, YKReaderViewController.swift:883).

## 4. Browse root — Product/Browse/YKBrowseViewController.swift

- Top bar — :63-75 — Global search :67 (:396-400), Filter sources :71 (:403-407); actions cleared on Extensions (:454).
- Pills — :186-192 — Sources, Extensions + count, Migrate; onSelect :108-119 (1 embeds extensions :410-429, 2 pushes migration :459-462).
- Last used section — :280-283. Pinned section — :286-294, pin toggle :472-479.
- Language groups — :296-307, with "Other" at :303.
- Source cell — :520-533 — Latest :531 opens the source at `.latest`, Pin :532, row tap opens `.popular` (:562).
- Add extension row — :543-546; note row :550-551. Tap result for the add row: unknown.
- Empty state — :326-336; source read failure :342-346.
- Extensions host — :171-181, :230-237 — hides the table while the Extensions pill is active.

## 5. Extensions — Product/Store

- The list is a child controller. Browse owns the top bar and the pills (YKExtensionsViewController.swift:4-5).
- Search field — :82-83; refresh :86-88; sections :304-349; installed rows :459-465; available rows :467-472; notices :473-492.
- Row tap — :509-514 — pushes the detail screen.
- Install — :666-695 — download, trust prompt (:726-741), install. Trust-only path :698-723.
- APK import — :869-895 — picker, trust prompt, install. Stores :908-911.
- Stores screen — YKExtensionStoresViewController.swift:29-32 add, :223-226 remove confirm.
- Detail top bar — YKExtensionDetailViewController.swift:40 — title only.
- Detail rows — :158-298 — header :191, source :204-232, incognito toggle :233-246, enable/disable all :247-259, cookies :260-269, trust :270-288, remove :289-298.
- Revoke trust — :426-444. Remove — :446-452.

## 6. Manga detail — Product/Detail

- Top bar — YKMangaDetailViewController.swift:167-184 — Download :168 (:994-1010), Chapter settings :173 (:1025-1029), More :178 (:934-990). Local hides Download (:184).
- Header view — :116, callbacks :230-242.
- Cover — YKDetailComponents.swift:132-134 → cover sheet (YKMangaDetailViewController.swift:867-871).
- Title and author — components :27-28 → menus :884-908. Meta line — components :29.
- Actions — components :73-86, :171-192 — Library, Interval, Tracking, WebView.
- Description — components :89-93, :212-219 — More/Less expands; links open externally (:242).
- Notes — components :95-96, :225 → notes screen (:876-878). Genres — components :317-325 → menu :911-919.
- Chapter heading — components :98-101; sort :43, :252-255; filter :45, :256-259.
- Chapter rows — components :467-476, :572-575; download button :474; row tap :1470-1475.
- Selection bar — YKMangaDetailViewController.swift:118, :256-286 — close, select all, invert, read, unread, previous, bookmark, download, delete.
- Overflow menu — :934-990 — Refresh, Notes, Edit manga, Edit categories, Migrate, Select chapters, Share, Copy link, Add to library.
- Chapter row menu — :1294-1341 — read, bookmark, download states, hide scanlator, select, share, copy link.

## 7. Reader — Product/Reader

- Chrome callbacks — YKReaderChromeView.swift:62-72; wiring YKReaderViewController.swift:94-104.
- Top bar — chrome :137 — back :76 (closeReader), title :85-86 tap :118 (openDetail), bookmark :77 (:257-259), more :78 (showMoreMenu :1166-1214).
- Page row — chrome :144 — previous :79, slider :88 with seek on release (:131-135), next :80.
- Action row — chrome :148 — counter :87 (:265), reading mode :81 (settings tab 0), rotation :82, crop :83, settings :84 (settings tab 1).
- More menu — reader :1168-1214 — Chapters, Bookmark, Reader settings, Tap zone map, Share chapter, Open in browser, Auto scroll, Mark previous read, Delete download.
- Page actions — reader :1148-1162 — long press: Save, Share, Copy image, Set as cover.
- Tap zones — viewerDidRequest :647-660; long press :662-666.
- Swipe back — :148-152, :1526, guard :1914-1921.
- Keyboard — :259-262 arrows; space hold :282-287. Scroll hides chrome — :680-684.

## 8. Settings — Product/Settings

- Hub — YKSettingsViewController.swift:29-38 search; :41-57 one row per group (11 groups), push :49-51.
- Search screen — :78-160 — up to 10 matches (:144), push :153-155.
- Detail screen — YKSettingsDetailViewController.swift:94-121 rows; visibility :129-146; activate :216-240; choice :265-291; multi :307-328; actions :429-499; confirm alerts :977-990.
- General — YKSettingsCatalog.swift:240-260 — Default tab :243, Customize tabs :252 (sheet per YKSettingsNavigation.swift:9-19).
- Appearance — :263-350 — Theme :266, Theme mode :276, Pure black :286, info :295, App language :302, Tablet UI :313, Date format :323, Relative timestamps :332, Description images :340.
- Library — :352-481 — Edit categories :355, Default category :362, Categorized display :369, Interval :379, Restrictions :389, Update categories :400, Refresh metadata :407, Smart update :415, Badge :424, Update now :432, Swipe start :445, Swipe end :454, Duplicate read :463, Hide missing :472.
- Reader — :512-863 — Reader :513, Display :551, E-Ink :578, Reading :600, Pager :618, Webtoon :674, Navigation :728, Actions :758, Advanced :809.
- Downloads settings — :868-939 — Wi-Fi :871, CBZ :875, Split tall :879, concurrency :883 and :888, delete rules :893-911, auto download :913-927, download ahead :929-937.
- Browse settings — :944-973 — Hide in library :947, Extension stores :951, Content warnings :957, Apply warnings :964.
- Data and storage — :978-1029 — Backup :981, Interval :986, Last backup :991, Local source :1001, Storage usage :1008, Clear cache :1012, Auto clear :1017, CSV :1021.
- Security — YKSecurityViewController.swift:35-137 — App lock :62, Lock type :72, Lock after :82, Secure screen :92, Hide notification content :102, Telemetry :121; sheets :236-301.
- Tracking — YKTrackingSettingsViewController.swift:19-93 — sync toggle :19, ask pills :26-31 and :78-89, enhanced rows :91-93; logout :132, login sheet :188-193.
- Statistics — YKStatisticsViewController.swift:39 — cards :211-240; empty states :204-205 and :416.
- Backup — YKBackupViewController.swift:40-92 — include toggles :47-57, Create :75, Restore :77-80, CSV :82, file list :159-163, storage :90-92; preview sheet :302-348.
- Downloads manager — YKDownloadsViewController.swift:48-52 — overflow :229-249, row actions :276-328, delete confirm :330-336.

## 9. Not read here

- Browse add-extension row tap result — `YKBrowseViewController.swift` `didSelectRowAt` case: unknown.
- Global search screen internals — YKGlobalSearchViewController.swift: unknown.
- Extension trust sheet contents — YKExtensionTrustSheet.swift: unknown.
- Reader chapter navigator — YKReaderChapterNavigator.swift: unknown.
- Tab shell and bottom bar — DesignSystem/YKTabShell.swift: unknown.
- Updates row bookmark is a `UIImageView` (:792), so it has no action.
