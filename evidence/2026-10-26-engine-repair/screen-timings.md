# Screen timings — 27 Oct 2026

Device: iPhone 11, UDID `00008030-001524113E51402E`, iOS 26.2. Debug build of 27 Oct (build 17).

Method: the app prints `YK time <label> +<ms>ms` (`YKScreenTiming`). A mark sits in the touch
handler (the tab tap, the library cell selection, the detail's start action) and
`YKViewController.viewDidAppear` marks the screen. The delta is the app-side time from the touch
handler to the screen's appearance. The automation input latency is not in the number. A screen's
own data (covers, source list, page pixels) loads after the appearance; the Browse data time is
included below.

| Screen | From | To | ms |
|---|---|---:|---:|
| Library tab | tab tap | viewDidAppear | 62 |
| Updates tab | tab tap | viewDidAppear | 39 |
| History tab | tab tap | viewDidAppear | 33 |
| Browse tab | tab tap | viewDidAppear | 52 |
| Browse sources data | tab tap | source list ready | 359 |
| More tab | tab tap | viewDidAppear | 77 |
| Manga detail | cell selection | viewDidAppear | 564 |
| Reader | start action | viewDidAppear | 515 |

Reference: Tachimanga warm screen times on the same phone are 0.39–0.48 s. The tab root switches
are faster (33–77 ms). The detail and reader pushes are about 0.5 s. The reader's first page
pixels are not part of the 515 ms.

Raw console: `/tmp/console-timing2.log`, `/tmp/console-timing3.log` (the run of this date).
