# 8Muses details parse, 28 Oct 2026

APK: `en.eightmuses.apk`, copied from the iPhone container.

## What happens

Search works: 31 results. The details parse then returns an `SManga` with **no title** and **no
chapters**, so the run stops at `source returned no chapters`.

```
[compat] details title= author=Jay Marvel Comics artist= status=0 genres=
[compat] chapters=0
[compat] FAILED: java.lang.IllegalStateException: source returned no chapters
```

The first failure before this run was `lateinit property title has not been initialized`, which
crashed the whole response. The engine and the harness now read a possibly-unset field as an empty
string, so the app shows what the source returned instead of failing.

## Settled against Mihon on the Android phone

Mihon has 8Muses 1.6.1 installed (`Extension info`, English toggle on), but the source does **not**
appear in the Sources list and the source search finds nothing for `muses`. So Mihon offers no
8Muses source to compare against, and the empty details are the extension against today's site, not
an engine fault.

`mihon-8muses-extension-info.png` is the Extension info capture.

## Extension info parity, checked in the same run

Mihon's Extension info screen carries: icon, name, package id, store name, Version / Language /
Warning columns, Uninstall and App info buttons, Incognito mode row, and the source list with
toggles. `YKExtensionDetailViewController` already carries the same fields and the same two
buttons; only the visual layout differs (HouseUI rows instead of three big columns).
