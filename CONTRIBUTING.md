# Contributing to Unio

Unio is a SwiftUI app (iOS 17+, Swift 6 strict concurrency) split into small local Swift packages.
This guide covers how to build it, where code goes, and the conventions every change follows.
Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) first. The decisions behind it are in [docs/adr](docs/adr).

## Build and run

Requirements: Xcode 26, [XcodeGen](https://github.com/yonaskolb/XcodeGen), SwiftLint.

```sh
brew install xcodegen swiftlint
xcodegen generate          # creates Unio.xcodeproj from project.yml (the .xcodeproj is not committed)
open Unio.xcodeproj
```

Configuration:

| Setting | Purpose |
|---|---|
| `UNIO_TEAM_ID` (env var for XcodeGen) | your Apple team, for signing on a device |
| `UNIO_GOOGLE_CLIENT_ID` (build setting) | Google OAuth iOS client; without it Google features stay hidden |
| `UNIO_HUB_URL`, `UNIO_HUB_KEY` (Info.plist in `project.yml`) | Supabase project URL and publishable key (safe to commit, RLS protects the data). Point them at your own project for a fork; remove them and shared features show "not enabled" |

No Mac? Push to a branch: CI builds an unsigned `Unio.ipa` on macOS and, on `main`, publishes it to the
`latest` release.

## Tests

Every package except the design system builds and tests on Linux, so most logic can be tested anywhere:

```sh
scripts/test-packages.sh                     # all packages
scripts/test-packages.sh Packages/UnioHub    # one package
```

* Tests use **Swift Testing** (`import Testing`, `@Suite`, `@Test`, `#expect`).
* Network code is tested with `MockHTTPClient` (records requests, returns canned responses).
* Feature view models are tested with the fakes in `UnioPreviewSupport` or a small fake next to the test.
* HTML fixtures are **synthetic or anonymised**. Never commit real names, IDs, grades or HTML from a real account.
* Database access rules are tested with `scripts/test-rls.sh` (Docker; plain Postgres with Supabase stand-ins, then
  every migration, then `supabase/tests/*_test.sql`). A new table, policy or RPC needs an abuse case there:
  "can another student read / change / delete this?". See `docs/SECURITY_AUDIT.md`.

## Where code goes

| You want to… | Put it in |
|---|---|
| Add a business rule (GPA, attendance, clashes) | `UnioDomain/UseCases`, pure Swift, with a test |
| Read a new SIS page | `UnioSIS`: selectors → parser → DTO → mapper → domain entity, plus a fixture test |
| Store something offline | `UnioPersistence`: a GRDB migration and a `Local…Repository` |
| Add a shared (multi-user) feature | SQL in `supabase/migrations/NNN_name.sql`, a protocol in `UnioDomain`, the REST calls in `UnioHub` (one file per feature) |
| Add a screen | a `Feature…` package: `…ViewModel.swift` (testable on Linux) + `…View.swift` (iOS only) |
| Wire it into the app | `App/Sources/AppContainer.swift` (services) and `MainTabView.swift` (tabs and navigation) |
| Add or change a notification | a rule in `UnioDomain/UseCases/NotificationPlanner.swift` with a test; actions in `App/Sources/NotificationScheduler.swift` |

`scripts/check-architecture.sh` enforces the dependency rule in CI: features import only `UnioDomain`,
`UnioCore` and `UnioDesignSystem`; only `UnioSecurity` touches the Keychain; the domain stays free of I/O.

## Adding a university

1. Add it to `UniversityCatalog.all` in `UnioDomain/Entities/University.swift` (id is a short lowercase slug)
   and to the `universities` table with a new migration (same id). Run the `UniversityTests`.
2. That alone gives its students the shared hub, Google and notifications.
3. Portal sync is optional and per university: add a `Portal` case, a data source that implements
   `SISDataSource` (selectors, parsers and anonymised fixtures, as in `UnioSIS`), its host in a
   `HostAllowlist`, and choose it in `AppContainer` from `AppContainer.currentUniversity`. Read the
   university's terms first, keep the same politeness rules (cache, 30-minute background limit,
   clear User-Agent), and never send the password anywhere but the university's own host.

## Conventions

**Swift**
* Swift 6 with complete concurrency checking. View models are `@MainActor @Observable final class`.
  Services are `actor`s or `Sendable` structs. Avoid `@unchecked Sendable` outside tests.
* Inject dependencies through initialisers (protocols from `UnioDomain`). No singletons, no global state.
* Time comes from the injected `DateProvider`, never `Date()` inside view models (SwiftLint enforces this).
* No `print`. Use `UnioCore.Log`, and never log HTML, cookies, tokens or personal data.
* Errors shown to the user are short Arabic sentences produced in the view model, not in the view.
* Keep files focused: one main type per file, and split a file once it passes roughly 400 lines.

**SwiftUI**
* Views read state from their view model and call its methods; no networking or persistence in views.
* View files are wrapped in `#if canImport(UIKit)` so the package still builds on Linux.
* Use the design system (`UnioColor`, `UnioFont`, `UnioSpacing`, `UnioCard`, `EmptyStateView`…), not raw values.
* Every tappable target is at least 44 pt. Icon-only buttons get an accessibility label.
* Animations go through `UnioMotion` and respect Reduce Motion.
* Destructive actions ask for confirmation and name the item.

**Text**
* The UI is Arabic (right to left). Write strings in clear, friendly Arabic.
* Code, identifiers, comments and commit messages are in English.

**Database (Supabase)**
* Every table has Row Level Security. Policies check `(select auth.uid())`.
* Functions that bypass RLS live in schema `private` or return only anonymous aggregates.
* Never edit an applied migration; add a new numbered one.

## Commits and pull requests

* One logical change per commit, imperative subject line under 72 characters, body explains *why*.
* Before opening a PR: tests pass, `scripts/check-architecture.sh` passes, `swiftlint` is clean for the files you touched.
* Fill in the PR template.

## Privacy rules (non-negotiable)

* The SIS password and cookies only ever go to `sis.alasala.edu.sa` over HTTPS, and are stored only in the Keychain.
* Requests to the university are polite: cached, rate-limited, at most one background refresh every 30 minutes.
* No analytics or third-party SDKs that send data elsewhere.
* Google access is read-only, and email content is never sent to any external AI service.
