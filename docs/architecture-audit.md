# Architecture review

The original review started from `d66fd74`. The first two message recovery fixes start from `50fca3b3` (1.0.19+19). The SSE follow-up starts from `6dc30829`. Of 87 rows, 66 client changes were verified, 10 protections were already present, 4 hosted workflow checks await execution and 7 depend on external guarantees. No row was classified as inapplicable.

The first 40 IDs preserve the original numbering. The second group covers the follow-up review. The last rows record issues found during implementation. Status labels follow the audit vocabulary. Verified means the stated client check ran locally. Store, server and hosted CI guarantees need their own evidence.

File and test names are stems under `lib/`, `test/` and `tool/`. For a test stem such as `session`, open `test/session_test.dart`. The workflow is [mobile.yml](../.github/workflows/mobile.yml). See the [architecture](../ARCHITECTURE.md) for ownership and the [API guide](api.md) for integration assumptions.


## Original findings

| ID | Defect | Diagnosis | Evidence | Change | Files | Tests | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| ARCH-01 | Session ownership | Rotation mixed with account lifecycle | Credentials lived in SessionController | Separate token rotation and recovery | session_credentials | session | Corrigé et vérifié |
| ARCH-02 | Session capabilities | Readers could mutate session state | Reader exposed synchronize | Move synchronization off reader, separate events | authenticated_session | architecture | Corrigé et vérifié |
| ARCH-03 | Transport boundaries | HTTP leaked through broad session type | Session API inherited event source | Use distinct HTTP and stream capabilities | authenticated_session | architecture | Corrigé et vérifié |
| ARCH-04 | Required dependencies | Construction allowed partial graphs | Shell accepted optional repositories | Require an explicit authenticated graph | app, main_shell | main_navigation | Corrigé et vérifié |
| ARCH-05 | UI composition | UI could construct production stores | Fallback repository set | Remove fallback and inject test vaults | main_flow, app | architecture | Corrigé et vérifié |
| ARCH-06 | Feature coordination | Cross-tab actions need one owner | Photo and visibility changes affect two tabs | Keep forwarding and teardown in MainFlow | main_flow | main_navigation | Déjà corrigé |
| ARCH-07 | Large controllers | Controllers combined independent lifetimes | Six owners measured below | Separate stateful work by lifecycle | see measurements | architecture | Corrigé et vérifié |
| ARCH-08 | State encapsulation | Public state was already guarded | Read-only selections and offers | Keep private setters and state checks | matches_controller, billing_controller | architecture | Déjà corrigé |
| NET-09 | Stale results | Late responses could replace newer reads | Two owners finish out of order | Publish by issue order within one live batch | read_snapshots | read_snapshots | Corrigé et vérifié |
| NET-10 | Freshness | Reuse rules were implicit | Cached navigation and explicit refresh coexist | Keep scope-based reuse and age photo grants separately | read_snapshots, private_photo_cache | cached_conversation | Corrigé et vérifié |
| NET-11 | Typed keys | Logical keys require result type | A key can return different types | Keep the type in the index | read_snapshots | read_snapshots | Déjà corrigé |
| NET-12 | Client responsibilities | Transport and feature decoding differ | Response parsing and status validation | Keep feature payloads in repositories | api_client, matches_repository | api_client | Déjà corrigé |
| NET-13 | HTTP limits | Oversize responses | Stream can lack a declared length | Retain byte ceilings and truncation checks | api_client | api_client | Déjà corrigé |
| NET-14 | Replay policy | Boolean obscured write safety | All renewable requests used a flag | Require a replay category and validate keys | authenticated_session, session_controller | session | Corrigé et vérifié |
| RT-15 | SSE location | Transport tied to a feature | Core event source already independent | Retain framework-independent decoder | realtime_client | realtime | Déjà corrigé |
| RT-16 | SSE contracts | Listeners need scoped subscriptions | Hub exposes logical channels | Inject explicit channels | realtime_hub, main_flow | realtime | Corrigé et vérifié |
| RT-17 | Connection lifecycle | Orphan reconnect risk | Last subscriber may leave during backoff | Retain stop on last release and reset on logout | realtime_hub | realtime | Déjà corrigé |
| RT-18 | Subscriber isolation | One listener can throw | Hub isolates callbacks | Retain guarded dispatch | realtime_hub | realtime | Déjà corrigé |
| RT-19 | Request amplification | Read amplification | 12 loaded pages per ordinary event | Reconcile overlapping prefix | conversation_history | message_recovery | Corrigé et vérifié |
| MSG-20 | Delivery independence | View owned delivery | Closing a view could cancel sends | Use one foreground session worker | message_delivery | message_recovery | Corrigé et vérifié |
| MSG-21 | Invalidation and revocation | Invalidation is ambiguous | A valid recipient can return | Hide, recheck, purge on definitive denial | message_outbox, message_delivery | message_recovery | Corrigé et vérifié |
| MSG-22 | Monolithic storage | Snapshot had no admission limits | Checkpoint and edit entry share owner | Keep incremental edits, reject oversized writes | draft_controller, message_outbox | local_drafts | Corrigé et vérifié |
| MSG-23 | Sources of truth | Duplicate busy state | View flag and queue claim could disagree | Derive busy state from claim | message_outbox | message_recovery | Corrigé et vérifié |
| MSG-24 | Durable writes | Crash between submission and receipt | Network can succeed before checkpoint update | Flush before sending and after acknowledgement | message_delivery, draft_controller | message_recovery | Corrigé et vérifié |
| SEC-25 | Immediate revocation | Late private response | Partner may withdraw before a read completes | Cancel work and keep revision barriers | match_photos | photo_sharing | Corrigé et vérifié |
| SEC-26 | Consent atomicity | Document can change after preflight | Earlier PUT sent choices only | Send evidence and handle an atomic 409, verify the transaction on staging | account_api, docs/api.md | consent_contract | Bloqué par une dépendance externe |
| SEC-27 | Session scope | Scope could be rebuilt by routes | Two repository graphs were representable | Inject one set for shell and notification routes | session_repositories | notification_navigation | Corrigé et vérifié |
| SEC-28 | Photo memory | Per-cache memory accounting | Independent owners had independent ceilings | Share LRU and slots | private_photo_cache | private_photo_cache | Corrigé et vérifié |
| SEC-29 | Clocks | Partial wall rollback | Wall age can remain positive | Use elapsed and wall age, invalidate on suspension | private_photo_cache | private_photo_cache | Corrigé et vérifié |
| BILL-30 | Purchase recovery | Interrupted purchase | Native delivery may precede sign-in | Verify cold receipts, validate actual store redelivery separately | purchase_queue | billing | Bloqué par une dépendance externe |
| BILL-31 | Queue blocking | One rejected receipt could starve others | Independent references in same batch | Keep per-pass attempted set and isolate refusal | purchase_queue | billing | Déjà corrigé |
| BILL-32 | Store availability | Stale purchase offers | Store may disappear on reload | Invalidate offers before reload | billing_controller | billing | Déjà corrigé |
| OPS-33 | Delivery checks | Manual release checks | Local preflight existed | Check staging, build Android debug and compile iOS release without signing | mobile.yml | check_release_config | Corrigé mais non validé à l'exécution |
| OPS-34 | Continuous integration | No workflow in checkout | No tracked CI definition | Run read-only checks on push, pull request and manual dispatch | mobile.yml | YAML parse | Corrigé mais non validé à l'exécution |
| OPS-35 | Backend contracts | Unproven server guarantees | Only mobile sources reviewed | Specify atomicity and recovery requirements | docs/api.md | casework_recovery | Bloqué par une dépendance externe |
| OPS-36 | Concurrency and cost | Missing overlap measurements | Initial concurrency failures reproduced | Add controlled futures and request counts | read_snapshots, conversation_history | read_snapshots, message_recovery | Corrigé et vérifié |
| OPS-37 | Reproducibility | SDK drift | Pinned dependency lock, no CI SDK | Pin Flutter and Java, enforce lock | mobile.yml, pubspec.lock | offline resolution | Corrigé et vérifié |
| OPS-38 | Environment consistency | Build target mismatch | Public values checked against independent target | Run positive and negative preflight locally | check_release_config_test | check_release_config | Corrigé et vérifié |
| OPS-39 | Observability | Diagnostics debug-only | No counters in release path | Use bounded enum counts in app zone | diagnostics | diagnostics | Corrigé et vérifié |
| OPS-40 | Architecture checks | Boundary checks incomplete | Feature dependency could point back at matches | Check delivery imports and production composition | architecture_test | architecture | Corrigé et vérifié |

