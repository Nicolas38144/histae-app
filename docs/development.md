# Development and testing

[Documentation](../README.md#documentation) · [Architecture](../ARCHITECTURE.md)

## Local checks

With the [project set up](../README.md#getting-started), run these from the repository root:

```bash
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze
flutter test
```

Unit tests cover parsing, controllers, the HTTP client, storage and retries. Widget tests exercise
routes, forms, layout and behavior across features. Both run locally with fake transports and platform
adapters from `test/support/`. The repository has no Flutter `integration_test/` suite for live devices
or providers.

[Discovery location tests](../test/discovery_location_test.dart) exercise the HTTP contract and Feed
with a simulated location service and controllable time. They cover discovery between freshness and
expiry, foreground return, rate limits, consent changes, account switching and distance labels.

For a focused run, pass one or more files to `flutter test`. Useful starting points are
[session and OTP](../test/session_test.dart), [HTTP failures](../test/api_client_test.dart),
[discovery](../test/discovery_test.dart), [message recovery](../test/message_recovery_test.dart),
[private photos](../test/photo_sharing_test.dart),
[notification preferences](../test/notification_preferences_test.dart) and
[store updates](../test/store_updates_test.dart).
[Cache lifecycle regressions](../test/cache_lifecycle_regressions_test.dart) exercise multiple features
and are useful when touching ownership or invalidation.

Match the checks to the change. For example, check a timed-out send followed by a restart before
changing message persistence, and revisit withdrawal and backgrounding before changing photo caching.
For localized changes, [regenerate and check the catalogues](../lib/core/l10n/README.md).

## Checks against an API

For a read-only smoke check, point the root `.env` at an HTTPS test environment and run:

```bash
dart run tool/check_catalog.dart
```

It fetches and decodes the public catalogue without signing in. The checker reads the config in
non-debug mode, so it requires HTTPS. For flows beyond the catalogue, run the app on a device with test
accounts and verify the corresponding API and provider behavior. The
[release verification list](../roadmap.md) covers provider and operating-system cases.

## Visual previews

The `tool/preview_*_test.dart` harnesses render Flutter widgets with fictional data. Some export images
or frames to `build/previews/`. [The branding harness](../tool/preview_brand_test.dart) uses golden
images. Generate them with `--update-goldens` and omit the flag to compare against reviewed reference
images. Set `FLUTTER_ROOT` to the SDK path if the harness needs to locate the SDK's Material Icons font.

```bash
flutter test tool/preview_brand_test.dart --update-goldens
flutter test tool/preview_feed_test.dart --dart-define=FEED_PREVIEW_ACTION=like
flutter test tool/preview_photo_reveal_test.dart --dart-define=PHOTO_PREVIEW_LONG=true
```

Feed also accepts `pass`. The photo reveal preview writes 15 fps frames and a `recording.json`.
`PHOTO_PREVIEW_PORTRAIT` overrides the fictional portrait, `PHOTO_PREVIEW_OUTPUT` changes the output
directory and `PHOTO_PREVIEW_RECEIPTS_ONLY=true` limits the capture to receipts. With FFmpeg installed,
turn the default frames into an MP4:

```bash
ffmpeg -framerate 15 -i build/previews/photo-reveal/frames/%04d.png -vf "pad=ceil(iw/2)*2:ceil(ih/2)*2" -c:v libx264 -pix_fmt yuv420p -movflags +faststart build/previews/photo-reveal/demo.mp4
```

Review long translations, 200% text, keyboard insets and reduced motion where relevant. These harnesses
run at the widget layer, so device capture protections stay enabled.

## Maintenance

Keep `pubspec.lock` with dependency changes and review the resulting native plugin changes. After an SDK
upgrade, rerun `flutter doctor -v`, check analysis and tests, then build each affected platform. Check
[third-party notices](../THIRD_PARTY_NOTICES.md) against the packages and native artifacts you ship.

The `build/` directory contains generated output. Save any bundles or previews you want to keep before
cleaning it. If cached artifacts become stale after an upgrade, run `flutter clean` followed by
`flutter pub get` and rebuild. Keep `.env` and signing material outside generated build output. For
signing and store testing, follow the [release guide](release.md).
