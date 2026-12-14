# Suggestions, the Komikku feature

Date 2026-10-28. iPhone 11.

## How Komikku builds them

`Source.getRelatedMangaList` runs two paths: the extension's own `fetchRelatedMangaList`, and a
search path. The search path strips the title into keywords (the title, the original title, then
each word of two characters or more, numbers removed) and searches the source once per keyword.
The results are grouped by keyword, the open title is dropped, and repeats are removed. The exact
title's group comes first, then the original title's, then the rest.

## What the app does

Mihon 1.6 extensions have no related API, so the search path is the whole feature, and it works
for every source.

- `YKSuggestions.keywords` is the Komikku splitter.
- `YKSuggestions.load` searches the source with the first four keywords in parallel, using the
  source's default filters. It drops the open title and every repeat, title's group first.
- The detail header holds a `Suggestions` strip of cover cards, between the genres and the chapter
  list. It hides when nothing comes back.
- A tap pushes the detail of the chosen title.
- The strip loads on the first store apply that carries the real title, not on `viewWillAppear`:
  a screen from the library starts with an empty title.

## Proof

- `suggestions-strip-baki.png`: Baki The Grappler lists Son of Ogre, New Grappler Baki, Baki-Dou
  and Baki Gaiden, from Weeb Central.
- `suggestion-opens-detail.png`: a tap opened Baki - Son of Ogre, which shows its own 321 chapters
  and its own strip.

## Open

- Four keywords per title is a ceiling, not Komikku's full list. Raise it when the engine answers
  faster.
- The strip has no long-press menu (library, tracking) yet.
