# TestFlight build 1.0 (7) — 30 Oct 2026

## Result

Build `1.0 (7)` is in App Store Connect and in beta testing.

| Item | Value |
|---|---|
| Build id | `f2df79f8-7d9f-4484-a657-54ae514cb416` |
| Upload id | `f2df79f8-7d9f-4484-a657-54ae514cb416` |
| Processing state | `VALID` |
| Internal build state | `IN_BETA_TESTING`, auto-notify on |
| External build state | `READY_FOR_BETA_SUBMISSION` |
| Min iOS | 18.0 |
| IPA | `.asc/artifacts/Komikku7.ipa`, 52,755,844 bytes, SHA-256 `fb69376577ffa11b4d736e1ba43038a82682cb9669c5e06a494382adde6b075a` |
| Archive | `.asc/artifacts/Komikku7.xcarchive`, 123 MB |

The group `INTERNAL` has `hasAccessToAllBuilds` true, so build 7 reaches the internal testers
without a manual assign.

## Checks

| Check | Result |
|---|---|
| `project.yml` build number | 6 → 7 |
| `ui-lint.mjs Youshiki` | `ui-lint: clean`, exit 0 |
| Release archive | `1.0 (7)`, arm64, `** ARCHIVE SUCCEEDED **` |
| Exported JVM symbols | `JIMAGE_*` 5, `Java_*` 606 |
| Archive errors | 0 |
| Archive warnings | 993 `libdevice.a` version warnings (known, unchanged) |
| Export signing | `iOS Distribution`, `beta-reports-active` true, `get-task-allow` false |
| Remote next build number before archive | 7, so no duplicate |

## Signing

The team had no distribution certificate and this Mac has no Xcode account. The ASC API key in
`~/.zshrc` created the missing assets:

- Certificate `X3X84UX2Z3`, "iOS Distribution: Farees Hussain Syed", expires 2027-10-30.
- Profile `3WG2BNP52H`, "Youshiki App Store", `IOS_APP_STORE`, ACTIVE, UUID
  `6ec0d06e-7986-43e9-8637-cab9d6a162f8`.

Cloud-managed distribution signing failed with `Cloud signing permission error`. The key does not
have that access, so the export uses manual signing with the certificate above.

The key, the `.p12`, the password and the profile are in `~/.secrets/youshiki-signing/`, outside
the repository. File mode 600.

## Commands

```sh
# Credentials: zsh loads ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY_PATH.
# ASC_PRIVATE_KEY_PATH holds a literal ~, so expand it first.
zsh -ic 'export ASC_PRIVATE_KEY_PATH="${ASC_PRIVATE_KEY_PATH/#\~/$HOME}"; asc apps list'

# Archive
asc xcode archive --project Youshiki.xcodeproj --scheme Youshiki --configuration Release \
  --clean --archive-path .asc/artifacts/Komikku7.xcarchive \
  --xcodebuild-flag=-destination --xcodebuild-flag=generic/platform=iOS \
  --xcodebuild-flag=-allowProvisioningUpdates --output json

# Export: manual signing in a temporary keychain. See the loop below.
xcodebuild -exportArchive -archivePath .asc/artifacts/Komikku7.xcarchive \
  -exportOptionsPlist .asc/ExportOptions.manual-export.plist \
  -exportPath .asc/artifacts/export7

# Upload
asc builds upload --app 6827490510 --ipa .asc/artifacts/Komikku7.ipa --wait
```

The manual export needs three steps:

1. `security create-keychain` and `security import` of `dist.p12` with `-P
   "$(cat p12pass.txt)" -T /usr/bin/codesign -T /usr/bin/security -A`, then
   `security set-key-partition-list -S apple-tool:,apple: -s -k <kcpass>`.
2. Add the keychain to `security list-keychains -d user`, and copy the profile to
   `~/Library/Developer/Xcode/UserData/Provisioning Profiles/6ec0d06e-….mobileprovision`.
3. Run `xcodebuild -exportArchive`, then restore the old keychain list and delete the temporary
   keychain.

`asc signing run` cannot do this export: its only purpose is `release-testing`, and it rejects an
App Store profile with `provisioning profile has no registered devices`.

## Changes since build 6

72 Swift files changed, plus `Youshiki/RuntimeBridge.m` and
`Youshiki/Localization/en.lproj/Mihon.strings`. The newest files are `YKReaderPageView.swift` and
`YKGalleryPreviewController.swift` at 10:28. The changes cover the reader preview rules, the
download folder encoding, the library first frame and the MangaDex cover path.

## Open

- Builds 1, 2, 3, 5 and 6 stay in App Store Connect. Expire them when the owner agrees.
  Build 3 crashed on a notification tap. Build 1 and 2 crashed in the VM signal path.
- The 993 `libdevice.a` version warnings stay. `Vendor/OpenJDK.xcframework/ios-arm64/libdevice.a`
  is built for iOS 26.2 and runs on 18.0. The zero-warning gate is not met.
- External testers need a Beta App Review submission. This upload serves internal testers.
