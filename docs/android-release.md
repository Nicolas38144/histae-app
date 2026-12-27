# Android release signing

Use the upload key for the existing Play listing to sign the bundle. Google Play signs the APKs it
delivers to users with the app-signing key. The two certificates serve different purposes when you
verify a bundle or configure a provider.
[Android signing guide](https://developer.android.com/studio/publish/app-signing)

Run the [release target check](release.md#check-the-build-target) before signing. After verifying
the bundle, test the Play-delivered build using the [device checklist](device-testing.md).
Keep signing material out of the bundled `.env`.

## Local signing

Create `android/key.properties` from your private signing records. Git ignores this file. Replace the
example path and values with your upload keystore settings.

```properties
storeFile=C:/path/to/upload-keystore.jks
storePassword=REPLACE_WITH_KEYSTORE_PASSWORD
keyAlias=REPLACE_WITH_KEY_ALIAS
keyPassword=REPLACE_WITH_KEY_PASSWORD
storeType=JKS
```

`storeFile` may be absolute or relative to `android/`. Forward slashes work on Windows. `storeType`
defaults to `JKS`. If Gradle reports missing signing values, check this file and the keystore path.
Keep the properties file, private keystore and passwords out of Git, build artifacts and `.env`.

Keep an encrypted backup of the keystore and its recovery details. On a replacement machine, restore the
key, update `storeFile` and compare the bundle's certificate fingerprint with the upload certificate in
Play Console. If the upload key is lost, use Play Console's upload key reset procedure before sending
another bundle.

## Build and verify

After [setting the version and environment](release.md#prepare-the-release), build the bundle.

```bash
flutter build appbundle --release
```

The AAB is at `build/app/outputs/bundle/release/app-release.aab`. With the JDK tools on your PATH,
verify its signature and inspect its certificate.

```bash
jarsigner -verify -verbose -certs build/app/outputs/bundle/release/app-release.aab
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
```

Compare the displayed SHA-256 with the registered upload certificate. If you have its public PEM file,
inspect it with `keytool -printcert -file upload_certificate.pem` from the directory containing it. Fix
any signature or digest verification failures before uploading.

## Play distribution

For a local device check, `flutter build apk --release` writes the APK under
`build/app/outputs/flutter-apk/`. Install over existing data only when the installed and candidate APKs
have the same signing certificate. To test an upgrade from a Play build, use a Play-distributed
candidate. Providers that identify installs from Play should be configured with the **Play app-signing**
certificate fingerprint.

Check a cold launch and an upgrade over existing app data. If the optimized build fails during
startup, inspect the native logs before looking at Flutter routes. The
[R8 rules](../android/app/proguard-rules.pro) retain the Room constructor that WorkManager needs before
Flutter renders. See [store update verification](release.md#store-update-gate) for the Play track setup.
