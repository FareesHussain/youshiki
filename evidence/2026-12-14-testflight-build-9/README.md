# TestFlight build 1.0 (9) — 14 Dec 2026

## Result

Build `1.0 (9)` is in App Store Connect, processed and in internal beta testing. This is not an App Store approval.

| Item | Value |
|---|---|
| Build id | `59df045e-94aa-4ce8-bec4-b725b1cdca05` |
| Upload id | `59df045e-94aa-4ce8-bec4-b725b1cdca05` |
| File id | `50e0e637-8932-49f9-a688-6dcb36feed1e` |
| Processing state | `VALID` |
| Internal build state | `IN_BETA_TESTING`, auto-notify on |
| External build state | `READY_FOR_BETA_SUBMISSION` |
| Min iOS | 18.0 |
| IPA | `.asc/artifacts/Komikku9.ipa`, 58,866,926 bytes, SHA-256 `c68596bbf94ad8a93c3fafb782410715a8a7ac869b3c2b77b1a6a57c583c4cb3` |
| Archive | `.asc/artifacts/Komikku9.xcarchive` |

## Checks

| Check | Result |
|---|---|
| Remote newest build before archive | 8, so 9 is the next number |
| `project.yml` build number | 8 → 9, `xcodegen generate` |
| `ui-lint.mjs Youshiki` | `ui-lint: clean` (`evidence/2026-12-14-app-icons/ui-lint.txt`) |
| Debug build, `generic/platform=iOS` | `** BUILD SUCCEEDED **`, 0 errors, 993 unique warnings = 992 `libdevice.a` version warnings (known) + 1 AppIntents metadata note. 0 new Swift warnings. |
| Release archive | `1.0 (9)`, `** ARCHIVE SUCCEEDED **` |
| Export | `** EXPORT SUCCEEDED **`, manual signing, profile `Youshiki App Store` |
| IPA Info.plist | `CFBundleAlternateIcons` lists all 8 alternates |
| Upload | `asc builds upload --app 6827490510 --wait`, build discovered, state `VALID` |

## Export

The export script was not saved after build 8. It is now `scripts/tf-export.sh <archive> <export-dir>`. It builds a temporary keychain with the `dist.p12` identity, every Apple WWDR intermediate found on this Mac and the Apple Root CAs, runs `xcodebuild -exportArchive` with `.asc/ExportOptions.manual-export.plist`, then restores the keychain search list and deletes the keychain. No secret is printed. Secrets stay in `~/.secrets/youshiki-signing/`.

## Commands

```sh
xcodegen generate
zsh -ic 'export ASC_PRIVATE_KEY_PATH="${ASC_PRIVATE_KEY_PATH/#\~/$HOME}"; \
asc xcode archive --project Youshiki.xcodeproj --scheme Youshiki --configuration Release \
  --clean --archive-path .asc/artifacts/Komikku9.xcarchive \
  --xcodebuild-flag=-destination --xcodebuild-flag=generic/platform=iOS \
  --xcodebuild-flag=-allowProvisioningUpdates --output json'
scripts/tf-export.sh .asc/artifacts/Komikku9.xcarchive .asc/artifacts/export9
cp .asc/artifacts/export9/Youshiki.ipa .asc/artifacts/Komikku9.ipa
zsh -ic 'export ASC_PRIVATE_KEY_PATH="${ASC_PRIVATE_KEY_PATH/#\~/$HOME}"; \
asc builds upload --app 6827490510 --ipa .asc/artifacts/Komikku9.ipa --wait'
```

## Changes since build 8

- Selectable app icons: Settings → Appearance → Display → App icon, nine choices (Default plus Red Nurse, Blue Nurse, Bunny, Cat, Soot Sprites, Pixel Book, Flower Girl, Flower Dark).
- The uncommitted working tree since build 8 is included: the reader fix and the other changes listed in `git status` at the start of the session.

## Open

- The icon switch was **not** run on the iPhone 11: `devicectl` lists it `unavailable`. The icon sheet, the row label update and the home-screen change are unverified on a device. See `evidence/2026-12-14-app-icons/README.md`.
- 993 `libdevice.a` version warnings stay. The zero-warning gate is not met.
- Builds 1, 2, 3, 5, 6, 7 and 8 stay in App Store Connect.
