# Version row and app name, 27 Oct 2026

Device: iPhone 11, UDID `00008030-001524113E51402E`.

## The problem

The More card said `Youshiki` and `Mihon v0.21.3 parity`. The installed app is `Komikku`, the
pinned extension API is Mihon `v0.21.2`, and parity is a goal. The row claimed a measurement it
did not have.

## The change

- `YKAppName.current` reads `CFBundleDisplayName` (Komikku), then `CFBundleName`.
- Every user-facing mention uses it: More card, About row, app lock copy, notification redaction,
  the missing-storage screen, diagnostics header and the share text.
- The More subtitle is `Version 1.0 (5) · Mihon v0.21.2 API`.
- The on-disk folder `Youshiki/` and the tracking User-Agent keep their old values: the first holds
  owner data, the second is a wire value that a source may depend on.

## Checks

| Check | Evidence |
|---|---|
| More card shows `Komikku` and the API version, no parity claim | `01-more-card-komikku-0.21.2-api.png` |
| All settings -> About shows `Komikku 1.0 (5)` | `02-about-row-komikku.png` |

## Note

An earlier reading showed the old strings because the install had failed silently: the command
printed `1` from `grep -ci bundleid`, which counted an error line. Read the install output itself.
