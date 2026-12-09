# 0005 — Web dashboard, staff roles and upload review

## Context
The course libraries accept uploads from every student. The university needs a way to manage content and people,
lecturers need their own space, and uploaded past exams and notes need checking before everyone sees them.
The owner works on Windows, so the admin side cannot be another iOS target.

## Decision
- A static web dashboard (`admin/`, React + Vite) served from GitHub Pages, talking to the same Supabase project.
  No server of our own: every rule lives in Postgres (RLS and `security definer` functions), so the browser holds
  only the publishable key.
- Roles in `public.staff` (`admin`, `reviewer`, `lecturer`). Invites by email in `public.staff_invites`, claimed on
  first sign-in by `whoami()`.
- Uploads carry `review_status`. A trigger forces student uploads to `pending`; another trigger stops anyone but the
  review functions from changing review columns. Staff uploads are approved and marked official.
- The `review-worker` edge function runs every minute (pg_cron + pg_net, only when there is work). It makes cheap
  checks first, then asks a model for a verdict with a confidence. Confident results are applied; the rest go to the
  committee. Thresholds are admin settings. Without an API key everything goes to the committee.
- Emails are rows in `public.email_outbox`, rendered and sent by the same worker (Resend). Sending can be turned on
  later without losing anything queued before.

## Consequences
- Rows that existed before migration 11 are `approved`.
- Staff carry a `university_id`; admin and review functions only touch that university's rows.
- The iOS app keeps working unchanged: other students simply do not receive unapproved rows. A later app update can
  show an "under review" badge to the uploader using `review_status`.
- Announcements exist in the database and dashboard; the app does not show them yet.