## Follow-up review

| ID | Defect | Diagnosis | Evidence | Change | Files | Tests | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| SIM-01 | Match decomposition | Too many match lifetimes | List, history, delivery and grants shared a controller | Keep list and selection, split history, photos and delivery | matches_controller, match_photos | matches, photo_sharing | Corrigé et vérifié |
| SIM-02 | Messaging boundary | Feature coupling | Draft persistence imported match models | Own intent in drafts and messages in messaging | message_intent, message_models | architecture | Corrigé et vérifié |
| SIM-03 | Session decomposition | Rotation and account state coupled | Concurrent 401s share one token pair | Give rotation its own state and generation checks | session_credentials | session | Corrigé et vérifié |
| SIM-04 | Discovery ownership | Clock state spread across feed | Server deadline and elapsed time interact | Isolate expiry timer and clock reconciliation | discovery_expiry | discovery, discovery_location | Corrigé et vérifié |
| SIM-05 | Push ownership | Tap consumption mixed with registration | Owner check crosses async session refresh | Serialize tap consumption and retain latest pending tap | notification_opens | notifications, notification_navigation | Corrigé et vérifié |
| SIM-06 | Profile and billing | Photo previews and receipts have independent lifetimes | In-flight image renewal and native redelivery | Separate photo state and purchase queue | profile_photos, purchase_queue | profile_owner_photo, billing | Corrigé et vérifié |
| SIM-07 | Simplification measures | Size alone hides coupling | AST counts below | Compare mutable fields, async methods and directives | six controllers | AST parse | Corrigé et vérifié |
| SES-01 | Private scope | Deferred work outlived its route | Main and push views can close independently | Own worker and photo budget with repositories | session_repositories | message_recovery | Corrigé et vérifié |
| SES-02 | Interface segregation | HTTP client inherited events | SessionReader also synchronized | Separate capabilities without new provider framework | authenticated_session | architecture | Corrigé et vérifié |
| SES-03 | Alternate composition | Implicit memory storage | Vault parameter was optional | Require a vault and inject test factories | session_repositories, session_scope_fixture | architecture | Corrigé et vérifié |
| NET-01 | Parallel reads | Reader replacement cancelled peers | Four failures on original algorithm | Track consumers by owner, reject stale batches | read_snapshots | read_snapshots | Corrigé et vérifié |
| NET-02 | Resource freshness | Different resource lifetimes | Navigation reuses reads, recovery needs fresh grants | Refresh pending recipients and scope cached reads | matches_controller, match_delivery | cached_conversation, message_recovery | Corrigé et vérifié |
| NET-03 | Typed replay | Replay opt-in was ambiguous | Read and keyed writes used same flag | Validate categories, replay only exact token rejection | session_controller, session_credentials | session, casework_recovery | Corrigé et vérifié |
| NET-04 | Transport separation | Duplicate request construction | Three repositories repeated transport arguments | One local request per repository with tagged mutations | matches_repository, profile_repository, privacy_repository | matches, profile, privacy | Corrigé et vérifié |
| RT-01 | Ordinary events | Full history on ordinary events | 12 page probe below | Read one overlapping page, fall back on uncertainty | conversation_history | message_recovery | Corrigé et vérifié |
| RT-02 | Shared SSE | SSE must remain shared | Worker adds a subscriber | Reuse hub, release on empty queue | realtime_hub, message_delivery | realtime, message_recovery | Corrigé et vérifié |
| MSG-01 | Session delivery | No startup recovery without UI | Earlier activation required MatchesController | Lookup pending recipients after vault restore | match_delivery, message_delivery | message_recovery | Corrigé et vérifié |
| MSG-02 | Quarantine | Expired access and revocation differed | Late receipt after removal | Cancel claim and quarantine until verified | message_delivery | matches_inactivity, message_recovery | Corrigé et vérifié |
| MSG-03 | Storage policy | Unbounded persisted edits | Snapshot accepted arbitrary text and count | Cap new admissions, keep previous durable copy | draft_controller, message_outbox | local_drafts, message_recovery | Corrigé et vérifié |
| MSG-04 | Persistence barriers | Submission crosses two writes | Failed storage must block transport | Check serialized flush before every attempt | draft_controller, message_delivery | local_drafts | Corrigé et vérifié |
| MSG-05 | Queue projection | Multiple views display one queue | Transient state was copied | Observe typed updates, read one outbox | message_delivery, matches_controller | message_recovery | Corrigé et vérifié |
| MEM-01 | Session budget | Concurrent caches | Session can own several views | Use shared accounting and local grant checks | private_photo_cache | private_photo_cache | Corrigé et vérifié |
| MEM-02 | Clock source | Rollback and suspension | Local wall age alone insufficient | Stamp reads using monotonic elapsed time | read_snapshots, private_photo_cache | private_photo_cache | Corrigé et vérifié |
| API-01 | Consent revision | Missing consent revision precondition | Earlier clients omitted edition and language | Pin the displayed version and translation, verify rejection on staging | account_api, docs/api.md | consent_contract, registration | Bloqué par une dépendance externe |
| API-02 | Idempotency | Server deduplication not observable | Fakes can assert key reuse only | List required bindings and retention per operation | docs/api.md | session, message_recovery | Bloqué par une dépendance externe |
| API-03 | Differential sync | No delta or tombstone contract | Cursor continues pages only | Specify snapshot fallback and deletion markers | docs/api.md | message_recovery | Bloqué par une dépendance externe |
| BILL-01 | Transaction recovery | Store recovery after process death | Unit tests cannot prove native delivery | Verify account-bound receipt before completion, require sandbox run | purchase_queue | billing | Bloqué par une dépendance externe |
| BILL-02 | Screen lifecycle | View-independent verification | Native callback before account restoration | Drain after successful authentication without opening billing | billing_controller | billing | Corrigé et vérifié |
| OPS-01 | CI workflow | Missing CI | No workflow at baseline | Run Ubuntu and macOS checks and retain LCOV and the debug APK | mobile.yml | YAML parse | Corrigé mais non validé à l'exécution |
| OPS-02 | SDK selection | SDK and lock reproducibility | Existing SDK matches Flutter version metadata | Pin validation SDK and enforce lock | mobile.yml | offline resolution | Corrigé et vérifié |
| OPS-03 | Release configuration | Target consistency | Wrong expected environment must fail | Check independent target values before build | check_release_config_test | check_release_config | Corrigé et vérifié |
| OPS-04 | Private diagnostics | No release observation | Debug-only output | Aggregate fixed categories and sample local logs | diagnostics, main | diagnostics | Corrigé et vérifié |
| OPS-05 | Repeatable validation | Repeated manual checks | Preflight not run in CI | Share the Flutter setup, locked resolution and synthetic preflight between both jobs | mobile.yml | check_release_config | Corrigé mais non validé à l'exécution |
| TEST-01 | Baseline coverage | Existing suite at risk | 472 passing before changes | Keep assertions, adapt dependency fixtures | test/support | full suite | Corrigé et vérifié |
| TEST-02 | Race coverage | Missing race scenarios | Independent reads and late confirmations | Add controlled completions, fake clocks and store redelivery | test/ | read_snapshots, message_recovery, billing | Corrigé et vérifié |
| TEST-03 | Performance measurements | No event cost baseline | Same probe on baseline and working tree | Record HTTP counts and cache occupancy | test/ | message_recovery, private_photo_cache | Corrigé et vérifié |
| TEST-04 | Dependency checks | Imports could drift | Dependency tests lacked messaging and fallback checks | Reject reverse edges and hidden session creation | architecture_test | architecture | Corrigé et vérifié |
| DOC-01 | Defect register | Audit link was broken | No tracked audit at baseline | Record prior and new findings here | architecture-audit.md | links | Corrigé et vérifié |
| DOC-02 | Architecture guide | Outdated ownership descriptions | Retry path and cache limits changed | Update graph and lifecycle descriptions | ARCHITECTURE.md | links | Corrigé et vérifié |
| DOC-03 | API guide | External assumptions implicit | No server source in app scope | Separate request behavior from required backend guarantees | docs/api.md | links | Corrigé et vérifié |
| DOC-04 | Validation record | No durable validation record | Commands and measurements were local | Record actual outcomes and follow-up checks | architecture-audit.md | links | Corrigé et vérifié |

