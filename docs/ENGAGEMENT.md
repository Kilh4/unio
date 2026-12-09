# What makes students open Unio, stay, and tell friends

A study of the main books and research on habit-forming products, motivation, and word-of-mouth growth,
turned into design rules for Unio. The aim is an app students come back to because it saves them time
and stress, not one that traps them. Every rule here has to pass the ethics check in section 5.

## 1. Sources

The list covers the most-cited works on each question rather than a hundred titles. Where a claim has a
number, the source is linked in section 7.

**Habits and behaviour**
- *Hooked*, Nir Eyal (2014): trigger, action, variable reward, investment.
- *Tiny Habits*, BJ Fogg (2019), and the Fogg Behavior Model (2009): behaviour = motivation × ability × prompt.
- *Atomic Habits*, James Clear (2018): make it obvious, attractive, easy, satisfying.
- *The Power of Habit*, Charles Duhigg (2012): cue, routine, reward.
- *Indistractable*, Nir Eyal (2019): users stay when the product respects their attention.

**Motivation and psychology**
- Self-Determination Theory, Deci and Ryan (1985–2017): autonomy, competence, relatedness.
- *Flow*, Mihaly Csikszentmihalyi (1990): clear goals and immediate feedback.
- *Drive*, Daniel Pink (2009): autonomy, mastery, purpose beat carrots and sticks.
- *Thinking, Fast and Slow*, Daniel Kahneman (2011): loss aversion, peak-end rule.
- *Nudge*, Thaler and Sunstein (2008): defaults decide most behaviour.
- Endowed progress effect, Nunes and Drèze (2006): people finish what looks already started.
- Goal-gradient effect, Kivetz, Urminsky and Zheng (2006): effort rises as the goal gets close.
- IKEA effect, Norton, Mochon and Ariely (2012): people value what they helped build.
- Zeigarnik effect (1927): unfinished tasks stay on the mind.

**Persuasion and spread**
- *Influence*, Robert Cialdini (1984/2021): social proof, reciprocity, commitment, authority, liking, scarcity, unity.
- *Contagious*, Jonah Berger (2013): STEPPS, meaning social currency, triggers, emotion, public, practical value, stories.
- *The Cold Start Problem*, Andrew Chen (2021): start with one small "atomic network", then copy it.
- *Hacking Growth*, Sean Ellis and Morgan Brown (2017): find the "aha moment" and shorten the path to it.
- *Crossing the Chasm*, Geoffrey Moore (1991): win one niche completely before the next.
- *Diffusion of Innovations*, Everett Rogers (1962/2003): relative advantage, compatibility, simplicity, trialability, observability.
- *The Tipping Point*, Malcolm Gladwell (2000): connectors, stickiness, context.

**Product and interface**
- *Don't Make Me Think*, Steve Krug (2000/2014); *The Design of Everyday Things*, Don Norman (2013).
- Doherty threshold (IBM, 1982): responses under about 400 ms keep people engaged.
- Apple Human Interface Guidelines: notifications, widgets, Live Activities.

**Case studies and data**
- Duolingo's growth model (2018–2022): a North Star of returning users; streaks, leaderboards, notifications.
- Dropbox's two-sided referral programme (2008–2010).
- Facebook's campus-by-campus launch (2004–2006).
- AppsFlyer, Adjust and Sensor Tower retention benchmarks (2025–2026).
- Center for Humane Technology and Apple's Screen Time research: the cost of attention-harvesting design.

## 2. Findings

1. **People come back for value they feel within the first minute.** Products that grow shorten the path to
   the "aha moment" (Ellis). For a student, that moment is seeing their own timetable and next lecture,
   not a feature tour.
2. **Behaviour needs motivation, ability and a prompt at the same moment** (Fogg). If any one is missing,
   nothing happens. Making the action easier usually works better than adding motivation.
3. **A useful external prompt becomes an internal habit** (Eyal, Duhigg). Prompts work when they arrive at the
   moment of need: ten minutes before class, the evening before an exam.
4. **Visible progress keeps people going.** Streaks, progress that has already started, and nearness to a
   goal all raise persistence (Clear; Nunes and Drèze; Kivetz). At Duolingo, users with a 7-day-plus streak
   grew to over half of daily users. Focusing on returning users helped DAU grow 4.5 times in four years.
5. **Investment creates attachment.** People value what they have shaped, such as settings, saved items or
   content they added (Norton; Eyal).
6. **Autonomy, competence and relatedness sustain motivation; pressure undermines it** (Deci and Ryan).
   Nagging notifications and guilt raise short-term clicks and long-term uninstalls.
