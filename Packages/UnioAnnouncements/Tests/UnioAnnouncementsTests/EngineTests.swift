import Foundation
import Testing
@testable import UnioAnnouncements
import UnioDomain

@Suite struct ClassifierTests {
    let c = AnnouncementClassifier()
    let courses = [CourseCode("ENGL201"), CourseCode("PHYS102")]

    @Test func normalizesArabic() {
        #expect(ArabicText.normalize("إنذارٌ ٢٠٪") == "انذار 20%")
        #expect(ArabicText.normalize("المحاضرة") == "المحاضره")
    }

    @Test(arguments: [
        ("تم إلغاء محاضرة اليوم", AnnouncementCategory.cancellation),
        ("تغيير القاعة لمادة PHYS 102", .roomOrTimeChange),
        ("موعد الاختبار النصفي", .exam),
        ("تم رصد الدرجات", .grade),
        ("تسليم الواجب الثاني", .assignment),
        ("رابط المحاضرة https://meet.google.com/abc-defg-hij", .onlineClass),
        ("سداد الرسوم الدراسية", .finance),
        ("ورشة عمل عن البحث العلمي", .event),
        ("Midterm exam schedule", .exam),
        ("أهلاً بكم", .general),
    ])
    func categories(text: String, expected: AnnouncementCategory) {
        #expect(c.classify(title: text, body: "", knownCourses: courses).category == expected)
    }

    @Test func attendanceWarningWithPercentAndCourse() {
        let r = c.classify(title: "إنذار غياب", body: "نسبة غيابك في مقرر ENGL 201 بلغت ١٥٪", knownCourses: courses)
        #expect(r.category == .academicWarning)
        #expect(r.priority == .urgent)
        #expect(r.courseCode == CourseCode("ENGL201"))
        #expect(r.attendanceWarning == AttendanceWarning(courseCode: CourseCode("ENGL201"), percent: 15, level: .warning))
    }

    @Test func denialDetected() {
        let r = c.classify(title: "Absence warning", body: "You are debarred from PHYS102 (26%)", knownCourses: courses)
        #expect(r.attendanceWarning?.level == .denial)
    }

    @Test func meetLinkAndUrgency() {
        let r = c.classify(title: "عاجل", body: "المحاضرة اليوم أونلاين https://meet.google.com/abc-defg-hij", knownCourses: courses)
        #expect(r.meetLink?.absoluteString == "https://meet.google.com/abc-defg-hij")
        #expect(r.priority == .urgent)
    }

    @Test func ignoresUnregisteredCodesWhenScheduleKnown() {
        #expect(CourseCodeExtractor.find(in: "Room B 101 for MATH 101", known: courses) == nil)
        #expect(CourseCodeExtractor.find(in: "MATH 101", known: []) == CourseCode("MATH101"))
    }
}

@Suite struct EngineTests {
    func item(_ id: String, _ title: String, _ body: String = "", source: Announcement.Source = .email,
              at seconds: TimeInterval = 1_796_900_000, read: Bool = false) -> Announcement {
        Announcement(id: id, source: source, sender: nil, title: title, body: body,
                     receivedAt: Date(timeIntervalSince1970: seconds), isRead: read)
    }

    @Test func dedupesAcrossSourcesAndRanks() async {
        let engine = AnnouncementEngine()
        let out = await engine.process([
            item("1", "ورشة عمل", at: 1_796_900_000),
            item("2", "إلغاء محاضرة ENGL201", "تم إلغاء محاضرة اليوم لمادة ENGL201 بسبب ظرف طارئ", at: 1_796_900_100),
            item("3", "إلغاء محاضرة ENGL201", "نفس الإعلان", source: .classroom, at: 1_796_900_200),
            item("4", "موعد الاختبار", at: 1_796_900_300, read: true),
        ], knownCourses: [CourseCode("ENGL201")])
        #expect(out.announcements.map(\.id) == ["2", "1", "4"])
        #expect(out.announcements.first?.summary == "تم إلغاء محاضرة اليوم لمادة ENGL201 بسبب ظرف طارئ")
    }

    @Test func collectsOnlineLinksPerCourse() async {
        let out = await AnnouncementEngine().process([
            item("1", "PHYS102 online today", "Join https://meet.google.com/abc-defg-hij"),
        ], knownCourses: [CourseCode("PHYS102")])
        #expect(out.onlineLinks[CourseCode("PHYS102")]?.host == "meet.google.com")
    }

    @Test func extractiveSkipsGreeting() async {
        let s = await ExtractiveSummarizer().summarize(title: "t", body: "السلام عليكم ورحمة الله\nنود إبلاغكم بتأجيل الاختبار إلى الأسبوع القادم.")
        #expect(s == "نود إبلاغكم بتأجيل الاختبار إلى الأسبوع القادم")
    }
}
