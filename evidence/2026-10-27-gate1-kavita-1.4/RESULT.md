# Gate 1 on a 1.4 extension, 27 Oct 2026

Fixture: the archived unchanged Kavita APK `tachiyomi-all.kavita-v1.4.13.apk`.
SHA-256 `ba0e7b69ad3bedef41437a5ea2eaaf5f33c1e7ec78cd9fcd35ef1732c1622983`.
Signer SHA-256 `7ce04da7773d41b489f4693a366c36bcd0a11fc39b547168553c285bd7348e23`.
Source: `https://raw.githubusercontent.com/tachiyomiorg/extensions/repo/apk/` (the archived
tachiyomiorg extensions repo). License: Apache-2.0 (Kavita extension). Local AAR-free test only.

Server: `mock-server.py` in this folder. It serves one series, one chapter and a 1×1 PNG. It carries
no third-party content.

## Result

`report.json` is the harness report: `ok: true`, 1864 ms.

| Step | Result |
|---|---|
| APK signature | v1 and v2 verified, signer matches |
| Conversion | 221 classes, dex2jar 2.4.38, `dexSites=673 patchedSites=0` |
| Sources | 3 Kavita sources created from the 1.4 factory |
| Search | 1 result: `Test Series` |
| Details | title, description and status parsed |
| Chapters | 1: `Volume 1 Chapter 1`, number 1.0, date 1577836800000 |
| Pages | 1 image URL from `/Reader/image` |
| Image | HTTP 200, 67 bytes, SHA-256 `ebf4f635a17d10d6eb46ba680b70142419aa3220f228001a036d311a22ee9d2a` |

This proves the 1.4 path end to end on the desktop JVM: the extension overrides
`searchMangaRequest`, `mangaDetailsParse`, `chapterListParse` and `pageListParse`, and the 1.6
`fetch*` methods call them.

## Command

```sh
java --enable-final-field-mutation=ALL-UNNAMED \
  -cp <harness classes>:<suwayomi jar>:<apksig jar> \
  dev.youshiki.compat.CompatHarness \
  --apk kavita-1.4.13.apk --work <work> --query test \
  --expect-signer 7ce04da7... --json report.json \
  --pref "Address=http://127.0.0.1:8787/api/opds/mock-token" \
  --pref "APIURL=http://127.0.0.1:8787/api" --pref APIKEY=mock
```

`--pref` is new. It seeds a store when the harness creates it, because the 1.4 extension reads
`source_<id>` in its constructor and caches the API URL in a lazy.

## What it does not prove

- A real Kavita server. The mock returns fixed JSON.
- The same APK on the iPhone. That is Gate 2 and Gate 3.
