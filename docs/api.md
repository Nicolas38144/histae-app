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
to temporary storage with a separate 512 MiB cap (1 GiB for assisted exports). Before publishing a
file the client verifies the length, UTF-8 and JSON object syntax in chunks, allowing up to 512
nested containers. Profile uploads use a 500,000-byte JPEG limit.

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
For an erasure receipt, the code is returned at creation. The client hides it when it expires or
another generation starts. Support and request threads respect `Retry-After` on reads and writes.
Drafts remain local until the user sends them. Repeated pagination cursors stop the list until refresh,
including a cycle across multiple pages of a thread or session list.

Account erasure and logout-all check access with `GET /api/auth/me` and refresh when needed before
writing the local `closing` marker. From then on, the app sends the account action once. It shows
whether the API confirmed it, refused it or left the result uncertain. For erasure, `202` with
`status: in_progress` means the API accepted the request and erasure is still running. See the
[privacy tests](../test/privacy_test.dart) and [casework recovery tests](../test/casework_recovery_test.dart).

## Replay boundaries

[ReplayPolicy](../lib/features/auth/domain/authenticated_session.dart) describes what can run
again **after a rejected access token**. The session renews once only for a 401 with the exact
code `invalid_or_expired_access_token`. A second rejection ends that attempt. Transport failures
do not trigger that path. The following reflects the mobile request builders and fake HTTP tests.
A staging integration run is still needed to establish the server guarantees.

| Request | What the client does | Server property to verify |
| --- | --- | --- |
| Read | Uses `read` for GET. A failed read can be requested again. | Reads have no business side effects. |
| Message or owner photo upload | Uses `keyedWrite` and freezes the key with the text or bytes. The message worker can retry a lost response. Upload retry is explicit. | Bind each key to account, operation and payload, return the original result on repeats and reject conflicting payloads. Retention must cover offline recovery. |
| Other profile edits, match actions, support and purchase intents | Uses `beforeHandler` where an expired token is rejected before mutation. Reconcile ambiguous outcomes against the resource. | Authentication must precede all writes. Never infer success or safe duplication from a transport timeout. |
| Consent choices | Uses `beforeHandler` with immutable evidence. Reconcile a lost response by reading the account. | Check every positive decision against the published edition in the same transaction. Reject the entire batch on conflict. |
| Device removal and notification preferences | Uses `idempotentWrite` for replacement or removal. | Applying the same target state twice must have the same business effect. |
| Receipt verification | Sends a store reference to the provider-specific verification endpoint. Only a 204 allows native completion. | Check the store purchase and account binding atomically. Duplicate verification after a lost response must not grant a second entitlement or transfer ownership. |
| Terminal account actions | The captured credential bypasses renewable replay after local closure. `never` disables the regular session retry for other non-replayable requests. | Provide a safe status lookup if the outcome must be recovered without resubmitting. |

## Legal documents and consent

The app consumes **four** decision types. Terms and the privacy notice are required.
Sensitive data and location are separate optional choices. The two informational policies
(acceptable use and law enforcement) are available on the website. They do not appear in the
consent array. The [parser](../lib/features/consents/domain/consent_state.dart) rejects duplicate,
missing and unknown types. The private dashboard catalogue is a separate response.

### Read the exact text

New archived legal documents include `document_sha256` and a version-specific URL.
The client checks the metadata shape and compares it before positive decisions, including
the digest when present. Registration and account settings fetch the exact translation
from public `GET /api/public/legal?slug=…&language=…&version=…`. The built-in Markdown reader
verifies the slug, language, edition and SHA-256 of the UTF-8 bytes against the displayed
consent. A mismatch or a network failure offers a retry without substituting a later version.
Legacy metadata without a digest still opens the configured HTTPS link.

See the [reader](../lib/features/consents/presentation/legal_reader.dart) and
[repository](../lib/features/consents/data/legal_repository.dart). Opening a text does not submit a choice.

### Submit a decision

Registration reads public `GET /api/legal/documents` before OTP. Signed-in screens use
`GET /api/users/me/consents`. Each positive choice freezes the displayed type, edition,
actual translation (including per-document fallback), URL, digest when present and optional document date.
The authenticated preflight can invalidate a choice but cannot replace its evidence.
`PUT /api/users/me/consents` sends one entry per type in `consents`.

