# Design index

File: `/Users/farees/dev/indie/youshiki/youshiki.pen` (the owner edits it in pen.dev).

| Screen | Node id | Notes |
|---|---|---|
| iOS 1 · Library, empty | `bHEX3` | Honest empty state, 44 pt trailing control, own bottom bar |
| iOS 2 · Library | `G9sJT` | 3-column grid, unread badges, bottom bar |
| iOS 3 · Browse | `b0btf4` | Sources, Installed, Keiyoushi store counts |
| iOS 4 · Manga detail | `mIqvi` | Back + title header, Read, chapter rows |
| iOS 5 · Reader | `usypz` | Full-bleed page, page counter above the home inset |
| iOS 6 · Source search | `fD2kd` | Search field, result count, 3-column grid, no bottom bar |
| macOS · Library | `IxJ1F` | 1280 × 800 window: 232 pt sidebar, large title, 6-column grid |

Variables (colors): `bg`, `surface`, `raised`, `text`, `muted`, `border`, `accent`.

The same wide layout is the iPad landscape target. The iPhone frames are 393 × 852.

Exports: `evidence/design/<node id>.png` at 2x.

## Historical code mapping — before the parity work

The earlier installed shell had Library, Browse and Settings. Its reader did not store reading history.
The parity code replaces that shell with Library, Updates, History, Browse and More.
The current device results belong in `AUDIT.md` and `evidence/2026-10-22-mihon-parity/`.

---

# Tachimanga / Duo additions (26 Oct 2026) — [DESIGN]

- Section `RBkAM` — `26 OCT · iPhone Duo · library + detail`, screen frame `sB5rM` at 951 × 669. The same library and detail tree at the inner-display width: 361 pt library pane, 506 pt detail pane, 84 pt trailing rail. Export: `evidence/design/sB5rM.png`.
- Section `HL0NB` — `26 OCT · Reader settings · per-series scope`, frame `NGG7I` at 393 × 852. It copies the parity reader sheet and adds the All series / This series pills and the Advanced tab. Export: `evidence/design/NGG7I.png`.
- Section `d5CWo` — `26 OCT · Customize tabs`, frame `NtJUe` at 393 × 620. Labels toggle, per-tab visibility and up/down order, Library and More locked. Export: `evidence/design/NtJUe.png`.
- The rail and pane widths come from measured width, not a device name: 84 pt at ≥ 700 pt, primary `clamp(0.38 × width, 320, 520)`.
- Owner action: save `youshiki.pen` in pen.dev (Cmd+S). The disk copy does not include these frames yet.

---

# Mihon v0.21.2 parity section (22 Oct 2026) — [DESIGN ONLY]

Reference: connected Pixel 10, Mihon Stable v0.21.2. Android behavior is the reference; every frame uses Apple layout and the house rules. Design only: sample art is the existing sample set, titles are design samples except the observed `One Piece` title. No content, no source data and no owner data appears here.

- Section frame: `bKXl0` — `MIHON 0.21.2 · parity screens`, 2400 wide, at x 0, y 18300. Ten rows of five frames. Do not overwrite it.
- Components frame: `R9Tfw` — `M · Components · Mihon parity`, 2400 wide, at x 0, y 15920.
- Canonical screens are 393 × 852. All frames are editable. Existing golden frames and the owner iPhone Duo / macOS / iPad sections are untouched.

Owner action: **save `youshiki.pen` in pen.dev (Cmd+S)**. The editor holds unsaved changes.

## Palette — Catppuccin Mocha (dark) / Latte (light)

New namespaced variables only. `GetVariables()` keeps the golden `bg`, `surface`, `raised`, `text`, `muted`, `border`, `accent` tokens unchanged. Themes: `mode` = dark | light.

