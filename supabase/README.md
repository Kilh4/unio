# Unio Hub (Supabase)

Shared per-course spaces: files (≤ 50 MB), recorded-lecture links, references, books, past work.
Identity is Supabase Auth only. SIS credentials and cookies never touch this backend.

* Project: `unio-hub` (free plan, region ap-south-1).
* Migrations in `migrations/` were applied in order with the Supabase MCP (`apply_migration`).
* Abuse tests: `scripts/test-rls.sh` runs every migration on a throwaway Postgres and then
  `tests/rls_security_test.sql` (also in CI). Findings and fixes: `docs/SECURITY_AUDIT.md`.
* Migration 10 (security hardening) must go live **together with** an app build that reads `community_feed()`.
* RLS verified with a rolled-back transaction: non-members see nothing and cannot insert; joining by code
  grants read + add; students cannot pin others' items or promote themselves; 3 reports auto-hide an item.

## One-time dashboard steps (Authentication)
1. **Sign in with Apple** → Providers → Apple → enable, add `app.unio.ios` under *Client IDs* (native sign-in needs no secret).
2. **Email code fallback** → Email Templates → *Magic Link*: put `{{ .Token }}` in the body so the app can verify a 6-digit code.
3. Optional: Auth → Rate limits, and a custom SMTP for more than a few emails per hour.

## Big recordings
Storage on the free plan is 1 GB total and 50 MB per file, so lecture recordings are shared as links
(YouTube unlisted / Google Drive / Classroom), stored as `kind = 'recording'` with a `url`.

## Administration and review committee (migrations 08–09)
Staff roles (`admin`, `reviewer`, `lecturer`), the upload review flow, moderation RPCs, announcements, an audit log
and an email outbox. Student uploads now start as `pending`, go through the `review-worker` edge function, and only
`approved` items are visible to other students. The web dashboard in `admin/` is the UI for all of it; see
`admin/README.md` for setup (first admin, secrets, schedule).

Tests: `supabase/tests/run-local.sh` applies every migration to a throwaway local Postgres with small Supabase stubs
and runs the policy tests in `supabase/tests/*.test.sql`. CI runs it on every change under `supabase/`.
