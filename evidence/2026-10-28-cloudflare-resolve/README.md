# Cloudflare: the Mihon resolve path

Date 2026-10-28. The iPhone 11 runs the build with the new engine jar.

## What Mihon does

Mihon does not solve a Cloudflare check itself. Its `CloudflareInterceptor` sees the challenge,
opens the site in a WebView, waits for the check to pass, takes `cf_clearance` from the WebView
cookie store, writes it into the source client's jar, and retries the request.

## What the app does now

1. `CloudflareInterceptor` throws `CloudflareChallengeException`. The message is the blocked page.
2. The engine error string starts with the class name, so `YKCloudflareChallenge.pageURL` gets the page.
3. `YKCloudflare.offer` shows an alert: what the check is, and the two choices.
4. "Open page" shows `YKSourceWebViewController` in `sharesCookies` mode at that page.
5. The page's challenge cookies go to `Engine.putCookie`, which uses the store's `addAll` path and
   reports `stored`. The alert says so when no cookie came back.
6. The caller retries: the detail fetch or the first page of the listing.

The app injects no script, runs no solver and sends no forged header. It shares the cookie the
check set, after the user asks for it.

## Checks

- `engine-check.txt`: a loopback server answers one page normally and one with HTTP 503,
  `Server: cloudflare` and `cf-mitigated: challenge`. The check proves the pass-through, the typed
  error with its status and page, and a cookie round trip through the engine jar.
- `message-check.txt`: the parse for the plain message, the message inside a cause chain, and three
  cases that must give no page.
- `source-loads-after-jar-swap.png`: Weeb Central answers after the new jar.

Command:
```
javac -cp Java/YoushikiEngine.jar -d /tmp/youshiki-java-checks tests/EngineCloudflareCheck.java
java -cp /tmp/youshiki-java-checks:Java/YoushikiEngine.jar app.youshiki.EngineCloudflareCheck
swiftc -O Youshiki/Policy/YoushikiPolicy.swift Youshiki/Engine/EngineClient.swift \
       tests/CloudflareMessageCheck.swift -o /tmp/cloudflare-message-check && /tmp/cloudflare-message-check
```

## Open

- No installed source answers with a challenge now, so the alert and the WebView step have no
  device run yet. Clear cookies and a source that challenges is the trigger to repeat the check.
- `Clear cookies` used the store's `removeAll` return value, which is false even when it clears.
  It now counts the cookies before the clear.
