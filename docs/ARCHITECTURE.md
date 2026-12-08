# Unio — Architecture

Unio is a personal, unofficial iOS client for the Al-Asala Colleges student portal (SIS).
It follows **Clean Architecture + MVVM**, split into **local Swift packages** so that every
layer that does not need UIKit/SwiftUI can be built and tested on Linux in CI.

## Layers

```mermaid
flowchart TB
    subgraph App["App target (iOS) — composition root"]
        AppContainer --> AppState
        AppState --> RootView
        BackgroundRefresh
        NotificationScheduler
    end

    subgraph Features["Features (SwiftUI + @Observable ViewModels)"]
        FeatureToday
        FeatureSchedule
        FeatureExams
        FeatureGrades
        FeatureCourses
        FeatureSettings
        FeatureOnboarding
    end

    subgraph Domain["UnioDomain (pure Swift, no I/O)"]
        Entities
        UseCases["Use cases: GPACalculator, NextLectureFinder,\nScheduleClashDetector, AttendanceCalculator, ChangeDetector"]
        Protocols["Repository protocols"]
    end

    subgraph Data["Data"]
        UnioSIS["UnioSIS\n(SwiftSoup parsers, DTO → Mapper)"]
        UnioPersistence["UnioPersistence\n(GRDB, single source of truth)"]
        UnioSync["UnioSync\n(SyncEngine actor)"]
        UnioPDF["UnioPDF\n(exam PDF + conflict engine)"]
    end

    subgraph Infra["Infrastructure"]
        UnioNetworking["UnioNetworking\n(PoliteHTTPClient, allowlist, rate limit)"]
        UnioSecurity["UnioSecurity\n(Keychain, cookie vault, Face ID)"]
        UnioCore["UnioCore\n(clock, calendar, logging, flags)"]
    end

    DS["UnioDesignSystem\n(tokens + components)"]

    App --> Features
    App --> Data
    App --> Infra
    Features --> Domain
    Features --> DS
    UnioSIS --> Domain
    UnioSIS --> UnioNetworking
    UnioPersistence --> Domain
    UnioSync --> Domain
    UnioPDF --> Domain
```

**Dependency rule:** arrows point inward. `UnioDomain` imports nothing but Foundation.
Feature packages import only `UnioDomain`, `UnioCore` and `UnioDesignSystem`; they never
import networking, persistence or parsing. `scripts/check-architecture.sh` enforces this in CI.

## Data flow (offline-first)

```mermaid
sequenceDiagram
    participant V as View
    participant VM as ViewModel
    participant R as Local*Repository
    participant DB as GRDB
    participant S as SyncEngine
    participant SIS as SISWebDataSource
    participant H as PoliteHTTPClient

    V->>VM: .task { await vm.start() }
    VM->>R: observe()
    R->>DB: ValueObservation
    DB-->>VM: cached snapshot (instant)
    VM->>S: sync(force: false)
    S->>DB: lastUpdated(key) vs FreshnessPolicy
    alt stale
        S->>SIS: fetchSchedule / fetchTranscript
        SIS->>H: GET https://sis.alasala.edu.sa/...
        H-->>SIS: HTML (or 303 → login = sessionExpired)
        SIS-->>S: Domain entities (via DTO + Mapper)
        S->>DB: save + ChangeDetector diff
        DB-->>VM: new snapshot (stream)
        S-->>VM: change events → notifications
    end
```

* The UI **always** renders from the database. The network only refreshes it.
* Freshness: schedule 12 h, transcript 6 h, semesters 24 h, student 7 d, exams 12 h.
* Background refresh at most every 30 min (`BGAppRefreshTask`); foreground refresh throttled to 5 min.
* `SyncEngine` coalesces concurrent calls, stops on `sessionExpired`, and emits diffs
  (grade posted, room changed, lecture added/removed) that drive local notifications.

## Security model

* Login happens in a `WKWebView` on the real university page, with a **non-persistent** data store.
  The app never sees the password field; it only receives the SIS cookies after leaving `/login`.
* Cookies live in the Keychain (`AfterFirstUnlockThisDeviceOnly`) via `SessionCookieVault`,
  which accepts cookies for the SIS domain only.
* `HostAllowlist.sisOnly`: every request must be HTTPS to `sis.alasala.edu.sa`. No backend,
  no analytics, no third-party SDKs that phone home.
* The database file uses `completeUntilFirstUserAuthentication` (so background sync works) and
  the app is gated behind Face ID / passcode.
* Logout = `SecureEraser`: Keychain + database + cookies wiped.
* Google and the course hub use their own cookie-less sessions with their own allowlists; the SIS session only ever reaches the SIS host.
* Only GET requests to the university. Clear User-Agent `Unio/1.0 (personal student client; iOS)`.

## Package map

| Package | Purpose | Linux tests |
|---|---|---|
| UnioDomain | Entities, use cases, repository protocols | ✅ |
| UnioCore | Clock, Riyadh/Hijri calendar, logging, feature flags | ✅ |
| UnioNetworking | Allowlist, rate limiter, retry, session-expiry detection | ✅ |
| UnioSecurity | Keychain store, cookie vault, biometric gate, eraser | ✅ (in-memory) |
| UnioSIS | Selectors v1, parsers, mapper, web data source | ✅ synthetic fixtures |
| UnioPersistence | GRDB schema, migrations, local repositories | ✅ |
| UnioSync | SyncEngine | ✅ |
| UnioPDF | Exam schedule text parser, conflict engine | ✅ (PDFKit part on iOS) |
| UnioDesignSystem | Tokens, components | macOS CI |
| UnioPreviewSupport | Fake data + mock repositories for previews/tests | ✅ |
| UnioGoogle | Read-only Google: PKCE OAuth, Gmail, Classroom | ✅ |
| UnioAnnouncements | On-device classifier, dedupe, ranking, attendance warnings, Meet links | ✅ |
| UnioHub | Supabase REST client for shared course spaces | ✅ |
| UnioLiveActivity | ActivityKit attributes shared by app and widget | builds |
| Features/* | ViewModels (Linux) + Views (iOS) | ViewModels ✅ |

## When SIS changes its HTML

1. `HealthCheck` reports `serverChanged(page:)` and the UI shows the cached data with a banner.
2. Add `SISSelectors.v2`, an anonymised fixture for the new markup, and a parser test.
3. Nothing outside `UnioSIS` changes, thanks to the DTO → Mapper anti-corruption layer.
