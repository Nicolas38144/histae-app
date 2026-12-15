# Development and testing

## Local checks

[Mobile checks](../.github/workflows/mobile.yml) pins Flutter 3.47.8 with Dart 3.13.7 and JDK 17.
Use the same toolchain when reproducing a failure. A clean checkout uses
`flutter pub get --enforce-lockfile`. CI supplies a synthetic staging origin under `.invalid`,
checks the [release target](release.md#check-the-build-target), runs the tests including
[dependency checks](../test/architecture_test.dart) and builds a debug APK. It has read-only
repository permissions. It never signs a store release or deploys. See the
[review results](architecture-audit.md) for what was measured locally.


After [setting up the project](../README.md#getting-started), format the Dart files you changed with
`dart format` and run these from the root.

```bash
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze --fatal-infos --fatal-warnings
flutter test --coverage
```

The formatter targets source directories so it skips generated Android build trees. Flutter writes
line coverage to `coverage/lcov.info`. Compare runs with the same test selection and generated files.

Unit and widget tests use fake transports and platform adapters from `test/support/`. They exercise
controllers, storage and HTTP behavior as well as screens, forms and navigation. Device permissions,
store purchases and push delivery need [a device run](device-testing.md) with the corresponding
service enabled.

For a quick check while editing, pass file paths to `flutter test`.

| If you changed… | Start with… |
| --- | --- |
| Sign-in, session refresh or sign-out | [OTP](../test/otp_test.dart), [sessions](../test/session_test.dart), [privacy](../test/privacy_test.dart) |
| Support or privacy replies | [Casework recovery](../test/casework_recovery_test.dart) |
| Location or Feed eligibility | [Discovery location](../test/discovery_location_test.dart), [discovery](../test/discovery_test.dart) |
| Interrupted message sends | [Message recovery](../test/message_recovery_test.dart) |
| Photo delivery or loss of access | [Signed downloads](../test/signed_photo_loader_test.dart), [photo sharing](../test/photo_sharing_test.dart), [private cache](../test/private_photo_cache_test.dart), [cache lifecycle](../test/cache_lifecycle_regressions_test.dart) |
| Purchases or subscription routing | [Verification queue](../test/billing_test.dart), [subscription navigation](../test/billing_navigation_test.dart), [benefits](../test/benefits_navigation_test.dart) |
| Push preferences or store updates | [Notifications](../test/notification_preferences_test.dart), [store updates](../test/store_updates_test.dart) |

For translations, follow the [catalogue and native resource checks](../lib/core/l10n/README.md).

## Checks against an API

If the catalogue is empty or fails to load, use the same HTTPS test origin as the app. Replace the
example host below and make a read-only request to the public endpoint.

```bash
curl --fail --silent --show-error https://api.example.test/api/plans
```

Use `curl.exe` if PowerShell resolves `curl` to a different command. Check that the response is JSON
and includes `offers` and `plans`. If it loads but the app still rejects it, run
`flutter test test/catalog_test.dart` to check the client decoder against the fixtures.

## Visual previews

Use the preview tests to see changes with fictional data. Their output goes to `build/previews/`.
Generate the brand images first. A later run without `--update-goldens` compares with those local
images. Set `FLUTTER_ROOT` to your SDK path if a harness cannot find the SDK's Material Icons font.
For the photo demo, supply a fictional portrait available on your machine.

```bash
flutter test tool/preview_brand_test.dart --update-goldens
flutter test tool/preview_feed_test.dart --dart-define=FEED_PREVIEW_ACTION=like
flutter test tool/preview_photo_reveal_test.dart --dart-define=PHOTO_PREVIEW_LONG=true --dart-define=PHOTO_PREVIEW_PORTRAIT=/path/to/fictional-portrait.png
```

Feed also accepts `pass`. The photo reveal preview writes 15 fps frames and `recording.json`.
`PHOTO_PREVIEW_OUTPUT` changes the output directory. `PHOTO_PREVIEW_RECEIPTS_ONLY=true` limits the
capture to receipts. With FFmpeg installed, turn the default frames into an MP4.

```bash
ffmpeg -framerate 15 -i build/previews/photo-reveal/frames/%04d.png -vf "pad=ceil(iw/2)*2:ceil(ih/2)*2" -c:v libx264 -pix_fmt yuv420p -movflags +faststart build/previews/photo-reveal/demo.mp4
```

Review long translations, 200% text, keyboard insets and reduced motion where relevant. These harnesses
run at the widget layer, so device capture protections stay enabled.

## Maintenance

Keep `pubspec.lock` with dependency changes and review the resulting native plugin changes. After an SDK
upgrade, rerun `flutter doctor -v`, check analysis and tests, then build each affected platform. Check
[third-party notices](../THIRD_PARTY_NOTICES.md) against the packages and native artifacts you ship.

You can regenerate `build/`. Copy out any bundles or previews you want to keep before cleaning. If an
upgrade leaves stale artifacts, run `flutter clean`, then `flutter pub get` and rebuild. For signing
and store testing, use the [release guide](release.md).
