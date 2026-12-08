# ADR 0002 — Data source strategy: web session scraping first

* Status: Accepted (2026-12-08)

## Context
The SIS is Moodle 2.7 with custom `/sis/students/*` pages. Web services are enabled globally, but
whether `moodle_mobile_app` works for students is unknown, and the custom SIS pages (schedule,
transcript) are not exposed through any Moodle web service anyway.

## Options
* **A. Moodle Web Services token** (`/login/token.php`): clean JSON, but only covers Moodle
  courses, not the custom SIS pages. Availability unconfirmed.
* **B. Authenticated web session + HTML parsing** (SwiftSoup): covers everything the student sees.
  Fragile to markup changes.
* **C. Embedded WebView only**: zero parsing, but no widgets, notifications, or offline use.

## Decision
**Hybrid, B primary.**
1. B for schedule, transcript, student info and semesters. Versioned selectors and a health check.
2. A is optional, added later for Moodle course content if the token test succeeds.
3. C is the fallback: any page we fail to parse can open in an in-app WebView with the same session.

Login is always done by the user in a WKWebView on the real page. **Planned, not built yet** (off by default):
the user may opt in to let the app keep the password in the Keychain with `biometryCurrentSet` to re-login
silently when the session expires. It never leaves the device except to the SIS over HTTPS.

## Consequences
* Read-only GET requests; polite rate limiting (1.5 s between requests, ≤1 background refresh / 30 min).
* Parser fixtures are synthetic and anonymised; real pages were only checked through counts.
* Markup changes are contained in `UnioSIS` (see ARCHITECTURE.md).
