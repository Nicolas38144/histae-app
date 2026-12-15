# Mobile architecture

## Where code belongs

Start in `lib/features/` when changing a screen. For example, the profile editor lives in
[`profile/presentation`](lib/features/profile/presentation/). Its widgets collect input and display
state. The [profile controller](lib/features/profile/application/profile_controller.dart) decides when
to load or save. The [repository](lib/features/profile/data/profile_repository.dart) sends requests and
decodes responses. Follow that path when a form displays the wrong value or a save appears to fail.
Other features use the same `presentation`, `application` and `data` directories where they need them.
Reusable networking, localization, theme, media and widgets live under `lib/core/`.

Startup begins in [`lib/main.dart`](lib/main.dart), which restores the device's language choice.
[Bootstrap](lib/app/bootstrap.dart) loads `.env`, cleans temporary exports and registers font licenses.
[AppDependencies](lib/app/app_dependencies.dart) creates the shared controllers, repositories and
platform gateways. `HistaeApp` disposes the shared dependencies it owns. Routes pass dependencies to
their screens, which also lets tests supply fakes.

## State and navigation

Keep focus, scroll position and other local interaction state in the widget. Feature controllers use
Flutter listenables for state shared with the screen. A route disposes the controllers, timers and
requests it creates. Session or app services survive navigation for as long as their owner lives.

[MainShell](lib/app/main_shell.dart) keeps Profile, Feed and Matches mounted so switching tabs preserves
view state, with Feed selected initially. Inactive pages use `Offstage` and `TickerMode`. The main tabs
support horizontal paging, and details open on the Flutter navigator. A push tap resolves a typed
destination and checks the current session and resource access before opening a private route. The
release update gate can cover existing navigation while preserving mounted routes and drafts.

## Who owns what

The bootstrap result is either a complete production graph or the unavailable screen. The
[composition root](lib/app/app_dependencies.dart) supplies the secure vaults and native gateways.
[MainFlow](lib/app/main_flow.dart) owns the tab controllers. It forwards changes to the owner's
photo to Matches, invalidates the Feed on a visibility change and clears an encounter after a match
is removed. Closing the shell detaches these listeners and disposes its controllers. Only the owner
of a repository set disposes it.

```mermaid
flowchart TD
    App[HistaeApp] --> Scope[SessionRepositories]
    App --> Session[SessionController]
    App --> Billing[BillingController]
    App --> Shell[MainShell]
    Shell --> Flow[MainFlow]
    Flow --> Tabs[Tab controllers]
    Tabs --> Repos[Feature repositories]
    Scope --> Repos
    Scope --> Drafts[DraftController and outbox]
    Scope --> Hub[RealtimeHub]
    Billing --> Hub
    Tabs --> Hub
    Repos --> API[SessionApi]
    Session -. implements .-> API
    Session --> Storage[SessionStorage]
    Session --> Account[AccountApi]
    Account --> Transport[ApiClient]
```

Arrows show ownership or use. The account adapter calls the renewable session for ordinary reads
and uses the captured bearer for a terminal command. The controller alone publishes the identity,
owns token rotation and decides when a generation ends. Repositories depend on
[session capabilities](lib/features/auth/domain/authenticated_session.dart). Consent screens use
`ConsentSession`. The privacy controller receives account commands separately from its repository.
A narrower interface limits accidental access in Dart. The API still authorizes each operation.

Features can reuse individual models or screens. For example, drafts serialize a message intent
from Matches, and Matches consumes the draft queue. There is no circular library import. The
[architecture tests](test/architecture_test.dart) check handwritten Dart imports and exports, keep
core independent of features and prevent data and application code from importing presentation.
The generated localization libraries refer to each other by design. The checks cover direct
directives and selected public state, not runtime wiring or all possible conditional imports.

## Access and freshness

