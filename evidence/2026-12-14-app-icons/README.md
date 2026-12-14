# Selectable app icons — 14 Dec 2026

Row: Settings → Appearance → Display → **App icon**, first row, value = current icon name. Tap opens `YKAppIconSheet` (nine radio rows with a 52 pt preview).

| Label | Alternate icon name | Source |
|---|---|---|
| Default | primary `AppIcon` | existing |
| Red Nurse | `AppIconRedNurse` | `design/app-icons/src/01-nurse-red.png` |
| Blue Nurse | `AppIconBlueNurse` | `02-nurse-blue.png` |
| Bunny | `AppIconBunny` | `03-bunny-white.png` |
| Cat | `AppIconCat` | `04-cat-black.png` |
| Soot Sprites | `AppIconSootSprites` | `05-soot-sprites.png` |
| Pixel Book | `AppIconPixelBook` | `06-pixel-book.png` |
| Flower Girl | `AppIconFlowerGirl` | `07-flower-girl.png` |
| Flower Dark | `AppIconFlowerDark` | `08-flower-dark.png` |

Assets are made by `swift scripts/make-app-icons.swift design/app-icons/src Youshiki/Assets.xcassets`: centre square crop, subject at 88 % of the canvas over the image's corner colour, 1024 × 1024 sRGB, no alpha (`sips -g hasAlpha` = no for all 8 and the default). Each has a 180 px `IconPreview<Name>.imageset`; the default has `IconPreviewDefault`.

## Results

| Check | Result |
|---|---|
| `ui-lint` | clean (`ui-lint.txt`) |
| Debug build `generic/platform=iOS` | succeeded, `build.log`; 993 unique warnings = 992 `libdevice.a` + 1 AppIntents note, all pre-existing; no Swift warning |
| Built Info.plist | `CFBundleIcons` and `CFBundleIcons~ipad` list all 8 `CFBundleAlternateIcons` |

## Not done

- **Device check not run.** The iPhone 11 (`00008030-001524113E51402E`) is `unavailable` in `devicectl list devices`. No install, no icon switch, no screenshot. The row label update, the iOS "changed the icon" notice and the home-screen icon are unverified.
- **No `.pen` frame was added.** The owner asked for the feature directly; Pencil was not used. `design/INDEX.md` has no app-icon frame (AGENTS.md §4.1.14 deviation).
