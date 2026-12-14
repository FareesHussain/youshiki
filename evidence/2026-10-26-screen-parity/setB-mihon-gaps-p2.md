# Mihon 0.21.3 — set B, pass 2: 8 settings screens, two visits each

Device RMX3081, serial `bf948460`, `app.mihon` 0.21.3, window 1080 × 2158, screenshots 1080 × 2400, 480 dpi.
Method: `uiautomator dump` for text, `screencap` pixels for every switch and every bottom-edge claim. Evidence `/tmp/ref/p2g/*.png|*.xml` (visit 1 `li1v1`, `dl1top|dl1bot`, `tr1top|tr1bot`, `br1top`, `ds1top|ds1bot`, `se1top`, `adv1_*`, `ab1`, then visit 2 `*2_*`, `ab2`. All 16 reads are inside 16:00–16:19). Checklist: `setB-mihon-settings-p1.md`.
`confirmed` = row and value matched p1 in both visits. `corrected` = p1 wrong. `missing` = row absent in 0.21.3. A switch reads on = white track with a dark thumb, off = dark track with a white ring.

## 1. Library settings — confirmed
`Edit categories` `6 categories` · `Default category` `Always ask` · `Per-category settings for sort` off · `Automatic updates` `Off` · `Categories` `Include: All / Exclude: None` · `Automatically refresh metadata` off · `Smart update` 4 of 4 · `Show unread count on Updates icon` on · swipe left `Bookmark chapter` · swipe right `Mark as read` · `Mark duplicate read chapter as read` `None` · `Hide missing chapter indicators` **off**.
`corrected` p1 §4 gives the last switch as `unknown`. It renders on the last row and reads off in both visits.
`corrected` the `Smart update` subtitle lists all 4 item names as text (`Skip entries with unread chapter(s), … Predict next release time`), so the row reads fine to VoiceOver. Only the dialog hides state.

## 2. Downloads — confirmed
`Only on Wi-Fi` on · `Save as CBZ archive` on · sliders 5 and 5 · `After manually marked as read` off · `After reading automatically delete` `Disabled` · `Allow deleting bookmarked chapters` on · `Excluded categories` `None` · `Download new chapters` on · `Skip downloading duplicate read chapters` on · `Categories` `Include: All / Exclude: None` · `Download ahead` `Next 3 unread chapters`.
`corrected` the `Download ahead` note draws in full with an info icon, 2 lines. p1 §5 and §13 call it cut.
`missing` `Split tall images`, both visits. No row is disabled.

## 3. Tracking — confirmed
`Update progress after reading` on · `Update progress when marked as read` `Always` · 9 trackers, icon and name only, no login state and no subtitle · `Enhanced trackers` is a section header, not a toggle · toolbar action labelled `Tracking guide`.
`corrected` `Available but source not installed: Komga, Kavita, Suwayomi` draws under the note and reads clearly. p1 §6 calls it missing. Requirement 16 repeats that.

## 4. Browse settings — confirmed
`Sources` header · `Hide entries already in library` off · `Extension stores` `1 store` · `Extensions` header · `Allowed content warnings` `Safe, Mixed, 18+` · `Also apply to installed extensions` on · the long note in full. No toolbar action.
`corrected` the two section headers `Sources` and `Extensions` exist. p1 §7 records neither.

## 5. Data and storage — confirmed, three corrections
`Storage location` `/storage/emulated/0/Tachiyomi` · `Create backup` · `Restore backup` · `Automatic backup frequency` `Every 12 hours` · `Last automatically backed up: 5 hours ago` · usage `/storage/emulated/0`, `Available: 14.92 GB / Total: 116 GB`, bar · `Clear chapter cache` `Used: 105 MB` · `Clear chapter cache on app launch` off · `Export` → `Library List`.
`corrected` `Last automatically backed up` IS present, as a second paragraph of the backup note. p1 §8 calls it missing, and requirement 18 builds on that.
`corrected` `Library List` reads in full at the bottom. p1 §13 calls it lost.
`confirmed` the toolbar action's label is `Tracking guide` on this screen. The glyph is `?`, so the a11y label is a copy error, not a visible one.
Drift: available space 14.92 GB here, 14.95 GB in p1. Not a defect.