## Additional findings

| ID | Defect | Diagnosis | Evidence | Change | Files | Tests | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| NEW-01 | Early edit during restore | User input could be ignored | Language reload regression | Apply edit after same-owner ready barrier | draft_controller | api_language | Corrigé et vérifié |
| NEW-02 | Renewable expiry treated as permanent | Temporary deadline hid a renewed match | Resume and visibility regressions | Only terminal revocation bars future fresh grants | matches_controller, message_delivery | matches_inactivity, matches_visibility | Corrigé et vérifié |
| NEW-03 | Native receipt before identity | Authentication could clear the first event | Cold-start fake delivery | Hold until authenticated verification or explicit sign-out | billing_controller | billing | Corrigé et vérifié |
| FIX-01 | Stale permission after a stream gap | Pending recipients with an in-memory grant escaped verification | Reconnect could retry before the lookup completed | Invalidate grants on loss, reject older reads and check access before transport | message_delivery, matches_controller | delivery_recovery, message_recovery | Corrigé et vérifié |
| FIX-02 | Recovery stalled after a 429 | The lookup only scheduled ordinary transient failures | A restored queue remained idle past the server deadline | Share one list deadline and save it with pending sends | message_delivery, message_retry_scheduler, matches_controller, api_client, message_outbox, draft_snapshot, draft_vault | delivery_recovery, local_drafts, api_client | Corrigé et vérifié |
| FIX-03 | Lookup started during an SSE outage | Reconnect skipped invalidation while a read was active | A late response triggered two premature sends | Cancel the old lookup and recheck pending recipients on reconnect | message_delivery | delivery_recovery | Corrigé et vérifié |

