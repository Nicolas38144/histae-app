# Mobile development guide

Use the [quick start](../README.md#getting-started) for the first build. Commands in this guide
run from `histae-app`. In `histae-api-rust`, see `docs/api/http-contract.md` for the HTTP contract
and the French and English Postman collections in `postman/postman_collection_fr.json` and
`postman/postman_collection_en.json` for request examples. The [mobile contract](api.md) describes
the decisions the client makes with those responses.

## Before testing with a server

| Check | Expected result | If it fails |
| --- | --- | --- |
| Public settings | The bundled `.env` selects the intended environment and API | Check the [origin rules](configuration.md#api-origin) and restart the app |
| Registration | Four distinct consent types arrive before the first SMS | Check publication in the dashboard and the [consent contract](api.md#legal-documents-and-consent) |
| Text reader | An archived edition opens in the returned language | Compare slug, edition and digest. Retry the same edition |
| Photos | The device reaches the signed origin as issued | Check [storage routing](configuration.md#signed-photo-urls-in-development) separately from the API |
| Store products | The native store and API agree on the available products | Check [purchases](configuration.md#purchases) and the account used for testing |
| Push and ads | Each enabled provider uses the intended app identity | Check [Firebase](configuration.md#push) and [AdMob](configuration.md#admob) on a device |

## What changes require a build?

- Publishing a new edition of an existing document updates the API. Reopen the reader or reload
  the consent state. An already displayed edition stays pinned to its original evidence.
- A new consent type changes the four-type parser. Coordinate it with the API and test the
  [registration flow](product-flows.md#registration-and-consent) before enabling it.
- Changing a bundled setting, native permission or translation requires a new build.
  Use the [target check](release.md#check-the-build-target) before signing.

## Working on a feature

Start with the [user journey](product-flows.md), then follow the [state owner](../ARCHITECTURE.md#who-owns-what)
to the repository or platform adapter. Check the [design system](../DESIGN_SYSTEM.md) and
[localization guide](../lib/core/l10n/README.md) when changing visible text. Select the corresponding
[local tests](development.md#local-checks), then run the [device scenarios](device-testing.md)
that depend on real permissions, purchase accounts or network behavior.
