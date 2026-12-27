# Environment and provider configuration

The root `.env` is bundled into the app. Put public client settings here. Keep signing keys, keystore
passwords, service account keys and APNs credentials in their private stores.

## Choose a target

| Target | Example API origin | Build |
| --- | --- | --- |
| Android emulator on the API host | `http://10.0.2.2:8080` | Debug, development |
| iOS simulator on the API host | `http://127.0.0.1:8080` | Debug, development |
| Physical phone | A reachable LAN gateway or a trusted HTTPS test origin | Check both API and storage connectivity |
| Production | `https://api.histae.com` | Verify the [release target](release.md#check-the-build-target) before signing |

The API and dashboard use different environment files. Never copy their contents here.
[AppConfig](../lib/core/config/app_config.dart) lists the accepted keys. For a minimal development
build, leave providers disabled until registration and consent work.

## API origin

Set `APP_ENV` to `development`, `staging` or `production`. Set `API_BASE_URL` to the scheme, host and
optional port. The app adds `/api` and the route. For a development API on port 8080 and an Android
emulator, use the following settings.

```dotenv
APP_ENV=development
API_BASE_URL=http://10.0.2.2:8080
```

On a phone, use an address the phone can reach over the network. On iOS, the debug target has a local
networking exception in App Transport Security. The app accepts HTTP only in debug with
`APP_ENV=development`. Use HTTPS for staging, production and distributed builds.

Release builds refuse to start a session with `APP_ENV=development`, even over HTTPS. Production
also rejects loopback addresses, `localhost` and its subdomains, and the Android emulator host
`10.0.2.2`. Check the actual domain before publishing. The app cannot tell whether a public HTTPS
hostname points to the intended deployment.

If the app opens on the service unavailable screen, check that `.env` is at the root and has one
`KEY=value` entry per line. Lines starting with `#` and quoted values are supported. Duplicate keys,
unknown keys and invalid origins fail validation. Stop and relaunch after editing the file so Flutter
and the native build pick up the changes.

## Signed photo URLs in development

If the API works on your device but photos fail to load, check the storage origin separately. The app
sends the signed URL with its original host, port, path and query. Both the API runtime and the test
device must be able to reach that address.

For local testing, a debug build with `APP_ENV=development` can accept one HTTP storage origin. Set
`PHOTO_STORAGE_ORIGIN` to the origin the API signs, such as `http://192.168.1.20:8335`. Use your
machine's actual LAN address or a hostname that both sides can resolve. The value is an origin, so
leave out credentials, resource paths, queries and fragments. HTTPS photos work without this setting.

The default API Compose setup signs with `http://storage.histae.localhost:8333` and binds RustFS to
loopback. A separate test device needs a reachable address. Keep RustFS on loopback and put a gateway
on the LAN. Configure the API's `OBJECT_STORAGE_ENDPOINT` to use that gateway, for example through a
local override loaded after `compose.dev.yaml`. The gateway forwards the original `Host` header, path
and query for signature verification. With Docker, a network alias and LAN DNS can resolve the same
hostname from the container and the device.

- **Android emulator.** `10.0.2.2` reaches the host loopback. For photos, it works only if the gateway
  answers there and the API signs that exact host and port.
  [Android Emulator networking](https://developer.android.com/studio/run/emulator-networking-address)
- **Physical phone.** Join the same network and allow the gateway port through the host firewall.
  On iOS, allow local network access if prompted. Use trusted HTTPS if the hostname falls outside the
  debug target's local networking exception.
  [Apple's local networking settings](https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity/nsallowslocalnetworking)

Open the storage origin from the device to check reachability. A response from the gateway, including
an HTTP error, confirms the network path. The app still needs a valid signed URL to download a photo.

## Support links

Set `SUPPORT_EMAIL` to let users open their mail app with a draft. Set `SUPPORT_WEBSITE_URL` to the
HTTPS origin used for the localized child-safety standards link. Both settings are optional.

## AdMob

Set the app ID for each platform on which ads are enabled. App IDs contain `~`.

```dotenv
ADMOB_ANDROID_APP_ID=
ADMOB_IOS_APP_ID=
```

Gradle and the iOS build phase configure the native SDK from these values. Both rewarded video and
sponsored Feed cards share SDK initialization and UMP consent. Rewarded video uses an API-issued intent
carrying the ad unit and verification data. Credits appear after the API confirms the reward. Sponsored
Feed cards use the unit and interval from the optional `native_ad` response field. The app skips the
slot when an ad cannot be shown.

Ad unit IDs contain `/` and come from the API. If an older `.env` still contains
`ADMOB_ANDROID_REWARDED_AD_UNIT` or `ADMOB_IOS_REWARDED_AD_UNIT`, remove those legacy entries.
`ADMOB_NATIVE_FEED_ENABLED`, `ADMOB_ANDROID_NATIVE_FEED_AD_UNIT` and `ADMOB_IOS_NATIVE_FEED_AD_UNIT`
are rejected as unknown keys. Use provider test units in a test environment and verify consent,
display and reward settlement on a device.

## Push

Enable push when Firebase is configured for the app on the target platform. Use the public options from
the Firebase app registration.

```dotenv
PUSH_ENABLED=false
FIREBASE_PROJECT_ID=
FIREBASE_MESSAGING_SENDER_ID=
FIREBASE_ANDROID_API_KEY=
FIREBASE_ANDROID_APP_ID=
FIREBASE_IOS_API_KEY=
FIREBASE_IOS_APP_ID=
FIREBASE_IOS_BUNDLE_ID=
```

When `PUSH_ENABLED=true`, supply the shared project and sender fields plus the complete set for each
platform being tested. The Android package is `com.histae.histae_app` and the iOS bundle ID is
`com.histae.histaeApp`. Dart configures Firebase using these options. Android also generates Firebase
resources at build time for delivery while the process is stopped.

On a signed iOS build, verify the Push Notifications capability, `aps-environment` entitlement and
provider configuration for APNs. The Runner declares the remote-notification background mode. Its
tracked entitlements file contains the Keychain group, so check the signed artifact before testing push.
Android 13 and later require runtime notification permission. See [device validation](device-testing.md) for
delivery and navigation checks.

## Purchases

`BILLING_ENABLED` defaults to `false`. Set it to `true` when Google Play or StoreKit products match the
IDs returned by `GET /api/billing/store-products` for the provider and the API can verify purchases.
Check an eligible Free account, a paid account and an account eligible for purchase restoration with
store test accounts before enabling it in production. Android providers that check a Play installation's
certificate need the [Play app-signing fingerprint](android-release.md#play-distribution).