| Token | Dark (Mocha) | Light (Latte) | Use |
|---|---|---|---|
| `m-bg` | `#181825` | `#E6E9EF` | Mihon screen background |
| `m-mantle` | `#181825` | `#E6E9EF` | Sheets, menus |
| `m-crust` | `#11111B` | `#DCE0E8` | Section backdrop, sheet scrim base |
| `m-surface` | `#1E1E2E` | `#EFF1F5` | Fields, buttons and containers |
| `m-raised` | `#45475A` | `#BCC0CC` | Progress track, disabled dots |
| `m-border` | `#313244` | `#CDD0DA` | Hairlines, dividers |
| `m-border-strong` | `#585B70` | `#ACB0BE` | Mihon outlined controls |
| `m-text` | `#CDD6F4` | `#4C4F69` | Primary text |
| `m-subtext` | `#BAC2DE` | `#5C5F77` | Body text |
| `m-muted` | `#A6ADC8` | `#6C6F85` | Secondary text, inactive controls |
| `m-faint` | `#7F849C` | `#8C8FA1` | Notes, chevrons, section labels |
| `m-accent` | `#CBA6F7` | `#8839EF` | Mihon primary action and selected icon |
| `m-accent-ink` | `#11111B` | `#DCE0E8` | Text on an accent fill |
| `m-accent-soft` | `#313244` | `#CDD0DA` | Mihon soft selected state |
| `m-mauve` | `#CBA6F7` | `#8839EF` | Settings icons, art accents |
| `m-blue` | `#89B4FA` | `#1E66F5` | Unread dot, tracker |
| `m-green` | `#A6E3A1` | `#40A02B` | Completed, saved |
| `m-yellow` | `#F9E2AF` | `#DF8E1D` | Warning |
| `m-red` | `#F38BA8` | `#D20F39` | Error, delete |
| `m-peach` | `#FAB387` | `#FE640B` | Downloads |
| `m-teal` | `#94E2D5` | `#179299` | Reserved accent |
| `m-scrim` | `#0B0B12CC` | `#3C3F51AA` | Sheet scrim |
| `m-reader` | `#000000` | `#000000` | Observed black reader letterbox |
| `m-shadow` | `#00000080` | `#00000080` | Menu and card shadow |

Numbers: `m-gutter` 20, `m-hit` 44, `m-row` 72, `m-radius` 12, `m-pill` 17, `m-sheet-radius` 20. Font: `m-font` = Roboto. The app bundles the unmodified Android Roboto variable font and its SIL Open Font License 1.1.

Use one app palette, not separate golden and parity UI systems. The parent matched the values to `CatppuccinColorScheme.kt`.

## Metrics

- Screen 393 × 852, `clip: true`, vertical layout, theme per frame.
- Root top bar: padding `[56, 20, 12, 20]`, gap 12, title 34 / 600, trailing 44 × 44 circle, `$m-surface`, icon 20.
- Pushed top bar: same padding, back 44, title 20 / 600, trailing 44 circles. No system navigation bar.
- Bottom bar: height 90, padding `[8, 12, 30, 12]`, five tabs of 50 pt. The selected icon has a 64 × 32 capsule with radius 16, `$m-accent-soft` fill and a 24 pt `$m-accent` glyph. The 11 / 500 label sits below the capsule with a 2 pt gap. Inactive glyphs and labels use `$m-muted`. It shows on a tab root only. Native safe-area height follows the device.
- Content: padding `[0, 20, 20, 20]`, gap 16 (14 for sheets and lists).
- Sheet: attached left, right and bottom; top corners 20; grabber 8 pt from the top, 36 × 5, then 20 pt to the header; 12 pt bottom padding. Header title 20 / 600, close 44. Modal sheets keep the scrim; drag, scrim tap and the VoiceOver escape gesture dismiss.
- Toggle: 51 × 31 in every layout (new `M · Toggle / on` and `/ off` use the Catppuccin colors).
- Pills: height 34, radius 17, padding `[0, 14]`, 13 / 500. Selected: `$m-accent-soft` + `$m-accent` stroke + `$m-accent` label.
- Settings row: height 72 (64 in lists), icon box 36 radius 10, title 16 / 500, subtitle 12 / 400, chevron 18.
- Choice row: height 48 (44 minimum), box 22 radius 6, label 15.
- Library grid: 4 columns, cover 80 × 112, radius 8, gap 10 and title 11 / 500 below the cover.
- The top-left badge group shows the downloaded count in green, then the unread count in secondary color. Height 20, radius 4. Text scales from 11 pt to a 14 pt maximum.
- Continue reading sits at the bottom right. Its accent action has a 44 × 44 hit target and radius 12.
- Language and local badges sit at the bottom left. Selection hides count badges when they could overlap the check.
- Tab badge text also stops at 14 pt for icon clearance. `SzVPJ` shows the default and maximum count badges in the component section.
- Statistics metrics stack vertically at accessibility text sizes. Values and captions wrap. `FQEo1` shows the accessible metric card.
- Source rows put actions below the full name and language at accessibility sizes. `wyghK` shows the layout.
- History places the full localized time below the chapter at accessibility sizes. `j0howa` shows the time and fixed-size actions.
- Long empty/error content scrolls below the status header. `U2CkcS` shows the content order without overlap.
- Custom top-bar titles scale to 44 pt maximum and wrap inside the action bounds. `oIIRS` shows both styles.
- Detail text actions and the source-search clear button keep at least 44 pt hit areas. `h0ZfTG` shows these bounds.
- Detail cover 116 × 164; source row 64; chapter row 56 with an 8 pt unread dot.
- Reader: page area inside `$m-reader` letterbox; top bar 100, bottom bar 118 (page row 40 + action row 44 + padding). Reader actions have icons only, each 44.
- Largest type: title 44, row 88, settings title 20, subtitle 15, labels 17, cover 140 × 160 in two columns. Controls keep 44 pt targets.
- No overscroll, no scroll indicator, no pull-to-refresh in the design language. OS surfaces (keyboard, file picker, share sheet) stay native and are not drawn.

