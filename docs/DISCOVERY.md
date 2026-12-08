# DISCOVERY — المرحلة 0: استكشاف SIS و Google

> تاريخ الفحص: 2026-12-08 · كل الطلبات كانت قراءة فقط وبدون أي بيانات دخول.

## 1) ملخص القرار

**القرار: الخيار C (هجين) — B هو المصدر الأساسي، A إضافة إن توفّر، والـ WebView احتياط.**

> تحديث بعد تسجيل الدخول: صفحات الطالب كلها مخصّصة، والجدول متاح كـ **GET نظيف** عبر `/sis/students/printstudschedule/?semester_id=…&schedule_type=…`، والسجل الأكاديمي GET واحد. هذا يجعل B بسيطاً وخفيفاً على الخادم (2–4 طلبات لكل مزامنة). التفاصيل في `SIS_MAP.md`. المقياس **من 4.00**. **لا توجد صفحة حضور وغياب**.

- **A — خدمات Moodle للجوال:** خدمات الويب **مفعّلة عموماً** على الخادم (`token.php` و `webservice/rest/server.php` يردّون JSON منظّم). يبقى سؤال واحد ما نقدر نجاوبه بدون دخول: هل خدمة `moodle_mobile_app` مفعّلة لحساب الطالب؟ ← اختبار من سطر واحد تسويه أنت (القسم 5).
- **لكن** صفحات الطالب المهمة (الجدول، الدرجات، المعدل، الحضور، المالية) موجودة تحت `/sis/students/...` وهذي **إضافة مخصّصة للجامعة وليست من Moodle الأساسي**، فالغالب أنها **ما لها دوال Web Service**. يعني حتى لو A اشتغل، بيعطينا بس: معلومات الحساب، المقررات المسجلة في Moodle، وربما التقويم.
- **B — جلسة ويب + تحليل HTML بـ SwiftSoup** هو المصدر الأساسي لبيانات SIS المخصّصة.
- **C — WebView** كاحتياط أخير للصفحات اللي يصعب تحليلها (مثلاً كشف الحساب لو كان PDF أو جدول معقد).

## 2) الحقائق المكتشفة

| البند | النتيجة | الدليل |
|---|---|---|
| إصدار Moodle | **2.7.x** (أحدث قسم في `lib/upgrade.txt` هو `2.6.4 / 2.7.1`، ولا يوجد قسم 2.8) | `/lib/upgrade.txt` مكشوف للعامة |
| YUI | 3.15.0 (يطابق Moodle 2.7) | `yui_combo.php?rollup/3.15.0/...` |
| الخادم | Apache/2.4.29 (Ubuntu) — قديم | صفحة 404 |
| `admin/tool/mobile` | **غير موجود** (404) ← يؤكد إنه أقدم من 3.1، فلا يوجد Launch/SSO للتطبيق الرسمي | `/admin/tool/mobile/launch.php` |
| Web services | مفعّلة: `token.php` يرد `"A required parameter (username) was missing"` (لو كانت معطلة كان بيقول `enablewsdescription`) | `/login/token.php?service=moodle_mobile_app` |
| REST endpoint | يعمل: `invalidtoken` بصيغة JSON | `/webservice/rest/server.php` |
| الثيم | `clean` مع قالب دخول مخصّص `sis-login-*` | `login/index.html` |
| robots.txt | `Disallow: /` لكل الزواحف | `/robots.txt` |
| صفحة جدول الطالب | `/sis/students/studentschedule?lang=ar` ← بدون جلسة يرجع **303 إلى `/login/index.php`** | سجل HTTrack + اختبار مباشر |
| اكتشاف انتهاء الجلسة | أي 303/302 إلى `/login/index.php` = جلسة منتهية | نفس الاختبار |

### نموذج الدخول (من النسخة المحفوظة)
- `POST https://sis.alasala.edu.sa/login/index.php`، `id="sis-login-form"`، `autocomplete="off"`
- الحقول: `username` (نص)، `password`، `rememberusername` (checkbox، `value=1`)، `testcookies=1` (مخفي)
- **لا يوجد `logintoken`** (أُضيف في Moodle 3.x) ← متوافق مع 2.7.
- مبدّل اللغة: `GET /login/index.php?lang=ar|en`
- `M.cfg.sesskey` موجود في كل صفحة (نحتاجه لو صار في أي طلب POST مستقبلاً — لكن التطبيق قراءة فقط).

