# TYRIOS Field Sales Lite

Offline-capable Flutter CRM for the repalogic technical assignment. Built with Dart pub workspaces, Melos, BLoC/Cubit, Dio, Hive and secure storage.

## Run locally

Prerequisites: Flutter stable 3.x (CI pins 3.50.3 / Dart 3.14), Android SDK and JDK 17. From the repository root:

```sh
flutter pub get
dart run melos bootstrap
cd apps/field_sales
flutter run --flavor dev
# Or: flutter run --flavor prod
```

There is no server to start. Both variants use an in-process Dio mock adapter and separate configured base URLs. The mock contains 30 fictional leads, access tokens expire after 60 seconds, and 10% of lead requests return a simulated HTTP 500 by default. Auth endpoints are excluded from random failures. For deterministic local testing or recording:

```sh
flutter run --flavor dev --dart-define=MOCK_FAILURE_RATE=0
```

| Environment | App name | Android application ID | API base URL |
| --- | --- | --- | --- |
| dev | TYRIOS Field Sales Dev | com.tyrios.fieldsales.dev | https://dev-api.tyrios.test |
| prod | TYRIOS Field Sales | com.tyrios.fieldsales | https://api.tyrios.test |

On macOS with Xcode and CocoaPods, run the same flavor commands against an iOS simulator (bundle IDs match the Android IDs). iOS schemes are included but have not been verified on Xcode.

The URLs are reserved demo domains; the adapter intercepts all requests before an actual socket is opened.

| Account | Role |
| --- | --- |
| rep1@tyrios.test | Sales rep 1 |
| rep2@tyrios.test | Sales rep 2 |
| manager@tyrios.test | Sales manager |

All demo accounts use `Pass@123`.

## Architecture — Clean Architecture with BLoC/Cubit

```
apps/field_sales/lib/
  main.dart                         Entry point
  app/
    config/                         Flavor configuration
    di/                             Composition root / dependency injection
    services/                       Connectivity monitor and sync coordination
    app.dart                        Theme and authenticated navigation
  features/auth/presentation/
    view_models/                    SessionCubit, SessionState
    views/                          Login view

packages/core_network/lib/src/
  contracts/                        Token persistence contract
  failures/                         Typed API failures
  models/                           JWT identity and token model
  services/                         Session lifecycle
  interceptors/                     Dio single-flight refresh
  repositories/                     Authentication repository

packages/mock_backend/lib/src/      In-memory demo API (isolated from networking)

packages/core_storage/lib/src/
  contracts/                        Persistent snapshot contract
  local/                            Hive snapshot implementation
  secure/                           Flutter secure token store

packages/feature_leads/lib/src/
  domain/
    entities/                       Lead, draft, page, sync status
    policies/                       Role and ownership policy
    repositories/                   LeadRepository contract
    use_cases/                      GetLeads, SaveLead, SyncLeads
  data/
    datasources/                    Dio remote and Hive local adapters
    models/                         LeadDto, OutboxMutation
    repositories/                   LeadRepositoryImpl
    sync/                           OutboxQueue and SyncEngine
  presentation/
    view_models/                    LeadListBloc and LeadFormCubit, state & events
    views/                          Lead list and lead form
```

Dependency direction: View → ViewModel → use case → repository contract.
The data implementation fulfils the contract and delegates to local/remote data sources. JSON mapping is isolated in DTOs; role policies and validation are in the domain, independent of widgets. The app composition root injects concrete implementations, constructs a separate repository per session and keeps feature packages independent. List BLoC models search, loading and paging as typed events with restartable handlers; Cubit handles direct form and session commands. Both act as ViewModels, not generic service locators.

### Authentication and refresh

Tokens are saved together in flutter_secure_storage, restored on startup, and the role is decoded from the JWT claim. A separate Dio instance handles login and refresh to avoid recursive interception. On 401, concurrent requests share a single refresh future; late stale-token responses reuse the refreshed token. Each request retries at most once. A 401/403 from the refresh endpoint invalidates the session and clears local data as required. Transient 5xx, timeouts and offline errors preserve tokens and unsynced work and surface a retryable error. Refresh tokens rotate; late stale-token responses reuse the single successful refresh. Session generations prevent old in-flight requests from persisting data after logout.

The mock JWT format is deliberately unsigned/demo-only. A real service must sign and validate JWTs and enforce authorization on the server. No real credentials or signing keys are committed.

### Offline synchronization

