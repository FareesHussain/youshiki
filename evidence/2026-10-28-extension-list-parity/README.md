# Extensions tab against Mihon, 28 Oct 2026

Android: Realme RMX3081, `app.mihon`. iPhone 11, Debug build.

## Mihon, Extensions tab

- Search field at the top, then `Sources | Extensions | Migrate`.
- `Installed` header, then one row per extension:
  - the extension's own icon (48 pt, rounded)
  - name, store name (`Keiyoushi`)
  - `Language • version` and an `18+` badge when the source is flagged
  - a gear at the trailing edge

## Youshiki, Extensions tab

Same structure: search field with a refresh button, `INSTALLED` header, and one row per extension
with the real icon, name, `Keiyoushi`, `Language · version`, `18+` and a `Trusted` badge, a gear and
a chevron.

Two extras, both deliberate: the `Trusted` badge (Mihon asks for trust in a dialog and does not keep
a badge) and the chevron. The tab also carries the update count as a badge.

Captures: `mihon-extensions-android.png`, `youshiki-extensions-ios.png`.

## Why this check mattered

The 26 Oct capture showed a placeholder puzzle icon. The icon catalog fills from the extension store
listings, so a store refresh is what turns the placeholders into real icons. With 31 extensions and
the Keiyoushi store loaded, every row now carries its real icon.
