# Environment and provider configuration

Start with the root `.env` shown in the [README](../README.md#getting-started). Flutter bundles it as an
asset, and the native build reads some of its values. Keep it limited to public client settings. Place
keystore passwords, Apple signing material, service account keys and APNs credentials in their
respective private stores.

## API origin

`APP_ENV` accepts `development`, `staging` and `production`. `API_BASE_URL` is an origin such as
`https://api.histae.com`. The app supplies `/api` and the remaining request path. Keep credentials,
paths beyond `/`, query parameters and fragments out of the origin.

For an API listening on the development machine at port 8080, an Android emulator can use:

```dotenv
APP_ENV=development
API_BASE_URL=http://10.0.2.2:8080
```

A physical device needs an address it can reach over the network. The iOS debug target allows local
networking through App Transport Security. Prefer HTTPS when testing an environment shared with other
developers. The client permits HTTP only when both the build is debug and `APP_ENV=development`. Invalid
configuration opens the service-unavailable screen.

Use one `KEY=value` per line. The parser accepts lines starting with `#` and quoted values. It rejects
unknown and duplicate keys and treats values literally. Stop and relaunch the app after editing the file
so Flutter and the native build pick up the changes.

## Signed photo URLs in development

Photos use HTTPS. A debug build with `APP_ENV=development` can also download HTTP photos from a
single storage origin configured in `.env`. Set `PHOTO_STORAGE_ORIGIN` to the scheme, host and port
used by the signed URLs. The value has no path beyond `/`, credentials, query or fragment.

```dotenv
APP_ENV=development
API_BASE_URL=http://10.0.2.2:8080
PHOTO_STORAGE_ORIGIN=http://192.168.1.20:8335
```

The app sends each signed URL with its original host, port, path and query. The storage endpoint
used to sign the URL (`OBJECT_STORAGE_ENDPOINT` in the Histae API) must be reachable from the API
runtime and from the device. For example, use the development machine’s LAN address instead of the
sample IP, or use a hostname that resolves to the gateway from both networks. With Docker, you can
use a network alias on the API side and a LAN DNS entry for the same hostname on the device side.

The API's default `compose.dev.yaml` sets `OBJECT_STORAGE_ENDPOINT` to
`http://storage.histae.localhost:8333` and publishes RustFS on the host's loopback interface.
For a physical device, keep RustFS on loopback and expose a gateway on a LAN port such as `8335`.
The gateway must forward the original `Host` header, path and query for signature verification.
Load a local Compose override after `compose.dev.yaml` to set the API container's
`OBJECT_STORAGE_ENDPOINT` to the gateway. For HTTP, set `PHOTO_STORAGE_ORIGIN` in the app to that
same origin.

- The Android emulator can reach the development machine’s loopback at `10.0.2.2`. Use it for
  photos only if the storage gateway answers at that address and the signer emits URLs with that
  host and port. See [Android Emulator networking](https://developer.android.com/studio/run/emulator-networking-address).
- On a phone, use the machine’s LAN address or a hostname the phone can resolve. Connect to the same
  network, expose the gateway on the LAN interface and allow its port through the host firewall.
  On iOS, allow local network access if prompted. If the hostname falls outside the debug target’s
  local networking exception, use HTTPS with a certificate the device trusts. See
  [Apple’s local networking settings](https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity/nsallowslocalnetworking).

Verify connectivity from the device by opening the storage origin. An HTTP error from the gateway
is enough to verify reachability. Hostnames ending in `.localhost` normally point to the device itself.

## Support links

Set `SUPPORT_EMAIL` to enable opening a message in the installed mail app. The user sends the message
from there. `SUPPORT_WEBSITE_URL` is an optional HTTPS origin used to construct the localized
child-safety standards link. In-app safety guidance is available on its own.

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

Ad unit IDs contain `/` and arrive from the API. The parser tolerates valid legacy
`ADMOB_ANDROID_REWARDED_AD_UNIT` and `ADMOB_IOS_REWARDED_AD_UNIT` values during upgrades, so those
entries can be removed from the mobile `.env`. The parser rejects `ADMOB_NATIVE_FEED_ENABLED`,
`ADMOB_ANDROID_NATIVE_FEED_AD_UNIT` and `ADMOB_IOS_NATIVE_FEED_AD_UNIT` as unknown keys. Use provider
test units in a test environment and confirm consent, display and reward settlement on a device.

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
Android 13 and later require runtime notification permission. See [device validation](../roadmap.md) for
delivery and navigation checks.

## Purchases

`BILLING_ENABLED` defaults to `false`. Set it to `true` when Google Play or StoreKit products match the
IDs returned by `GET /api/billing/store-products` for the provider and the API can verify purchases.
Check an eligible Free account, a paid account and an account eligible for purchase restoration with
store test accounts before enabling it in production. Android providers that check a Play installation's
certificate need the [Play app-signing fingerprint](android-release.md#play-distribution).
