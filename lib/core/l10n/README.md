# Localization

Keep interface strings in the app and legal Markdown in the API. The
[consent reader](../../../docs/api.md#read-the-exact-text) uses the language returned for each
document. Translating an interface label does not publish an edition or record a decision.

## Editing copy

Edit the French, English, Spanish and Italian [ARB files](arb/) for interface text, validation and
accessibility labels. French is the fallback and the [generation template](../../../l10n.yaml).
Declare any placeholders and their types in `app_fr.arb`. Use ICU plural rules for count-dependent
messages. Regenerate the tracked Dart files from the repository root and review the diff.

```bash
flutter gen-l10n
```

Widgets read `AppStrings.of(context).messages`. `AppStrings` also provides shared formatting. Map typed
errors to localized text in the UI. Biographies, answers and messages stay in the language entered by
their author.

## Device and account preferences

If a language differs from the account setting, check the device preference first. It includes the
choice to follow the system and takes precedence. With no saved device choice, the app uses the
verified account's `GET /api/users/me/language` result as a fallback until sign-out. An explicit
signed-in choice updates the UI immediately and calls `PATCH /api/users/me/language`. If the save
fails, the app displays the failure and keeps the selected UI language. Restoring a choice or
following the system leaves the saved account language alone.

`LocaleController` provides `Accept-Language` for API requests, including multipart uploads, exports and
the event stream. A language change invalidates localized reads and pagination while retaining open
routes and drafts. Replayable writes preserve their original language when the request requires it. A
push device can have its own language override. A null device override follows the account. Store prices
and native dialogs follow their platform settings.

## Legal documents

Consent checks compare the publication version, URL, actual `document_language` and the date
when both responses supply it. A change invalidates the affected positive selection. The
translation can fall back independently for each document. The PUT uses the displayed
language. `accepted_document_language` records the saved translation. Changing languages
alone never changes consent. See the [consent contract](../../../docs/api.md#legal-documents-and-consent).

## Native resources

After changing permission text, privacy shield copy or notification category names, regenerate iOS
strings and Android notification channel resources.

```bash
dart run tool/generate_native_localizations.dart
flutter test test/localization_test.dart test/api_language_test.dart
```

Review the generated resources alongside the ARBs. Test first launch, language changes before sign-in
and the signed-in preference on a device. See
[visual previews](../../../docs/development.md#visual-previews) for long translations and text scaling.
