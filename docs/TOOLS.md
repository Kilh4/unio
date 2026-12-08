# TOOLS — 50 أداة من GitHub لـ Unio

> بيانات النجوم والرخص وآخر تحديث مأخوذة من GitHub API بتاريخ 2026-12-08. «آخر تحديث» = آخر push.

**معايير القبول:** SPM أو أداة CLI، iOS 17+ / Swift 6، رخصة MIT/Apache/BSD، نشاط خلال ~12 شهر (أو استقرار واضح)، وما تجمع أو ترسل بيانات لطرف ثالث. كل أداة استُبدلت من القائمة الأولية مذكورة في القسم الأخير.


## الشبكات وتحليل HTML وPDF

| # | الأداة | وش تسوي | ليش تفيد Unio | الرخصة | ⭐ | issues | آخر تحديث | القرار |
|---|---|---|---|---|---|---|---|---|
| 1 | [scinfu/SwiftSoup](https://github.com/scinfu/SwiftSoup) | محلل HTML بأسلوب jsoup بـ Swift خالص | قلب طبقة SIS: نحلل printstudschedule و gradestranscript بـ CSS selectors، ويشتغل على Linux فنختبر المحللات في CI | MIT | 5,147 | 0 | 2026-12-07 | **نستخدمها الآن** |
| 2 | [Alamofire/Alamofire](https://github.com/Alamofire/Alamofire) | أشهر مكتبة HTTP لـ Swift | بديل جاهز لو احتجنا multipart/interceptors؛ حالياً URLSession + async يكفي ويقلل الاعتماديات | MIT | 42,396 | 44 | 2026-12-06 | **احتياط** |
| 3 | [kean/Get](https://github.com/kean/Get) | عميل HTTP خفيف مبني على async/await | مرجع ممتاز لتصميم HTTPClient الخاص فينا (Request/Response typed) بدون إضافته | MIT | 989 | 8 | 2024-10-15 | **مرجع فقط** |
| 4 | [kean/Nuke](https://github.com/kean/Nuke) | تحميل وكاش الصور | صور المحاضرين ومواد Classroom لاحقاً | MIT | 8,701 | 27 | 2026-11-22 | **احتياط** |
| 5 | [kean/Pulse](https://github.com/kean/Pulse) | مسجّل شبكة على الجهاز | تصحيح أعطال SIS أثناء التطوير؛ ممنوع في نسخة الإنتاج لأنه يخزن الردود (HTML حساس) | MIT | 7,267 | 47 | 2026-12-06 | **احتياط (Debug فقط)** |
| 6 | [apple/swift-http-types](https://github.com/apple/swift-http-types) | أنواع HTTP موحدة من Apple | أنواع Request/Response نظيفة لطبقة Networking بدون ربطها بـ Foundation | Apache-2.0 | 1,042 | 23 | 2026-11-17 | **مرجع فقط** |

## التخزين المحلي والكاش وKeychain والأمان

| # | الأداة | وش تسوي | ليش تفيد Unio | الرخصة | ⭐ | issues | آخر تحديث | القرار |
|---|---|---|---|---|---|---|---|---|
| 7 | [groue/GRDB.swift](https://github.com/groue/GRDB.swift) | SQLite بـ Swift مع Migrations وValueObservation | قاعدة البيانات المحلية (مصدر الحقيقة)، تشتغل داخل App Group للودجات، ترحيل إصدارات صريح، وقابلة للاختبار — أنضج من SwiftData للحزم المستقلة | MIT | 8,772 | 12 | 2026-12-08 | **نستخدمها الآن** |
| 8 | [kishikawakatsumi/KeychainAccess](https://github.com/kishikawakatsumi/KeychainAccess) | غلاف بسيط لـ Keychain | آخر تحديث 2024؛ نكتب CredentialStore خاص فوق Security.framework (أقل من 150 سطر) ونستلهم منها | MIT | 8,266 | 55 | 2024-05-31 | **مرجع فقط** |
| 9 | [evgenyneu/keychain-swift](https://github.com/evgenyneu/keychain-swift) | غلاف Keychain آخر | نفس السبب أعلاه | MIT | 3,011 | 82 | 2024-05-26 | **مرجع فقط** |
| 10 | [sindresorhus/Defaults](https://github.com/sindresorhus/Defaults) | UserDefaults مُنمّطة | الإعدادات غير الحساسة (المظهر، أوقات التنبيه)؛ @AppStorage يكفي حالياً | MIT | 2,505 | 23 | 2026-06-23 | **احتياط** |
| 11 | [apple/swift-collections](https://github.com/apple/swift-collections) | OrderedDictionary/Deque/Heap | ترتيب الخلاصة وإزالة التكرار في محرك الإعلانات | Apache-2.0 | 4,563 | 84 | 2026-11-30 | **نستخدمها الآن** |
| 12 | [apple/swift-log](https://github.com/apple/swift-log) | واجهة تسجيل موحدة | نستخدم os.Logger مباشرة مع privacy: .private، وهذي فقط لو احتجنا تسجيل في اختبارات Linux | Apache-2.0 | 4,063 | 21 | 2026-12-04 | **احتياط** |

## البنية والمعمارية وحقن الاعتماديات

| # | الأداة | وش تسوي | ليش تفيد Unio | الرخصة | ⭐ | issues | آخر تحديث | القرار |
|---|---|---|---|---|---|---|---|---|
| 13 | [pointfreeco/swift-composable-architecture](https://github.com/pointfreeco/swift-composable-architecture) | إطار TCA | قوي لكن ثقيل ومخالف لقرار MVVM بدون ADR | MIT | 15,044 | 31 | 2026-11-05 | **مرجع فقط** |
| 14 | [pointfreeco/swift-dependencies](https://github.com/pointfreeco/swift-dependencies) | حقن اعتماديات بأسلوب Environment | بديل Factory؛ أثقل قليلاً ويجر اعتماديات pointfree | MIT | 2,207 | 16 | 2026-10-30 | **احتياط** |
| 15 | [hmlongco/Factory](https://github.com/hmlongco/Factory) | حاوية DI خفيفة وآمنة وقت الترجمة | حاوية Composition Root فقط، مع Constructor Injection في كل مكان آخر | MIT | 2,941 | 1 | 2026-12-05 | **نستخدمها الآن** |
| 16 | [pointfreeco/swift-sharing](https://github.com/pointfreeco/swift-sharing) | حالة مشتركة مع حفظ | GRDB + Observation يغطون الحاجة | MIT | 806 | 10 | 2026-12-03 | **مرجع فقط** |
| 17 | [apple/swift-async-algorithms](https://github.com/apple/swift-async-algorithms) | debounce/merge/throttle لـ AsyncSequence | دمج تدفقات المزامنة، تقييد التحديث، ودمج مصادر الخلاصة | Apache-2.0 | 3,718 | 101 | 2026-11-23 | **نستخدمها الآن** |

## مكونات واجهة SwiftUI جاهزة

| # | الأداة | وش تسوي | ليش تفيد Unio | الرخصة | ⭐ | issues | آخر تحديث | القرار |
|---|---|---|---|---|---|---|---|---|
| 18 | [SwiftUIX/SwiftUIX](https://github.com/SwiftUIX/SwiftUIX) | توسعات SwiftUI ضخمة | كبيرة جداً؛ نأخذ منها أفكار فقط | MIT | 8,209 | 33 | 2026-09-18 | **مرجع فقط** |
| 19 | [siteline/swiftui-introspect](https://github.com/siteline/swiftui-introspect) | الوصول لعناصر UIKit تحت SwiftUI | حالات خاصة (مثلاً ScrollView) لو احتجنا | MIT | 6,583 | 0 | 2026-11-22 | **احتياط** |
| 20 | [exyte/PopupView](https://github.com/exyte/PopupView) | نوافذ منبثقة وToasts | نكتب Toast خاص بنظام التصميم بدلها | MIT | 4,064 | 2 | 2026-12-06 | **احتياط** |
| 21 | [elai950/AlertToast](https://github.com/elai950/AlertToast) | تنبيهات Toast جاهزة | آخر تحديث 2024 ومشاكل مفتوحة | MIT | 2,443 | 32 | 2024-11-12 | **مرجع فقط** |
| 22 | [markiv/SwiftUI-Shimmer](https://github.com/markiv/SwiftUI-Shimmer) | تأثير Shimmer للـ Skeleton | صغيرة جداً؛ نكتب modifier خاص (20 سطر) مع احترام تقليل الحركة | MIT | 1,702 | 7 | 2024-08-14 | **مرجع فقط** |
| 23 | [SvenTiigi/WhatsNewKit](https://github.com/SvenTiigi/WhatsNewKit) | شاشة «وش الجديد» | مفيدة بعد التحديثات؛ لاحقاً | MIT | 4,441 | 10 | 2024-10-10 | **احتياط** |
| 24 | [gonzalezreal/swift-markdown-ui](https://github.com/gonzalezreal/swift-markdown-ui) | عرض Markdown في SwiftUI | عرض نصوص الإعلانات والإيميلات المنسقة؛ AttributedString يكفي مبدئياً | MIT | 3,942 | 62 | 2025-12-28 | **احتياط** |
| 25 | [SFSafeSymbols/SFSafeSymbols](https://github.com/SFSafeSymbols/SFSafeSymbols) | أسماء SF Symbols آمنة وقت الترجمة | كل أيقونات التطبيق بدون أخطاء نصية، ومع فحص توفر الرمز حسب إصدار iOS | MIT | 1,901 | 13 | 2026-11-15 | **نستخدمها الآن** |

## الحركة والأنيميشن والتأثيرات والـ Haptics

| # | الأداة | وش تسوي | ليش تفيد Unio | الرخصة | ⭐ | issues | آخر تحديث | القرار |
|---|---|---|---|---|---|---|---|---|
| 26 | [airbnb/lottie-ios](https://github.com/airbnb/lottie-ios) | أنيميشن Lottie | حجم كبير؛ SwiftUI الأصلي (PhaseAnimator/KeyframeAnimator) يكفي | Apache-2.0 | 26,964 | 48 | 2026-11-30 | **احتياط** |
| 27 | [EmergeTools/Pow](https://github.com/EmergeTools/Pow) | تأثيرات انتقال وتغيير جاهزة مع Haptics | لمسات «واو» مدروسة: ظهور درجة جديدة، تسليم الواجبات، مع احترام Reduce Motion | MIT | 4,440 | 20 | 2026-04-13 | **نستخدمها الآن** |
| 28 | [simibac/ConfettiSwiftUI](https://github.com/simibac/ConfettiSwiftUI) | تأثير قصاصات احتفالي | Pow + Vortex يغطيان الاحتفال | MIT | 2,476 | 9 | 2026-01-05 | **احتياط** |
| 29 | [twostraws/Vortex](https://github.com/twostraws/Vortex) | محرك جزيئات SwiftUI عالي الأداء | خلفية «الكرات المتدرجة» الحية واحتفال نهاية الاختبارات | MIT | 1,598 | 11 | 2026-11-25 | **احتياط** |
| 30 | [krzysztofzablocki/Inject](https://github.com/krzysztofzablocki/Inject) | Hot reload لـ SwiftUI | تسريع تلميع الواجهة على Mac؛ أداة تطوير فقط | MIT | 3,501 | 0 | 2026-04-29 | **احتياط (Debug)** |
| 31 | [johnno1962/InjectionIII](https://github.com/johnno1962/InjectionIII) | محرك الحقن خلف Inject | يُستخدم مع Inject | MIT | 4,661 | 5 | 2026-10-05 | **احتياط (Debug)** |

## التقويم والجداول والرسوم البيانية

| # | الأداة | وش تسوي | ليش تفيد Unio | الرخصة | ⭐ | issues | آخر تحديث | القرار |
|---|---|---|---|---|---|---|---|---|
| 32 | [richardtop/CalendarKit](https://github.com/richardtop/CalendarKit) | عرض يومي/أسبوعي بأسلوب تقويم Apple | مرجع لتصميم الشبكة الزمنية؛ نبنيها بـ SwiftUI Layout خاص لدعم RTL كامل | MIT | 2,705 | 35 | 2026-12-06 | **مرجع فقط** |
| 33 | [WenchaoD/FSCalendar](https://github.com/WenchaoD/FSCalendar) | تقويم شهري UIKit | آخر تحديث 2024 و503 مشكلة مفتوحة | MIT | 10,625 | 503 | 2024-08-10 | **مرجع فقط** |
| 34 | [airbnb/HorizonCalendar](https://github.com/airbnb/HorizonCalendar) | تقويم عالي الأداء من Airbnb | التقويم الأكاديمي الشهري لو احتجنا أكثر من DatePicker | Apache-2.0 | 3,169 | 66 | 2026-10-19 | **احتياط** |
| 35 | [ChartsOrg/Charts](https://github.com/ChartsOrg/Charts) | رسوم بيانية (MPAndroidChart لـ iOS) | Swift Charts الأصلي يغطي رسم تطور المعدل | Apache-2.0 | 27,959 | 978 | 2026-03-07 | **مرجع فقط** |
| 36 | [pointfreeco/swift-clocks](https://github.com/pointfreeco/swift-clocks) | Clock قابل للتحكم (TestClock/ImmediateClock) | العد التنازلي للمحاضرة والاختبار والتنبيهات قابلة للاختبار بدون انتظار | MIT | 352 | 5 | 2026-12-07 | **نستخدمها الآن** |

## تكامل Google (تسجيل دخول، Gmail، Classroom)

| # | الأداة | وش تسوي | ليش تفيد Unio | الرخصة | ⭐ | issues | آخر تحديث | القرار |
|---|---|---|---|---|---|---|---|---|
| 37 | [google/GoogleSignIn-iOS](https://github.com/google/GoogleSignIn-iOS) | تسجيل دخول Google الرسمي | مرحلة Google لاحقاً (بعد SIS) | Apache-2.0 | 766 | 89 | 2026-12-05 | **احتياط (مرحلة لاحقة)** |
| 38 | [google/google-api-objectivec-client-for-rest](https://github.com/google/google-api-objectivec-client-for-rest) | مكتبة Google APIs الرسمية (Gmail/Classroom) | Objective-C وثقيلة؛ نفضّل REST مباشر بـ Codable على Gmail وClassroom | Apache-2.0 | 858 | 1 | 2026-12-07 | **مرجع فقط** |
| 39 | [openid/AppAuth-iOS](https://github.com/openid/AppAuth-iOS) | OAuth 2 + PKCE معياري | بديل GoogleSignIn لو احتجنا تحكم أدق في الصلاحيات | Apache-2.0 | 2,050 | 231 | 2026-12-03 | **احتياط** |

## الاختبارات (Unit / Snapshot / UI)

| # | الأداة | وش تسوي | ليش تفيد Unio | الرخصة | ⭐ | issues | آخر تحديث | القرار |
|---|---|---|---|---|---|---|---|---|
| 40 | [pointfreeco/swift-snapshot-testing](https://github.com/pointfreeco/swift-snapshot-testing) | Snapshot tests للواجهات | لقطات فاتح/داكن، عربي/إنجليزي، أحجام خط | MIT | 4,404 | 227 | 2026-10-21 | **نستخدمها الآن** |
| 41 | [pointfreeco/swift-custom-dump](https://github.com/pointfreeco/swift-custom-dump) | مقارنة ومخرجات مقروءة للقيم | فروقات واضحة عند فشل اختبارات المحللات | MIT | 892 | 7 | 2026-12-06 | **نستخدمها الآن** |
| 42 | [Quick/Nimble](https://github.com/Quick/Nimble) | Matchers تعبيرية | Swift Testing (#expect) الأصلي يكفي | Apache-2.0 | 4,834 | 31 | 2026-05-04 | **مرجع فقط** |
| 43 | [Quick/Quick](https://github.com/Quick/Quick) | إطار BDD | نفس السبب: Swift Testing | Apache-2.0 | 9,822 | 49 | 2026-05-18 | **مرجع فقط** |

## أدوات التطوير وجودة الكود والبناء والنشر

| # | الأداة | وش تسوي | ليش تفيد Unio | الرخصة | ⭐ | issues | آخر تحديث | القرار |
|---|---|---|---|---|---|---|---|---|
| 44 | [realm/SwiftLint](https://github.com/realm/SwiftLint) | فحص أسلوب الكود | CI + قواعد تمنع import مخالف للطبقات | MIT | 19,815 | 532 | 2026-12-05 | **نستخدمها الآن** |
| 45 | [nicklockwood/SwiftFormat](https://github.com/nicklockwood/SwiftFormat) | تنسيق الكود تلقائياً | تنسيق موحد | MIT | 8,968 | 298 | 2026-12-07 | **نستخدمها الآن** |
| 46 | [yonaskolb/XcodeGen](https://github.com/yonaskolb/XcodeGen) | توليد مشروع Xcode من YAML | المشروع ما يُعدّل يدوياً، وينبني على GitHub Actions | MIT | 9,015 | 384 | 2026-12-08 | **نستخدمها الآن** |
| 47 | [fastlane/fastlane](https://github.com/fastlane/fastlane) | أتمتة البناء والتوقيع والرفع | رفع TestFlight من GitHub Actions بما إن جهازك ويندوز | MIT | 42,602 | 520 | 2026-12-08 | **نستخدمها الآن** |
| 48 | [SwiftGen/SwiftGen](https://github.com/SwiftGen/SwiftGen) | توليد كود للموارد | String Catalogs + Asset symbols في Xcode تغني عنه | MIT | 9,546 | 159 | 2026-12-03 | **مرجع فقط** |

## مراجع تصميم ومستودعات مفتوحة للتعلم منها

| # | الأداة | وش تسوي | ليش تفيد Unio | الرخصة | ⭐ | issues | آخر تحديث | القرار |
|---|---|---|---|---|---|---|---|---|
| 49 | [moodlehq/moodleapp](https://github.com/moodlehq/moodleapp) | تطبيق Moodle الرسمي | أسماء دوال Web Service وسلوك token.php للإصدارات القديمة | Apache-2.0 | 1,013 | 10 | 2026-12-04 | **مرجع فقط** |
| 50 | [dkhamsing/open-source-ios-apps](https://github.com/dkhamsing/open-source-ios-apps) | قائمة تطبيقات iOS مفتوحة المصدر | أمثلة SwiftUI حقيقية (تقويم، ودجات، Live Activities) | CC0-1.0 | 53,706 | 5 | 2026-12-08 | **مرجع فقط** |

## المختار النهائي (14 حزمة/أداة)

| الحزمة | الوحدة اللي تستخدمها | السبب |
|---|---|---|
| SwiftSoup | UnioSIS | تحليل HTML صفحات SIS، ويشتغل على Linux للاختبار في CI |
| GRDB.swift | UnioPersistence | مصدر الحقيقة المحلي، Migrations، ValueObservation → AsyncStream، يعمل في App Group مع الودجات |
| Factory | UnioApp (Composition Root فقط) | DI خفيف وآمن، بدون Singletons مخفية في الميزات |
| swift-async-algorithms | UnioSync, UnioAnnouncements | دمج/تقييد تدفقات المزامنة |
| swift-collections | UnioAnnouncements | OrderedDictionary لإزالة التكرار في الخلاصة |
| SFSafeSymbols | UnioDesignSystem | أيقونات آمنة وقت الترجمة |
| Pow | UnioDesignSystem | تأثيرات وHaptics مدروسة |
| swift-clocks | UnioCore + الاختبارات | عدّ تنازلي وتنبيهات قابلة للاختبار |
| swift-snapshot-testing | اختبارات الميزات | لقطات الواجهات |
| swift-custom-dump | كل الاختبارات | فروقات مقروءة |
| SwiftLint | CI | جودة + منع import مخالف |
| SwiftFormat | CI | تنسيق |
| XcodeGen | البناء | توليد المشروع |
| fastlane | CI/CD | TestFlight من GitHub Actions |

**من نظام Apple بدل مكتبات:** Swift Charts (المعدل)، WidgetKit، ActivityKit، App Intents، PDFKit (جداول الاختبارات)، LocalAuthentication، Security.framework (Keychain)، BackgroundTasks، UserNotifications، EventKit، NaturalLanguage + Foundation Models (التلخيص على الجهاز)، Swift Testing.

**ليش GRDB بدل SwiftData؟** نحتاج: (1) حزمة Persistence مستقلة تُختبر بدون تطبيق، (2) قراءة من الودجات وShare Extension عبر App Group بأمان، (3) Migrations صريحة، (4) Swift 6 strict concurrency بدون مشاكل `ModelContext`. GRDB يحقق الأربعة.

## استبدالات من القائمة الأولية

- `danielgindi/Charts` انتقل إلى `ChartsOrg/Charts` (نفس المشروع).
- `googleapis/google-api-objectivec-client-for-rest` اسمه الحالي `google/google-api-objectivec-client-for-rest`.
- `apple/swift-log` و`SwiftGen` و`tuist` و`vsouza/awesome-ios` و`matteocrippa/awesome-swift`: فُحصت؛ tuist (MIT) بديل XcodeGen لو كبر المشروع، والقوائم المرجعية ممتازة لكن خارج الخمسين.
- أُضيفت `twostraws/Vortex` و`airbnb/HorizonCalendar` و`pointfreeco/swift-clocks` و`pointfreeco/swift-custom-dump` و`kean/Pulse` و`apple/swift-http-types` لأنها أنسب من مرشّحين قدامى (مثل `markiv/SwiftUI-Shimmer` المتوقفة منذ 2024 بقيت كمرجع فقط).
- مكتبات Haptics مستقلة (Haptica 2025، Haptico 2025) استُبعدت: `sensoryFeedback` في SwiftUI يغطيها.
