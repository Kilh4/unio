# Unio — Design

## Principles
1. **Glanceable first.** The Today screen answers "what's next, where, and how long until it starts" in one look.
2. **Calm, not noisy.** One hero card per screen, soft depth, no rainbow gradients.
3. **Motion with meaning.** Springs (`UnioMotion.snappy` 0.28 s, `.smooth` 0.45 s) only on state changes:
   day switch (matched geometry), new grade (Pow shine), countdown ticks. Respects Reduce Motion.
4. **Arabic-first, RTL-native.** Layout uses leading/trailing everywhere; numbers stay Western for times/GPA.
5. **Honest states.** Every screen has loading (skeleton), empty, stale (banner with last updated time), and error states.

## Tokens (`Packages/UnioDesignSystem/.../Tokens/UnioTokens.json`)
| Token | Light | Dark | Use |
|---|---|---|---|
| brand | #A3123F | #E2416F | primary actions, hero gradient |
| brandDeep | #5E0A27 | #2A0614 | gradient end |
| accent | #B8892B | #E0B65A | GPA, highlights |
| violet | #5B50FF | #8C84FF | online classes |
| success / warning / danger | #0A8F50 / #B26A00 / #B42318 | #3DD68C / #F5B347 / #FF6B5E | attendance, alerts |

Radius 10/16/24/32 · Spacing 4/8/12/16/24/32 · Each course gets a stable colour from its code (`UnioColor.course(code)`).

The palette is inspired by, not copied from, the university crimson. The app icon is an original
8-point star with a "U" (no university logo), with light, dark and tinted variants.

## Components
`UnioCard`, `HeroCard`, `unioGlass` (Liquid Glass on iOS 26, material fallback on 17–25),
`OrbField` + `UnioBackground` (slow ambient orbs), `SectionHeader`, `StatTile`, `Chip`,
`JoinButton` (opens Meet), `CountdownText`, `SkeletonBlock`, `EmptyStateView`, `StatusBanner`, `LoadState`.

## Screens
| Tab | Content |
|---|---|
| اليوم | greeting, next lecture hero with countdown + join button, today's timeline, GPA / hours tiles, next exam |
| الجدول | day view with animated day picker, week grid |
| الاختبارات | grouped by day, countdown, rescheduled badge, conflict warnings, PDF import |
| الدرجات | cumulative GPA chart, per-semester grades, what-if calculator, target GPA |
| المزيد | courses + attendance logging, settings, licenses, disclaimer, logout |

Widgets: Next Lecture (small, medium, lock-screen rectangular and inline), Exam Countdown.

## Disclaimer (shown in onboarding and settings)
«تطبيق شخصي غير رسمي، غير تابع لكليات الأصالة»