| Decision | Fields sent |
| --- | --- |
| Accept | `consent_type`, `granted: true`, `document_version` from the displayed `required_document_version`, and the displayed `document_language` |
| Withdraw sensitive-data or location consent | `consent_type` and `granted: false` only. No edition check is needed for a withdrawal. |

`document_version` and `accepted_document_language` describe the saved choice. Only
`document_confirmed: true` identifies explicit evidence. A historical grant is current only when its saved version matches the required one.
`onboarding_complete` and `required_actions` determine navigation. A language change alone
never records consent. The user can explicitly confirm another translation of the same edition.

### Reconcile the result

A local `legal_documents_changed` stops the PUT. HTTP 409 `legal_document_version_conflict`
rejects the whole batch and triggers a fresh GET. Both paths reset affected positive choices,
or all positives if the changed edition cannot be identified. The registration draft and
valid OTP session survive. Submission requires an explicit user action.

Before publishing an HTTP 200 response, [`saveConsents()`](../lib/features/auth/application/session_controller.dart)
checks every original decision with `confirmedBy()`. A grant requires `granted: true`,
`document_confirmed: true`, the displayed version and the accepted language matching the
displayed translation. A withdrawal requires only `granted: false` for that type.

After an ambiguous write, the app reads the account once and applies the same checks.
If any decision lacks matching evidence or the reconciliation read fails, the app keeps
the previous consent state and reports `consent_result_unknown` for the whole batch.
It never resends the PUT to resolve uncertainty. See the [consent tests](../test/consent_contract_test.dart).
Session generations reject previous accounts' responses. A successful write supersedes
older reads even if a subsequent translation refresh fails.

A pure withdrawal may return HTTP 204 after the server committed it. This immediately
invalidates local authorizations and cancels dependent requests. One GET attempts to recover
the authority snapshot. If it is unavailable or inconsistent, the user sees the recorded
withdrawal and the application stays restricted until a fresh read. HTTP 204 for a grant
or mixed batch is unexpected. Every HTTP 200 decision is still verified against the
original submitted evidence.

## Profile edits

`PATCH /api/users/me/profile/bio` sends exactly `{"bio": string-or-null}`. The API applies
the existing text validation and moderation policy and leaves identity untouched.
`PATCH /api/users/me/profile/sex` sends only `{"sex": value}` for a first entry.
The owner profile exposes `sex_locked`. Missing lock information from an older server is
treated as locked. HTTP 409 prevents a second entry even after withdrawing and granting
sensitive-data consent. The client reloads the owner resource after mutation.

## Blocked accounts

`GET /api/users/me/blocks?limit=50` returns `blocks` and an optional `next_cursor`.
The next request passes the opaque value as a Dart URI query parameter named `cursor`.
The UI requests one page at a time, preserves server order and deduplicates UUIDs.
An absent cursor ends the list. Repeated cursors, 400 `invalid_pagination` and
409 `block_pagination_required` require a refresh. A transient page error keeps earlier
rows and allows retry. Read snapshots include the session, language and page cursor.
`POST` and `DELETE /api/users/me/blocks/{userId}` return 204 and invalidate block, match
and message reads. Refresh and unblocking cancel older page requests.

## Event stream and private photos

A shared Bearer-authenticated `GET /api/users/me/events` uses `Accept: text/event-stream`.
The last subscriber stops the stream. EOF, network loss, 429 and 503 use capped exponential
backoff with jitter and respect a longer `Retry-After` even across a brief unsubscribe.
An expired access token follows the single renewal rule above. A revoked family
(`401 authentication_required`) ends the session. A relay outage leaves it intact.

