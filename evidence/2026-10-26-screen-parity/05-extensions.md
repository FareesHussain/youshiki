# Extensions — Tachimanga v5.2 (525)

Evidence: `/tmp/ref/screenparity/tachimanga/51-browse-extensions.png`, `52-install-extension.png`, `53-install-picker.png`, `54-state.txt`, `55-state.txt`, `60-extension-info-kiutaku.png`, `61-ext-help.png`, `63-ext-changelogs.png`.

## 1. Route and entry

Browse tab → "Extensions" segment. Back: the segment pill switches to Sources. Extension info is a pushed screen with a back chevron.

## 2. Element table — installed and catalogue

| Element | Position | Type | Label | State | Tap result |
|---|---|---|---|---|---|
| Search | nav pill, left | button | "Search" | idle | in-place field, keyboard |
| Install extension | nav pill, middle | "+" button | "Install extension" | enabled | 2-row menu |
| Languages | nav pill, right | "文A" | "Languages" | enabled | unknown — not opened |
| "Installed" header | list | text | "Installed" | — | none |
| Kemono row | list | button | "Kemono\nMulti 1.6.1 18+" | installed | pushes extension info |
| Kiutaku row | list | button | "Kiutaku\nMulti 1.6.0 18+" | installed | pushes extension info |
| Settings (per installed row) | row right | text button | "Settings" | enabled | unknown — not opened |
| "Multi" header | list | text | "Multi" | catalogue | — |
| Catalogue row | list | group | "<name>\nMulti <version> [18+] [KEI]" | not installed | — |
| Globe icon | catalogue row right | icon button | no label | — | unknown — not tapped |
| Add | catalogue row right | text button | "Add" | enabled | unknown — install not performed (rule) |
| Language footer | list end | text | "The extensions are available in 中文 (1), Indonesia (24) …" | — | none |

Catalogue rows seen: Komga 1.4.47, AHottie 1.6.4, Akuma 1.6.10, AllPornComics.co 1.6.55, AsmHentai 1.6.13, BaoBua 1.6.0, Buon Dua 1.6.11, Comic Fury 1.6.0, Comic Growl 1.6.1, Comick (Unoriginal) 1.6.6, ComicsKingdom 1.6.0, Komga 1.6.74.
Tag meanings: "18+" = adult, "KEI" = Keiyoushi store, a bare version = another store. Tags sit after the version on the same line.

## 3. Element table — extension info (`60-extension-info-kiutaku.png`)

| Element | Type | Label | Tap result |
|---|---|---|---|
| Back | round chevron | "Back" | pops to Browse/Extensions |
| Help | round "?" | "Help" | in-app Safari sheet at tachimanga.app (Extensions help) |
| Icon + name | header | "Kiutaku" | — |
| Package id | text | "all.kiutaku" | — |
| Version | stat | "1.6.0" | — |
| Language | stat | "Multi" | — |
| Package format | stat | "JAR" | — |
| Remove | filled pill | "Remove" | unknown — not tapped (uninstalls a source) |
| Changelogs | outlined pill | "Changelogs" | in-app Safari to github.com; showed GitHub rate-limit copy |
| Sources list | rows under the pills | "Kiutaku\nMulti" with pin + warning icons | row push unknown |

## 4. Element table — install menu (`52-install-extension.png`)

| Row | Sub-label | Tap result |
|---|---|---|
| Extension repositories | "Add Mihon/Tachiyomi extensions" | unknown — not opened |
| Install extension | "Select an APK or JAR file to install" | opens the system Files picker |

Picker: OS surface (Recents / Shared / Browse). Cancel returns to the app and shows the toast "File not selected!". No file was chosen.

## 5. Gesture table

| Gesture | Where | Result |
|---|---|---|
| Tap | segment | swaps Sources / Extensions |
| Tap | installed row | extension info |
| Tap | catalogue "Add" | install (not performed) |
| Tap | Help | in-app Safari sheet; X closes |
| Tap | Changelogs | in-app Safari; X closes |
| Tap | "+" | menu; tap outside closes |
| Swipe up | catalogue | scrolls the long list |

## 6. State matrix

| State | Observed | Note |
|---|---|---|
| loading | yes | a short load before the catalogue rows appeared (a skeleton was not captured) |
| empty | no | the catalogue is never empty here |
| error | yes | Changelogs web page showed a GitHub rate-limit error (network, not app) |
| content | yes | 2 installed, ≥12 catalogue rows visible |
| selected | yes | "Extensions" segment |
| disabled | no | — |

## 7. Timing

Not measured. Reason: `agent-device record` was not started in this pass (request budget). No estimate.

## 8. Requirements for Youshiki

1. The Extensions segment lists installed extensions first under an "Installed" header, then the catalogue under its language header.
2. Each installed row shows name, language, version and an "18+" tag, and offers a "Settings" action.
3. Each catalogue row shows name, version, tags and an "Add" action, plus a link icon.
4. The install action opens a two-row menu: extension repositories, then install from file.
5. Install from file opens the system document picker. Cancelling shows the toast "File not selected!".
6. The extension info screen shows the icon, name, package id, version, language and package format.
7. The extension info screen offers Remove and Changelogs, and lists the sources the extension provides with pin and warning state.
8. Help and Changelogs open an in-app browser sheet, never an external app.
9. Store tags are visible on the row: "18+" and a store short tag.

## 9. Evidence

`51-browse-extensions.png`, `52-install-extension.png`, `53-install-picker.png`, `54-state.txt` (picker close, toast), `55-state.txt`, `60-extension-info-kiutaku.png`, `61-ext-help.png`, `63-ext-changelogs.png`, `57-browse-search.png` (search filters the catalogue: "kom" → Komga ×2, Komix, KokoMangas + language footer).
Second visit: the Extensions segment was re-entered after the info screen pop; the installed rows and the catalogue re-rendered with the same tags.
Not captured: "Add" confirm dialog (install forbidden), extension repositories screen, per-extension Settings, source settings gear, Remove.
