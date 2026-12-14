# MangaDex 1.6.0 through the engine, 28 Oct 2026

Device: iPhone 11, UDID 00008030-001524113E51402E. Build: Debug, team JVVUN7BSSF.
Extension: MangaDex 1.6.0, Keiyoushi signer, trust explicit, package `eu.kanade.tachiyomi.extension.all.mangadex`.

## Defects found and fixed in this run

1. `android.widget.EditText` did not extend `android.widget.TextView`.
   MangaDex passes an `EditText` where `TextView` is declared, so the verifier rejected the
   class and every source preference screen failed with
   `VerifyError: Bad type on operand stack ... m1.onBindEditText(Landroid/widget/EditText;)V`.
   Fix: `EditText extends TextView`.
2. The bundled android stubs threw `RuntimeException("Stub!")` from `TextView.setText`.
   After fix 1 the preference model failed with `RuntimeException: Stub!`.
   Fix: `engine/src/main/java/android/widget/TextView.java` stores text, hint, filters, size,
   typeface, colour and enabled state.
3. `YKGlobalSearchViewController` labelled a manga search across sources "Search sources".
   Fix: placeholder "Search all sources", accessibility label "Search manga in all sources".
4. A source row in the extension detail sheet did nothing. Mihon opens the source.
   Fix: `didSelectRowAt` pushes `YKSourceSearchViewController`; the gear keeps source settings.

## Device flow (AX text)

- Extensions tab shows `Extensions · 31`
- Extension filter finds `MangaDex · Keiyoushi · All · 1.6.0 · Trusted`
- Source list renders with no error cell: `Afrikaans · mangadex.org`, `shqip · Albanian · ...`
- Extension detail opens the source: `Popular` / `Latest` / `Filter`
- `Latest` returns: `Little Yuu-kun and Big Kana-chan`
- Details: `1 chapter`, row `Ch.1 - Kapitulli 1`
- Reader: `Page 1 / 3`, page image present

## Checks

- `./scripts/check-widget-stubs.sh` -> `[check] PASS: 10 widget stub checks`
- `ui-lint` -> exit 0
- `pages/` holds the safe screens of the flow.
