# Category row targets and labels, 27 Oct 2026

Device: iPhone 11, UDID `00008030-001524113E51402E`. Method: `agent-device snapshot -i --json`
reports each accessibility node with its frame in points.

## Before

| Node | Size | Label |
|---|---|---|
| Container per row | 374 × 64 | `Hide in library` (the eye button's label, synthesised) |
| Eye button | 44 × 44 | `Hide in library` |

The row's own name was not the container label, so VoiceOver read the eye action as the name of
the row. `category-row-tree-before.json`.

## After

| Node | Size | Label |
|---|---|---|
| Cell | 374 × 64 | `binge` |
| Eye button | 44 × 44 | `binge, Hide in library` (or `Show in library`) |
| Rename button | 44 × 44 | `binge, Rename category` |
| Delete button | 44 × 44 | `binge, Delete category` |
| Add category | 166.5 × 48 | `Add category` |

`category-row-tree-after.json` is `category-row-tree.json`.

Every icon-only control meets the 44 pt target and carries the category name, so a screen reader
never hears a bare "Hide in library". The cell keeps the row name, the button trait and the Move up
and Move down custom actions. UIKit still lists a container node per row with a synthesised label;
it is not an element and takes no focus.

## Open

- VoiceOver focus order, Reduce Motion and Dynamic Type passes on Library, Detail and Reader.
- The test navigation marked more One Piece chapters read on the gate phone.
