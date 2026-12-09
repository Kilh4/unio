# لوحة Unio (Admin dashboard)

لوحة ويب للإدارة ولجنة المراجعة وأعضاء هيئة التدريس. تشتغل على نفس مشروع Supabase اللي يستخدمه التطبيق،
والصلاحيات كلها محمية داخل قاعدة البيانات (RLS + دوال)، فاللوحة نفسها ما فيها أي سر.

## مين يشوف وش

| الصلاحية | الصفحات |
|---|---|
| مدير `admin` | نظرة عامة، لجنة المراجعة، مكتبات المواد، الإشراف على المحتوى، دليل الدكاترة، الإعلانات، الصلاحيات، سجل الإيميلات، الإعدادات، سجل العمليات، موادي |
| لجنة المراجعة `reviewer` | نظرة عامة، لجنة المراجعة، مكتبات المواد (عرض) |
| هيئة التدريس `lecturer` | ملفي، تقييماتي، موادي (رفع مواد رسمية وتثبيتها)، إعلانات لطلاب مواده |

الدخول برمز يوصل على الإيميل. أي حساب ما له صلاحية يشوف صفحة «ما عندك صلاحية».
كل موظف تابع لجامعة وحدة، ويشوف بيانات جامعته فقط (المكتبات، الدكاترة، المنشورات، الحراج، الملفات).

## مسار الملفات المرفوعة

```
طالب يرفع ملف ──► pending ──► فحص تلقائي (review-worker)
                                 ├─ واثق إنه مناسب   ──► approved  ──► إيميل لصاحب الملف
                                 ├─ واثق إنه مخالف   ──► rejected  ──► إيميل بالسبب
                                 └─ غير متأكد        ──► needs_review ──► إيميل للجنة ──► قرار اللجنة ──► إيميل
```

- ملفات المدير والدكاترة تنشر مباشرة بعلامة «رسمي».
- الطالب يشوف ملفه دايماً (حتى لو بالانتظار)، والباقين يشوفون المقبول فقط.
- لو صاحب الملف غيّر الملف أو العنوان بعد القبول، يرجع للمراجعة.
- نسب الثقة للقبول والرفض التلقائي تتعدل من صفحة الإعدادات.

## التشغيل لأول مرة

1. **قاعدة البيانات:** بعد migration 10، طبّق `supabase/migrations/20261209000011_admin_review_committee.sql` ثم `…12_review_worker_schedule.sql`.
2. **أول مدير:** من SQL editor في Supabase:
   ```sql
   insert into public.staff(user_id, role, full_name, university_id)
   select id, 'admin', 'اسمك', 'alasala' from auth.users where email = 'your@email';
   ```
   (لازم يكون الحساب سجل دخول مرة وحدة على الأقل، من التطبيق أو من اللوحة.)
3. **دالة الفحص:** انشر `supabase/functions/review-worker` مع إيقاف التحقق من JWT (الدالة تتحقق بنفسها)،
   وحط هذي الأسرار في Edge Functions → Secrets:
   | السر | مطلوب؟ | الوصف |
   |---|---|---|
   | `WORKER_SECRET` | لا | اختياري؛ الدالة تقارن بسر `review_worker_secret` في Vault |
   | `ANTHROPIC_API_KEY` | للفحص التلقائي | بدونه كل الملفات تروح للجنة مباشرة |
   | `CHECK_MODEL` | لا | الافتراضي `claude-opus-5-5` |
   | `RESEND_API_KEY`, `EMAIL_FROM` | للإيميلات | من [resend.com](https://resend.com)؛ بدونها الإيميلات تنتظر في السجل |
   | `DASHBOARD_URL` | لا | رابط اللوحة اللي يظهر في الإيميلات |
4. **الجدولة:** أضف سرين في Vault (موضحة أعلى ملف migration 12) عشان الفحص يشتغل كل دقيقة.
5. **نشر اللوحة:** في إعدادات المستودع فعّل GitHub Pages بمصدر «GitHub Actions». أي دمج على `main` ينشرها تلقائياً.
6. **إيميل الدخول:** في Supabase → Authentication → Email Templates → Magic Link، تأكد إن القالب فيه `{{ .Token }}`.

## For developers

Stack: React 18 + TypeScript + Vite, `@supabase/supabase-js`. No UI framework; styles live in `src/styles.css`.

```bash
cd admin
npm install
npm run dev        # http://localhost:5173
npm run build      # type-check + production build into dist/
```

Point it at another Supabase project with `admin/.env.local` (see `.env.example`).

```
src/
  App.tsx              routes; each route lists the roles allowed to open it
  components/
    Layout.tsx         sidebar; NAV decides which links each role sees
    ui.tsx             small shared building blocks (Page, Card, Tabs, ActionButton, …)
    LecturerForm.tsx   create/edit a lecturer (admin directory and lecturer profile)
  lib/
    supabase.ts        client, rpc() helper, Arabic error messages
    session.tsx        signed-in user + staff role (via the whoami RPC)
    useAsync.ts        load-on-mount hook with reload
    format.ts, types.ts
  pages/               one file per screen; pages/lecturer/ for the lecturer portal
```

Adding a screen: create `pages/MyScreen.tsx`, add a route in `App.tsx` and a link in `NAV` (`Layout.tsx`).
Anything privileged must be enforced in SQL (a `security definer` function that checks `private.is_admin()` or
`private.is_reviewer()`, or an RLS policy) — hiding a button is never the security boundary.

Backend pieces:

- `supabase/migrations/20261209000011_admin_review_committee.sql` — roles, review columns, RPCs, policies.
  Staff are scoped to one university (`private.staff_university()`); every admin RPC filters by it.
- `supabase/functions/review-worker/` — automatic check (`decision.ts`, `index.ts`) and email sending (`emails.ts`).
- `supabase/tests/review_committee_test.sql` — policy tests, run with every other test by `scripts/test-rls.sh`
  (needs Docker).