## Message recovery follow-up

Nine regression cases failed on `50fca3b3` before the fixes. In one, a queued send could reuse
its grant after reconnect. In another, a restored queue made no second read after a seven-second
429 expired. [The new tests](../test/delivery_recovery_test.dart) use controlled futures, fake
time and simulated HTTP responses. The case labels group related assertions.

- A01 to A13 cover permission loss, grouped reads, revocation, session changes, concurrent sends
  and late results. A timeout during a lookup discards only that recipient's result. The original
  acknowledgement can still settle its own claim if the stream alone dropped.
- B01 to B14 exercise both header formats, fallback delays, oversized values, repeated 429s,
  suspension, cold restoration, refusal and teardown.
- C01 to C09 combine those paths and check persisted keys, request counts and ordering. The list
  view and worker observe the [same endpoint deadline](api.md#recovering-message-permissions).

In the shared hub test three immediate disconnect/connect cycles produce one verification and
one send before the view's separate refresh. An ordinary send needs no extra permission read.
Two existing reconnect tests now signal the worker's own subscription. The original assertions
on duplicate keys and retry budgets still apply.

## Changes in ownership

The table counts library directives, non-final instance fields and async methods
using the Dart analyzer AST. Line counts include the whole file. Each pair compares the baseline
with `50fca3b3`. A final list or map can still hold mutable data. These are structural
indicators, not a measure of correctness or total application complexity.

| Controller | Directives | Mutable fields | Async methods | Lines | Change in responsibility |
| --- | --- | --- | --- | --- | --- |
| Matches | 20 to 23 | 39 to 36 | 12 to 10 | 1149 to 957 | Keeps list, selection, reads, ending and blocking. ConversationHistory owns page boundaries. MatchPhotos owns grant barriers. MessageDelivery owns claims through the outbox, retries and recovery. Closing a view no longer interrupts sends. |
| Session | 15 to 16 | 25 to 20 | 11 to 9 | 825 to 699 | Keeps identity, access generation, consent and closing decisions. SessionCredentials owns live tokens, pending rotation and one renewable attempt. It calls back into the owner on invalidation. |
| Discovery | 12 to 13 | 36 to 30 | 10 to 10 | 768 to 708 | Keeps location, pagination, profile synchronization and feed actions. DiscoveryExpiry owns the timer and both deadline estimates. It signals the owner when a new status read is needed. |
| Push | 14 to 15 | 24 to 22 | 15 to 15 | 748 to 715 | Keeps gateway registration, permission, account and vault synchronization. NotificationOpens owns pending owner, consumption and recent IDs. Opening still waits for synchronization and persistence. |
| Profile | 15 to 14 | 23 to 19 | 5 to 5 | 486 to 462 | Keeps edits and server state. ProfilePhotos owns image eviction, upload identity, preview revision and single-flight renewal. The controller still checks read generation and validation. |
| Billing | 12 to 13 | 20 to 19 | 7 to 7 | 464 to 410 | Keeps offers, access and the sole native listener. PurchaseQueue owns processing, attempted references and deduplication. Receipt validation can run before any screen activates. |

The six controllers went from 167 to 146 reassignable fields. Their directives rose from
88 to 94. Delivery no longer takes the current chat, view epoch or selected-tab state as inputs.
Both views use the same claim instead of synchronizing two busy flags. Concurrent token failures share a single
rotation attempt. The purchase queue checks one cancellation scope before and
after verification. These transitions are covered by separate tests. There is no reliable
single numerical count of implicit transitions.

There are 260 Dart libraries under `lib/` versus 249 previously. Direct cross-feature
import/export pairs rose from 51 to 53 distinct directions, with 160 directives versus 152.
The bidirectional pairs fell from eight to seven. The drafts-to-matches edge is gone. Messaging
depends on drafts and receives match capabilities through an adapter. Mutual feature references
remain between matches and continuation, profile and discovery, profile and notifications,
privacy and help, privacy and notifications, billing and catalog, and auth and consents.
These are feature-level links across distinct libraries. The [dependency test](../test/architecture_test.dart)
rejects handwritten library cycles and dependencies back from messaging or drafts to matches.
Generated translations are excluded. This change adds files and explicit composition work.

## Measurements

The same fake HTTP probe loaded twelve one-message pages for one match on the baseline and the
changed branch. The baseline probe ran from a separate Git archive. The test drives events
directly into the controller and advances Flutter's fake clock through the 180 ms coalescing
window. Each row incurred one additional match-list read on both versions.

| Input | History GETs before | History GETs after |
| --- | ---: | ---: |
| One message creation | 12 | 1 |
| 100 creations in one burst | 12 | 1 |
| Same event ID twice | 12 | 1 |
| Receipt followed by creation in reverse order | 12 | 1 |
| One read receipt | 12 | 1 |
| Reconnect | 12 | 12 |
| Global invalidation | 12 | 1 |

The invalidation row starts from an empty private window after access is withdrawn. It does
not merge the previous tail. These are request counts for an overlapping first page. With no
overlap, the loaded window must be reconciled. A long match list may still need several pages.
The probe cannot quantify server latency, native memory or rendering cost.

The [history tests](../test/conversation_history_test.dart) cover a missing boundary, deletion
within the refreshed prefix, receipt arrival during a read and cancellation during pagination.

The [photo tests](../test/private_photo_cache_test.dart) submit 12 loads across two caches. Three
clients open before memory pressure cancels the rest. Two 144-pixel entries in a 100,000-byte
budget leave one retained entry at 82,944 bytes plus the file. Clearing releases the tracked
bytes. This estimates one RGBA frame. Engine allocations, live widgets and transfer buffers are
outside the retained cache count.

The [vault tests](../test/local_drafts_test.dart) confirm one checkpoint write across three edits
of a migrated conversation, zero overwrites of an unreadable document and two successful writes
around an oversized edit. The [outbox tests](../test/message_recovery_test.dart) retain all 128
keys and the next editable draft at capacity. Typing can lose the final 250 ms or a write still
in progress when the process dies. A submitted send waits for a successful flush. A lost
acknowledgement may require the same idempotency key after restart. The limits are client
admission choices. Measure real secure-storage costs before increasing them.

## External guarantees

The seven blocked rows reflect the original review. SEC-26 and API-01 now have a
[versioned mobile contract](api.md#legal-documents-and-consent) and client regression
tests in `consent_contract_test.dart`. The remaining integration checks follow.

- **Consent.** Exercise the atomic 409 response on staging by changing an edition between
  preflight and PUT. Confirm that no entry in the batch was written.
- **Messages and other writes.** Confirm key scope, payload conflict behavior and retention across
  restarts. Exercise a committed write with a dropped response. Confirm the pre-handler 401 rule
  for support, data requests, purchase verification and unkeyed mutations.
- **Synchronization.** Verify cursor stability, late deletion, missed revocation and reconnection
  against an authenticated API. A differential protocol needs a revision, tombstones and a reset
  response. See [the required contract](api.md#synchronization-limits).
- **Billing.** With test accounts on both stores, interrupt before verification and before native
  completion. Restore and switch accounts. Confirm one entitlement for the bound owner and none
  for a different account. No raw receipt is written to app storage. Store redelivery and backend
  binding remain external requirements.

## Validation record

### iOS privacy shield under Xcode 26.6

The iOS job failed on an invalid [UIKit capture state](https://developer.apple.com/documentation/uikit/uiscenecapturestate).
The [native shield](../ios/Runner/ScreenPrivacyShield.swift) now requires an explicit
`.inactive` capture state before revealing an active scene on iOS 18 and later. Static
checks covered all six combinations of scene activity and capture state, both Runner plists
and the scene delegate callbacks. The iOS 15–17 path still observes `UIScreen.isCaptured`.
The obsolete case no longer occurs in tracked files.

On Windows, strict Flutter analysis and `git diff --check` passed. All 528 Flutter tests
passed, including the [widget test](../test/app_privacy_shield_test.dart) for background
masking, accessibility and draft restoration. These tests do not execute UIKit.

The local Flutter CLI has no iOS build target. The attempted
`flutter build ios --release --no-codesign --no-pub` stopped before Swift compilation.
Rerun the macOS job to confirm the build. On a device, start and stop screen recording
and screen sharing separately. Check that the app switcher stays masked and returning
to the foreground reveals content only after capture stops.

### Mobile checks after `d573228`

The previous GitHub run showed a successful Ubuntu job and deprecation warnings for
`checkout@v4` and `setup-java@v4`. The updated [workflow](../.github/workflows/mobile.yml)
pins the replacement actions and the artifact uploader by commit. Java annotations remain
enabled explicitly. The [development guide](development.md#mobile-checks-on-github) lists
the automatic checks and artifact retention periods.

On Windows, the Dart YAML parser resolved both jobs. Comparing the expanded steps with the
previous workflow confirmed that the original nine Ubuntu steps keep their order and commands,
Temurin 17, Flutter 3.47.8 and the 35-minute timeout. Both jobs share checkout, Flutter setup,
staging configuration and the target check. The local check also covered the three triggers,
read-only permissions, artifact paths and iOS build flags.

An isolated checkout used the synthetic staging values and
`flutter pub get --offline --enforce-lockfile`. The release target test passed, formatting
left 365 files unchanged and strict analysis reported no issues. All 528 tests passed
with coverage and produced `coverage/lcov.info`. Local documentation links and
`git diff --check` passed.

The local debug APK build passed with Android Studio JBR 25.0.4.1. Gradle needed a writable
temporary project and SDK, plus read-only access to the dependency cache. The SDK launcher
used the matching Flutter tools snapshot. The APK contained exactly the two synthetic settings
in its bundled `.env` and no keystore or signing properties. The existing Kotlin plugin, SDK
XML and Java deprecation warnings remain. The Ubuntu job still uses Temurin 17.

The earlier GitHub run predates these changes. A hosted run still needs to confirm action
resolution, Java annotations, artifact uploads and downloads, and the unsigned release build
with Swift Package Manager and Xcode. Check manual dispatch once this version is on the
default branch. Device tests, signing and store submission remain manual.

### SSE reconnect race at `6dc30829`

The [regression test](../test/delivery_recovery_test.dart) advances the retry clock by two
seconds while SSE is down. Two completers hold the permission reads on either side of reconnect.
On the original code, releasing the first response raised the send count from two to four
while the new permissions were still unknown.

Removing the early return in `reconnect()` lets the existing invalidation cancel the old read
and advance the revision. Duplicate connection notifications trigger just one replacement
read. The existing timer still enforces `Retry-After`. The test revokes one recipient during
the replacement read and confirms only the other message retries with its original key.

The 48 targeted delivery, recovery and realtime tests passed. The full run of
`flutter test --no-pub -r expanded` passed all 528 tests, including the original 527.
`flutter analyze --no-pub --fatal-infos --fatal-warnings` reported no issues.
`dart format --output=none --set-exit-if-changed lib test tool` checked 365 files
with no changes. `git diff --check` passed. The SSE and HTTP responses were simulated.

### Message recovery on 1.0.19+19

The first run of the broader selection caught a manual retry returning before the send
completed. Two more regressions exposed a list 429 reaching the view first and an in-flight
timeout overtaking a verification. All three pass after the fixes.

The Windows checks used Flutter 3.47.8 and Dart 3.13.7 via the Flutter tools snapshot and
a writable SDK copy. Dependency resolution ran in an isolated project copy with the same
lockfile. Formatting, analysis and tests ran in the working tree.

| Check | Result |
| --- | --- |
| `flutter pub get --offline --enforce-lockfile` | Resolved from cache, lockfile unchanged. |
| `dart format --output=none --set-exit-if-changed lib test tool` | 365 files, zero changes. |
| `flutter analyze --no-pub --fatal-infos --fatal-warnings` | No issues. |
| `flutter test --no-pub -r expanded` on 13 selected test files | 161 passed. |
| `flutter test --no-pub -r expanded --coverage` with a temporary coverage path | 527 passed, including 30 new cases. |
| `git diff --check` | Clean. The new test file was also checked for trailing whitespace. |

These checks simulate HTTP, stream interruptions, time and storage. Live API enforcement,
idempotency retention and real device suspension remain unverified. No build or deployment
was run for this follow-up.

### Original review through `50fca3b3`

The working tree originally matched `d66fd74`. The initial full run passed 472 tests. Four new
concurrent-read cases failed against the earlier reader. During implementation the full suite
also caught an early draft edit and two cases involving renewed access. All three original
assertions were retained. No dependency or app version change was needed.

Local runs used Flutter 3.47.8, Dart 3.13.7 and the original lockfile. The installed Flutter
launcher could not write its SDK lock in this environment. Checks used the matching SDK snapshot
and writable copies of the SDK and package cache. The staging build used a separate checkout
of the working files and synthetic public settings. The local Android runtime was Android
Studio JBR 25.0.4.1. Gradle 9.3.1, AGP 9.1.0 and Kotlin 2.4.0 come from the project. CI uses
JDK 17, matching the Java source and target settings. Runner targets iOS 15 through Swift Package
Manager. No Podfile or tracked Swift resolution file was present.

| Check | Result |
| --- | --- |
| `flutter --version` and `flutter pub get --offline --enforce-lockfile` | SDK versions above, resolution succeeded with the lockfile. |
| `dart format --output=none --set-exit-if-changed lib test tool` | 364 files checked, zero changes. |
| `flutter analyze --no-pub --fatal-infos --fatal-warnings` | No issues found. |
| `flutter test --no-pub -r expanded --coverage` with a temporary coverage path | 497 tests passed. LCOV recorded 16,331 covered lines out of 22,215, compared with 15,978 out of 21,851 initially. |
| [Release preflight](release.md#check-the-build-target) | Staging and synthetic iOS push settings passed. Wrong environment, origin, Firebase app ID and bundle failed as expected. |
| `flutter build apk --debug --no-pub` | Passed in isolated staging with an ephemeral debug keystore (175,299,157 bytes). The APK was a build check only. No signing material was copied. |
| `git diff --check` and local link scan | Passed. |

The Android build required a writable temporary SDK and Android user directory, a local copy of
the locked packages and read-only access to the existing Gradle dependency cache. Earlier attempts
failed at directory access, plugin resolution, the Flutter launcher and debug key creation. The
successful build still warned about the Kotlin plugin used by `flutter_image_compress_common`,
SDK XML versions, Java native access and deprecated Android plugin APIs. Review these when
upgrading the SDK. No build warning was suppressed in the project.

The original [workflow](../.github/workflows/mobile.yml) had nine Ubuntu steps.
The repository has no `integration_test/` suite.
Run [device checks](device-testing.md) on Android and iOS, including background resume, account
switch, notification taps, consent changes, photo withdrawal and real store recovery.
Signed distribution requires the appropriate accounts and certificates. Remote diagnostics
would need a privacy and product decision. Only local aggregate counters are enabled.
