# One command for the standalone checks, 27 Oct 2026

## The gap

`tests/` held 19 standalone checks, each with its compile command in a header comment, and no
runner. Three headers were broken, two checks were stale and four had no command at all.

## The runner

`scripts/run-checks.py` reads each check's header command, runs it from the repo root and prints
PASS, FAIL or SKIP. It also runs `scripts/check-storage.sh`. Exit status 1 on any failure.

## What it found and what changed

- `ChapterActionsCheck`, `CredentialStateCheck`, `ImageCacheCheck`: the header had `-o /tmp/x` and
  then `/tmp/x` on the next line with no `&&`, so `swiftc` received the output path as an input.
  The missing `&&` is in place; all three pass.
- `ChapterActionsCheck` and `ImageCacheCheck` also pair their run path with `&&` now.
- `LibraryQueryCheck` expected the Default tab to be named `All`. The app names it `Default`, as
  Mihon does. The check now expects `Default`.
- `ReaderBehaviorCheck` needed `YKPreferences`, which imports MMKV and cannot link into a command
  line check. `tests/Support/YKPreferencesStub.swift` supplies the two members the compiled sources
  use.
- `PreferencesBehaviorCheck` wrapped its command in backticks; the runner strips them.
- `ReadingStateCheck`, `SourceReconnectCheck`, `TagsCheck`, `TrackingStateCheck` gained a documented
  command. `TagsCheck` also needed the tracking sources.

## Result

`python3 scripts/run-checks.py`:

```
15 passed, 0 failed, 7 skipped
```

The skips are the six `tests/*.java` engine checks, which run from `scripts/compat-*`, and the
`StorageCheck` line, because `scripts/check-storage.sh` runs in its place and passes.

Log: `run-checks.log`.
