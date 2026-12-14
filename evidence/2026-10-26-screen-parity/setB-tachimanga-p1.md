# Set B — Tachimanga v5.2 (525), pass 1 — Reader and reader settings

Device: iPhone 11, UDID `00008030-001524113E51402E`, `com.mangacrush.ios`. Tool: agent-device 0.21.12.
Evidence: `/tmp/p1b/b01…b71` (PNG, plus crops `c-*.png`). No pass 1 file exists for these screens, so the rows below are the first record. Entry: Browse → Kiutaku → "Byoru - Cinderella Crystal Wave (NIKKE) - Mitaku" → Continue reading Page 3. Two visits: §1–§3 first visit, §4 second visit after the settings walk.

## 1. Reader chrome

| Element | Finding |
|---|---|
| Chrome hidden (default) | The page fills the screen. One floating pill, bottom centre: `<current> / <total>` ("17 / 18"). No top bar, no scroll indicator (`b01`) |
| Reveal | A tap anywhere on the page shows the chrome. A second tap hides it (`b02`, `b62`, `b63`) |
| Top bar | Not a bar: a 52 pt translucent circle with a `<` back chevron at the left edge, a centred pill with the chapter title and a `⌄` chevron, a 52 pt circle with `…` at the right (`b02`, root `c-top.png`) |
| Chapter URL | Small grey text under the title pill, centred ("https://kiutaku.com/7370?page=3"). It is a **button** in the AX tree (`b29`) |
| Bottom row 1 | Bookmark circle at the left, gear circle at the right. Both 52 pt, translucent black, no label text (`c-bottom.png`) |
| Bottom row 2 | `<` circle, one wide capsule, `>` circle. The capsule holds the current page, a track with a lavender fill and a 30 × 18 pt white oval thumb, then the total page |
| Page labels | Left label = current page, right label = total pages. RTL mirrors the row (total left, current right) and the thumb starts at the left (`b13`, `b65`) |
| Slider | Drag seeks. AX role `slider`, value "17 / 18". No page-number field, no go-to dialog (`b26`) |
| Chapter arrows | Disabled = grey chevron on the same dark circle. `<` = previous chapter, `>` = next chapter. On the last chapter `>` is grey (`c-prev.png`, `c-next.png`) |
| RTL arrows | Paged (right to left) swaps the two arrows: the left is grey and the right is white. The AX labels do not swap: the grey left node announces "Previous chapter" and the white right node "Next chapter" (`b13`) |
| Chapter pill tap | Opens a dark card of chapter rows ("Page 1", "Page 2", "Page 3"). The current row shows a check. Each row carries a small marker: filled dot on Page 1 and 2, hollow ring on the current Page 3. Which marker means read is not resolved (§5) (`b04`) |
| Overflow `…` | Two rows only: Share, Open in Web View. No Reader settings, Tap zone map, Auto scroll, Mark previous read or Delete download in this state (`b03`) |
| Bookmark | Outline → filled on tap. The AX label is "Bookmarked" in **both** states, so a screen reader cannot tell them apart (`c-bookmark.png`, `c-bookmark2.png`) |
| Status bar | Visible in the reader although Advanced → "Show status bar" reads off. Not explained (`b62`, `b44`) |

## 2. Reader settings sheet

`b05`, `b35`, `b53`, `b58`; AX dumps: `Scrim`, `Dismiss`, one node per row.

- Bottom sheet, full width, attached to the left, right and bottom edges, only the top corners round (24 pt). Grabber 5 pt high, 20 pt to the content. Covers about 70 % of the screen and scrolls.
- A scrim dims the reader. A tap on the dim area closes the sheet and does not reach the reader (`b11`).
- No title, no Close, no Apply. Every change applies live.
- Row = 28 pt grey icon, 17 pt title, 15 pt grey value, about 73 pt tall. A crown glyph after a title marks a Premium feature.
- **The row list depends on the reading mode.**
  - Webtoon / Default: Reading Mode, Rotation, Tap zones, Background color 👑, Side padding, Crop borders, Autoscroll, Press and hold to scroll, Bottom Toolbar, Advanced.
  - Paged: Reading Mode, Page Layout 👑, Rotation, Tap zones, Background color 👑, Side padding, Crop borders, Autoscroll, Bottom Toolbar, Advanced. "Press and hold to scroll" is absent.
