# Architecture

[Documentation](README.md#documentation) · [Product flows](resume.md)

## Layers and ownership

Dependencies flow from `presentation` to `application`, `data` and `core/network`.
Widgets render state and collect input; controllers coordinate flows; repositories handle API
contracts and cache policy. `core` must not import features. The
[Rust API](../histae-api-rust/docs/api/http-contract.md) enforces business authorization. The app
uses the public and authenticated client routes.

`AppDependencies` creates shared dependencies and `HistaeApp` disposes them. `SessionRepositories`
owns account-scoped repositories, snapshots, drafts and the realtime hub. Routes dispose the
controllers they create, never injected shared objects. Cancellation follows the same ownership.

[`MainShell`](lib/app/main_shell.dart) retains the main tabs. Hidden pages use
`Offstage` and `TickerMode` to preserve views across tab changes without routine API reads.
Localization revisions are separate from session/resource identity.

## Reads and invalidation

[`ReadSnapshots`](lib/core/network/read_snapshots.dart) preserves the original read time.
Explicit refresh requests new state. Identical requests coalesce only when their key and
cancellation owner match. Independent consumers retain independent cancellation.

Writes invalidate affected snapshots before and after the request, including uncertain outcomes.
Generation checks reject late responses. Errors, cancellations, exports and SSE streams are not
cached. Account/access changes clear private state; language changes invalidate localized reads.

Refresh only affected resources after writes, relevant server events or known deadlines.
Follow the [refresh controls](docs/development.md#refresh-controls) guide for manual recovery.
Expired feed presence clears stale candidates and refreshes readiness once. An explicit location
action lets [`DeviceLocation`](lib/features/discovery/data/device_location.dart) request a
cancellable fix. Android can request native location activation. iOS and unsupported devices
offer settings.

## Authentication and writes

See [registration and consent](resume.md#registration-and-consent) for the save order
and [API request languages](docs/api-languages.md#consistency-rules) for the consent
precheck. Atomic publication and acceptance require an
[API precondition](roadmap.md#known-dependencies).

[`ProfileDraft`](lib/features/profile/data/profile_models.dart) owns identity comparison
and biography-only drafts after creation. The controller rejects identity changes before HTTP.
Biography edits use the latest owner snapshot to preserve corrections received while the editor
stays open.

An uncertain OTP send retries the frozen phone, language and UUID. An uncertain verification
requires a new code. Display only the phone prefix and last two digits.

Logout and deletion barriers prevent stale responses from restoring a session. See
[Session recovery](docs/session-recovery.md) for refresh rotation and deployment order.

Mutations keep immutable intentions and idempotency keys until resolved. Do not automatically
repeat arbitrary writes after a timeout or treat a local success state as server confirmation.
Message retries are a specific exception: the API durably deduplicates the frozen send key.

## Local state and messages

Encrypted drafts are scoped to account and API origin. Debounced, serialized writes flush on
lifecycle changes; logout clears them. Only unsent messages and unpublished answers persist,
excluding biographies, photos and tokens. Submitted message intentions persist separately with
their exact text, match and original key, in the same atomic encrypted snapshot. Flush must succeed
before POST. Restart restores pending intentions without turning them into new sendable drafts.

Messages use a FIFO outbox while the composer remains editable. Acknowledgement requires the
confirmed server message. [`MessageRetryScheduler`](lib/features/matches/application/message_retry_scheduler.dart)
bounds transport retries and owns timer cancellation. Reopening an interrupted chat or reconnecting
realtime resumes recoverable sends. Suspension cancels active requests and timers. Handle storage,
validation and permission failures outside the transport retry loop. The matches controller checks
current access before sending and restores drafts and intentions together. Realtime updates merge
silently and preserve composer focus.

[`RealtimeHub`](lib/features/matches/data/realtime_hub.dart) shares one SSE connection between
matches, notifications and subscription state. Reconnection resynchronizes resources. Limit each
event to its affected resources to keep unrelated conversations and their drafts stable.

Match deadlines disable actions locally and trigger one server confirmation when necessary.
Server fields remain authoritative for inactivity.

## Private photos

`PartnerPage` reuses the selected profile projection. Opening it from shared-photo details replaces
that route so Back returns directly to the conversation and preserves its draft.

[`SignedPhotoLoader`](lib/core/network/signed_photo_loader.dart) uses a separate HTTPS transport
that rejects redirects and omits the API Bearer token. Private photos are displayed only on the
active route. Signed-link expiry limits new downloads while authorized pixels remain in memory.

[`PrivatePhotoCache`](lib/core/media/private_photo_cache.dart) shares foreground thumbnails
between list and conversation and keeps a separate cache for opened partner profiles.
Backgrounding, logout, withdrawal, replacement, access loss and deadlines purge affected photos.
An unconfirmed withdrawal immediately blocks stale grants from restoring images.

Match cards keep authorized thumbnails mounted during main-tab transitions. Muted tabs wait until
they are selected to start new thumbnail loads. A live photo-sharing update hides only the affected
photo until a list request started after the event confirms access. A continuation confirmation
leaves the photo visible. List refreshes reread through the previously loaded activity range.
The owner's photo settings and feed preview share a foreground cache. An uncertain photo write
triggers a profile check, and replayable write intents stay available for explicit recovery.

Evaluate the signed URL's download window from the snapshot's original timestamp.
A stale or rejected URL permits one authorized renewal on the affected resource. Keep private
photos in memory and download partner photos on demand.

`PhotoCropPage` owns private image/session lifecycle and preparation; `PhotoCropEditor` owns
gestures and controls. Immutable geometry and the shared renderer keep export/avatar framing aligned.
An uncertain upload retry preserves the staged bytes and write key. Discard interrupted Android
capture copies. Use server-provided photo availability to drive the UI and keep biography and
answer moderation separate.

## Native adapters and privacy

`AdmobRewardedVideoGateway` shares platform consent checks and SDK initialization across rewarded
and native feed ads. `DiscoveryController` counts confirmed decisions and schedules slots from API
metadata. `FeedNativeAdSlot` checks the subscription before preloading and releases the ad when its
card leaves the feed. `RewardTracker` follows the server reward intent. See
[credits, ads and subscriptions](resume.md#credits-ads-and-subscriptions) for the server-owned
eligibility and purchase flows.

Billing controllers isolate store SDKs from screens and use product identifiers supplied by the
API. `SubscriptionPlanCarousel` owns selection and layout. Subscription events refresh quota
without reloading chat history.

Push registration follows the [notification flow](resume.md#help-notifications-and-privacy)
after account verification. First-use prompting respects refusals, manual opt-outs and remotely
removed devices.
Typed push destinations distinguish conversations, subscriptions, support cases, privacy requests and
sessions. Each open rechecks authentication and fresh resource access. Privacy messages and assisted
export notices open the request thread. Support notices read the specific case through the owner API.
Private routes own their controller and cleanup.
Partner names belong only to server-rendered display copy, never client routing.

Android uses `FLAG_SECURE` and Recents masking. iOS masks background/app-switcher and recording
content; it cannot globally prevent still screenshots. Do not use secure-text-field workarounds.

Historical limitation and objection requests remain readable only. Uncertain submissions retain
their exact intention. Privacy request messages are plain text. Authorized administrators apply
identity corrections through a separate audited endpoint. Scope export cleanup to app-owned
temporary files.

[Localization](lib/core/l10n/README.md), [API languages](docs/api-languages.md) and the
[design system](DESIGN_SYSTEM.md) define the remaining shared conventions.
