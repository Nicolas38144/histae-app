# Android release signing

[Documentation](../README.md#documentation) · [Build and publish](release.md)

The Play bundle is signed with the app's upload key. Google Play uses the app-signing key to sign the
APKs delivered to users. Use the upload key associated with the existing Play listing, and keep it
available for future releases.
[Android signing guide](https://developer.android.com/studio/publish/app-signing)

## Local signing

Create the ignored file `android/key.properties` from your private signing records. The values below are
placeholders.

```properties
storeFile=C:/path/to/upload-keystore.jks
storePassword=REPLACE_WITH_KEYSTORE_PASSWORD
keyAlias=REPLACE_WITH_KEY_ALIAS
keyPassword=REPLACE_WITH_KEY_PASSWORD
storeType=JKS
```

`storeFile` may be absolute or relative to `android/`. On Windows, forward slashes work in Java property
files. `storeType` defaults to `JKS`. Release builds fail when the required signing values are missing.
Keep the properties file, private keystore and passwords away from Git, build artifacts and the bundled
`.env`.

Keep an encrypted backup of the keystore and its recovery details. On a replacement machine, restore the
key, update `storeFile` and compare the bundle's certificate fingerprint with the upload certificate in
Play Console. If the upload key is lost, use Play Console's upload key reset procedure before sending
another bundle.

## Build and verify

After setting the version and environment in the [release guide](release.md#prepare-the-release), run:

```bash
flutter build appbundle --release
```

Use the AAB at `build/app/outputs/bundle/release/app-release.aab`. With JDK tools on your PATH, verify
the signature and read its certificate:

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

On the optimized release, verify launch from a stopped process and an upgrade over existing app data.
[The R8 rules](../android/app/proguard-rules.pro) retain the Room constructor WorkManager needs during
startup. Check cold launch if release startup fails before Flutter renders. See
[store update verification](release.md#store-update-gate) for the Play track setup.
