# SIS_MAP — خريطة صفحات الطالب

> فُحصت 2026-12-08 بجلسة الطالب نفسه، طلبات قراءة فقط بفاصل 1.5 ثانية. كل الأمثلة **مجهّلة كأشكال** (A = حرف كبير، a = صغير، 9 = رقم). لا يوجد أي HTML أو بيانات حقيقية في هذا الملف.

## 0) قواعد عامة
- الإطار: صفحات مخصّصة داخل Moodle 2.7 (ثيم clean + Bootstrap 2 + jQuery/blockUI). الحاوية: `div.sis-container` والعنوان `.sis-caption`.
- **الواجهة الإنجليزية افتراضية** في هذه الصفحات (حتى مع `lang=ar`). المحلل يعتمد على الإنجليزية.
- **نمط AJAX:** الفلترة ترسل `POST` إلى `/sis/studentsajx/<action>/<base64>` حيث `<base64>` = `optcontroller=students|optaction=<action>`، والرد HTML يُحقن في `#ajaxlist`.
- **انتهاء الجلسة:** أي رد 303/302 إلى `/login/index.php`.
- `M.cfg.sesskey` موجود في كل صفحة؛ لا نحتاجه لأننا لا نعدّل شيئاً.
- معرّف الفصل الحالي: `semester_id=27` = «First 2026» (قائمة `semester_id` فيها 29 فصلاً منذ 2016).

## 1) الصفحات ذات الأولوية

| # | الصفحة | الرابط | الطريقة | البيانات | الأولوية |
|---|---|---|---|---|---|
| 1 | **الجدول (نسخة الطباعة)** ⭐ | `GET /sis/students/printstudschedule/?semester_id={id}&schedule_type={1\|2}` | GET نظيف بدون AJAX | 1 = حسب المقرر، 2 = حسب الأيام | 🔴 أساسي |
| 2 | الجدول (الصفحة) | `/sis/students/studentschedule` + `POST /sis/studentsajx/studentschedule/…` | فلتر `semester_id`, `schedule_type` | نفس رقم 1 | احتياط |
| 3 | **السجل الأكاديمي** ⭐ | `GET /sis/students/gradestranscript` | GET | كل الفصول: المقرر، العنوان، CR، LG، PT + ملخص فصلي وتراكمي (EHR, QHR, QPT, GPA) + الحالة الأكاديمية | 🔴 أساسي |
| 4 | نتائج الفصل | `/sis/students/semesterresults` + `POST /sis/studentsajx/semesterresults/…` (`year_sem`) | AJAX | درجات الفصل الحالي (يرجع تنبيه إذا ما انتشرت النتائج) | 🔴 أساسي وقت الاختبارات |
| 5 | حاسبة المعدل | `POST /sis/studentsajx/gpacalculator` (`credit[i]`, `grade[i]`) → JSON | AJAX/JSON | `{"semester_gpa":…, "semester_credit":…}` | مرجع للمقياس فقط (نحسب محلياً) |
| 6 | كشف الحساب | `/sis/students/financialstatement` (POST `from_date`, `to_date`) | فلتر تاريخ | الحركات المالية | 🟠 |
| 7 | رسوم الفصل الحالي | `GET /sis/students/cursemesterfee` | GET | قائمة `dl.list-side-by-side` | 🟠 |
| 8 | الحالة العامة | `GET /sis/students/curgssstatus` | GET | جدول: Status, Reason, Year, Semester, Date | 🟡 |
| 9 | المتطلبات السابقة / الخطة | `GET /sis/students/courseprereq` | GET | 69 صفاً موزعة على متطلبات الجامعة/التخصص | 🟡 (للخطة الدراسية) |
| 10 | ملاحظات المرشد | `/sis/students/academicadvrems` (POST `advisor_id`) | فلتر | ملاحظات | 🟡 |
| 11 | الملفات الإلكترونية | `GET /sis/students/efiles` | GET | # / File name / Is Uploaded / Status / File | ⚪ |
| 12 | التسجيل | `GET /sis/students/register` | GET | فاضي حالياً (التسجيل مغلق) | ⚪ عرض فقط |
| 13 | جداول الشعب العامة | `/sis/students/sessionschedule` (POST `semester_id`, `college_id`, `department_id`) | فلتر | كل الشعب المطروحة | ⚪ لاحقاً |
| 14 | الملف الشخصي (Moodle) | `/user/profile.php?id={userid}` | GET | الاسم الأول للتحية | 🟡 |

**صفحات لا يلمسها التطبيق أبداً:** `onlinepayment`, `placementtestbooking`, `makemypoll`, `issueidcard`, `ieltscerti`, `informationconfirmation`, `admandregform`, `complaintslist`, `studentacrequests`, `change_password.php`, `logout.php` (أي شيء فيه إرسال أو تعديل).

## 2) تفاصيل المحللات

