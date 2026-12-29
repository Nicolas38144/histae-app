# Device and release validation

Run these checks on the release candidate and its target API. Start with the scenarios touched by the
change, then cover the platform services enabled in the build. Record the build number, API
environment, device, OS version and result so another developer can repeat the check.

[Build the candidate](release.md) or [run the local checks](development.md#local-checks).

## Checks on devices

- **iOS:** Build and sign on macOS, then check cold launch, Keychain session restoration, picker
  cancellation, location permission/settings, data-export sharing, app-switcher and recording masks, and
  enabled APNs and StoreKit flows. Start and stop recording and screen sharing separately.
  Check that returning to the foreground reveals content only after capture stops.
  Verify the [store update gate](release.md#store-update-gate)
  with a production receipt.
- **Android:** Check an upgrade and cold launch of the optimized release. Check screenshot/recording
  protection and Recents masking. Exercise location permission, the native location-services prompt and
  the cancelled or interrupted picker. Test notification permission on Android 13 and later, channel
  settings and background and stopped-process delivery.
- **Discovery area:** On both platforms, test a fix with approximate permission, foreground return
  before and after the area deadline, and a rejected location update while the previous area is valid.
  Confirm that active conversations remain usable when the Feed needs a location update.
- **Ads and purchases:** With Free and Premium test accounts, check a sponsored card, skip, no
  inventory, declined consent and continued Feed navigation. Verify reward settlement, store purchase
  and owner-bound restoration on each enabled provider.
- **Notifications and messaging:** Check device opt-out, discreet copy, mute expiry and authorized tap
  destinations across accounts and devices. Test lost responses and process termination during a send,
  plus recovery after changing networks.
- **Layout:** Check narrow screens, large text, insets, keyboard and reduced motion. Verify portrait
  behavior and the scrollable content under the bottom bar on representative devices.

## Privacy and API compatibility

Run on Android and iOS with isolated accounts, synthetic media, simulated OTP and the
store test environment. Use a staging relay or test transport for dropped responses.

1. Change one legal edition between preflight and a multi-choice PUT after OTP. Expect
   HTTP 409 `legal_document_version_conflict`. Read the account again and verify that
   none of the choices were saved. Check that the affected choice resets, the draft
   survives and no second SMS or automatic PUT occurs. Switch
   language during a save, check fallback per document and withdraw an outdated grant.
2. Load 101 blocks in groups of 50, 50 and 1. Fail page two, retry, then unblock or refresh
   while a page is delayed. Switch accounts before releasing an old response.
3. Open a shared photo, disconnect, revoke on the second device, then resume and reconnect.
   Delay an earlier download and verify that no image returns in the list, chat or profile.
   End a conversation during reconnect and check that pending sends stop.
4. Simulate 429 and 503 with Retry-After, background the app and restore the network.
   Check for one stream, a fresh history and updated credits. Sign out during backoff.
   Check [pagination and missed deletions](api.md#synchronization-limits) after reconnect.
5. Drop a refresh response and a successful message response. Restart and confirm a single
   message with the same key. Reuse the key with a different payload and verify that the
   server rejects it and retries stop. For support, data requests and purchase verification,
   check that an expired-token 401 occurs [before any write](api.md#replay-boundaries).
6. In Play test mode and the App Store sandbox, double-tap checkout. Interrupt the app
   before verification and, in a separate run, after verification but before native
   completion. Restart, restore and switch accounts during a delayed response. Verify
   one entitlement for the original owner, none for the other account and native
   completion only after server confirmation.

With test accounts, withdraw sensitive-data and location consent, revoke a session, remove a push device
and withdraw photo sharing. Check both participants' cached views and app restart. Verify a correction
request through to its reply, confirm export cleanup after leaving the sharing flow, and check deletion
and the available web deletion path. Review the store disclosures against the permissions, data flows
and SDKs in the release build.

## Check a legal publication

Use a test environment and two distinct editions. Open the first in the registration flow,
change language, and verify that the displayed text matches the language returned for that document.
Publish the second edition from the test dashboard. The old reader must still show the original
text. Return to the form, refresh and check the new version before accepting it. Verify that
publishing an informational policy leaves the four decisions unchanged. For failure cases,
include a bad digest, an unavailable reader and a withdrawal that returns an empty 204.

## Record the result

Record the build name and number, OS, device, environment, server revision and provider mode
with each result. Distinguish mocked transport, a live test server and an installed store build.
Retest atomic rejection of mixed consent batches against the target API. Never attach OTPs,
tokens, signed URLs or real profiles to a test report.

### Local checks on 2026-12-28 and 2026-12-29

The mobile checks used revision `9ae74a7` with the new regression tests, version `1.0.21+21`,
Windows 11 Pro, Flutter 3.50.4 and Dart 3.14.4. No live API or production service was used.

| Date | Environment | Result |
| --- | --- | --- |
| 2026-12-28 | Flutter, simulated HTTP and SSE | 62 registration, identity and Feed tests and 87 consent, chat and recovery tests passed. The full suite passed all 594 tests with coverage. Formatting and strict analysis passed. |
| 2026-12-29 | Android 17 (API 37), Pixel 6 emulator, x86_64, airplane mode | The optimized APK passed the staging configuration check and signature verification with a temporary test key. Cold launch and return from Recents worked. Screenshots, two recorded frames and the Recents preview masked the welcome screen. |
| 2026-12-29 | Same emulator, system permissions via ADB | Notifications and location were initially denied. Granting and revoking notifications and approximate location worked. Precise location stayed denied. The app reopened with a secure window. |
| 2026-12-29 | iOS and Android resources on Windows | Regenerating Flutter and native translations produced no changes. The signed iOS build and device checks require macOS, Xcode and an iOS device. |

The [Feed test](../test/discovery_test.dart) checks resuming after three empty pages.
The [consent tests](../test/consent_contract_test.dart) simulate a rejected mixed batch and
verify that the client retains the session and requests review. The [chat test](../test/match_profile_test.dart)
checks that messages and a cached thumbnail stay hidden after a simulated outage, access loss
and foreground return. Server-side atomicity and real two-device reconnection remain open.

The emulator used an unreachable staging origin with push, purchases and ads disabled. No API
revision applies. Repeat the signed-in flows, native permission prompts, private-screen checks,
notification delivery and sandbox purchases on the target devices.

### Previous checks

On 2026-12-17, the consent fix on top of `51b5bcb` (1.0.20+20) passed strict Flutter
analysis, all 73 targeted tests, the full 571-test suite and a whitespace check on
Windows with Flutter 3.47.8. The HTTP responses were simulated. The staging check for
atomic rejection of a batch remains open.

An Android phone pass covered sign-in, discovery, conversations, providers and accessibility on
2026-11-05. Push delivery was confirmed after an API deployment on 2026-11-07. Those results apply to
the builds tested on those dates.