- Side padding row: a slider with a `%` value and a separate reset circle at the right. Reset returns 0 % in one tap (`b59` → `b58`). The reset button has no AX label.
- Advanced rows a `>` chevron. Bottom Toolbar has none, yet both push a screen (`b53`). Inconsistent affordance.
- Background White retints the whole chrome light at once, down to the sheet. Selecting Black then leaves the chrome light until the next render (`b31`, `b34`, `b35`). Stale theme for one screen.
- Live apply seen on: Reading Mode, Background color, Side padding, Autoscroll. No control needs a commit.

## 3. Settings sub-screens

| Screen | Shape |
|---|---|
| Reading Mode | Floating card, 8 radio rows, Cancel. No OK: a tap applies and closes. Row "Default" shows the resolved mode as its subtitle ("Webtoon"). Rows: Default, Paged (left to right), Paged (right to left), Paged (vertical), Continuous (left to right), Continuous (right to left), Continuous (vertical), Webtoon (`b60`) |
| Page Layout 👑 | Floating card, 3 radio rows (Single Page, Double Page, Automatic), 2 switches (Separate first page, Invert double pages), Cancel. Both switches are **disabled** while Single Page is selected (`b14`) |
| Rotation | Floating card, 5 radio rows (Follow Device, Portrait (App), Landscape (App), Portrait (Reader), Landscape (Reader)), Cancel (`b29`) |
| Background color 👑 | Floating card, 3 radio rows (Black, White, Automatic) plus a `?` help glyph, Cancel. No crown inside the card (`b30`) |
| Tap zones | A taller sheet: title + Close. Horizontal carousel of 6 phone diagrams: Default, Disabled, L Shaped, Right And Left, Edge, Kindle-ish. The chosen card is blue with a check. Two switches, Invert tap zones and Animate page transitions, both **disabled** on Default (`b19`–`b22`) |
| Tap zone diagrams | Default: a diagonal split, no chevrons. L Shaped: blue top band with `<`, green bottom band with `>`, centre `…`. Right And Left: blue left `<`, centre `…`, green right `>`. Edge: green left `>`, centre `…`, green right `>`, blue bottom `<`. Kindle-ish: black top `…`, blue bottom left `<`, green bottom right `>`. The diagrams carry no text: AX reads only "Default Default", "Edge Edge" |
| Bottom Toolbar | A pushed screen: back circle, title, no scrim. A 3-segment control Classic / Compact / Custom with a check on the active one, then a live preview card. Custom adds "This is a Premium-only feature.", removable slots with `+` / `−`, and a "Toolbar buttons" list with Remove / Add per row. "Settings" Remove is disabled. Rotation, Tap zones, Background color and Side padding have no button at all (`b37`–`b40`) |
| Bottom Toolbar preview | Exposed to AX as real controls ("Bookmarked", "Settings", "Previous chapter", "25 %", "Next chapter") that do nothing. A screen reader walks dead controls (`b37`) |
| Advanced | A pushed screen: back circle, title, a "Reset" outline pill. Sections Gestures / Display / General. 11 rows: Swipe right to go back (Always), Double tap to zoom in (on), Press and hold to scroll (off), Long press action menu (on), Limit zoom range (off), Keep screen on (off), Show status bar (off), Scroll indicator (off), Show page progress (on), Classic start button (off), Mouse wheel speed (1.00 + reset) (`b44`–`b46`) |
| Advanced detail | Choices row opens a card: Always / Disable / Disable in horizontal mode, Cancel (`b52`). A sticky blurred header covers the first row at full scroll. A scroll indicator shows here. The Reset pill was not pressed (§5) |

## 4. Gestures and the second visit

- **Tap zones, Default preset:** a tap anywhere toggles the chrome. Centre, left-middle and upper-right taps all did the same. No tap turns a page (`b63`, `b64`, `b66`).
- **Swipe left** = next page, **swipe right** = previous page (Paged left to right). The page counter follows (`b67`, `b68`).
- **Swipe right to go back = Always** does not fire in Paged mode: the page turn wins, the reader stays open. Not retested in Webtoon after the budget stop.
- **Double tap** = zoom in; a second double tap returns to fit. No zoom indicator, no zoom buttons (`b69`, `b70`).
- **Auto scroll:** the switch adds "2.0s per page", a speed slider and an Auto-stop row ("No limit"). In Paged mode it advanced one page per interval until the last page, then stopped and showed the toast "There's no next chapter". The switch read "Disable" again afterwards (`b56`, `b57`).
- Second visit: after the settings walk the reader returned in Default (Webtoon) at page 17 of 18 with the same chrome. No stale state (`b71`).
- Every setting was re-read from the sheet at the end; all values match the first visit (§6).