## Components (editable, reusable)

| Component | Node id | Notes |
|---|---|---|
| `M · Sheet header` | `qaFjp` | Grabber, title, close, divider. Instances override `Sheet title` |
| `M · Row · setting` | `K2krSC` | Icon, title, subtitle, chevron. Override `Row icon`, `Row title`, `Row subtitle` |
| `M · Row · value` | `Bm42d` | Adds `Row value`; use for pickers |
| `M · Row · toggle on` | `yDBmH` | Nested `M · Toggle / on` |
| `M · Row · toggle off` | `WJY6P` | Nested `M · Toggle / off` |
| `M · Row · check on` | `A8CVYa` | 22 pt box, check glyph |
| `M · Row · check off` | `HtyfH` | Empty box, 1.5 pt stroke |
| `M · Section label` | `G5mJun` | 12 / 600 uppercase, `$m-faint` |
| `M · Source row` | `G1fPKF` | Icon, name, language, `Latest`, pin |
| `M · Chapter row` | `VDXbK` | Unread dot, title, date |
| `M · Empty state` | `tobZY` | Icon, title, body, action |
| `M · Toggle / on` | `D4cfy` | 51 × 31; thumb `$m-text` |
| `M · Toggle / off` | `Vn3wk` | 51 × 31; thumb `$m-muted` |
| `M · Pill` | `nkCJA` | 34 pt outlined pill |
| `M · Pill · selected` | `vS0w6` | Soft fill + accent stroke |
| `M · Cover · sample 1…6` | `BLJhT`, `p11ay`, `Md2kf`, `n6keh2`, `wuC5G`, `j2UZbo` | Existing sample art. 160 × 224; instance at 80 × 112 or 116 × 164 |

## Frames — every family

| # | Screen | Node id | Family |
|---|---|---|---|
| 01 | Library · root | `PC1Kt` | 5-tab shell / Library |
| 02 | Updates · root, honest empty | `imnYx` | 5-tab shell / Updates |
| 03 | History · root, grouped | `OP27x` | 5-tab shell / History |
| 04 | Browse · Sources | `IT8Mq` | 5-tab shell / Browse |
| 05 | More · root | `HpQnK` | 5-tab shell / More |
| 06 | Library · display sheet | `TJJPi` | Library preferences |
| 07 | Library · filter sheet | `Oytoh` | Library filter |
| 08 | Library · sort menu | `f9FsHx` | Library sort |
| 09 | Library · selection | `wAzFn` | Library selection |
| 10 | Library · categories | `MNBdv` | Library categories |
| 11 | Library · no sources | `pIVGA` | Honest empty state |
| 12 | Library · category empty | `AP3kd` | Honest empty state |
| 13 | Browse · extensions | `dr4w0` | Browse extensions / trust |
| 14 | Browse · migrate | `U1RXT7` | Browse migrate |
| 15 | Search · global | `Fyyjo` | Global search |
| 16 | Source · popular | `QaY50` | Source catalogue |
| 17 | Source · latest | `hctMM` | Source catalogue |
| 18 | Source · filter sheet | `T0vCG` | Source filter tree |
| 19 | Source · filter preferences | `JAhWK` | Source filter order |
| 20 | Manga · detail | `TrLfH` | Metadata, actions, chapters |
| 21 | Manga · chapter filter sheet | `rKq4i` | Chapter controls |
| 22 | Manga · chapter actions | `Yiy02` | Chapter controls |
| 23 | Manga · tracking | `xuFMK` | Tracking login |
| 24 | Reader · chrome | `rVFgd` | Reader chrome |
| 25 | Reader · webtoon | `PvORC` | Reader modes |
| 26 | Reader · RTL | `a9DdHh` | Reader modes |
| 27 | Reader · settings sheet | `Bs8Zc` | Reader settings |
| 28 | Reader · chapter transition | `b83Bo` | Chapter transition |
| 29 | Reader · page error | `aLgjG` | Error |
| 30 | Downloads · queue | `wf58i` | Downloads |
| 31 | Settings · root, all groups | `D06oHJ` | Settings |
| 32 | Settings · appearance | `zgOe2` | Settings / theme |
| 33 | Settings · library | `LI29H` | Settings / library |
| 34 | Settings · reader | `UFVFh` | Settings / reader |
| 35 | Settings · downloads | `aURL3` | Settings / downloads |
| 36 | Settings · tracking | `IGsD8` | Settings / tracking |
| 37 | Settings · data and storage | `dGv07` | Data and storage |
| 38 | Backup · create | `X0ZnfW` | Backup |
| 39 | Backup · restore, nothing selected | `pjv4V` | Backup / restore |
| 40 | Settings · security and privacy | `KnVtY` | Security |
| 41 | App lock · passcode | `obciO` | App lock |
| 42 | App lock · wrong passcode | `gHYXK` | App lock error |
| 43 | Library · light | `orS3I` | Light theme |
| 44 | Settings · light | `Z9git` | Light theme |
| 45 | Library · largest type | `qL0Al` | Largest type |
| 46 | Settings · largest type | `SU55y` | Largest type |
| 47 | Library · largest filter sheet | `E6WZH7` | Largest type sheet |
| 48 | Manga · edit metadata | `ocRhj` | Manga metadata |
| 49 | Source · multiline preference sheet | `Kd6Cn` | Typed source input, 96 pt text area, keyboard-safe Save and Cancel |
| 50 | Settings · Advanced | `R1niX` | Native operation logging, real browser data clear, diagnostics, engine network and trust actions |