### 2.1 الجدول — `printstudschedule` (schedule_type=1، حسب المقرر)
- `table.print-table`: أول الصفوف ترويسة الجامعة (`.logo`, `.addrbase`, `.address`)، ثم `td.contenttd` فيه `dl.list-side-by-side` (Student ID / الاسم / التخصص / الفصل / التاريخ).
- صف ترويسة `th`: `Courses | Instructor | Credit Hours | Session ID`.
- كل صف مقرر:
  | العمود | الشكل | مثال مجهّل |
  |---|---|---|
  | Courses | `AAAA999 - Title` (أحياناً `AAAA999.` بنقطة زائدة ⚠️) | `ENGL201 - Sample Title` |
  | Instructor | `Aa. First Last` | `Dr. Xxxx Yyyy` |
  | Credit Hours | `9` | `3` |
  | Session ID | `AAAA` + أرقام = رمز المقرر + السنة + الفصل + **الشعبة** | `ENGL201202610006` |
- الجزء الثاني من نفس الصفحة فيه ترويسة `Day | Time | Classroom`.

### 2.2 الجدول — schedule_type=2 (حسب الأيام) ⭐ مصدر الوقت والقاعة
- صفوف بالأيام: `Sunday … Thursday`.
- الخلية الثانية تحتوي **عدة محاضرات ملتصقة**، شكل كل وحدة:
  `AAAA999  HH.MM - HH.MM  [A9999]  Aa. First Last`
  - الوقت بنقطة `08.00 - 09.15` (24 ساعة على الأغلب — **يحتاج تأكيد**).
  - القاعة بين أقواس مربعة `[B1234]`.
- المحلل يقسم بالـ regex: `([A-Z]{3,4}\d{3}\.?)\s*(\d{1,2}\.\d{2})\s*-\s*(\d{1,2}\.\d{2})\s*\[([^\]]+)\]\s*(.+?)(?=[A-Z]{3,4}\d{3}|$)` مع تفضيل عناصر DOM الداخلية إن وُجدت.

### 2.3 السجل الأكاديمي — `gradestranscript`
- `table.transcript` الأول: بيانات الطالب (ID، البريد).
- لكل فصل: جدول `table.table-striped` بأعمدة `Sem | Course | Title | CR | LG | PT`، يتبعه جدول ملخص بصفوف `Semester` و `Cumulative` وأعمدة `EHR | QHR | QPT | GPA` (أرقام `99.99`).
- في الأسفل: `Student Status` و `Academic Standing`.
- رموز خاصة شوهدت: `NP` (بدون نقاط). متوقع أيضاً `W`, `IP`, `DN` ← تُعامل كـ «بدون نقاط».

### 2.4 مقياس المعدل ✅ **من 4.00**
| A+ | A | B+ | B | C+ | C | D+ | D | F |
|---|---|---|---|---|---|---|---|---|
| 4.0 | 3.75 | 3.5 | 3.0 | 2.5 | 2.0 | 1.5* | 1.0 | 0 |

(*) D+ استنتاج من النمط؛ الباقي مؤكّد من السجل وحاسبة الجامعة نفسها.

## 3) فجوات مهمة (ما لقيتها في SIS)
1. **الحضور والغياب: لا توجد صفحة** في قائمة الطالب. البدائل: إنذارات الغياب من الإيميل، أو Moodle الأساسي (`mod/attendance`) إن وُجد في مقرراتك، أو إدخال يدوي. ← **يحتاج قرارك**.
2. **جدول الاختبارات: غير موجود في SIS** ← يأتي فقط كـ PDF من `studentaffairs@` (مطابق لخطتك).
3. **روابط الكلاسات الأونلاين:** غير موجودة في SIS ← من Classroom/الإيميل.
4. **تنسيق الوقت (12/24 ساعة)** يحتاج تأكيد بصري منك على جدولك.


## Finance (mapped 2026-12-09, counts and shapes only)

| Page | Request | Structure |
|---|---|---|
| Statement | `GET /sis/students/printstatement/?from_date=dd-mm-yyyy&to_date=dd-mm-yyyy` (same request the page's Print button makes) | `table.listing` rows: Date `dd/mm/yyyy`, Intake `First - 2026`, Remarks (`Kind \| detail \| ref`), Debit, Credit, Balance. First row = Opening Balance (empty date), last row = `Closing Balance:` with colspan 3. Rows sorted ascending. **Balance = previous − debit + credit; negative = owed.** |
| Current semester fee | `GET /sis/students/cursemesterfee` | two `dl.list-side-by-side`: College/Degree/Program/Major, then Tuition Fee (`SAR 9,999.99`), Student Scholarship, Scholarship Percentage (`99.99…%`), After Scholarship |
| Pay online | `/sis/students/onlinepayment` | opened in the browser only; the app never handles payments |

Other student pages found in the menu (not used yet): semesterresults (AJAX by `year_sem`), academicadvrems (AJAX by `advisor_id`), courseprereq, sessionschedule, register, gpacalculator, efiles, complaintslist.
No academic calendar page exists in the SIS.
