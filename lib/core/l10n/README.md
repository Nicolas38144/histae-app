# Localization

[Documentation](../../../README.md#documentation)

The [ARB catalogues](arb/) contain interface, validation and accessibility copy in French, English,
Spanish and Italian. French is the fallback and the template configured in
[l10n.yaml](../../../l10n.yaml). Keep personal biographies, answers and messages in their original
language.

## Editing copy

Update all four ARBs together. Define placeholders and their types in the French template. Use ICU
plural rules for count-dependent messages. After editing the catalogues, regenerate the tracked Dart
files and review the diff.

```bash
flutter gen-l10n
```

Widgets read `AppStrings.of(context).messages`. Use `AppStrings` for shared formatting and localize
typed errors at the UI boundary.

## Device and account preferences

The saved device choice, including system mode, takes precedence. Without one, the app reads
`GET /api/users/me/language` for the verified account and applies it as a fallback. Signing out clears
that account fallback. An explicit signed-in language choice changes the UI immediately and calls
`PATCH /api/users/me/language`. A failed save keeps the UI usable and surfaces the failure. Restoring a
choice or following the OS leaves the account value alone.

`LocaleController` provides `Accept-Language` for API requests, including multipart uploads, exports and
the event stream. A language change invalidates localized reads and pagination while retaining open
routes and drafts. Replayable writes preserve their original language when the request requires it. A
push device can have its own language override. A null device override follows the account. Store prices
and native dialogs follow their platform settings.

## Legal documents

Consent checks compare the publication version, URL and `document_language`. A difference invalidates
unsaved selections, even if the version string is unchanged. `accepted_document_language` records the
language of a historical acceptance. Changing languages alone never changes consent. A failure to load
documents leaves the session available for recovery.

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
