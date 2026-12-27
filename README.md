# Histae mobile app

Histae is a dating app for Android and iOS. People get to know each other through written profiles and
conversations. Photos become visible when both people agree to share them. The app supports French,
English, Spanish and Italian.

## Find the right guide

| Task | Start here |
| --- | --- |
| Run a local build | [Getting started](#getting-started) and [public settings](docs/configuration.md) |
| Follow a user journey | [Registration, discovery, chat, purchases and account controls](docs/product-flows.md) |
| Work on an API change | [HTTP, recovery and events](docs/api.md) and [legal documents and consent](docs/api.md#legal-documents-and-consent) |
| Change a screen | [Architecture](ARCHITECTURE.md), [design system](DESIGN_SYSTEM.md) and [translations](lib/core/l10n/README.md) |
| Check a build | [Automated checks](docs/development.md) and [device tests](docs/device-testing.md) |
| Distribute an update | [Release procedure](docs/release.md) and [Android signing](docs/android-release.md) |

The [mobile development guide](docs/README.md) connects these workflows and lists the checks
to run before testing against an API.

## Getting started

To match [CI](.github/workflows/mobile.yml), use Flutter 3.50.4 with its bundled Dart SDK. The locked packages require Dart
3.14 or later within the 3.x series.

- **Android** supports API 24 and later. CI uses JDK 25. Install Android SDK Command-line Tools,
  Platform-Tools and the SDK platform selected by Flutter. The [Android build](android/app/build.gradle.kts)
  uses `flutter.compileSdkVersion`. The minimum device API level and the compile SDK are separate settings.
  The project pins the Gradle distribution. If `flutter doctor` reports licenses to accept, run `flutter doctor --android-licenses`.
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

## First sign-in

Check `GET /health/ready` on the target API, then `GET /api/legal/documents` with the device language.
A healthy API can still have an incomplete catalogue. On a new database a superadmin must publish
the four consent documents before registration. A test account also needs a working OTP delivery path.
See the [integration checklist](docs/README.md#before-testing-with-a-server).

## License

The [source-access terms](LICENSE.md) apply to original Histae materials. The
[third-party notices](THIRD_PARTY_NOTICES.md) cover dependencies and bundled fonts.