## 6. Security and privacy — confirmed
`Require unlock` off · `Hide notification content` off · `Secure screen` `Incognito mode` · `Send crash logs` on · `Allow analytics` on. `missing` `Lock when idle`, both visits.
`corrected` the headers `Security` and `Analytics and Crash logs` exist. p1 §9 records neither.
The analytics note has no final period: `…make future updates more relevant to your needs`.

## 7. Advanced — confirmed, two corrections
6 headers: `Background activity`, `Data`, `Networking`, `Library`, `Reader`, `Extensions`.
Switches: `Verbose logging` off · `Redact sensitive headers` on · `Update library manga titles to match source` off · `Disallow non-ASCII filenames` off · `Enable chapter name hash suffix` on.
Values: `DNS over HTTPS (DoH)` `Disabled` · `Default user agent string` `Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Mobile Safari/537.36` · `Custom hardware bitmap threshold` `Default (16384)` · `Installer` `PackageInstaller`.
Actions with no switch and no chevron: `Share crash logs`, `Debug info`, `Onboarding guide`, `Manage notifications`, `Disable battery optimization`, `Don't kill my app!`, `Reindex downloads`, `Clear database`, `Clear cookies`, `Clear WebView data`, `Refresh library covers`, `Reset per-series reader settings`, `Custom display profile`, `Revoke trusted unknown extensions`.
`corrected` p1 §10 records no headers and requirement 20 asks for a split that Mihon already ships, in those exact 6 groups.
`corrected` `Revoke trusted unknown extensions` is an action row with no switch, not a switch of unknown value.

## 8. About — confirmed
`Version` `Stable v0.21.3 (26/10/2026 03:03)` · `Check for updates` · `What's new` · `Open source licenses` · `Privacy policy` · 6 social icons, each with a `content-desc`. No toolbar action. The 4 action rows carry no chevron.

## 9. The bottom-clipping defect does not hold — the biggest correction
Both visits, read from pixels after the final scroll, these all draw in full: `Hide missing chapter indicators` with its switch, the `Download ahead` note, `Available but source not installed`, `Library List`, `Revoke trusted unknown extensions`, the Security note, `Advanced`, and the Settings footer `About` + `Mihon Stable v0.21.3`.
`uiautomator` reports bounds that stop at 2158, and reports `[0,0]` for the Settings footer and the version line. The pixels show them drawn. p1 §13 and requirement 2 read the dump, not the screen, so the "one defect on 7 of 9 screens" does not exist.
Residue that is real: the list draws edge to edge with no bottom padding, so while scrolling a row passes under the translucent system nav bar (`Data` header on Advanced, `Clear chapter cache` on Data and storage sit over the gesture pill). No content is lost.

## 10. State and rules
One dialog opened (`Mark duplicate read chapter as read`, 2 unchecked boxes, `Cancel` / `OK`), cancelled with `Cancel`. Its row still reads `None`. No switch, slider, tracker login, download, backup, delete, purchase or reader ran.
Restored and re-read at 16:19: More root `Downloaded only` off and `Incognito mode` off with no strip. The Library tab is back on category `gallery` with no filter strip. All other values equal p1 §15.
Second a11y sample: that dialog reports `checkable=false` and `checked=false` on both boxes, so p1 §4 stands for dialogs.

## 11. Requirement deltas for Youshiki — these override p1
1. Delete p1 requirement 1's clause "Mihon's footer never lays out" and requirement 2's "Mihon fails on 7 of 9 screens". Both are false. Keep bottom padding plus 16 pt as an improvement, not a fix.
2. Delete requirement 18's claim that Mihon hides `Last automatically backed up`. It shows it.
3. Rewrite requirement 20: Mihon DOES group Advanced. The real gap is that a switch row and an action row look alike, because an action row draws no chevron, no button and no switch.
4. Add to the requirement set: About's 4 action rows and Advanced's 14 action rows need a trailing chevron or button, so a tap is predictable.
5. These p1 defects stand: dialog checkboxes expose no state (req 12), tall pickers ship no Cancel (req 11), a long press flips a switch (req 5), Data and storage carries a `Tracking guide` label (req 18), trackers show no login state (req 16).
