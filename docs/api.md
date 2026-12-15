# API integration

To find how the app calls an endpoint, start with the feature's repository under `lib/features/`.
[ApiClient](../lib/core/network/api_client.dart) handles transport using the
[configured API origin](configuration.md#api-origin). Repositories decode responses and the UI maps
typed failures to translated messages.

## Requests and failures

Supply an `/api/...` path and query parameters separately. The client adds `Accept-Language` and an
`X-Request-ID`. Authenticated calls carry an access Bearer token. Ordinary requests time out after
15 seconds by default. Event streams and export downloads have their own lifecycle. The client rejects
redirects. JSON responses are limited to 4 MiB, with a 64 KiB limit for HTTP errors. The transport
checks delivered bytes as they arrive, even without a length header. Identity responses with a
declared length must be complete. A compressed length cannot establish decoded size. Exports stream
to temporary storage with a separate 512 MiB cap. Profile uploads use a 500,000-byte JPEG limit.

When a write times out on the device or the connection drops, the server may already have applied it.
Read the affected resource before another attempt. For endpoints that support idempotency, retry with
the original key and payload. An API response of `408 request_body_timeout` is different from a client
timeout. The API returns it before the handler runs. A rate-limited response can also provide a
`Retry-After` deadline.

When investigating a failure, use the request ID, operation, status and failure kind. Keep credentials,
request bodies, OTP codes, precise location, signed URLs and personal text out of logs.

## Authentication and session recovery

Sign-in and registration send a code with `POST /api/auth/otp/send`. The request includes
`phone_number` and `challenge_bound: true`, plus `registration: true` during sign-up. The app then
passes `phone_number`, `challenge_id` and `otp` to `POST /api/auth/otp/verify`. An accepted send opens
code entry. If sending times out, use the original phone number, language and key. If verification
is uncertain, request a new code. See the [registration flow](product-flows.md#registration-and-consent).

Before calling `POST /api/auth/refresh`, the session controller saves the original refresh token and
a UUID. That UUID is sent as both `Idempotency-Key` and `recovery_id`. Refresh uses no access Bearer
token, and concurrent callers share the attempt.

If a refresh response is lost, or the API is busy or rate-limiting the client, private routes wait.
Retry, foreground return and restart can recover using the stored token and UUID after any cooldown.
The app saves the replacement credential before it opens private routes again. Definitive rejection,
an unavailable account or sign-out clears the attempt. Older rotation records without a key require
sign-in.

See [OTP tests](../test/otp_test.dart) and [session tests](../test/session_test.dart) for the recovery
cases. Before release, check sign-in and session restoration against the target API.

## Support, privacy and account closure

Support tickets, replies to data requests and erasure receipts can be sent once more after refreshing
on `401 invalid_or_expired_access_token`. The API sends that error before the write handler runs. If
the response is lost, the app keeps the message draft and offers to reload the ticket list or thread.
For an erasure receipt, the code is returned at creation. Generating another receipt replaces it.

Account erasure and logout-all check access with `GET /api/auth/me` and refresh when needed before
writing the local `closing` marker. From then on, the app sends the account action once. It shows
whether the API confirmed it, refused it or left the result uncertain. For erasure, `202` with
`status: in_progress` means the API accepted the request and erasure is still running. See the
[privacy tests](../test/privacy_test.dart) and [casework recovery tests](../test/casework_recovery_test.dart).

## Other client contracts

For existing accounts, the client re-reads consent versions and document metadata before
`PUT /api/users/me/consents`. It sends consent types and boolean choices. A document can change
between that read and the write. See [outstanding contracts](architecture-audit.md#external-guarantees).

Public `GET /api/legal/documents` provides localized legal metadata. The app checks it again before
saving onboarding choices. The [localization guide](../lib/core/l10n/README.md#legal-documents)
describes what changes invalidate those choices.

The authenticated `GET /api/users/me/events` stream is shared across matches, notifications and
subscription state. Event handlers refresh the affected resource. After reconnect, consumers
resynchronize their state. Private photos use a separate transport with signed URLs and no API
Bearer token. HTTPS is required outside the [debug storage exception](configuration.md#signed-photo-urls-in-development).
See [private data](../ARCHITECTURE.md#private-data).

`GET /api/plans` provides the public catalogue. When billing is enabled, the app reads provider product
IDs from `GET /api/billing/store-products` and verifies purchases through the account subscription
routes. The API remains authoritative for eligibility and balances. Use the
[catalogue smoke check](development.md#checks-against-an-api) and
[provider configuration](configuration.md) when diagnosing missing data in an environment.

## Discovery area

`GET /api/users/me/discovery-status` reports `ready`, `required_actions`, and the account's
`location` when supported. The location status and UTC dates describe the same server observation.
Keep checking the other discovery prerequisites in `required_actions`.

| Location status | Client behavior |
| --- | --- |
| `recent` or `valid_zone` | Allow discovery when the other prerequisites are met. Keep the current card when freshness ends. |
| `expired` or `missing` | Offer a voluntary location update. |
| `consent_required` | Open the existing consent screen before asking for a fix. |

`fresh_until` marks when a location fix stops being recent. `discovery_until` is when the Feed must
stop showing profiles for that area. The app falls back to `presence_expires_at` if the discovery
deadline is absent. Unknown states or malformed responses pause discovery and offer a retry.

The client uses the HTTP `Date` header when available and counts elapsed time locally. On expiry
it drops candidate cards, stops new swipes and rereads status. A swipe already sent can still
settle according to its response. Foreground return also checks status. Temporary read failures
can retain a previously confirmed area up to its original deadline.

A voluntary fix goes to `PATCH /api/users/me/presence` as `latitude` and `longitude`. The app uses
the status read after the write to confirm eligibility. `429 presence_update_limited` and
`Retry-After` delay another location attempt while any still-valid area remains usable. The client
uses the Feed's `distance_km` as an approximate upper distance between areas. Candidate coordinates
and update times are private.
