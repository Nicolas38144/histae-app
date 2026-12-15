# Histae mobile app

Histae is a dating app for Android and iOS. People get to know each other through written profiles and
conversations. Photos become visible when both people agree to share them. The app supports French,
English, Spanish and Italian.

## Getting started

Use Flutter 3.47 or later with Dart `^3.13.1`. Flutter 3.47.8 ships with Dart 3.13.7 and is a known
working combination. Use the Dart executable bundled with your Flutter SDK.

- **Android** supports API 24 and later with Flutter 3.47.8. Install JDK 17, Android SDK Platform 36 and
  platform tools through Android Studio or the Android command-line tools. The project pins the
  Gradle distribution. Flutter supplies missing wrapper files and selects the compile SDK, target SDK
  and NDK versions. If `flutter
  doctor` reports licenses to accept, run `flutter doctor --android-licenses`.
- **iOS** targets iOS 15 and later. Build on macOS with Xcode, its command-line tools and a simulator
  runtime. Select a signing team in Xcode to run on a physical device. Runner loads Flutter plugins
  through Swift Package Manager.

Create `.env` at the repository root. Flutter bundles this file in the app, so use public client
settings. This example assumes a development API listening on your computer at port 8080 and an
Android emulator.

```dotenv
APP_ENV=development
API_BASE_URL=http://10.0.2.2:8080
```

For an iOS simulator, physical phone or shared test API, set an origin that the device can reach.
Use a test account for sign-in and see [environment configuration](docs/configuration.md#api-origin)
for HTTP and HTTPS rules. The root `.env` is also needed when Flutter bundles test assets.

From the repository root, check your toolchain, install dependencies and start the app.

```bash
flutter doctor -v
flutter pub get
flutter devices
flutter run
```

If several devices are connected, pick one from `flutter devices` with `flutter run -d <device-id>`.
If the app opens on the service unavailable screen, check the root `.env` first, then relaunch it.

## Documentation

- **Get a feature running** with [environment and provider settings](docs/configuration.md) and the
  [product flows](docs/product-flows.md).
- **Change the app** using the [architecture](ARCHITECTURE.md), [API notes](docs/api.md),
  [design system](DESIGN_SYSTEM.md) and [translation guide](lib/core/l10n/README.md).
- **Check a change** with [tests and previews](docs/development.md).
- **Ship an update** with the [release guide](docs/release.md), [Android signing](docs/android-release.md)
  and [device tests](docs/device-testing.md).

## License

The [source-access terms](LICENSE.md) apply to original Histae materials. The
[third-party notices](THIRD_PARTY_NOTICES.md) cover dependencies and bundled fonts.
