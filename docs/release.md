# Build and publish

[Documentation](../README.md#documentation)

## Prepare the release

Set the release environment in the root `.env` and check the [provider configuration](configuration.md).
Update `version: name+number` in `pubspec.yaml`. Flutter also accepts `--build-name` and
`--build-number` when building. The number becomes Android's version code and iOS's build number. Choose
a higher build number for a new upload and keep the user-facing version aligned with the store listing.

Run the [local checks](development.md#local-checks) and exercise changed flows with test accounts on
both platforms. Review the intended API environment, store metadata, release notes, privacy disclosures,
account deletion link and any reviewer access instructions before submitting. Use the actual SDKs and
behavior of the candidate build when completing the Play Data safety and App Store privacy forms. See
[device validation](../roadmap.md).

## Android

For a local debug build:

```bash
flutter build apk --debug
```

For an optimized device check use `flutter build apk --release` with the
[release signing configuration](android-release.md). Use `flutter build appbundle --release` for the
Play upload. The Android guide explains certificate verification and testing with a Play-installed
build.

Upload the signed bundle to the intended Play Console testing track. Verify install and upgrade from the
track with an eligible account before promoting the release. Test purchases and Play update behavior
there when applicable. Submit or roll out in Play Console once the release is ready.

## iOS

On macOS, run `flutter pub get`. Open `ios/Runner.xcworkspace` in Xcode and choose the signing team for
Runner. Use `com.histae.histaeApp` for the existing app record. Ensure the distribution signing
identity, provisioning and any enabled capabilities match that record. Runner's scheme prepares the
Swift package for Flutter plugins. For push, check the signed entitlement and APNs configuration as
described in [Configuration](configuration.md#push).

```bash
flutter build ipa --release
```

Flutter places the archive in `build/ios/archive/` and the exported IPA in `build/ios/ipa/`. If the
export needs different distribution settings, export the archive from Xcode Organizer with the intended
signing configuration.

Upload from Xcode Organizer or use Transporter with the exported IPA. After processing in App Store
Connect, distribute the build through TestFlight and test launch, session restoration, permissions,
notifications and enabled purchases. Select the reviewed build for the App Store version, complete the
metadata and submit it for review. Check Apple's current tool requirements when preparing the upload.
[Flutter iOS deployment](https://docs.flutter.dev/deployment/ios) ·
[App Store Connect upload requirements](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/)

## Store update gate

Release builds check for updates at launch, on foreground return and after roughly 15 minutes in the
foreground. A confirmed update covers navigation with a store action while keeping routes and drafts
mounted. A failed check leaves the previous decision in place. The decision is held in memory.

- **Android** uses Play In-App Updates. Test with an older Play-installed build that contains the gate
  and a higher version code available to the same account, track and device. An update already in
  progress also counts.
- **iOS** looks up the listing in the account's App Store storefront and compares the published numeric
  version and minimum OS version with the running build. It requires a production receipt. TestFlight
  and simulator runs skip this check.

Check opening the store, returning to the app, loss of connectivity and a build without an available
update. Test update policy in Dart with `flutter test test/store_updates_test.dart`. Store availability
requires the distribution checks above.
