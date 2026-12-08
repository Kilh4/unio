# ADR 0004 — Shared per-course hub (deferred, needs a backend)

* Status: Proposed — later phase

## Context
The user wants each course to have a shared space: uploads from students and lecturers, recorded
lectures, references, books, past work. Phase 1 is strictly on-device with no backend, and the
password/cookies must never leave the device.

## Decision (for now)
* Phase 1 ships without the hub. `FeatureFlags` keeps it hidden.
* The hub will be a **separate service with its own identity** (not the SIS password, not SIS cookies).
  Students join a course space with a code; the SIS course code is only used as a label.
* Storage/backend choice (e.g. Supabase or Firebase-free alternatives, Google Drive per course,
  or Classroom attachments) will be decided in a follow-up ADR once Google Classroom read-only
  integration exists, since Classroom may already cover lecturer uploads.

## Open questions
* Moderation and copyright for shared books and past work.
* Who administers a course space (class rep? lecturer?).
* Cost and data retention.
