# API integration

The app uses the origin in [client configuration](configuration.md#api-origin). Feature repositories
under `lib/features/` own the request paths and response models. Shared HTTP behavior lives in
[ApiClient](../lib/core/network/api_client.dart). Keep UI decisions above the repository and keep
authorization decisions on the server.

## Requests and failures

Pass `/api/...` paths and query parameters separately. The client supplies `Accept-Language` and an
`X-Request-ID` for diagnostics. Authenticated calls attach an access Bearer token. When a write has an
idempotency contract, pass its key explicitly and preserve it with the original payload during recovery.
The client rejects redirects and times out ordinary requests after 15 seconds by default. Event streams
and export downloads have their own lifecycle.

Repositories decode successful responses into their models. API error codes, HTTP status, transport
failures and cancellations become typed failures. Screens display localized copy and offer a retry where
it is meaningful. For instance, `409 discovery_not_ready` returns the Feed to readiness checks. A rate
limit can supply a `Retry-After` deadline. A timeout after sending a request leaves its outcome
uncertain. Reconcile from a fresh read or replay a supported frozen intention. Avoid retrying arbitrary
writes automatically.

Use the diagnostic request ID, operation, status and failure kind when investigating a request. Keep
credentials, bodies, OTP codes, precise location, signed URLs and personal text out of logs. Tests can
inject a transport and use synthetic credentials.

## Authentication and session recovery

Returning users and new registrations use `POST /api/auth/otp/send` followed by
`POST /api/auth/otp/verify`. Send passes `phone_number`, `challenge_bound: true` and
`registration: true` for signup. Verify passes `phone_number`, `challenge_id` and `otp`. An accepted
send opens code entry without establishing that an SMS arrived or that the phone belongs to an account.
If a send times out, retry its original phone number, language and key. If verification is uncertain,
request a new code. See the [registration flow](../resume.md#registration-and-consent).

For `POST /api/auth/refresh`, the session controller saves the original refresh token and a UUID before
sending. The UUID is both the `Idempotency-Key` header and the `recovery_id` body field. Refresh sends
no access Bearer token. Concurrent callers share the refresh attempt.

Network failures, rate limits and server errors keep the stored attempt and gate private routes. An
explicit retry, foreground return or restart can reuse the same token and UUID after any cooldown. A
successful response is persisted before the session is exposed. A definitive credential rejection,
unavailable account or logout clears recovery state. Legacy rotating records without a key require a new
sign-in.

The target API must support challenge-bound OTP and idempotent refresh recovery. Test session
restoration after a lost response and process restart against the target environment before releasing.
The focused tests are in `test/otp_test.dart` and `test/session_test.dart`.

Support tickets, replies to data requests and erasure receipt creation can replay once after a
`401 invalid_or_expired_access_token`. The API returns that error before writing. If a response is
lost, refresh the ticket list or the request thread to check what was saved. A lost receipt code
cannot be read back. Issuing a new receipt replaces the previous code.

Account erasure and logout-all check access with `GET /api/auth/me` before saving the local
`closing` marker. Once the app has crossed that barrier, it sends the terminal request once.
`202` with `status: in_progress` confirms acceptance of erasure while processing continues.
A lost terminal response leaves the remote outcome unknown.

## Other client contracts

Public `GET /api/legal/documents` provides localized legal metadata. The app checks it again before
saving onboarding choices. The [localization guide](../lib/core/l10n/README.md#legal-documents)
describes what changes invalidate those choices.

The authenticated `GET /api/users/me/events` stream is shared across matches, notifications and
subscription state. Event handlers refresh the affected resource. After reconnect, consumers
resynchronize their state. Private photos use a separate transport with signed URLs and no API
Bearer token. HTTPS is required outside the [debug storage exception](configuration.md#signed-photo-urls-in-development).
See [private data](../ARCHITECTURE.md#private-data).

Profile data, messages and account management use authenticated repositories under
[features](../lib/features/). Use the repository models to check the response fields for the feature
you are changing.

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

`fresh_until` describes the age of the last fix. Use `discovery_until` for the Feed deadline and
fall back to `presence_expires_at` when the new deadline is absent. The current API puts the same
discovery deadline in both fields. With an older API the fallback retains its shorter validity.
Unknown states and malformed responses show a retry and gate discovery. Deploy the API and its
maintenance first, then verify both client versions against the status and Feed routes.

The client uses the HTTP `Date` header when available and counts elapsed time locally. On expiry
it drops candidate cards, stops new swipes and rereads status. A swipe already sent can still
settle according to its response. Foreground return also checks status. Temporary read failures
can retain a previously confirmed area up to its original deadline.

A voluntary fix goes to `PATCH /api/users/me/presence` as `latitude` and `longitude`. The app uses
the status read after the write to confirm eligibility. `429 presence_update_limited` and
`Retry-After` delay another location attempt while any still-valid area remains usable. The client
uses the Feed's `distance_km` as an approximate upper tier between areas. The current API rounds
up in steps of 5 km, with a minimum of 5 km, and exposes neither candidate coordinates nor update
times. Area data remains personal data.
