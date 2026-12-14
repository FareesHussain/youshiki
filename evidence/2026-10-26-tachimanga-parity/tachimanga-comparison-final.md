# Tachimanga clone — final reconciliation, 26 Oct 2026

This file corrects the matrix in `tachimanga-comparison.md` for the final build.
The comparison was written before the last slices landed. Where the two files
differ, this file wins.

Device: iPhone 11 (iPhone12,1), UDID `00008030-001524113E51402E`, iOS 26.2.
Build: Youshiki 1.0 (1), installed 12:16, 26 Oct 2026.

## Rows that changed since the first comparison

| Feature | First comparison | Final state |
|---|---|---|
| Customize tabs | missing | `[IMPLEMENTED]` More → Settings → General → Customize tabs. Show labels toggle (51 × 31), visibility, order, Library and More locked, Reset in the header. |
| Default tab | missing | `[IMPLEMENTED]` More → Settings → General → Default tab. Choices: Last opened tab, Library, Updates, History, Browse, More. A cold relaunch opened Updates when it was chosen. |
| Tab order and labels | not configurable | `[IMPLEMENTED]` Order, visibility and labels persist. The owner set Library, Updates, History, Browse, More with labels on. |
| Reader settings per series | missing | `[IMPLEMENTED]` Reader sheet has `All series` / `This series` pills. Every key resolves series → global → default. Reading mode and orientation stay per series. A reset clears the series keys only. |
| Reader settings tabs | 17 rows in one list | `[IMPLEMENTED]` Four pills: Mode, General, Filter, Advanced. All four fit without clipping at the default text size. The fourth pill scrolls into view at larger sizes. |
| Help | no browser | `[IMPLEMENTED]` Help row opens an in-app Safari sheet. |
| Classic start button | floating Start only | `[IMPLEMENTED]` Setting "Classic start button" swaps the floating pill for the classic action. Default off. |
| Extension stores | APK import only | `[IMPLEMENTED]` Store index URL sheet, signer display, trust before load, plus the APK import path. |
| Background downloads | not mentioned | `[IMPLEMENTED]` `YKBackgroundTasks` and `YKDownloadManager`. iOS schedules; the system decides the start time. |
| MMKV | UserDefaults | `[IMPLEMENTED]` MMKV 2.4.3 backend. One-time typed copy from UserDefaults; the migration marker is on the phone. |
| Reading cache | whole-file decode on write | `[IMPLEMENTED]` Reading and library state stay decoded in their actors. Writes keep the atomic JSON and `.bak` recovery. |
| Youshiki launch time | unmeasured | `[VERIFIED]` First frame 0.46–0.60 s. Library content 2.16–2.31 s over three cold runs. See `launch-timings.txt`. |
| Youshiki reader settings | sheet not captured | `[VERIFIED]` `youshiki-final-reader-settings.png`. |
| Raw localisation keys | three raw keys seen | `[NOTE]` The dump reads the AX identifier of the first row. The visible labels and the accessibility label are translated. Not a user-visible defect. |
| Per-screen push times | unmeasured | `[BLOCKED]` The agent-device recorder exits during recording on this phone. Screen pushes use the HouseUI 0.3 s animation; the tab bar swaps roots with no teardown. |

## Time, same device, same axis

| Path | Tachimanga | Youshiki |
|---|---|---|
| Cold launch call → library content | 5.96 s | 2.16–2.31 s |
| App window → library content | 2.30 s | 2.16–2.31 s (same window included) |
| Tab switch | 0.33–0.77 s (tears the tab down) | instant (root swap, no teardown) |
| More → settings group | 0.40 s | 0.3 s animation, not measured |
| Library search keystroke → filter | full-screen search field | ~1.2 s inline, live |

Mihon 0.21.3 on the Android phone: 1.07, 1.14, 1.57 s cold launch (adb TotalTime).

## Still missing or blocked

| Item | State | Reason |
|---|---|---|
| Sync | `[BLOCKED]` | Tachimanga Sync is a cloud service. AGENTS.md forbids a new app backend. The app states the limit. |
| Premium and paywall | `[BLOCKED]` | Store product with no counterpart. Nothing to unlock. |
| iCloud Drive backup | `[BLOCKED]` | Needs an iCloud entitlement and a signing-profile change. Needs the owner's written yes. |
| iPhone Duo pose check | `[BLOCKED]` | `Vendor/OpenJDK.xcframework` is device-only; no simulator slice. The regular-width layout runs on the iPhone 11 in landscape. |
| Tracking logins | `[PARTIAL]` | Twelve adapters exist. No account login was exercised on the device. |
| Watermark removal | `[NOT DONE BY RULE]` | The app adds no watermark. |
| Reader scroll indicator | `[NOT DONE BY RULE]` | House rule 7. |
| Liquid Glass controls | `[NOT DONE BY RULE]` | House rule 2. |
| OCR page text | `[NOT DONE BY RULE]` | AGENTS.md rule 49. |

## Different by design

- Youshiki keeps one Settings entry with search; Tachimanga puts 15 groups on More.
- Youshiki keeps the four-column library and the per-cover resume pill. The owner chose both.
- Youshiki keeps the Mihon tab order. Customize tabs can change it.
- Youshiki shows chapter age; Tachimanga shows the last-read page position. Mihon shows age.
