# ADR 0006 — Every university, on-device notifications, and scaling on Supabase

* Status: Accepted (2026-12-09, requested by the user)

## Context
The user asked for three things together: Unio should work for students of any university and stay free,
the notification system should be very strong on iPhone and iPad, and the app should hold up if 100,000
students use it at the same time. They also invited us to switch to stronger API, backend, cache or
security technology if we found one.

## Decision
* **Universities.** A bundled `UniversityCatalog` plus a `universities` table with the same ids. Hub rows
  carry `university_id` and every client query filters on it. Portal sync stays per university behind
  `University.Portal`; universities without an adapter still get the hub, Google and notifications.
* **Notifications stay local.** Rules live in `NotificationPlanner` (pure Swift, tested on Linux); the app
  only maps plans to `UNNotificationRequest`s. Per-type switches, quiet hours, grouping by course, quick
  actions and deep links. No push server: it needs APNs (paid account) and would send student data to a
  server, which the privacy rules forbid for portal data.
* **Stay on Supabase.** Postgres with row-level security fits our relational data and keeps security next to
  the data. Scaling comes from keyset pagination, indexes, CDN-friendly photo URLs and jittered retries,
  plus Pro plan and compute sizing for peaks (docs/SCALING.md). Firebase, an own backend, GraphQL, a Redis
  layer and certificate pinning were considered and rejected for now; reasons are in SCALING.md §5.

## Consequences
* Adding a university is a catalog entry and a database row (CONTRIBUTING «Adding a university»).
* Before a public launch: Pro plan, custom SMTP for sign-in codes, CAPTCHA on Auth, load test on staging.
* `20261209000009_drop_single_campus_leftovers.sql` removes the single-campus RPCs and indexes. Run it only
  after every installed build uses the university-scoped RPCs.
