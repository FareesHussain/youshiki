# TestFlight build 1.0 (8) — 30 Oct 2026

## Result

Build `1.0 (8)` is in App Store Connect and in beta testing.

| Item | Value |
|---|---|
| Build id | `0bc87711-bc6b-4c3f-81a4-2a6f92c2c380` |
| Upload id | `0bc87711-bc6b-4c3f-81a4-2a6f92c2c380` |
| File id | `8ef2e157-ddce-43b0-b013-12953411735b` |
| Processing state | `VALID` |
| Internal build state | `IN_BETA_TESTING`, auto-notify on |
| External build state | `READY_FOR_BETA_SUBMISSION` |
| Min iOS | 18.0 |
| IPA | `.asc/artifacts/Komikku8.ipa`, 52,765,668 bytes, SHA-256 `fe4ffd5e49a71898d81b800db0577236e11c0e09a61f5b0536d54b8e8a1acefb` |
| Archive | `.asc/artifacts/Komikku8.xcarchive`, 123 MB |

The group `INTERNAL` has `hasAccessToAllBuilds` true, so build 8 reaches the internal testers
without a manual assign.

## Checks

| Check | Result |
|---|---|
| `project.yml` build number | 7 → 8 |
| Remote newest build before archive | 7, so build 8 is the next number |
| `ui-lint.mjs Youshiki` | `ui-lint: clean`, exit 0 |
| Release archive | `1.0 (8)`, arm64, `** ARCHIVE SUCCEEDED **` |
| Exported JVM symbols | `JIMAGE_*` 5, `Java_*` 606, same as build 7 |
| Archive errors | 0 |
| Archive warnings | 993 `libdevice.a` version warnings (known, unchanged) |
| Export signing | `iOS Distribution`, `beta-reports-active` true, `get-task-allow` false |
| IPA entitlements | `application-identifier` `JVVUN7BSSF.app.farees.youshiki`, team `JVVUN7BSSF` |

## Signing

The App Store certificate `X3X84UX2Z3` and the profile `3WG2BNP52H` (`Youshiki App Store`,
UUID `6ec0d06e-7986-43e9-8637-cab9d6a162f8`) are in `~/.secrets/youshiki-signing/`, outside the
repository.

The first export failed with `unable to build chain to self-signed root for signer` and
`errSecInternalComponent`. The `.p12` holds no CA certificates, and the export built no trust path
from the login keychain. The export now imports the Apple WWDR and Root CA certificates into the
same temporary keychain as the identity, then signs. A `codesign -f` test with that keychain
passed before the export.

## Commands

```sh
# Bump the build number, then regenerate.
# project.yml: CURRENT_PROJECT_VERSION "7" -> "8"
xcodegen generate

# Archive
zsh -ic 'export ASC_PRIVATE_KEY_PATH="${ASC_PRIVATE_KEY_PATH/#\~/$HOME}"; \
asc xcode archive --project Youshiki.xcodeproj --scheme Youshiki --configuration Release \
  --clean --archive-path .asc/artifacts/Komikku8.xcarchive \
  --xcodebuild-flag=-destination --xcodebuild-flag=generic/platform=iOS \
  --xcodebuild-flag=-allowProvisioningUpdates --output json'

# Export: temporary keychain with the identity and the Apple CA chain.
# See /tmp/tf8-export.sh in the session log. Three parts:
#   1. create-keychain, import dist.p12 with p12pass.txt, import the WWDR and Root CA PEMs,
#      set-key-partition-list.
#   2. add the keychain to the user search list, keep the old list for the restore.
#   3. xcodebuild -exportArchive with ExportOptions.manual-export.plist, then restore the list
#      and delete the keychain.
xcodebuild -exportArchive -archivePath .asc/artifacts/Komikku8.xcarchive \
  -exportOptionsPlist .asc/ExportOptions.manual-export.plist \
  -exportPath .asc/artifacts/export8

# Upload
zsh -ic 'export ASC_PRIVATE_KEY_PATH="${ASC_PRIVATE_KEY_PATH/#\~/$HOME}"; \
asc builds upload --app 6827490510 --ipa .asc/artifacts/Komikku8.ipa --wait'
```

## Changes since build 7

Build 8 carries the UI fix pass of 30 Oct:

- downloads: every queued chapter of an active source runs together through one page gate per
  source, as `Downloader.launchSourceJob` does; the queue row shows `done/total · percent`; the
  chapter ring draws on the button bounds so the spin turns about the icon.
- gallery: the preview opens the tapped page of its own chapter; grid slots are fixed per page; a
  page fits unless the user zoomed it; a slow drag closes the preview at either end.
- reader: chapter order is `getChapterSort(sortDescending = false)`; right-to-left slots mirror the
  reading order, so a right swipe advances.

`tests/ReaderBehaviorCheck.swift` has 167 checks and passes.

## Open

- Builds 1, 2, 3, 5, 6 and 7 stay in App Store Connect. Expire them when the owner agrees.
  Build 3 crashed on a notification tap. Build 1 and 2 crashed in the VM signal path.
- The 993 `libdevice.a` version warnings stay. `Vendor/OpenJDK.xcframework/ios-arm64/libdevice.a`
  is built for iOS 26.2 and runs on 18.0. The zero-warning gate is not met.
- External testers need a Beta App Review submission. This upload serves internal testers.
- The device UI pass for the 30 Oct fixes is open: the agent-device session did not bring the app
  to the foreground or deliver taps after its runner rebuild.