Each `connected` hides private match rows and history until fresh reads verify them.
Foreground return also rechecks access. `matches.invalidated` clears the private view
without assigning a cause. An ended match cancels its conversation and queued sends.
Sharing changes discard that match's signed URL, thumbnails, decoded images and pending
downloads. A stale list or download cannot restore the photo. The 60-second signature
lifetime grants no permission to display it. Photos stay in memory and use a separate
transport without a Bearer token. See [private data](../ARCHITECTURE.md#private-data).

Only creation and message hints use a bounded history of 128 event IDs. Revocations,
global invalidations and reconnects always run. No recovery depends on `Last-Event-ID`.

## Native subscriptions

`GET /api/plans` provides the public catalogue. When billing is enabled, the app reads provider product
IDs from `GET /api/billing/store-products` and verifies purchases through the account subscription
routes. The API remains authoritative for eligibility and balances. Use the
[catalogue smoke check](development.md#checks-against-an-api) and
[provider configuration](configuration.md) when diagnosing missing data in an environment.

`connected` and `subscription.updated` invalidate entitlements. Changes during checkout,
restoration or store management are coalesced into a fresh read. Pending purchases confer
no rights. Unfinished receipts can be redelivered and verified after restart.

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

## Feed pagination

`GET /api/feed?limit=20` can return an empty `profiles` array with a non-null `next_cursor`
when the server reaches its search limit. Pass that opaque value as the next request's
`cursor` query parameter. Only `next_cursor: null` ends pagination.

The [discovery controller](../lib/features/discovery/application/discovery_controller.dart)
reads up to three pages automatically, stopping as soon as it has a new profile to show or
reaches the end. It skips duplicate user IDs and profiles already reviewed. If the third page
still yields no new profile and has a cursor, the inline **Refresh feed** button resumes from
that last cursor. Refreshing from the menu starts over without a cursor.

The Feed shows its end state once the cursor is null and the last queued profile has been
reviewed. A cursor seen on any prior page in this sequence is an error. On `invalid_cursor`, the
controller restarts once without a cursor and keeps confirmed choices.

## Recovering message permissions

[lookupPending](../lib/features/matches/application/match_delivery.dart) requests fresh pages of
`GET /api/matches/me` until it finds every pending recipient or reaches the last page. A failed
page or a repeated cursor cannot prove that a match disappeared. A confirmed removal purges that
queue. A failed lookup leaves the text and idempotency key in storage and blocks transmission.

The response does not specify a per-match quota. The app treats a 429 on this list as a limit
on the account's list endpoint. While messages are pending, both list pagination in the UI and
the delivery worker observe the same deadline, regardless of which received the 429 first.
This does not extend the limit to message POSTs with independent valid grants or to other accounts.

[ApiClient](../lib/core/network/api_client.dart) converts decimal seconds or an HTTP date in
`Retry-After` to an absolute deadline. Oversized decimal values saturate at the supported calendar
limit. A missing, malformed, zero or past value uses delays of 2, 5, 10 and then 20 seconds
for each further 429. A valid future deadline takes precedence over that sequence. One timer
wakes at most a day into a long wait and rechecks the deadline before making a request.
Neither reconnecting nor tapping retry shortens the wait.

The optional UTC field `lookup_not_before` lives alongside pending messages in the local
account checkpoint. Older snapshots have no deadline. Recovery after restart depends on a
successful secure write and a correct device clock. No background execution is required.
Network failures, timeouts, temporary server failures and invalidated reads with a live owner
use bounded retries. Session changes and cancellations of the owner stop that work. A refusal
or a malformed page does not start a retry loop.

Access can still change between the read and the POST. The server must check permission on
each send and deduplicate a repeated key after a lost response. See the [replay rules](#replay-boundaries).
Each intent retains one UUID v4 `Idempotency-Key` for its owner, match and immutable content.
HTTP 409 `idempotency_key_conflict` retires only that intent from the durable queue.
It is never rekeyed automatically. HTTP and SSE reconciliation merges messages by server ID.

## Synchronization limits

Treat the event stream as an invalidation hint. A page cursor continues a list read. It does
not establish which changes occurred since a previous read. The app uses stable message IDs and
the newest-first order to reconcile the visible prefix. If the boundary is missing it reads the
rest of the loaded window. An explicit revocation hides data immediately. Reconnect and manual
refresh revisit the loaded window, including older read receipts.

A silent deletion outside the refreshed prefix cannot be detected from a message-created or
message-read event alone. A fully differential contract needs an account-bound revision,
ordered changes with stable IDs, read receipts, deletion markers and explicit access revocations.
Return a replacement snapshot when the cursor is too old or invalid. Until that exists, retain
full reconciliation on uncertainty. For a live check, interrupt the stream, remove an older
message or revoke the conversation, reconnect and compare all loaded IDs with the API. Also
verify that paginating across concurrent inserts never skips a grant change.
