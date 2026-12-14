# Coomer through the desktop gate, 28 Oct 2026

APK: `all.coomer.apk`, copied from the iPhone container.

## Result

Search, details and the page list work. The run stops at the first page image:

```
[compat] FAILED: java.io.IOException: Connect timed out
  at eu.kanade.tachiyomi.source.online.HttpSource.getImage
Caused by: java.net.SocketTimeoutException: Connect timed out
```

The image host did not answer the TCP connect within 30 s. The page URLs are correct
(`coomer.st/data/...`), so this is the CDN and not the extension or the engine.

## Trusted-host check, 3Hentai and Coomer

A thread dump during a Coomer run showed the main thread waiting in
`okhttp3.internal.http2.Http2Stream.waitForIo`, which looked like the stall the iPhone trace showed
for `latest` on 3Hentai and Coomer. The same run then completed the page list, so that wait was
normal blocking I/O. A forced HTTP/1.1-only client was tried and reverted: no evidence it fixes
anything, and it would cost HTTP/2 for every extension.

## Open

The iPhone trace shows `start latest` for 3Hentai and Coomer with no outcome line. The engine trace
now writes `failed <method> <message>`, so the next occurrence carries the reason. Cause not proven.
