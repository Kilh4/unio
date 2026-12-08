# ADR 0003 — GRDB as the local source of truth, with file protection

* Status: Accepted (2026-12-08)

## Context
Offline-first UI, widgets reading the same data from an App Group, background refresh, and tests on Linux.

## Decision
* **GRDB** (SQLite) in the App Group container, schema via migrations, observation via
  `ValueObservation` exposed as `AsyncStream`.
* Resources (schedule, transcript, …) stored as versioned JSON blobs per key with `updatedAt`;
  user-generated data (attendance, announcement read state) in normal tables.
* File protection **`completeUntilFirstUserAuthentication`**, not `complete`, so `BGAppRefreshTask`
  can write while the phone is locked. The app UI is additionally gated by Face ID.

## Alternatives
* **SwiftData**: iOS-only (no Linux tests), weaker control over migrations and concurrency,
  awkward sharing with widgets.
* **Core Data**: same Linux problem, more boilerplate.
* **`complete` protection**: stronger at rest but breaks background sync and widgets when locked.

## Consequences
* All persistence logic is tested on Linux with an in-memory DB.
* Logout erases the database file and Keychain entries.
