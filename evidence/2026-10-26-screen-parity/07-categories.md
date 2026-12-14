# Add to Library and categories — Tachimanga v5.2 (525)

Evidence: `/tmp/ref/screenparity/tachimanga/23-detail-in-library-tap.png`, `28-detail-edit-category.png`, `29-category-settings.png`.

## 1. Route and entry

Detail screen → "Add to Library" (flat button 1), or detail overflow → "Edit Category".
Back: Cancel on the dialog, or the scrim.

## 2. Category count in this account

Zero. The library settings row reads "Edit Category (0 categories)" in the earlier survey, and the dialog reports the same:

> "You don't have any Categories. Create one in settings for organizing your library"

## 3. Element table — Add to Library

| Element | Position | Type | Label | State | Tap result |
|---|---|---|---|---|---|
| Add to Library | detail, button 1 | flat button | "Add to Library" | not in library | adds the entry at once; no dialog appears; label becomes "In library" |
| In library | detail, button 1 | flat button | "In library" | in library | removes the entry at once; no confirm; label returns to "Add to Library" |

Observed on the Kemono sample: one tap added the entry, one tap removed it (screenshots `22` → `23`). The library was empty before and after.

## 4. Element table — Edit Category dialog (`28-detail-edit-category.png`)

| Element | Position | Type | Label | State | Tap result |
|---|---|---|---|---|---|
| Scrim | overlay | — | "Dismiss" | — | closes the dialog |
| Title | card top | text | "Add manga to..." | — | — |
| Gear | card top right | icon button | no label | enabled | unknown — the tap closed the dialog; the category screen was not reached |
| Body | card | text | "You don't have any Categories. Create one in settings for organizing your library" | empty only | — |
| Cancel | card footer | text button | "Cancel" | enabled | closes the dialog |

There is no OK button and no checkbox list while the account has no categories.

## 5. Category list with at least one category

Not captured. Reason: no category exists, and creating one was out of the authorised actions for this pass. The expected shape from the dialog name and from Mihon is a checkbox list plus Cancel and OK; that shape is unverified here and must not be built from this file alone.

Path to capture it later: More → Library → Edit Category → new category, then repeat the Add to Library tap, then delete the category.

## 6. State matrix

| State | Observed | Note |
|---|---|---|
| loading | no | local |
| empty (0 categories) | yes | body sentence, gear, Cancel only |
| error | no | — |
| content (≥1 category) | no | not reachable without creating a category |
| selected | no | no checkboxes exist yet |
| disabled | no | — |

## 7. Timing

Not measured. Reason: `agent-device record` was not started in this pass (request budget). No estimate.

## 8. Requirements for Youshiki

1. "Add to Library" adds the entry immediately when the account has no categories, and it must not open an empty dialog.
2. The button label changes to "In library" and a second tap removes the entry with no confirm dialog.
3. "Edit Category" opens a modal card titled "Add manga to...".
4. With no categories the card shows the explanatory sentence, a gear that leads to category management, and Cancel.
5. With at least one category the card must show the category list with checkboxes and a commit action. This behaviour is unverified on Tachimanga; treat the Mihon pattern as the reference.

## 9. Evidence

`23-detail-in-library-tap.png` (label back to "Add to Library" after the toggle), `28-detail-edit-category.png` (empty category dialog), `29-category-settings.png` (state after the gear tap: dialog closed).
Second visit: the dialog was opened twice, once from the overflow and once from the detail re-entry; both showed the same empty body.