Reader structure follows the new device evidence: top Back, series + chapter, bookmark, More; bottom previous/next page, seekbar, then Reading mode / Rotation / Crop borders / Settings with icon-only 44 pt targets; letterboxed page on `$m-reader`. The reader settings sheet uses the observed tabs Reading mode / General / Custom filter and the `For this series` group.

## Exports and checks

- PNG exports at 2x: `evidence/2026-10-22-mihon-parity/design/<node id>.png` (786 × 1704 for the 393 × 852 frames).
- The export folder contains the screen frames and the component, vector and section previews.
- The owner must save the open `youshiki.pen` document with Cmd+S. Do not infer the saved state from an export.
- Not drawn on purpose: the system keyboard, file picker, share sheet, permission prompts and Face ID. They stay OS-owned. `Backup · restore` shows the honest "no file selected" state instead of a fake file list.
- No iPad or Mac parity frames in this section. The existing iPadOS and macOS sections stay the reference for those layouts.
- A design frame is not a behavior proof. Parity needs the device check in `PLAN.md`.
- Every mutating pen call starts with the guard `Get('bHEX3').name` must include `Library`; a wrong document throws before any write.
- Re-read bounds with `Get(id, {depth: 0})` before a change. Screens are clipped on purpose; `ctx.problems` on component children can report false clipping because bounds are printed in a parent space, so use a focused `TakeScreenshot` for those.
- UI code starts from this index. Any geometry change in code must change the `.pen` frame first.

### Mihon tab vectors and font

`NbqZV` holds the ten exact Mihon v0.21.2 vector end states. `plAvo` shows the selector. The native asset names are `MihonLibrary`, `MihonUpdates`, `MihonHistory`, `MihonBrowse`, `MihonMore`, and their `Selected` pairs. Native UIKit crossfades the end states. Reduce Motion swaps them without an animation. Android path morphs are not the native motion.


### Harness source accessibility layout — 23 Oct 2026

`VptVA` shows the source catalogue at accessibility text sizes.
It keeps two columns, a 44 pt title cap and the measured 71 pt scrollable pill row.
Comfortable titles use two scaled lines. List rows fit two body lines and one subtitle line.
Normal text keeps four columns. The native implementation uses the existing Library sizing rule.
The frame uses the existing design-only cover art. It does not add demo data to the app.
The original 95 frames and the 50 parity frames remain unchanged.
Search fields use their native intrinsic height with a 44 pt minimum.
Pill rows grow with their text. Sheet footer buttons keep 8 pt of padding above and below their text.
Export: `evidence/2026-10-22-mihon-parity/design/VptVA.png`.
The owner must save `youshiki.pen` with Cmd+S.

### Harness value-row layout — 23 Oct 2026

`f5RvXP` shows the shared value row at accessibility text sizes.
The value sits below the title and subtitle. The accessory keeps its own trailing column.
Normal text keeps the inline layout. The native row uses `UIStackView`, not a new UI system.
The same rule applies to source-filter values and filter-state pills.
A tap anywhere on a non-toggle row activates its action. Decorative views do not consume it.
The new design frames leave the original 95 frames and 50 parity frames unchanged.
Export: `evidence/2026-10-22-mihon-parity/design/f5RvXP.png`.
The owner must save `youshiki.pen` with Cmd+S.
