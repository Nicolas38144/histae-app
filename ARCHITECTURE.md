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

[SessionRepositories](lib/app/session_repositories.dart) puts the repositories, caches, drafts and
realtime hub under the active account. Changing accounts or losing access clears private state. A
language change refreshes localized data while preserving navigation and drafts. Responses that arrive
after the session changes are discarded. [ReadSnapshots](lib/core/network/read_snapshots.dart) keeps
the original read time and shares identical requests only within the same cancellation scope. Writes
invalidate affected reads even if the response is lost.

## Message drafts and sends

The outbox stores a submitted message's match, text and original key before sending it. Messages go
out in order while the composer stays editable. Server confirmation removes the pending send.
After a network failure, [MessageRetryScheduler](lib/features/matches/application/message_retry_scheduler.dart)
schedules up to four retries after 2, 5, 10 and 20 seconds. Reconnecting can bring the next attempt
forward. It uses the same key and counts toward the same limit. Suspension cancels the timer.
Reopening the conversation checks its current state before resuming the outbox.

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
widgets, temporary buffers and the engine can use additional memory. Backgrounding, sign-out and
access revocation invalidate cached images and pending work.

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