7. **Products spread when sharing makes the sharer look good or help a friend** (Berger). Practical value
   and social currency are the strongest drivers for a study tool.
8. **Network products must win small, dense groups first** (Chen; Facebook). One course or one batch where
   everyone is present beats a thin spread across many universities.
9. **Referral rewards help only when the product is already loved.** Dropbox's two-sided reward brought a
   lasting 60% lift and 35% of daily sign-ups. Duolingo's referral programme raised new users by only 3%.
   Sharing has to come from real value.
10. **Benchmarks are low.** Median app retention is about 25% on day 1, 8% on day 7 and 4% on day 30. Strong
    apps reach 30–40%, 10–15% and 5–8%. A daily-use student app should aim above the strong range.

## 3. Design rules for Unio

| Rule | From | In Unio |
|---|---|---|
| Show the student's own day within 60 seconds of install | 1, 2 | Onboarding ends on «اليوم» with the next lecture and countdown |
| Prompt at the moment of need, never at random | 3 | Class, exam and assignment reminders, quiet hours, per-type switches |
| One calm, predictable weekly touchpoint | 3, 6 | **New:** Thursday-evening «أسبوعك الجاي» summary, silent, can be turned off |
| Make the core action one tap | 2 | **New:** «سجّل حضوري» straight from the class notification |
| Show progress, not guilt | 4, 6 | **New:** attendance streak card; an excused absence keeps it, and a zero streak gets an invitation, not a warning |
| Let students invest | 5 | Themes, course libraries they add to, lecturer ratings, market listings |
| Invite at the moment of value | 7, 9 | **New:** «ادعُ زملاءك» on every course library, share on market listings, invite row in «المزيد» |
| Win one campus, one batch at a time | 8 | Hub content scoped per university; launch plan in section 6 |
| Fast everywhere | Doherty | Offline-first data, skeleton loading, keyset paging |
| Glanceable surfaces outside the app | 1, 3 | Widgets, Live Activity, Siri |

## 4. What was built in this round

- `AttendanceStreak` (UnioDomain): consecutive class days attended, tested. Shown as a card on «مقرراتي».
- `NotificationPlanner.weeklyRecap`: Thursday 20:00 summary of next week's classes, deliverables and
  exams within two weeks. Sent silently, and skipped when there is nothing to say. It has its own switch.
- Share and invite: `UnioLinks` (UnioCore) holds the download link and invitation texts. Share buttons are on
  course libraries, market listings and the «المزيد» tab.

## 5. Ethics check (every new mechanic must pass)

1. It saves the student time or stress, or helps a classmate. Engagement alone is not a reason.
2. No guilt, fear or fake urgency. No "you'll lose everything" copy. Streaks forgive excused absences.
3. No infinite feeds built to keep people scrolling. Lists end, and the app is fine with being closed.
4. Every notification type can be switched off, and quiet hours are on by default.
5. No dark patterns in sharing: we never send messages on the student's behalf or upload contacts.
6. Privacy rules stay absolute: no analytics SDKs, and portal data never leaves the phone.

## 6. Launch and growth plan (from Chen, Moore, Rogers)

1. **One atomic network:** a single batch or major at Al-Asala. Recruit 5–10 students who already share
   notes to seed the libraries of their courses before launch, so the first visitor finds value.
2. **Make value visible:** printable QR posters in study areas, with «أولدات مادتك هنا». Ask course
   representatives to pin the invite in course WhatsApp groups.
3. **Copy the network:** when a course library has old exams for most of the batch's courses, move to the
   next batch, then the next university.
4. **Measure without spying:** count weekly active hub accounts and content added per course from the
   database (aggregate SQL, no per-person tracking). Target day-30 hub retention above 8% in the first
   campus. Look at Supabase Auth's monthly active users.
5. **Later, when on the App Store:** ask for a rating right after a good moment (a new grade or a finished
   exam week), never at launch. The app can also show the number of classmates in each course library.

## 7. Numbers cited

- Duolingo: 4.5× DAU in four years; returning-user retention (CURR) up 21%; 7-day-plus streak users went to
  over half of DAU; leaderboards raised learning time 17%; referral programme added about 3% new users.
  [Lenny's Newsletter, "How Duolingo reignited user growth"](https://lennysnewsletter.com/p/how-duolingo-reignited-user-growth)
- Dropbox: 35% of daily sign-ups from referrals, a lasting 60% lift, and 100k to 4M users in 15 months.
  [Referral Rock](https://referralrock.com/blog/dropbox-referral-program/)
- Retention medians and strong-app ranges: [UXCam benchmarks 2026](https://uxcam.com/blog/mobile-app-retention-benchmarks/),
  based on AppsFlyer, Adjust and Sensor Tower.
