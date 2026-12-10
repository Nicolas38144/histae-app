# Mobile architecture

[Documentation](README.md#documentation) · [Product flows](resume.md)

## Where code belongs

`lib/main.dart` restores the local language choice before rendering. [Bootstrap](lib/app/bootstrap.dart)
loads public configuration, cleans temporary exports and registers bundled font licenses.
[AppDependencies](lib/app/app_dependencies.dart) wires the repositories, controllers and platform
gateways. `HistaeApp` owns their disposal. Widgets receive their dependencies from the app or the route
that creates them.

Most features under `lib/features/` use `presentation` for widgets and routes, `application` for
controllers and `data` for repositories, models and platform adapters. Widgets render state and collect
input. Controllers coordinate loading, writes and recovery. Repositories handle transport, decoding and
caching. `lib/core/` provides reusable networking, localization, theming, media and widgets, without
dependencies on features.

## State and navigation

Stateful widgets own local interaction state such as focus and scroll position. Feature controllers
expose observable state with Flutter listenables. A route disposes its own controllers, timers and
requests. Shared services retain their app or session lifetime. This separation lets widget tests
provide fake dependencies without booting platform services.

[MainShell](lib/app/main_shell.dart) keeps Profile, Feed and Matches mounted so switching tabs preserves
view state, with Feed selected initially. Inactive pages use `Offstage` and `TickerMode`. The main tabs
support horizontal paging, and details open on the Flutter navigator. A push tap resolves a typed
destination and checks the current session and resource access before opening a private route. The
release update gate can cover existing navigation while preserving mounted routes and drafts.

[SessionRepositories](lib/app/session_repositories.dart) owns the account-scoped repositories, cache,
drafts and realtime hub. [ReadSnapshots](lib/core/network/read_snapshots.dart) preserves the original
read time and coalesces identical requests only when their cancellation owner matches. Refreshes,
relevant events and deadlines reread the affected resource. Writes invalidate reads before and after the
operation, including uncertain results. Generation checks discard late responses. An account or access
change clears private state. A language change invalidates localized reads while preserving navigation
and drafts.

Messages are queued in order while the composer stays editable. The outbox persists a submitted
message's match, text and original key before sending. Only server confirmation removes the pending
send. [MessageRetryScheduler](lib/features/matches/application/message_retry_scheduler.dart) bounds
retries and cancels work on suspension. Opening an interrupted chat or reconnecting realtime can resume
recoverable sends. Reconcile from the affected match or conversation to preserve drafts and avoid
reloading unrelated chats.

## Private data

[SecureSessionVault](lib/features/auth/data/session_vault.dart) uses platform secure storage for the
refresh credential and recovery state. The live access token stays in memory.
[SecureDraftVault](lib/features/drafts/data/draft_vault.dart) stores unsent messages, unpublished
answers and submitted message intentions scoped to the account and API origin. Logout clears drafts.
Biographies and staged photos stay outside this persisted draft store. Device preferences such as app
language and reading settings have their own stores. See
[session recovery](docs/api.md#authentication-and-session-recovery) for rotation and retry behavior.

[SignedPhotoLoader](lib/core/network/signed_photo_loader.dart) downloads authorized photos over HTTPS
without API credentials or redirects. [PrivatePhotoCache](lib/core/media/private_photo_cache.dart) keeps
authorized images in memory while the app is active. When a signed link expires, reload the owning
resource once if access is still valid. Backgrounding, sign-out, withdrawal and loss of access clear the
affected images. Photo cropping stages a bounded JPEG with metadata stripped. Upload occurs on explicit
save, with the original staged bytes retained for supported retries.

Android protects privacy with `FLAG_SECURE` and a Recents mask. iOS masks app-switcher and capture
content but can still be screenshotted while active. Exports use temporary files in app storage. Cleanup
applies to those app-owned copies. A user can retain a copy shared to another app.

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
