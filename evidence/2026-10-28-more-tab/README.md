# More tab parity

Reference: the connected Android Komikku (Mihon v0.21.2 API), `reference-android-more.png`.

## Gaps found and closed

| Row | Before | Now |
|---|---|---|
| Library update errors | missing | row after Statistics, opens `YKUpdateErrorsViewController` |
| Batch Add | missing | row after Data and storage, opens the new `YKBatchAddViewController` |
| About, Help | listed after Support Us | Mihon order: Settings, About, Help, then Support Us |

`more-top.png` and `more-bottom.png` show the final list. `batch-add-screen.png` shows the paste
screen: heading, description, a text area, the source row (last-used source) and the Add button.
`batch-add-run.png` shows the status line after a run.

## Batch Add, and why it is not Komikku's version

Komikku's Batch Add (`exh/ui/batchadd`) is an E-Hentai gallery tool: it takes gallery links and adds
them to the library. This app has no E-Hentai-only path, so the screen takes any installed source: a
line that is a URL goes to the source that owns its host, and any other line is a search whose first
result is added. A title already in the library is skipped.

## Test write and cleanup

The first run used a nonsense query. The 3Hentai search answered it with a real result, so the app
added the title "My H manga - last year's short doujin". That title is not the owner's, so it was
removed through the library UI (long press, More, Remove, From library). The library file was then
read back from the device: 221 entries, no "My H manga", newest entry "Sentai Taboo" from 05:24Z,
which is the state before the test.
