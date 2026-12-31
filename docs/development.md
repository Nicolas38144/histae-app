# Development and testing

Start with [local checks](#local-checks) for a single change. Use [device testing](device-testing.md) for OS and provider behavior.

## Mobile checks on GitHub

[Mobile checks](../.github/workflows/mobile.yml) runs on pushes to `main`, pull requests,
published GitHub releases and Mondays at 05:00 UTC. To check a branch manually, open
**Actions → Mobile checks → Run workflow**.

Three jobs run in parallel on Ubuntu with read-only repository access. Each checks for tracked client
configuration files and signing keys before setting up Flutter 3.50.4. All use
`flutter pub get --enforce-lockfile` and a temporary `.env` with `APP_ENV=staging` and
`API_BASE_URL=https://api.example.invalid`. The builds need no live API or signing secrets.

- **quality** checks formatting, strict analysis and generated translations. To refresh the
  translations, run `flutter gen-l10n` and `dart run tool/generate_native_localizations.dart`
  and commit the generated files. The job also checks locked packages for advisories and retractions.
- **tests** runs the full Flutter suite and saves the `coverage-lcov` artifact for seven days.
  Coverage from a failed test run may be incomplete.
- **android** uses Temurin 25, runs the [configuration test](release.md#check-the-build-target),
  builds a debug APK and checks its bundled settings. Download
  `android-staging-debug` from the run summary within three days. Its API address is unreachable.

The final **verify** check requires all three jobs to succeed. The workflow checks generated
iOS translations on Ubuntu. It does not build iOS or publish to a store.

[Dependabot](../.github/dependabot.yml) checks GitHub Actions, Dart packages and Android Gradle
dependencies weekly. It groups minor and patch updates by ecosystem.

Use the [device checklist](device-testing.md) to verify permissions, push delivery, purchases
and live API behavior. The [release guide](release.md) covers real configuration, signing,
distribution and testing through Play and TestFlight.

## Offline Android photo check

With a disposable Android emulator and an isolated checkout configured for local testing, run
`flutter build apk --release --no-pub --target-platform android-x64 -t tool/photo_compression_smoke.dart`
using test signing credentials. Install the resulting APK on an offline x86_64 emulator and launch it.
The entry point generates pixels locally, rotates and crops them, runs the native JPEG encoder and
decodes the result. Check the Flutter log for `HISTAE_PHOTO_OK 480x600` and the byte count.
The check has no interactive screen. Use the normal entry point for app builds.

Flutter 3.50.4 scans plugin build scripts for the legacy Kotlin declaration. The conditional fallback
in `flutter_image_compress_common` 1.1.1 matches that pattern. The Android root build checks whether
the plugin actually applies legacy Kotlin. Repeat the optimized smoke check on SDK or plugin changes.

## Local checks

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
| Markdown, digest verification and version matching | [Legal reader](../test/legal_content_test.dart), [choice controls](../test/consent_control_test.dart) |
| Consent evidence, conflicts or translation fallback | [Consent contracts](../test/consent_contract_test.dart), [registration](../test/registration_test.dart), [API language](../test/api_language_test.dart) |
| Blocked accounts and cursors | [Block pagination](../test/block_pagination_test.dart), [shared cache](../test/cache_lifecycle_regressions_test.dart) |
| Stream interruption or lost access | [Realtime](../test/realtime_test.dart), [matches](../test/matches_test.dart), [private profile](../test/match_profile_test.dart), [delivery recovery](../test/delivery_recovery_test.dart) |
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
