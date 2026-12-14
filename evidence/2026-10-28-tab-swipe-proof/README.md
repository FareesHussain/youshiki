# Category and tab swipe, code proof, 28 Oct 2026

The owner asked again for Mihon's category behaviour: hide and unhide, and a left-right swipe that
turns the page, in Library and in Browse. Both are in the tree. This file names the code so the next
device pass has exact targets.

## Library categories

- Hide the row: `YKLibraryViewController.render()` line 847, `pills.isHidden = !categoryTabs || tabs.count <= 1`.
  The setting is `YKLibraryKey.categoryTabs` (`display_category_tabs`), toggled in the display sheet.
- Swipe: `handleCategoryPan(_:)` line 760. A horizontal pan over 8 pt picks the neighbour category
  (`neighbourCategoryIndex(for:)`), keeps the outgoing page as a snapshot, and both pages follow the
  finger (`slideCategories(to:)`). A release past 30 % of the width, or a fling over 500 pt/s in the
  same direction, commits (`endCategorySlide(commit:)`); Reduce Motion skips the snapshot.
- The bar and the grid both move: `categoryHosts` covers `[collectionView, emptyHost]`.
- A tap on a pill calls `selectCategory(_:)`, so tap and swipe share one selection path.

## Browse tabs

- Swipe: `installTabSwipes()` line 647 with `YKHorizontalPanGestureRecognizer`; `handleTabPan(_:)`
  line 674 uses the same 8 pt start, 30 % commit and 500 pt/s fling rule, over the four tabs
  Sources, Feed, Extensions and Migration (`neighbourIndex(for:)`, `tabIndex(_:)` lines 210-217).
- The outgoing page stays as a snapshot (`beginTabSlide(index:)`, `slideTabs(to:)`, `endTabSlide`).

## Host checks

- `tests/TabOrderCheck.swift` covers the bar rules: a hidden tab leaves the bar, Library and More
  cannot hide, the saved order holds, an unknown or duplicate id is ignored, and Customize tabs lists
  shown tabs first.

## Still open

The gesture itself needs the iPhone 11: the finger must move the pages and the release must commit at
the threshold. The device was locked on 28 Oct.

## What Mihon 0.21.2 actually does

Checked against the restored source, not a memory:

- `app/src/main/java/eu/kanade/presentation/library/components/LibraryTabs.kt` uses a
  `PrimaryScrollableTabRow` and a `Tab` with **`onClick` only**. There is no long-press action on a
  category tab, so hiding a category is not a tab gesture in Mihon.
- Hiding the whole row is the Library setting `display_category_tabs`, which the app has
  (`YKLibraryKey.categoryTabs`).
- Swiping between categories is Mihon's `PagerState`; the app has `handleCategoryPan` with the same
  8 pt start, 30 % commit and 500 pt/s fling rule.
- The row scrolls when the categories are wider than the screen: `YKPills.canScrollHorizontally`
  and its inner `UIScrollView`.

So the app matches the Mihon source for hide, scroll and swipe. What remains is the finger test.

## Chapter swipe keys are inverted on purpose

Checked against Mihon, because a literal-key scan flags it as a swap:

- `manga/MangaViewModel.kt:173` `chapterSwipeStartAction = libraryPreferences.swipeToEndAction.get()`
  and `:174` `chapterSwipeEndAction = libraryPreferences.swipeToStartAction.get()`.
- Youshiki follows that exactly: `YKMangaDetailViewController` leading swipe reads
  `pref_chapter_swipe_end_action`, trailing swipe reads `pref_chapter_swipe_start_action`, and
  `YKChapterSwipeAction` documents the inversion.
- The settings rows bind to the same keys (`library.swipeStart` -> `pref_chapter_swipe_end_action`),
  so the label, the stored key and the side agree.

So the pair is not a bug. It stays as Mihon has it, with a comment on both call sites.
