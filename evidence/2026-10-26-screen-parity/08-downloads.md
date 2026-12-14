# Download control — Tachimanga v5.2 (525)

Evidence: `/tmp/ref/screenparity/tachimanga/24-downloads-empty.png`, `25-download-queue.png`, `26-download-settings.png`, `92-download-progress-1.png`, `93-download-progress-2.png`, `94-state.txt`, `95-download-started.png`, `96-download-done.png`, `97-downloads-with-item.png`, `98-downloads-list.png`, `99-recently-downloaded.png`, `100-download-delete-confirm.png`, `101-download-removed.png`.

## 1. Route and entry

Three entries:
1. Detail nav → "Downloads" button → scope menu → "Download queue".
2. Detail chapter header → download icon → same menu.
3. Detail chapter row → per-row download button.

Back: chevron on the Downloads screen; the queue is a pushed screen over the detail.

## 2. Element table — detail download menu (`24-downloads-empty.png`)

| Row | Tap result |
|---|---|
| Next chapter | queues the first unread chapter (not executed) |
| Next 5 chapters | queues 5 (not executed) |
| Next 10 chapters | queues 10 (not executed) |
| All unread chapters | queues all unread (not executed) |
| All chapters | queues all (not executed) |
| Download queue | pushes the Downloads screen |

## 3. Element table — Downloads screen (`25-download-queue.png`)

| Element | Position | Type | Label | State | Tap result |
|---|---|---|---|---|---|
| Back | nav left | chevron | "Back" | — | pops |
| Settings | nav right, left | gear | "Settings" | — | pushes Download settings |
| More | nav right, right | "…" | "More" | — | unknown — not opened |
| Info banner | top | row | "Downloads will pause when you leave the app or lock your device. Tap to enable background download." | dismissible (X at its right) | unknown — not tapped |
| Recently Downloaded | row | button | "Recently Downloaded" with chevron | — | pushes the Downloaded list |
| Resume | pill | button | "Resume" | shown with an empty queue | unknown — not tapped |
| Concurrent downloads | pill | button | "Concurrent downloads: 1" | — | unknown — not tapped |
| Empty art | centre | text | "(˘･_･˘)" | empty queue | — |
| Empty text | centre | text | "No Downloads" | empty queue | — |

Key finding: the queue stays at "No Downloads" while a chapter is already downloaded. Completed chapters live under "Recently Downloaded", not in the queue.

## 4. Element table — Download settings (`26-download-settings.png`)

| Row | Sub-label | Premium crown | Tap result |
|---|---|---|---|
| Concurrent downloads | "1" | yes | unknown — sub-screen not opened |
| Background Download | "Disable" | yes | unknown — sub-screen not opened |
| Delete download after reading | toggle off | yes | toggles (not changed) |

Only three rows. The crowns mark premium-only features; the account is subscribed so they are usable.

## 5. Element table — Downloaded list (`99-recently-downloaded.png`)

| Element | Type | Label | Tap result |
|---|---|---|---|
| Back | chevron | "Back" | pops |
| Manga row | row | "<title>\n<author>\n<status>" | unknown — not tapped |
| Trash | icon button | no label | "Remove download?" dialog |
| Empty art | text | "(ಥ_ಥ)" | empty state |

Remove dialog: title "Remove download?", buttons Cancel and Remove. Remove clears the files and the row immediately.

## 6. Download progress walk (measured by observation, not timed)

1. Tap the row download button on "Page 1". A first-run card appears: "Enable Background Download?" with "This feature lets your downloads keep running even when you leave the app or lock your device." and Cancel / Learn more (`93`).
2. Tap Cancel. The download starts anyway.
3. The row button becomes a progress ring and its accessibility label reads "15%" (`95`).
4. On completion the ring becomes a filled grey circle with a check (`96`).
5. The queue screen still shows "No Downloads" (`98`). The Downloaded list shows the title with a trash button (`99`).
6. Trash → "Remove download?" → Remove → the list shows "(ಥ_ಥ)" (`101`).

## 7. Gesture table

| Gesture | Where | Result |
|---|---|---|
| Tap | nav Downloads | scope menu |
| Tap | row download | starts the download, or opens it if present |
| Tap | ring while running | unknown — not tapped mid-download |
| Tap | trash in Downloaded | remove dialog |
| Tap | scrim | closes the scope menu |
| Swipe | Downloads body | nothing to scroll when empty |

## 8. State matrix

| State | Observed | Note |
|---|---|---|
| loading | yes | progress ring with a percentage label |
| empty | yes | "(˘･_･˘) No Downloads" in the queue; "(ಥ_ಥ)" in Downloaded |
| error | no | none shown |
| content | yes | one downloaded chapter in the Downloaded list |
| selected | no | — |
| disabled | no | — |

## 9. Timing

Not measured. Reason: `agent-device record` was not started in this pass (request budget). A one-chapter Kiutaku download finished between two screenshots 4 s apart; that is not a timing measurement and must not be quoted as one.

## 10. Requirements for Youshiki

1. The detail nav holds one round download control that opens a menu with the 6 scopes and the queue.
2. Each chapter row has a trailing download control with three states: idle arrow, progress ring, downloaded check.
3. The progress state shows a percentage in the accessibility label.
4. The first download shows a one-time background-download card with Cancel and Learn more, and Cancel must not block the download.
5. The queue lists pending items only. Completed items appear under "Recently Downloaded".
6. The queue shows a dismissible background-download banner, a "Recently Downloaded" row, a Resume pill and a "Concurrent downloads: N" pill.
7. Download settings holds Concurrent downloads, Background Download and Delete download after reading.
8. The Downloaded list groups by title and offers a trash action with a "Remove download?" confirm.
9. Both empty states use a distinct face and a short sentence.

## 11. Evidence

`24-downloads-empty.png` (scope menu), `25-download-queue.png` (empty queue), `26-download-settings.png`, `92-download-progress-1.png` (first-run card), `93-download-progress-2.png` (card copy), `94-state.txt` (Cancel / Learn more refs), `95-download-started.png` (15 % ring), `96-download-done.png` (check state), `97-downloads-with-item.png` (scope menu again), `98-downloads-list.png` (queue still empty), `99-recently-downloaded.png` (Downloaded list), `100-download-delete-confirm.png` (dialog), `101-download-removed.png` (empty).
Second visit: the queue was opened twice, once from the Kemono detail and once from the Kiutaku detail after the download; both showed the same empty queue, which is the finding above.
Not captured: Resume, Concurrent downloads pill, More on the queue, the two download sub-screens, a running-then-cancelled download.
