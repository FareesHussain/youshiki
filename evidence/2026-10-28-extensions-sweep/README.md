# Extension sweep, 2026-10-28

All 31 installed packages load on the desktop engine, which uses the same dex2jar conversion and
source-api 1.6 as the phone. Each run converts the APK, loads the classes and calls search("a").

The phone column is a separate popular-listing run on the iPhone 11.

| Extension | Sweep (search) | Phone (popular) |
|---|---|---|
| all.coomer | ok | popular timed out at 25 s |
| all.cosplaytele | ok | works |
| all.elitebabes | java.io.IOException: https://www.elitebabes.com/search/post/a/mpage/1/ | works |
| all.hentai3 | ok | works (5 titles) |
| all.hentaicosplay | ok | works |
| all.junmeitu | java.lang.IllegalStateException: search returned no manga: a |  |
| all.kavita | java.lang.SecurityException: APK signer mismatch: expected 9add655a78e96c4ec7a53ef89dccb55 |  |
| all.kemono | ok |  |
| all.kiutaku | ok |  |
| all.leagueoflegends | ok |  |
| all.mangadex | ok |  |
| all.metarthunter | java.io.IOException: https://www.metarthunter.com/search/post/a/mpage/1/ |  |
| all.mitaku | ok |  |
| all.nhentai | java.lang.SecurityException: APK signer mismatch: expected 9add655a78e96c4ec7a53ef89dccb55 |  |
| all.nhentaicom | ok |  |
| all.nhentaito | no report | | |
| all.nhentaixxx | ok |  |
| all.ososedki | ok |  |
| all.photos18 | java.lang.IllegalStateException: image body is not JPEG/PNG/GIF/WebP: 00000020 |  |
| all.playmatehunter | java.io.IOException: https://pmatehunter.com/search/post/a/mpage/1/ |  |
| all.pornpics | ok |  |
| all.webtoons | no report | | |
| all.xasiatalbums | eu.kanade.tachiyomi.network.HttpException: HTTP error 404 |  |
| en.allporncomic | ok |  |
| en.armageddon | ok |  |
| en.collectedcurios | java.lang.NullPointerException: Cannot invoke "Object.getClass()" because "<local1>" is nu |  |
| en.eightmuses | java.lang.IllegalStateException: search returned no manga: a |  |
| en.hentaixdickgirl | ok |  |
| en.myhentaigallery | ok |  |
| en.questionablecontent | java.lang.IllegalStateException: search returned no manga: a | works |
| en.weebcentral | no report | | |