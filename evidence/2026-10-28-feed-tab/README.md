# Browse -> Feed, Komikku parity

Komikku's Browse has four tabs (Sources, Feed, Extensions, Migrate). The app had three. This adds
the Feed page.

## What it does

- `YKFeedViewController`: one section per pinned saved search. A section shows the saved search name,
  the source name and a chevron, then that search's page-1 results in a horizontal carousel.
  - The header opens the source with the saved query (`YKSourceSearchViewController(initialQuery:)`).
  - A cover opens the manga detail.
  - A long press on the header opens Move up, Move down and Remove from feed.
  - A long press on a cover starts Komikku bulk selection: count, Select all, Select inverse,
    Add to library and Close. Add uses the library category sheet, the same control the source
    listing uses.
  - Five searches run at once, as Komikku's `FeedPolicy` does.
- `YKFeedAddSheet`: the Android two-step dialog in one sheet. Every saved search of every source is a
  radio row with a search field. A source with no saved searches adds no dead row.
- `YKFeedOrderViewController`: the order screen, drag handles plus a trash button per row.
- `YKFeedStore`: the order lives in one JSON string under `feed_searches` in preferences, so a backup
  carries it.
- `YKFeedOrder` holds the pure list rules. `YKBrowseSelfCheck.checkFeedOrder` covers them.

## Checked on the iPhone 11, 28 Oct 2026

| Step | Result |
|---|---|
| Tab row | Sources, Feed, Extensions · 31, Migrate; a flick moves between all four |
| Add sheet | one row "3Hentai / one piece"; Add pins it |
| Feed page | real 3Hentai results for "one piece", three covers |
| Header tap | opens 3Hentai with "one piece" in the field and its saved-search pill active |
| Long press header | Move up and Move down dimmed on a single row; Remove from feed acts |
| Bulk selection | long press gives count 1 with a tick; a second tap gives count 2 |
| Order screen | "Feed order", row 3Hentai / one piece, reorder grabber and trash |
| Remove | the feed returns to the empty state |

The test pinned an existing saved search ("one piece" on 3Hentai) and removed it after the check, so
the app is back to the owner's data.

## Not done yet

- Komikku shows a source row without a saved search (its "Popular" feed item). This app models a feed
  row as a saved search only, because a saved search is the only pin the app stores.
- Pull to refresh is a house-rule stop. The feed reloads on tab switch, on foreground and after a
  write, like the other pages.
