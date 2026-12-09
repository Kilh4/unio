# Scaling plan: 100,000 students at the same time

This document explains how Unio holds up when 100k students open it at once (for example, when final
exam schedules come out), what each piece costs, and why we keep the current stack instead of switching.

## 1. Where the load goes

| Part | Who serves it | Load from 100k users |
|------|---------------|----------------------|
| University data (schedule, grades, finance) | Each phone talks to its own university portal directly | Zero on our servers. Each phone syncs at most once per 30 min in the background and once per 5 min in the foreground, with in-flight coalescing. |
| Gmail / Classroom | Google, read-only, from the phone | Zero on our servers. |
| Notifications | Built and scheduled on the phone (`NotificationPlanner`) | Zero. No push server needed. |
| Shared hub (libraries, lecturers, community, campus market) | Supabase (Postgres + PostgREST + Storage + Auth) | The only shared part. Planned below. |

So the hard question is only the hub. Most hub traffic is **reads** of short lists.

## 2. Why the hub scales

- **The app never opens database connections.** It calls PostgREST over HTTPS, and PostgREST keeps its own
  small connection pool. 100k phones mean 100k HTTPS requests, not 100k Postgres connections.
  Direct/pooler connection limits (60–480 direct, 200–3,000 pooled depending on compute size) only matter for
  server-side jobs, which should use the Supavisor transaction pooler.
- **Every list is paged by keyset** (`created_at=lt.<cursor>`, 40 rows per page) and scoped by
  `university_id`. Each page is an index range scan, so the cost does not grow with table size.
  Indexes: `posts_university_created_idx`, `posts_university_course_created_idx`,
  `listings_university_created_idx`, `lecturers_university_name_idx`, `spaces_university_idx`
  (migration `20261209000008`).
- **RLS is written the fast way**: `(select auth.uid())` instead of `auth.uid()`, roles named in every policy,
  helpers in the `private` schema, and the client always adds the same filter the policy checks
  (Supabase's RLS performance guide).
- **Counters are pre-computed** (lecturer rating summaries via one RPC per university, report counts in a
  trigger), so a list screen is one query, not one per row.
- **Photos come from the CDN.** Smart CDN is on for Pro and above. Signed URLs are cached at the edge per
  token, so the app now reuses each signed URL for up to 6 hours (`SupabaseHub.signedPhotos`) instead of
  signing on every view; otherwise the CDN cache never warms. Photos upload with
  `cache-control: max-age=604800` because their paths are never reused.
- **Retries cannot stampede.** `PoliteHTTPClient` retries only GETs, waits a random time in the upper half of
  an exponential window (jitter), and honours `Retry-After` from 429/503 responses (capped at 30 s).

## 3. Sizing and cost (Supabase pricing, checked 2026-12-09)

| Stage | Plan | Compute | Approx. monthly |
|-------|------|---------|-----------------|
| Pilot, one university, under 50k monthly users | Free | Shared | $0 (project pauses after 7 idle days; no downloadable backups) |
| Launch, 50k–100k monthly users | Pro ($25, 100k MAU included) | Small ($15, 2 GB) → Medium ($60, 4 GB) | $40–$85 |
| 100k at the same moment (exam-schedule day) | Pro | Large ($110, 8 GB) for the peak week, then back down | about $135 that month |
| Several universities, 300k monthly users | Pro + MAU overage ($0.00325 per MAU above 100k) | Large or XL ($210, 16 GB) + read replica | about $900–$1,100 |

Compute can be changed in minutes from the dashboard, so the plan is to size up for known peaks
(registration, exam schedules, results day) and size down after.

## 4. Things that will break first, and the fix

1. **Email sign-in codes.** Supabase's built-in mail sender allows only a couple of emails per hour.
   Before any real launch, set up **custom SMTP** (e.g. Amazon SES, Resend, Postmark) in Auth settings.
   Without it, sign-up stops after the first few students.
2. **Sign-up abuse.** Turn on **CAPTCHA** (Cloudflare Turnstile or hCaptcha) for sign-up and sign-in in Auth
   settings. The app will need the token field added to `sendEmailCode` when this is switched on.
3. **Auth rate limits** are per IP. A whole campus behind one NAT can hit token-refresh limits (1,800/hour per
   IP). Watch the Auth logs on the first big day and raise limits with support if needed.
4. **Free-plan pausing.** Move to Pro before launch so the project never pauses.
5. **Backups.** Enable PITR once the database passes about 4 GB.

## 5. Should we switch technology?

We compared the main options for the hub's API, cache and security. Recommendation: **stay on Supabase and
add the pieces above.** Reasons:

| Option | Verdict |
|--------|---------|
| **Supabase (current)**: Postgres, row-level security, PostgREST, Storage + CDN, Auth | Keep. Relational data (courses, lecturers, ratings) fits Postgres; RLS puts security next to the data; open source, so we can self-host later without rewriting the app. |
| Firebase (Firestore) | No. Ratings averages, per-university filters and reports need joins and aggregates that Firestore makes awkward and costly per read. It also locks us to Google. |
| Own backend (Vapor/Go/Node + Redis) | Not now. More control, but we would have to run, patch and secure servers ourselves. Worth it only if we outgrow PostgREST, which is far beyond 100k users for this read pattern. |
| GraphQL (pg_graphql) | No gain for our fixed screens; REST with keyset pages is simpler to cache and to rate-limit. |
| Redis cache in front | Not needed yet. The lists are index scans and photos are on the CDN. Revisit if a single query shows up hot in `pg_stat_statements`. |
| Certificate pinning | No. Supabase and the university rotate certificates; a pin would lock students out after a rotation. We rely on ATS (TLS 1.2+) plus the host allowlist. |
| App Attest / DeviceCheck | Yes, later. Needs a paid Apple developer account. It would let Edge Functions reject requests from non-genuine apps. |

## 6. How to load-test before a launch

Use [k6](https://k6.io) against a **staging** project (never production):

```bash
k6 run -e HUB_URL=https://<staging>.supabase.co -e KEY=<publishable key> -e TOKEN=<test user access token> \
  scripts/loadtest/hub-read.js
```

The script ramps to 2,000 virtual users reading the community feed and the market for 5 minutes. Pass
criteria: p95 under 400 ms and under 1% errors. Read the Performance Advisor and `pg_stat_statements`
afterwards. A test user's token comes from signing in on staging; never use a real student's account.

## Sources

- Supabase pricing and compute sizes: https://supabase.com/pricing
- RLS performance: https://supabase.com/docs/guides/database/postgres/row-level-security-performance
- Smart CDN and signed URLs: https://supabase.com/docs/guides/storage/cdn/smart-cdn
- Production checklist (auth rate limits, SMTP, CAPTCHA, PITR, load testing): https://supabase.com/docs/guides/deployment/going-into-prod
