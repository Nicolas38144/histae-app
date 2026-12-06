# Histae mobile app

Histae is a Flutter app for Android and iOS. People discover one another through written profiles and
conversations, with photos shared by mutual agreement. The interface is available in French, English,
Spanish and Italian.

## Getting started

Install Flutter on the stable channel. The lockfile requires Flutter 3.47 or newer, and `pubspec.yaml`
requires Dart `^3.13.1`. Flutter 3.47.8 with its bundled Dart 3.13.7 meets both constraints. Use
Flutter's bundled Dart for the project commands.

- **Android** runs on API 24 and later with the current Flutter SDK. Install Android Studio or the
  Android command-line tools, JDK 17, Android SDK Platform 36 and platform tools. The project takes its
  compile SDK, target SDK and NDK version from Flutter. With Flutter 3.47.8, the compile and target
  levels are 36 and the NDK is `28.2.13676358`. The repository provides the Gradle wrapper. Accept the
  SDK licenses with `flutter doctor --android-licenses` if prompted by `flutter doctor`.
- **iOS** runs on iOS 15 and later. Build on macOS with Xcode and its command-line tools. Install a
  simulator runtime or configure signing for a physical device. The Runner project integrates Flutter
  plugins through Swift Package Manager.

After cloning the repository, create `.env` at its root. This file is ignored by Git and bundled into
the application. The minimum configuration is an API origin and the intended environment.

```dotenv
APP_ENV=production
API_BASE_URL=https://api.histae.com
```

This example connects to the live service. For local work, use a development API or staging with a test
account. See [environment and provider configuration](docs/configuration.md) for a local emulator
example and optional services.

From the repository root, run:

```bash
flutter doctor -v
flutter pub get
flutter devices
flutter run
```

If several devices are connected, select one with `flutter run -d <device-id>`. Use a device or emulator
with access to the configured API. Running the test suite also requires the root `.env` asset.

## Documentation

- [Configuration](docs/configuration.md) covers environments, support links, ads, push and purchases.
- [Architecture](ARCHITECTURE.md) explains where state, navigation and native integrations live. The
  [product flows](resume.md) describe what the user sees.
- [API integration](docs/api.md) covers requests, authentication, retries and environment compatibility.
- [Design system](DESIGN_SYSTEM.md) and [localization](lib/core/l10n/README.md) cover shared UI,
  typography, translations and request language.
- [Development](docs/development.md) covers analysis, tests, previews and maintenance.
- [Release](docs/release.md) covers versioning, store submissions and the update gate. See also
  [Android signing](docs/android-release.md) and [device validation](roadmap.md).

## License

The [source-access terms](LICENSE.md) apply to original Histae materials. The
[third-party notices](THIRD_PARTY_NOTICES.md) cover dependencies and bundled fonts.
