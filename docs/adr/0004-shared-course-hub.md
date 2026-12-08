# ADR 0004 — Shared per-course hub on Supabase

* Status: Accepted (2026-12-09, chosen by the user over "Google Drive per course" and "later")

## Context
Each course needs a shared space: uploads from students and lecturers, recorded lectures, references,
books, past work. Phase 1 is on-device only, and SIS credentials must never leave the device.

## Decision
* **Supabase** project `unio-hub` (free plan, ap-south-1): Postgres + Auth + Storage, no custom server code.
* **Separate identity**: Sign in with Apple (native id_token flow) or a 6-digit email code.
  The SIS password and cookies never reach this backend.
* Data model: `spaces` (one per course/term, invite `join_code`), `space_members` (owner, moderator, lecturer,
  student), `resources` (file, recording, link, book, past_work, reference, note), `reports`.
* **Row Level Security everywhere**: only members can read a space or add to it; uploader or a moderator can
  pin, hide or delete; the owner promotes the lecturer; 3 reports auto-hide an item.
* Storage: private bucket `hub`, 50 MB per file, path `<space_id>/<uuid>/<name>`, signed URLs (10 min).
  Recorded lectures are shared as links (free plan has 1 GB total).
* The iOS client is a small REST client (`UnioHub`), not the Supabase SDK, so it runs through the same
  host allowlist and is unit-tested on Linux.

## Consequences
* One-time dashboard setup for auth providers (see `supabase/README.md`).
* Moderation is community-based; copyrighted books should be links to legal sources. The app shows a report action on every item.
* If usage outgrows the free plan, upgrade or move recordings fully to links.
