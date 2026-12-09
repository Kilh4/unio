# Security audit — December 2026

Scope: the iOS app (all packages) and the Unio Hub backend (Supabase project `unio-hub`, migrations 01–07).
The university SIS itself was **not** tested (no scanning, no load, no login attempts): it is not ours.

## Standards used

| Standard | What it covers | How it was applied |
|---|---|---|
| [OWASP MASVS v2.1](https://mas.owasp.org/MASVS/) + [MASTG](https://mas.owasp.org/MASTG/) | Mobile app: storage, crypto, auth, network, platform, code, resilience, privacy | Code review of every package against MASVS-L1 controls |
| [OWASP Mobile Top 10 (2024)](https://owasp.org/www-project-mobile-top-10/) | Most common mobile risks | Checklist below |
| [OWASP API Security Top 10 (2023)](https://owasp.org/API-Security/) | REST API risks (BOLA, BOPLA, BFLA, resource consumption…) | Abuse-case tests against the Supabase REST/RLS layer |
| [OWASP ASVS 5.0](https://github.com/OWASP/ASVS) | Backend access control, input validation, logging | Access-control chapter applied to RLS policies and RPCs |
| Supabase security advisor | Supabase-specific lints | Run on the live project |

## Findings

Severity follows OWASP risk rating (likelihood × impact). All High findings were reproduced on the live
database inside a transaction that was aborted, so nothing was changed.

| # | Severity | Standard | Finding | Fix |
|---|---|---|---|---|
| F1 | High | API5 / ASVS V8 | The first student to open a course library became its **owner**: they could delete the whole library (cascade-deleting every student's files), rename it, or remove other students. | Libraries have no owner (`handle_new_space`), existing library owners demoted; owner update/delete policies exclude libraries; only `title`/`term` are updatable; moderators can't remove the owner. |
| F2 | High | API3 (BOPLA) | An uploader could **un-hide** their own item after 3 reports, reset `reports_count`, pin it, or move it to another space. | `private.guard_resource_update` trigger: moderation columns only by moderators; `space_id`, `uploaded_by`, `storage_path` immutable. |
| F3 | High | API1/API3 | **Any** signed-in user could rewrite any lecturer's e-mail/phone (phishing: "send your work to this address") and forge `updated_by`. | Name/e-mail/phone editable only by the student who added the lecturer; editor and time stamped by the database; full private edit history (`private.lecturer_changes`). |
| F4 | High | MASVS-PRIVACY / API3 | "Anonymous" community posts returned `author_id` to every user, so a post could be tied to its author. | Column privileges hide `author_id`; the app reads `community_feed()` which returns only `is_mine`. |
| F5 | Medium | API4 | No limit on how fast one account could post, list, upload, add lecturers, create spaces or report. | Per-user rolling limits in the database (`private.enforce_rate_limit`). |
| F6 | Low | ASVS V8 (defence in depth) | Supabase default grants gave `anon` every table privilege (incl. `TRUNCATE`); RLS was the only barrier. | `anon` gets nothing; `authenticated` loses `TRUNCATE/TRIGGER/REFERENCES`. |
| F7 | Medium (bug + availability) | MASVS-AUTH | SIS login form body left `+` unescaped, so passwords containing `+` failed. | RFC 3986 form encoder (`HTTPRequest.formEncoded`). |
| F8 | Low | MASVS-AUTH | Any failure while refreshing the hub token (even offline) signed the student out. | Network errors keep the session; only a rejected refresh token signs out. |
| F9 | Low | MASVS-PLATFORM | A notification's "join" link was opened whatever its scheme. | Only `https` links open. |
| F10 | Low | MASVS-STORAGE | SIS cookie filter used a bare suffix match (`evilsis.alasala.edu.sa` would pass). | Exact host or sub-domain match. |

Migration `20261209000008_hub_security_hardening.sql` contains F1–F6; app changes contain F4 (client side), F7–F10.
**The migration must be applied to the live project and a new build installed together**: the current build
reads the community feed directly from `posts` and will show an error there until it is updated.

### Still open (need a dashboard or a product decision)

* **Auth settings** (dashboard → Authentication): set OTP expiry to ≤ 10 minutes, keep e-mail rate limits on,
  enable CAPTCHA (hCaptcha/Turnstile) for sign-up before opening the app to other universities, and enable
  leaked-password protection if passwords are ever added (the app uses e-mail codes today).
* **Sybil accounts**: anyone with several e-mail addresses can rate a lecturer several times or hide a post with
  3 reports. Fix before scaling: restrict sign-up to university e-mail domains, or weight reports by account age.
* **Join codes** are 8 hex characters (32 bits) with no attempt limit; fine for now, add a limit on
  `join_space` attempts if private spaces start holding sensitive material.
* **Hub bucket** accepts any file type (50 MB). Consider an allow-list (PDF, Office, images, audio, zip).
* **Resilience (MASVS-RESILIENCE)**: no jailbreak/tamper detection. Not required at MASVS-L1; revisit if the
  app ever handles payments.
* **MASVS-L2 extras** not in place: certificate pinning (SIS + Supabase), app-switcher privacy blur.

## What passed

* Keychain: `AfterFirstUnlockThisDeviceOnly`, never synced; the saved SIS password additionally needs current
  biometry (`biometryCurrentSet`). Logout wipes Keychain, database and cookies.
* Network: HTTPS only, host allow-list checked before every request, no ATS exceptions.
* Google OAuth uses PKCE (S256) and checks `state`.
* Logging goes through `Log` with `.private` interpolation; no `print` of secrets.
* Local database uses iOS file protection; downloaded hub files use `.completeFileProtection`.
* Every table has RLS; SECURITY DEFINER functions pin `search_path = ''`; helper functions live in `private`.
* The publishable Supabase key in `project.yml` is meant to ship (RLS protects the data).

## How to re-run

```bash
./scripts/test-rls.sh            # throwaway Postgres in Docker: stubs → all migrations → abuse tests
./scripts/test-rls.sh --skip 000008   # shows the findings again without the fix
```

CI runs the same script in the `rls` job. Add a check to `supabase/tests/rls_security_test.sql` with every new
table or policy.
