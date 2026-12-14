# TestFlight build 1.0 (6) — 28 Oct 2026

## What this build carries

The owner changed 42 Swift files after build `1.0 (5)`: library sheets, model and filters, reader
feed, chrome, page source, pager and strip, settings More, diagnostics and batch add, Browse
self-check, and style and control tweaks. The newest file is `YKLibraryFilterCheck.swift` at
14:36.

`project.yml` moved `CURRENT_PROJECT_VERSION` from 5 to 6. Nothing else changed there.

## Checks

| Check | Result |
|---|---|
| `ui-lint.mjs Youshiki` | exit 0 |
| Release archive | `** ARCHIVE SUCCEEDED **`, version 1.0 (6) |
| Exported JVM symbols | `JIMAGE_*` 5, `Java_*` 606 |
| Release-testing install on the iPhone 11 | installed |
| Console launch | JVM starts, Webtoons 1.6.0 JAR loads, no crash |
| Screen | `build6-history.png`: History with the owner data, the new bottom bar and badges |
| Crash log | no new report |

The screenshot is the visual proof for the new UI. `agent-device` snapshots time out on this
screen, so the check used the screenshot path.

## Artifacts

| Artifact | Path | Size / hash |
|---|---|---|
| Archive | `.asc/artifacts/Komikku6.xcarchive` | version 1.0 (6) |
| App Store IPA | `.asc/artifacts/Komikku6.ipa` | SHA-256 `9cb4c7773efda807d511515fab956882627da52ca37e1381ab548185c82274ec` |
| Release-testing IPA | `.asc/artifacts/Komikku6-release-testing.ipa` | same code, `release-testing` method |

Signing: `iOS Team Store Provisioning Profile: app.farees.youshiki`, `beta-reports-active` true,
`get-task-allow` false, team JVVUN7BSSF.

## Commands

```sh
xcodegen generate
asc xcode archive --project Youshiki.xcodeproj --scheme Youshiki --configuration Release \
  --clean --archive-path .asc/artifacts/Komikku6.xcarchive \
  --xcodebuild-flag=-destination --xcodebuild-flag=generic/platform=iOS \
  --xcodebuild-flag=-allowProvisioningUpdates --output json
asc xcode export --archive-path .asc/artifacts/Komikku6.xcarchive --ipa-path .asc/artifacts/Komikku6.ipa \
  --export-options .asc/ExportOptions.export.plist \
  --xcodebuild-flag=-allowProvisioningUpdates --output json
xcodebuild -exportArchive -archivePath .asc/artifacts/Komikku6.xcarchive \
  -exportOptionsPlist .asc/ExportOptions.upload.plist -exportPath .asc/artifacts/upload-out6 \
  -allowProvisioningUpdates
```

## Open

- The internal TestFlight group distributes each processed build by itself. Expire every build
  below 6.
- The Release link still prints 993 `libdevice.a` version warnings (built for iOS 26.2, linked at
  18.0). The zero-warning gate is not met.
