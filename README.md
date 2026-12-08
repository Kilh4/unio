# Unio

تطبيق iOS شخصي لحياتك الجامعية في كليات الأصالة: الجدول، القاعات، الدرجات والمعدل، الاختبارات وتعارضاتها، الحضور.

> **تطبيق شخصي غير رسمي، غير تابع لكليات الأصالة.** لا يُنشر في App Store باسم الجامعة.

## الخصوصية باختصار
- تسجيل الدخول يتم داخل صفحة الجامعة الحقيقية (WebView). التطبيق ما يشوف كلمة المرور.
- كل الطلبات HTTPS إلى `sis.alasala.edu.sa` فقط. لا خادم وسيط، لا Firebase، لا تحليلات.
- الكوكيز في Keychain على الجهاز فقط، والتطبيق مقفول بـ Face ID.
- طلبات قراءة فقط (GET)، وتحديث بالخلفية مرة كل 30 دقيقة كحد أقصى.

## وش جاهز (المرحلة 1: بيانات SIS)
- اليوم: المحاضرة الجاية + عدّ تنازلي + زر الانضمام للأونلاين، جدول اليوم، المعدل والساعات، أقرب اختبار.
- الجدول: يومي وأسبوعي.
- الدرجات: رسم المعدل، حاسبة "لو جبت كذا"، المعدل المستهدف، تنبيه الإنذار الأكاديمي.
- الاختبارات: استيراد PDF، كشف التعارضات وحلها بالبدائل.
- المواد والحضور: تسجيل غياب بلمسة، نسبة الغياب، تنبيه 15% وحرمان 25%.
- ودجات + إشعارات للمحاضرات والاختبارات والتغييرات.
- الإعلانات: إيميل الجامعة وGoogle Classroom (قراءة فقط) مصنفة ومرتبة حسب الأهمية على جهازك، مع إنذارات الغياب وروابط Meet والواجبات.
- المالية: كشف الحساب ورسوم الفصل والمبلغ المستحق.
- Live Activity للمحاضرة الجاية في الجزيرة الديناميكية وشاشة القفل.
- سيري: "وش محاضرتي الجاية في Unio"، "كم معدلي"، "سجل غياب"، وغيرها.
- مساحة المواد المشتركة (Supabase): ملفات ومحاضرات مسجلة ومراجع وكتب ونماذج سابقة لكل مادة، بحساب منفصل عن حساب الجامعة.

### ربط قوقل (مرة وحدة)
1. في [Google Cloud Console](https://console.cloud.google.com/) سوّ مشروع وفعّل Gmail API وGoogle Classroom API.
2. OAuth consent screen: نوع External، وضيف إيميلك الجامعي كـ Test user.
3. Credentials → OAuth client ID → iOS، والـ Bundle ID `app.unio.ios`.
4. حط الـ Client ID في GitHub Secrets باسم `UNIO_GOOGLE_CLIENT_ID`.
ملاحظة: التطبيق في وضع Testing عند قوقل يطلب إعادة الربط كل 7 أيام. هذا من قوقل، وتقدر تتجنبه بطلب التحقق من التطبيق لاحقاً.

## التشغيل من الصفر وأنت على Windows (بدون Mac)

ما تقدر تبني تطبيق iOS على Windows مباشرة، لكن GitHub Actions يعطيك أجهزة macOS سحابية.

1. **حساب GitHub** + مستودع **خاص** (private) فيه هذا الكود.
2. **CI تلقائي:** أول ما ترفع الكود، `ci.yml` يشغّل اختبارات Linux وفحص المعمارية وبناء التطبيق على محاكي iOS (بدون توقيع). هذا يتأكد إن الكود يترجم.
3. **حساب Apple Developer** (للتثبيت على جوالك):

   | | مجاني (Apple ID عادي) | مدفوع (99$ سنوياً) |
   |---|---|---|
   | طريقة التثبيت | يحتاج Mac أو أداة مثل Sideloadly من Windows | TestFlight من GitHub Actions مباشرة |
   | مدة صلاحية التطبيق | **7 أيام** ثم لازم تعيد التوقيع | 90 يوم لكل نسخة TestFlight |
   | الودجات وApp Groups | محدودة | كاملة |
   | الخلاصة | للتجربة السريعة | **الموصى به** |

4. **TestFlight (الحساب المدفوع):** في App Store Connect سوّ App ID باسم `app.unio.ios` (و`app.unio.ios.widgets`) وApp Group `group.app.unio.ios`، وأنشئ مفتاح API. بعدين في GitHub → Settings → Secrets أضف:
   `UNIO_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` (base64), `MATCH_PASSWORD`, `MATCH_GIT_URL`.
   ثم Actions → **TestFlight** → Run workflow. النسخة توصلك في تطبيق TestFlight على جوالك (اختبار داخلي فقط، مو App Store).
5. افتح التطبيق، سجّل دخولك في صفحة الجامعة، وخلاص.

## للمطورين
```
Packages/        حزم SPM محلية (Domain, SIS, Persistence, Sync, ...)
Packages/Features/  الشاشات (ViewModels تُختبر على Linux)
App/             نقطة الدخول + AppContainer
Extensions/      الودجات
docs/            ARCHITECTURE, DESIGN, TOOLS, SIS_MAP, ADRs
```
- اختبارات بدون Mac: `swift test --package-path Packages/UnioSIS` (أو أي حزمة غير واجهات).
- على Mac: `brew install xcodegen && xcodegen generate && open Unio.xcodeproj`.
- قواعد المعمارية: `scripts/check-architecture.sh`.
- ملفات الاختبار (fixtures) مصطنعة ومجهّلة بالكامل. لا تضف HTML حقيقي من حسابك.

شوف [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) و[docs/adr](docs/adr).