- The repository loads its role-scoped Hive snapshot, caches pages of 20 server leads and searches downloaded leads locally while offline.
- Every local create/edit validates the form and checks permissions in the data layer. New leads receive a client UUID. The cache and outbox are persisted together before the UI reports success.
- Repeated offline changes to the same lead coalesce into one mutation, retaining its original server version. A pending create stays a create until the first acknowledgement.
- On connection return, and every eight seconds while connected, the app runs a serialized sync. Transient failures (offline, 5xx, 408, 429) leave mutations queued for retry. Permanent 4xx failures move to a persisted failed list and do not block subsequent work. A lead displays its sync state; editing a rejected draft requeues it. Network calls run outside the cache lock; if a new edit arrives during sync, the acknowledged server version is used to rebase the newer local draft. The mock POST is idempotent by UUID; a confirmed server copy replaces the local snapshot.
- A rep can only read/edit their own leads; only managers can set Won or Lost. The mock endpoint also checks these rules. Manager-created leads must be assigned to rep 1 or rep 2.
- Explicit logout (and rejected refresh credentials) clears cached leads and pending work as required. Logout displays a confirmation if there are pending or failed edits. Hive snapshots use AES encryption with a key generated and kept in secure storage.

### Conflicts

Server wins on a stale PATCH (409): the mock returns the current lead, the repository stores that version, removes the rejected mutation and informs the user. This keeps the example deterministic and avoids silently overwriting another rep's change. A production version would retain the rejected draft for manual resolution.

### Mock limitations and trade-offs

The simulated server is in memory, so server edits reset when the process restarts; the device's cache and queued work persist. The demo refresh tokens rotate and consumed tokens are rejected during the current mock process. Since the mock backend is in memory, token format restoration after a process restart is deliberately demo-only. Both flavors use the isolated mock package because no real backend is supplied; a production system must use the actual API. Connectivity detects network interfaces (not guaranteed internet reachability); the toolbar Wi-Fi icon also simulates offline mode, and actual connection errors map to offline failures. Offline search covers previously cached data rather than the entire server dataset. On server errors, a cached page is shown with a banner if available, otherwise the error state is displayed. Pending local entries are shown immediately on the first page in addition to the server page when necessary.

## Tests and CI

Run from the root:

```sh
dart run melos run analyze
dart run melos run test
```

Tests cover concurrent 401 refresh, refresh rejection, refresh 500 preservation, retry-once, session restore, mock pagination, persistent Hive snapshots, direct outbox coalescing and rebase, UUID idempotency, 500 mid-queue retries, permanent 4xx isolation, concurrent local edit while syncing, server-error cached fallback, stale-version conflicts, role rules, lead list BLoC states, and form validation. The GitHub Actions workflow runs analysis and tests on pushes and pull requests, then builds a debug dev APK.

**Verified:** [GitHub Actions run on main](https://github.com/twiraparmar/tyrios-field-sales-lite/actions/runs/50316585027) passed static analysis, all automated tests, and the dev APK build and artifact upload using Flutter stable 3.50.3.

## Demo walkthrough (2–3 minutes)

[Screen recording (2:08)](docs/demo/TYRIOS_Field_Sales_Demo.mp4) · [Token refresh log](docs/demo/TYRIOS_Token_Refresh_Log.txt) · [Verified recording workflow](https://github.com/twiraparmar/tyrios-field-sales-lite/actions/runs/50352898737).

The recording captures the real Flutter application running in a browser with mock failures disabled. It demonstrates rep login, an offline status edit, reconnect and successful synchronization, expiry-triggered token refresh (see log), manager login and a Won status update. A separate [signed Android demo release APK](https://github.com/twiraparmar/tyrios-field-sales-lite/actions/runs/50350366492) was built and verified by apksigner using a temporary demo key; it is not Play Store signed.

1. Run the dev build, sign in as rep1, and show the 15 assigned leads.
2. Use the Wi-Fi icon to simulate offline mode. Edit a lead and save; show the Offline banner and pending count.
3. Reconnect, wait for the queue to drain, and show the updated lead.
4. Once 60 seconds have elapsed since login, pull to refresh. The debug console shows “Access token refreshed successfully” (no tokens logged).
5. Log out and sign in as manager. Show both reps' leads and the Won/Lost options in the form. Do not log out while work is pending unless you intend to discard it.

## Scope and next steps

Implemented the four core features, Android flavors, the in-process mock, test source, and CI configuration. Optional deep links, method channels, crash reporting and integration testing are not included. Native iOS dev/prod schemes and bundle IDs are included. Android debug dev APK and signed demo release APK build in CI; the browser walkthrough is recorded. Android physical-device and iOS build verification remain pending. Next steps include checking release signing with the company, stronger server-side security, exponential retry/backoff and retaining unresolved conflict drafts. Hive was chosen because it is explicitly required by the brief; a maintained alternative could be evaluated for production. The Flutter SDK Material import is retained for Flutter 3.x compatibility with targeted deprecation annotations, rather than changing UI libraries during the assignment.

### AI assistance

AI was used for code review, implementation assistance and targeted debugging of token refresh, offline synchronization and CI. Analysis, tests and the Android dev APK build were verified through GitHub Actions.