### الهوية البصرية من `login.css` (إلهام فقط، لا نسخ)
- **الأساسي:** عنابي/قرمزي `#C2003C` – `#C4003D`، مع تدرّج `135deg: #D70A4D → #BD003D → #990030`.
- **الداكن العميق:** `rgba(52,0,21,.88)`، `rgba(95,0,38,.70)` ← خلفيات «الكرات المتدرجة».
- **لون ثانوي خفيف:** بنفسجي `rgba(91,80,255,…)` في الـ orbs.
- **النص:** `#172033` (عنوان)، `#344054`، `#667085` (ثانوي)، `#98A2B3` (باهت).
- **الخلفيات:** `#FAFCFF` → `#EDF3FA`.
- **دلالية:** نجاح `#079455`، خطر `#B42318` على `#FFF1F2`.
- **أنصاف الأقطار:** 10–24pt (الكروت 16–24).
- الاقتراح لـ Unio: نأخذ العنابي كلون أساسي لكن بدرجة خاصة فينا (مثلاً أعمق/أدفأ) + لون مميّز ذهبي/رملي خفيف للهوية العربية، عشان ما يصير شكلنا نسخة من الموقع.

## 3) ملاحظات أمنية مهمّة

1. **ملفات HTTrack على جهازك فيها كلمة المرور كنص صريح** (`hts-cache/new.txt`, `new.zip`, `doit.log`) — راجع رسالتي في المحادثة: احذفها وغيّر كلمة المرور.
2. الخادم قديم (Moodle 2.7 صادر 2014، Apache 2.4.29): نتعامل معه بلطف شديد — كاش، حد أقصى للطلبات، وما نرسل إلا GET بعد الدخول.
3. `robots.txt` يمنع الزحف. التطبيق **ليس زاحفاً**: هو عميل شخصي يفتح صفحات حسابك أنت بنفس معدل إنسان تقريباً (مزامنة كل 30 دقيقة كحد أدنى، صفحة صفحة)، وبـ User-Agent واضح `Asalati/1.0 (personal student client)`.
4. في Moodle 2.7، `token.php` يستقبل كلمة المرور مباشرة ← لو استخدمناه، التطبيق يرسلها **فقط** إلى `https://sis.alasala.edu.sa/login/token.php` ويحفظ التوكن الناتج في Keychain، وما يحفظ كلمة المرور نفسها.

## 4) الهندسة المقترحة لمصدر البيانات (`DataSourceStrategy`)

```mermaid
flowchart LR
  A[Moodle WS token] -->|متاح؟| S1[site_info + courses + calendar]
  B[WKWebView login على صفحة الجامعة الأصلية] --> C[MoodleSession cookie → Keychain]
  C --> D[URLSession GET /sis/students/*]
  D --> E[SwiftSoup Parsers → DTO → Domain]
  E -->|فشل/تغيّر الهيكل| F[WebView + CSS injection]
```

- الدخول عبر **WKWebView على صفحة الجامعة الحقيقية** (أنت تكتب في صفحتهم)، ثم ننقل `MoodleSession` و `MOODLEID1_` إلى `URLSession`.
- **إعادة الدخول بـ Face ID:** خياران (القرار لك لاحقاً):
  - (1) نحفظ كلمة المرور في Keychain محمية بـ `.biometryCurrentSet` ونعبّي النموذج تلقائياً عند انتهاء الجلسة — أسلس.
  - (2) ما نحفظها أبداً، وعند انتهاء الجلسة نفتح صفحة الدخول وتكتبها أنت — أأمن لكن مزعج (جلسات Moodle تنتهي عادة خلال ساعات).

## 5) المطلوب منك لإكمال المرحلة 0

1. **اختبار خدمة الجوال (A):** شغّل هذا في PowerShell على جهازك (يسألك عن كلمة المرور بشكل مخفي، وما تمر علي):
   ```powershell
   $c = Get-Credential -UserName "<رقمك الجامعي>" -Message "SIS"
   Invoke-RestMethod -Method Post -Uri "https://sis.alasala.edu.sa/login/token.php" -Body @{username=$c.UserName; password=$c.GetNetworkCredential().Password; service="moodle_mobile_app"}
   ```
   - لو رجع `token` ← **لا تلصقه لي**، فقط قل «رجع توكن». بعدها نكمل نختبر الدوال المتاحة.
   - لو رجع `servicenotavailable` أو `Web service is not available` ← A غير متاح للطلاب، ونعتمد B بالكامل.
2. **خريطة SIS:** سجّل دخولك بنفسك في نافذة المتصفح المدمج في تطبيق Claude (فتحتها على موقع SIS)، وبعدها أتصفح أنا صفحات `/sis/students/...` قراءة فقط وأكتب `SIS_MAP.md` بأمثلة مجهّلة.
3. **Google:** جرّب تسجّل دخول بحسابك الجامعي في أي تطبيق خارجي يطلب صلاحية Gmail (أو نجربها لاحقاً من نسخة التطبيق الأولى). لو ظهرت رسالة «تم حظر هذا التطبيق من قبل المسؤول» ← نروح للخطة البديلة (تحويل الإيميلات + Share Extension).
