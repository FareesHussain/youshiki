Source screen swipe, 27 Oct 2026

Device: iPhone 11. Screen: Browse -> Sources -> Weeb Central.

- Popular -> Latest with a left swipe: the Latest pill is selected.
- Latest -> Popular with a right swipe: the Popular pill is selected.
- A search listing has no neighbour, so the swipe does nothing there.

Code: YKSourceSearchViewController installs a pan on the result grid. It snapshots the current page,
loads the neighbour listing and moves both with the finger; below a third of the width it springs back.
Reduce Motion skips the snapshot and switches directly.
