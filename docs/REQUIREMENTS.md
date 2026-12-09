# Product requirements and status

What the product owner asked for, in their words where useful, and where each item stands.
Keep this file current: when you finish or start an item, update its status in the same PR.

Status: ✅ done · 🚧 in progress · 📋 planned · ⛔ blocked

## Student portal (SIS) data

| Request | Status | Notes |
|---|---|---|
| Schedule (daily/weekly), rooms, next lecture with countdown, join button for online classes | ✅ | `FeatureToday`, `FeatureSchedule` |
| Grades, GPA chart, "what if" calculator, target GPA, academic warning alert | ✅ | `FeatureGrades`, 4.00 scale |
| Final exam timetable from PDF, clash detection and alternatives | ✅ | `UnioPDF`, `FeatureExams` |
| Attendance: one-tap logging, 15% warning and 25% deprivation alerts | ✅ | SIS has no attendance page |
| Finance statement and balance | ✅ | `FeatureFinance` |
| Native login screen instead of the university website («وش هذا الخياس يدخلني موقع ال sis») | ✅ | `SISLoginForm`; password only to the SIS host, Keychain only if «تذكرني» |
| Connect to everything at the university, nothing missing | 🚧 | Gmail + Classroom done; more portals per university (see below) |

## Communication

| Request | Status | Notes |
|---|---|---|
| University email and Google Classroom, read-only, ranked by importance | ✅ | needs a Google OAuth client ID in CI |
| Very strong notification system, integrated on iPhone and iPad | ✅ | `NotificationPlanner` (UnioDomain): per-type toggles, quiet hours, grouping by course, quick actions (join, log attendance, snooze, mark read), tap opens the right screen. Push for hub activity needs APNs (paid account) |
| Live Activities and Siri shortcuts | ✅ | iPhone |

## Shared, crowd-sourced features (Supabase)

| Request | Status | Notes |
|---|---|---|
| Open each course and find past exams («أولدات») and a big library that any student or lecturer can add to | ✅ | olds, books, references, recordings, files, links |
| A page for each course's groups | ✅ | group links inside each course library |
| Lecturer directory: phone, email, office, office hours | ✅ | `LecturersView` |
| Lecturer ratings on three points: الشرح، الدرجات، الأسلوب | ✅ | anonymous, one rating per student |
| Community where any student can share information | ✅ | anonymous posts, 3 reports hide |
| «حراج الجامعة»: sell used items (books, tools, lab coats…) | ✅ | no payments in the app |

## Experience

| Request | Status | Notes |
|---|---|---|
| Full-screen UI (no letterboxing) | ✅ | launch screen fix |
| Entry animation, motion, customisable themes | ✅ | 6 themes, Reduce Motion respected |
| In-app PDF viewer | ✅ | Quick Look |
| iPad support | ✅ | notifications open the right screen per window (`targetContentIdentifier`); sidebar layout planned |
| Apple Watch: next lecture, today's schedule | 📋 | free signing has no App Group, so WatchConnectivity |
| A strong, animated logo instead of the plain U | ✅ | `UnioLogoMark`, `UnioIntroView`, icons from `design/logo` |
| Keep improving the interface (Apple HIG style) | 🚧 | new animated logo and icon, skeleton loading in hub lists, tab haptics |

## Scale and reach

| Request | Status | Notes |
|---|---|---|
| Work for every university, free for students | ✅ | 13 Saudi universities in `UniversityCatalog`; hub data scoped by `university_id`; portal sync only where an adapter exists (Al-Asala today). See CONTRIBUTING «Adding a university» |
| Handle 100,000 people at the same time | ✅ | keyset paging, indexes, CDN-friendly photo URLs, jittered retries; sizing and cost in [SCALING.md](SCALING.md). Needs custom SMTP and Pro plan before launch |
| A plan to earn money while staying free for students | 🚧 | business plan written separately |
| High security, tested against the most important global standards | 🚧 | security testing done separately |

## Engagement and growth

| Request | Status | Notes |
|---|---|---|
| Study what makes people stick with an app and spread it, and apply it | ✅ | [ENGAGEMENT.md](ENGAGEMENT.md): attendance streak, Thursday weekly summary, invite and share buttons, campus-by-campus launch plan, ethics check |

## Business

| Request | Status | Notes |
|---|---|---|
| Paid subscription | ⛔ | needs a paid Apple Developer account and App Store distribution |

## Engineering

| Request | Status | Notes |
|---|---|---|
| Strong, readable code that any developer can extend | ✅ | CONTRIBUTING.md, ADRs, tests on Linux |
| Batch fixes; don't push one fix at a time | ✅ | team practice |
