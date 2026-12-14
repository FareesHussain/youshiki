# Webtoons 1.6.2 through the desktop gate, 28 Oct 2026

Command: `./scripts/compat-run.sh` (default fixture `tachiyomi-all.webtoons-v1.6.2.apk`).

Result: `ok: true` in `report.json`.

| Step | Result |
|---|---|
| APK signer | pinned signer accepted |
| Sources | 7 |
| Search "tower of god" | 10 results |
| Details | `Tower of God: Urek Mazino`, status 1 |
| Chapters | first chapter has 126 pages |
| Page image | HTTP 200, 192504 bytes, sha256 `62279eef93e09dcbecc69ff25ad6478758217f0851f8ac0de7606bbc68527f8b` |
| Request headers | User-Agent, Referer, Origin, `Accept-Encoding: br, gzip, zstd` |
| Cookies | 4 entries, no GDPR/CCPA/COPPA interstitial |

`page-image.bin` is the fetched page. The image request carried the extension's own headers, so the
engine path is unchanged from the extension's point of view.

## Extension matrix so far

| Extension | Version | Where | Flow |
|---|---|---|---|
| Weeb Central | 1.6 | iPhone 11 | search to page |
| MangaDex | 1.6.0 | iPhone 11 | catalogue, details, chapter, page |
| Kavita | 1.4.13 | iPhone 11 + mock server | search to page |
| Webtoons | 1.6.2 | desktop JVM | search to page |
