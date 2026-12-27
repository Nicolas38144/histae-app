# Build and publish

## Decide what to ship

A change to the text of an existing legal document is published through the dashboard.
Check the [device behavior](device-testing.md#check-a-legal-publication) after publication.
Changes to the client, bundled settings, SDKs or consent model follow the build procedure below.

## Prepare the release

Set the target API in the root `.env` and review the [provider settings](configuration.md) for that
environment. Update `version: name+number` in `pubspec.yaml`. Use a higher build number for each
store upload. Flutter uses it as the Android version code and iOS build number. You can also pass
`--build-name` and `--build-number` to the build command.

Review [Mobile checks](development.md#mobile-checks-on-github) for the candidate commit.
Confirm that **verify** passed and the workflow uploaded the staging debug APK and coverage
report. CI builds Android only. For an iOS release, [build on macOS](#ios). Repeat the target check
below with the intended settings, verify signing and use the store builds for distribution tests.

Run the [local checks](development.md#local-checks) and [test the candidate on a device](device-testing.md)
with the services enabled for release. Before sending it for review, check the store version, release
notes, [account data page](https://www.histae.com/fr/account/data/) and any reviewer access instructions.
Open the public page while signed out before checking the authenticated removal flow with a test account. Use the SDKs and behavior of the candidate
build when completing Play Data safety and App Store privacy forms.

## Check the build target

Before signing, compare the local public settings against the release target approved for this
build. Supply the expected values independently of the bundled file. The following example is
for staging, with billing, push and ads disabled. Replace the example origin with the intended
scheme, host and optional port, without a trailing slash.

```bash
flutter test tool/check_release_config_test.dart --dart-define=EXPECTED_ENV=staging --dart-define=EXPECTED_API_ORIGIN=https://api.example.invalid
```

For production, set `EXPECTED_ENV=production`. Add `--dart-define=EXPECTED_BILLING=true` for native
purchases. When push is enabled, supply `EXPECTED_FIREBASE_PROJECT` and the public
`EXPECTED_FIREBASE_ANDROID_APP_ID` and/or `EXPECTED_FIREBASE_IOS_APP_ID` for the configured
platforms. The iOS check compares the Firebase bundle setting against the Runner project. Supply `EXPECTED_ADMOB_ANDROID`
and `EXPECTED_ADMOB_IOS` for configured public application IDs. Use one `--dart-define=KEY=value`
per setting. The check fails on mismatches without printing configuration values. It cannot verify
ownership of a public host, native app registration or the live product catalog. Verify those in the
target consoles and on devices. Keep signing and publishing outside the validation workflow.

## Android

Build an APK to install a debug build locally.

```bash
flutter build apk --debug
```

For an optimized device build, set up [release signing](android-release.md) and run `flutter build apk
--release`. For a Play upload, build and verify the [signed app bundle](android-release.md#build-and-verify).

Upload the signed bundle to your Play Console testing track. Install it from Play with an eligible
account, then check an upgrade. Run purchase and in-app update checks there if those features are part
of the release. Promote the tested bundle when the release is ready.

## iOS

On macOS, run `flutter pub get`, open `ios/Runner.xcworkspace` in Xcode and choose the signing team for
Runner. The existing app record uses `com.histae.histaeApp`. Match its distribution identity,
provisioning and capabilities. Runner's scheme prepares the Swift package for Flutter plugins. If
push is enabled, check the [signed entitlement and APNs setup](configuration.md#push).

```bash
flutter build ipa --release
```

Flutter places the archive in `build/ios/archive/` and the exported IPA in `build/ios/ipa/`. If the
export needs different distribution settings, export the archive from Xcode Organizer with the intended
signing configuration.

Upload from Xcode Organizer or use Transporter with the IPA. Once App Store Connect processes the
build, distribute it through TestFlight and verify launch, session restoration, permissions and any
enabled push or purchase flows. Select the tested build for the App Store version and submit it with
the release metadata.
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
