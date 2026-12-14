# Onboarding stepped flow and crash note — 29 Oct 2026

## Onboarding (`YKOnboardingFlowViewController`)

Mihon `OnboardingScreen` ported to the house chrome. Four steps, Back on each step after the first,
Next, Finish, Skip, and the `n / 4` counter.

| Step | Content | Notes |
|---|---|---|
| 1 Theme | Theme mode and App theme as value rows over `YKChoiceSheet`; a change applies live | `step1-theme.png` |
| 2 Storage | Mihon's storage text with the app name and "this iPhone", plus the honest note that iOS has one storage area | `step2-storage.png` |
| 3 Permissions | Notification permission with Grant; Next stays disabled until granted, Skip exits | `step3-permissions.png` |
| 4 Guides | Getting started guide link, returning-user line, Restore backup | `step4-guides.png` |

- Shown automatically only when `onboarding_completed` is unset **and** the library has no entry, so
  an existing library never sees it.
- Advanced › Onboarding guide opens the same flow; the old six-step guide screen is gone.
- Debug launch hooks: `-YKShowOnboarding` or `YK_SHOW_ONBOARDING=1` (Debug builds only).

## Crash note (`YKCrashNoteViewController`)

Mihon `CrashScreen` for the next launch. `session_active` is set in
`didFinishLaunching` and cleared after the first frame; a still-set flag marks this launch with
`crash_report_pending`, and the shell shows the note once.

- Title "Whoops!", Mihon's `crash_screen_description`, the iOS truth ("The app closed before it drew a
  frame. iOS keeps the crash log on this iPhone."), the Analytics Data path with Copy, and OK.
- Seen on the iPhone 11: `crash-note.png`.
- Debug launch hook: `-YKShowCrashNote` or `YK_SHOW_CRASH=1` (Debug builds only).

## Checks

`xcodegen generate`, device build **BUILD SUCCEEDED**, zero Swift warnings, `ui-lint` exit 0, host
suite 26 passed / 0 failed.

## Migration search sheet (`YKMigrationSearchSheet`)

- `[VERIFIED]` Debug launch hook `YK_SHOW_MIGRATION_SEARCH=1` presents the sheet over the shell. The
  title, the prefilled "One Piece" field, the Search button and the Cancel footer render.
  `migration-search-sheet.png`.
- `[VERIFIED]` Search ran a real engine query through **Weeb Central** and drew 5 results with the
  source name (One Piece, One Piece (Color), One Piece Party, One Piece - Ace's Story - The Manga,
  One Piece - Shokugeki no Sanji). `migration-search-results.png`.

## Queue sort and track remote delete

Both are in `YKDownloadsViewController.installTopBarActions`/`presentSortMenu` and
`YKTrackingViewController` + `YKTrackingService.unbind(_:alsoDelete:)` (with `canDeleteRemote` and the
local-only fallback when the remote delete fails). Their device proofs need data this phone does not
hold: a non-empty download queue (the sort action shows only while work exists, as Mihon does) and a
bound tracker account.
