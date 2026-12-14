# Device and release validation

Run these checks on the release candidate and its target API. Start with the scenarios touched by the
change, then cover the platform services enabled in the build. Record the build number, API
environment, device, OS version and result so another developer can repeat the check.

[Build the candidate](release.md) or [run the local checks](development.md#local-checks).

## Checks on devices

- **iOS:** Build and sign on macOS, then check cold launch, Keychain session restoration, picker
  cancellation, location permission/settings, data-export sharing, app-switcher and recording masks, and
  enabled APNs and StoreKit flows. Verify the [store update gate](release.md#store-update-gate)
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

Sign in and check recovery after losing the response to a refresh. Switch languages and check that
consent screens display the expected legal documents. The app rereads legal metadata before saving
choices, so include a change of document version while the consent screen is open.

With test accounts, withdraw sensitive-data and location consent, revoke a session, remove a push device
and withdraw photo sharing. Check both participants' cached views and app restart. Verify a correction
request through to its reply, confirm export cleanup after leaving the sharing flow, and check deletion
and the available web deletion path. Review the store disclosures against the permissions, data flows
and SDKs in the release build.

## Previous device runs

An Android phone pass covered sign-in, discovery, conversations, providers and accessibility on
2026-11-05. Push delivery was confirmed after an API deployment on 2026-11-07. Those results apply to
the builds tested on those dates.
