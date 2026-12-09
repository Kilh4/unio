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
        FeatureInbox
        FeatureFinance
        FeatureHub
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
        UnioGoogle["UnioGoogle\n(read-only Gmail + Classroom)"]
        UnioAnnouncements["UnioAnnouncements\n(on-device ranking)"]
        UnioHub["UnioHub\n(Supabase REST: libraries,\nlecturers, community, market)"]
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
    UnioHub --> Domain
    UnioHub --> UnioNetworking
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

* **SIS login** uses a native form (`SISLoginForm` → `SISLoginService`): one form POST to
  `https://sis.alasala.edu.sa/login/index.php`, verified by fetching a student page. The password
  goes nowhere else. It is stored only if the student turns on «تذكرني», as a Keychain item
  (`AfterFirstUnlockThisDeviceOnly`), and is used only to silently renew an expired session.
  The real university page in a non-persistent `WKWebView` remains as a fallback.
* Cookies live in the Keychain via `SessionCookieVault`, which accepts cookies for the SIS domain only.
* `HostAllowlist.sisOnly`: every SIS request must be HTTPS to `sis.alasala.edu.sa`. Apart from the login
  POST, all SIS requests are GETs. Clear User-Agent `Unio/1.0 (personal student client; iOS)`.
* No analytics and no third-party SDKs that phone home.
* The database file uses `completeUntilFirstUserAuthentication` (so background sync works) and
  the app is gated behind Face ID / passcode.
* Logout = `SecureEraser`: Keychain + database + cookies wiped.
* Google and the shared hub use their own cookie-less sessions with their own allowlists. The SIS
  session and password only ever reach the SIS host.

## Shared features (UnioHub + FeatureHub)

Everything students share lives in one Supabase project with **its own identity** (email code or Apple),
separate from SIS. See ADR 0004 and ADR 0005.

| Feature | Tables / storage | Protection |
|---|---|---|
| Course library (olds, books, references, recordings, files, links, groups) | `spaces`, `space_members`, `resources`, bucket `hub` | RLS by membership; `open_course_space` RPC joins the caller |
| Lecturer directory + ratings (الشرح، الدرجات، الأسلوب) | `lecturers`, `lecturer_ratings` | ratings readable only by their author; anonymous aggregates via RPCs |
| Community feed | `posts`, `post_reports` | author-only delete; 3 reports hide a post |
| Campus market («حراج الجامعة») | `listings`, `listing_reports`, bucket `market` | seller-only edit (column grants), 3 reports hide; no payments |

SQL lives in `supabase/migrations/` (numbered, applied in order). The iOS side is a small REST client
(`SupabaseHub` actor, split by feature into `SupabaseCommunity.swift` and `SupabaseMarket.swift`) behind
the domain protocols `HubService`, `CommunityService` and `MarketService`. `UnavailableHub` is the
no-backend fallback.

## Universities

`University` and `UniversityCatalog` (UnioDomain) list the supported universities; the same ids live in the
`universities` table. The student picks one in onboarding (stored under `settings.university`).

* Shared hub data (libraries, lecturers, posts, listings) carries `university_id`, and every query from
  `SupabaseHub` filters on it, so each campus sees only its own content.
* Portal sync (schedule, grades, finance) only exists where an adapter exists (`University.Portal`). Today
  that is Al-Asala's SIS. For other universities the SIS tabs are hidden and background sync skips the
  portal; Google, the hub and notifications still work.

## Notifications

All alerts are local; there is no push server. The rules live in `NotificationPlanner` (UnioDomain, tested on
Linux) and produce plain `PlannedNotification` values. `App/Sources/NotificationScheduler.swift` maps them
to `UNNotificationRequest`s.

* Kinds: lecture, online class, exam, schedule change, grade, announcement, assignment. Each can be turned
  off in Settings → التنبيهات, with lead times and quiet hours (`NotificationPreferences`, stored as JSON).
* Grouping: `threadIdentifier` is per course, so Notification Center stacks alerts by course.
* Urgency: class and exam reminders and room/time changes are time-sensitive; during quiet hours
  non-essential alerts arrive silently (passive) rather than being dropped.
* Actions: انضم الآن (opens the meeting), سجّل حضوري (logs attendance in the background), snooze 10 min /
  1 hour, تمت القراءة (marks an announcement read and updates the badge), افتح (original link).
* Routing: a tap sets `NotificationRouter.route`; `MainTabView` switches tab or pushes the screen. On iPad,
  `targetContentIdentifier` carries the same route so iPadOS picks the right window.
* iOS keeps at most 64 pending requests; `NotificationPlanner.budget` keeps weekly class reminders first,
  then the soonest dated reminders. Every reschedule replaces, never duplicates.
* Time-sensitive delivery needs the Time Sensitive Notifications capability, which is only available with
  a paid developer account. Without it iOS treats those alerts as normal ones.

## Scale

See [SCALING.md](SCALING.md): keyset pagination, indexes, CDN-friendly signed photo URLs, jittered retries
with `Retry-After`, sizing and cost for 100k concurrent students, and why we stay on Supabase.

## Package map

| Package | Purpose | Linux tests |
|---|---|---|
| UnioDomain | Entities, use cases (incl. `NotificationPlanner`), repository protocols, university catalog | ✅ |
| UnioCore | Clock, Riyadh/Hijri calendar, logging, feature flags | ✅ |
| UnioNetworking | Allowlist, rate limiter, retry with jitter and Retry-After, session-expiry detection | ✅ |
| UnioSecurity | Keychain store, cookie vault, biometric gate, eraser | ✅ (in-memory) |
| UnioSIS | Selectors v1, parsers, mapper, web data source | ✅ synthetic fixtures |
| UnioPersistence | GRDB schema, migrations, local repositories | ✅ |
| UnioSync | SyncEngine | ✅ |
| UnioPDF | Exam schedule text parser, conflict engine | ✅ (PDFKit part on iOS) |
| UnioDesignSystem | Tokens, components | macOS CI |
| UnioPreviewSupport | Fake data + mock repositories for previews/tests | ✅ |
| UnioGoogle | Read-only Google: PKCE OAuth, Gmail, Classroom | ✅ |
| UnioAnnouncements | On-device classifier, dedupe, ranking, attendance warnings, Meet links | ✅ |
| UnioHub | Supabase REST client: course libraries, lecturers, community, market | ✅ |
| UnioLiveActivity | ActivityKit attributes shared by app and widget | builds |
| Features/* | ViewModels (Linux) + Views (iOS) | ViewModels ✅ |

## When SIS changes its HTML

1. `HealthCheck` reports `serverChanged(page:)` and the UI shows the cached data with a banner.
2. Add `SISSelectors.v2`, an anonymised fixture for the new markup, and a parser test.
3. Nothing outside `UnioSIS` changes, thanks to the DTO → Mapper anti-corruption layer.