## 5. Unknowns

- Chapter-row marker semantics (filled dot vs hollow ring) — a test needs a read of another chapter, which writes owner progress.
- Pinch zoom, long-press action menu, tap zones other than Default, the Disabled card diagram, and the two disabled switches (a preset change is not safe to revert with the gestures available).
- Advanced → Reset: not pressed, because it may overwrite the owner's values.
- Timings: `not measured`. Reason: `agent-device record` is reported unreliable and was not used; each CLI call adds 2–10 s of tool overhead, so no per-screen wall clock can be isolated. No value is estimated.

## 6. Restored state (verified in this pass)

| Change | Restored | Proof |
|---|---|---|
| Reading Mode Default → Paged (right to left) → Paged (left to right) | Yes, Default | `b61`, and sheet reads "Reading Mode / Default" |
| Background color Black → White | Yes, Black | sheet reads "Background color / Black"; `b35` dark sheet |
| Side padding 0 % → 18 % | Yes, 0 % (reset button) | sheet reads "Side padding / 0 %" |
| Autoscroll off → on → off | Yes, Disable | sheet reads "Autoscroll / Disable" |
| Bottom Toolbar Classic → Compact → Custom | Yes, Classic | `b42` preview shows 2 rows |
| Bookmark off → on → off | Yes, outline icon | `c-bookmark3.png` |
| Reading position 17 → 18 (auto scroll, swipes) | Yes, page 17 of 18 | `c-final-row.png` |
| Reading mode Page Layout, Rotation, Tap zones | Never changed | all rows still show Single Page, Follow Device, Default |
| History rows | No row created: the whole walk stayed on chapter "Page 3", which the owner already had | reader never left the chapter |

One unrestorable delta: none found. The owner's history row keeps chapter Page 3, page 17.

## 7. Final requirements for Youshiki

1. The reader shows its own chrome, never a system bar: a circular back button, a centred chapter pill with a `⌄`, a circular overflow, and the chapter URL under the pill as a tappable line.
2. The bottom chrome is two rows: bookmark and settings circles, then previous-chapter circle, page capsule, next-chapter circle.
3. The page capsule holds the current page, a seek track with a large oval thumb and the total page. The labels and the fill mirror for right-to-left. No go-to-page dialog is needed.
4. A tap anywhere toggles the chrome by default. Page turning by tap needs another zone preset, so ship the zone presets as named diagrams with text, not pictures alone.
5. Tap zone presets: Default, Disabled, L Shaped, Right And Left, Edge, Kindle-ish. Each has a text label; "Invert tap zones" and "Animate page transitions" enable only for presets that use them.
6. Swipe left and swipe right turn pages in paged mode. A right-swipe-back must not fight the page turn in paged mode.
7. A double tap zooms to a fixed level and a second returns to fit, with no extra control. Long press opens the page action menu.
8. The chapter pill opens the chapter list with a check on the current chapter and a read marker per row.
9. The reader settings sheet: attached left, right and bottom, only the top corners round, grabber, scrim tap closes, live apply, no Apply or Cancel, no title. Height fits the content and scrolls.
10. The row set follows the reading mode: Page Layout and no "Press and hold to scroll" in paged; "Press and hold to scroll" and no Page Layout in webtoon and continuous.
11. A crown marks a Premium row. Keep one crown place, not two.
12. Side padding is a slider with a live `%` and a reset control beside it. Reset needs an accessibility label.
13. Every value row and every switch carries its own name and its on/off state in the accessibility tree. Today "Autoscroll" and "Press and hold to scroll" expose "0" or "1", the switch state is absent, and the side-padding slider is not adjustable.
14. A bookmark toggle must announce its state: "Bookmarked" alone cannot tell marked from unmarked.
15. Bottom Toolbar offers Classic, Compact and Custom with a live preview. Custom lists every toolbar button with Add or Remove, and Settings has no Remove.
16. Advanced groups Gestures, Display and General, with a sticky header. No first row may hide under that header.
17. Do not copy the one-render theme lag after a background change: the chrome and the sheet must retint together.
18. No scroll indicator on the settings screens. Tachimanga shows one on the sheet and on Advanced; the house rule forbids it.
19. No status bar in the reader; Tachimanga shows it while its own setting reads off.