The [repository set](lib/app/session_repositories.dart) shares one read cache and one event source.
A new login changes the generation. A different consent fingerprint changes the resource revision,
cancels the previous request scope and invalidates private reads. Changing language refreshes localized
data without dropping user input. Sign-out immediately hides private state and queues a durable
`closing` marker. A rotation already in progress can supply credentials for remote logout but cannot
write a new ready session over that marker. On restart a closing record requires a new sign-in.
If secure storage fails the current process stays locked. See [recovery](docs/api.md#authentication-and-session-recovery).

[ReadSnapshots](lib/core/network/read_snapshots.dart) keeps up to 128 validated results by scope,
logical key and result type. A cache hit retains the original read time. Simultaneous reads share
a future only under the same cancellation owner. Replacing or invalidating an entry makes the old
completion fail with `cancelled`, including for callers that joined it. This rejects the result even
if the HTTP operation finishes. Each write invalidates its tags before and after the operation,
including a lost response.

Use cached profile data, preferences and conversation pages for navigation within the same scope.
A fresh request drops the previous snapshot, so a failed refresh cannot silently make it current.
Public catalog data has its own localized repository. Consent versions, signed links, access to a
conversation and subscription benefits have separate checks. Offline state can preserve a draft,
but cannot establish a new grant.

## HTTP and live updates

Repositories own paths, payloads, expected statuses and replay choices. The transport applies
language, deadlines, cancellation and response limits. The [API guide](docs/api.md) describes the
single expired-token replay and the recovery rules for ambiguous writes. The
[event hub](lib/core/realtime/realtime_hub.dart) opens a single stream on the first subscription and
closes it on the last release. A failing listener cannot interrupt another. The decoder discards
incomplete frames, and the connection remembers the last 128 event IDs. Duplicate events outside
that window are possible.

Events invalidate state. Re-read authoritative data on reconnect. Matches coalesces bursts for
180 ms and marks an overlapping refresh for another pass. A removal hides content immediately.
Reconnect uses elapsed time, capped exponential backoff with jitter and any longer server delay.
Absolute deadlines use server timestamps when available. Timers stop on suspension or disposal.
Debug diagnostics report the subsystem and a failure category only.

## Message drafts and sends

[DraftController](lib/features/drafts/application/draft_controller.dart) owns a single
[outbox](lib/features/drafts/application/message_outbox.dart) per account and API origin. The tab
and a notification route share it. A claim allows one sender per match. A submitted message has a
fixed text and key. Each submission waits for secure persistence before transmission. An accepted
response removes the intention and triggers another write. If the process dies between server
acceptance and local confirmation, recovery uses the same key. This depends on server deduplication.

Closing a chat leaves its active send running. A foreground refresh follows pagination to find
pending matches, then can resume eligible sends without opening the chat. The selected chat's
[retry scheduler](lib/features/matches/application/message_retry_scheduler.dart) permits up to
four retries after 2, 5, 10 and 20 seconds. A reconnect can bring the next attempt forward.
Suspension cancels the timer. A failed offscreen message can be retried on reopening.
There is no background delivery service.

A global invalidation or local deadline hides affected drafts and cancels delivery until a fresh
grant arrives. A definitive removal, denial or absence from the complete authoritative list purges
the conversation. A partial page cannot prove absence. Sign-out purges all private drafts.

Typing uses a 250 ms debounce. The last edit can be lost on abrupt termination before the write.
The secure vault reads the existing v1 document and adds a random revision on the next full write.
Repeated edits to one conversation use a separate encrypted entry tied to that revision. Changes
to pending sends, deletions, answers or multiple drafts replace the checkpoint before clearing
the edit. An interrupted cleanup leaves an obsolete revision that is ignored. A failed read blocks
replacement of the document. Older binaries ignore the extra entry, so a downgrade can lose the
latest unsubmitted edit. Credentials use a different key.

## Purchases

[BillingController](lib/features/billing/application/billing_controller.dart) invalidates store
offers before a reload. Checkout needs a current server subscription, matching store products
and a server-issued account binding. A native event never grants access. Verification must succeed
before native completion. The queue coalesces receipts by reference, retries ambiguous results on
activation or restore and isolates validation refusals. An account error or rate limit stops the pass.
A failed native completion stays eligible for reconciliation. Recent completed references are
session-local and cleared on a new checkout or restore.

The store and server remain the recovery sources after process death. Use Restore for unfinished
purchases. Never persist raw receipts in the draft vault. See the [audit and external checks](docs/architecture-audit.md)
before changing receipt recovery or consent handling.

## Private data

[SecureSessionVault](lib/features/auth/data/session_vault.dart) uses platform secure storage for the
refresh credential and recovery state. The live access token stays in memory.
[SecureDraftVault](lib/features/drafts/data/draft_vault.dart) stores unsent messages, unpublished
answers and submitted message intentions scoped to the account and API origin. Logout clears drafts.
Biographies and staged photos stay outside this persisted draft store. Device preferences such as app
language and reading settings have their own stores. See
[session recovery](docs/api.md#authentication-and-session-recovery) for rotation and retry behavior.

Private photos use signed URLs and a separate [downloader](lib/core/network/signed_photo_loader.dart)
that sends no API credentials and follows no redirects. HTTPS applies outside the
[debug storage exception](docs/configuration.md#signed-photo-urls-in-development). A stale link or a
storage response of 401, 403 or 410 can trigger one fresh read of the owner's or match's photo grant.
The app checks access again before downloading. Network errors, cancellations and invalid images
do not trigger that read.

The downloader limits a file to 5,000,000 bytes and checks JPEG, PNG or WebP signatures against
the declared media type when present. Flutter validates the image during decoding. Each
[photo cache](lib/core/media/private_photo_cache.dart) budgets the file plus one RGBA frame at the
requested dimensions. The default 8 MiB limit applies to retained entries in that cache. Visible
widgets, temporary buffers and the engine can use additional memory. Each cache admits at most three active downloads and queues the rest.
Memory pressure, backgrounding, sign-out and access revocation invalidate retained images and
pending work. These are per-cache limits. They do not measure total native or GPU memory.

Cropping prepares a JPEG with metadata stripped. Saving uploads it and preserves the staged bytes
for a supported retry.

Android uses `FLAG_SECURE` and masks the Recents view. iOS masks the app switcher and detected capture,
while still allowing an active screenshot. The app cleans up its temporary export files. Copies the
user shares to other apps belong to those apps.

## Permissions and native services

Location requires the applicable account consent and the OS grant. An explicit Feed action requests
one cancellable fix and submits it to the presence route. Android requests high accuracy from the
start, while iOS requests medium accuracy. Acquisition has a 25-second timeout and respects the
permission granted by the OS. The app keeps the confirmed area status and deadlines in memory for the
current session. It discards the fix after the request and cancels native collection on backgrounding,
consent change or sign-out. Android can prompt to enable location services, while iOS and devices
without a native resolution prompt offer settings.
The [Feed contract](docs/api.md#discovery-area) describes expiry and foreground checks.

Camera and photo selection use platform pickers. Cancelling leaves the current photo or staged edit
available. Android handles interrupted picker copies. The
[Android manifest](android/app/src/main/AndroidManifest.xml) declares network, coarse and fine location,
and notification permissions. iOS declares location, camera and photo library usage in its property
lists and localized strings. See [native localization](lib/core/l10n/README.md#native-resources) when
changing permission copy.

Push registers a device after account verification with permission and enabled provider configuration.
Permission refusal, manual opt-outs and remote device removal are respected. Notifications delivered
outside the app use OS alerts, while the open app uses realtime state. A push device and a signed-in
session are separate records. Ads, purchases and store updates also use platform gateways. Keep the
provider calls in those adapters so controllers can be tested independently. See
[provider setup](docs/configuration.md).
