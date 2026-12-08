# ADR 0001 — Clean Architecture + MVVM in local SPM packages, hand-written container

* Status: Accepted (2026-12-08)

## Context
One developer, no Mac, and an app that must grow (Classroom, shared course hub) without rewrites.
We need fast feedback in CI on Linux and a strict separation so parsing changes never ripple into UI.

## Decision
* Clean Architecture layers (Domain → Data → Presentation) as **local Swift packages**.
* MVVM with `@Observable @MainActor` view models; views are thin.
* Dependency injection by constructor everywhere; one **hand-written `AppContainer`** as the
  composition root.
* Swift 6 language mode with complete strict concurrency.

## Alternatives
* **TCA**: powerful but heavy, steep for one developer, and fights plain MVVM.
* **Factory / swift-dependencies**: fine, but the graph is small (≈15 objects). A plain struct
  with lazy properties is clearer and adds no dependency. Factory stays as a fallback in TOOLS.md.

## Consequences
* ~60 tests run on Linux in seconds; only SwiftUI needs macOS CI.
* `scripts/check-architecture.sh` fails CI if a feature imports networking/persistence.
* More `Package.swift` files to maintain (mitigated by `mkfeature.sh`).
