import Foundation
import UnioDomain

/// Fictional student data (no real names, IDs or grades).
public enum SampleData {
    public static let semester = Semester(id: 27, title: "First 2026", year: 2026, term: .first)
    public static let student = Student(studentID: "10000001", fullName: "فيصل تجريبي", major: "Electrical Engineering")

    static func course(_ code: String, _ title: String, _ hours: Int) -> Course {
        Course(code: CourseCode(code), title: title, creditHours: hours)
    }

    public static let sections: [CourseSection] = [
        CourseSection(sessionID: "ENGL201202610006", course: course("ENGL201", "Academic Writing", 3), instructor: "Dr. Sara Ahmed"),
        CourseSection(sessionID: "MATH202202610012", course: course("MATH202", "Calculus III", 4), instructor: "Dr. Omar Khalid"),
        CourseSection(sessionID: "PHYS102202610008", course: course("PHYS102", "Physics II", 3), instructor: "Dr. Lina Yousef"),
        CourseSection(sessionID: "EE210202610003", course: course("EE210", "Circuits Lab", 1), instructor: "Eng. Nasser Ali"),
        CourseSection(sessionID: "CS201202610002", course: course("CS201", "Data Structures", 3), instructor: "Dr. Huda Saleh"),
    ]

    static func meeting(_ code: String, _ day: Weekday, _ start: Int, _ startMin: Int, _ end: Int, _ endMin: Int,
                        room: String, online: Bool = false) -> ClassMeeting {
        let section = sections.first { $0.course.code == CourseCode(code) }!
        return ClassMeeting(sessionID: section.sessionID, courseCode: section.course.code, weekday: day,
                            start: TimeOfDay(hour: start, minute: startMin), end: TimeOfDay(hour: end, minute: endMin),
                            room: room, instructor: section.instructor,
                            mode: online ? .online(url: URL(string: "https://meet.google.com/abc-defg-hij")) : .inPerson)
    }

    public static let meetings: [ClassMeeting] = [
        meeting("ENGL201", .sunday, 8, 0, 9, 15, room: "B1204"),
        meeting("MATH202", .sunday, 10, 0, 12, 0, room: "C2101"),
        meeting("PHYS102", .monday, 14, 0, 16, 0, room: "Online - L4", online: true),
        meeting("CS201", .monday, 9, 0, 10, 15, room: "D105"),
        meeting("ENGL201", .tuesday, 8, 0, 9, 15, room: "B1204"),
        meeting("EE210", .tuesday, 17, 0, 19, 0, room: "E301"),
        meeting("CS201", .wednesday, 9, 0, 10, 15, room: "D105"),
        meeting("MATH202", .thursday, 13, 0, 14, 0, room: "Online - L2", online: true),
    ]

    public static let schedule = SemesterSchedule(semester: semester, sections: sections, meetings: meetings)

    public static let transcript: Transcript = {
        let grades = [
            Grade(semesterTitle: "2025 First", course: course("MATH101", "Calculus I", 4), letter: .a),
            Grade(semesterTitle: "2025 First", course: course("ENGL101", "English Composition", 3), letter: .bPlus),
            Grade(semesterTitle: "2025 First", course: course("PHYS101", "Physics I", 3), letter: .b),
            Grade(semesterTitle: "2025 Second", course: course("MATH102", "Calculus II", 4), letter: .aPlus),
            Grade(semesterTitle: "2025 Second", course: course("CS101", "Programming I", 3), letter: .a),
            Grade(semesterTitle: "2025 Second", course: course("CHEM101", "General Chemistry", 3), letter: .cPlus),
        ]
        let records = [
            GPARecord(semesterTitle: "2024 Second",
                      semester: .init(earnedHours: 12, qualityHours: 12, qualityPoints: 37.5, gpa: 3.13),
                      cumulative: .init(earnedHours: 12, qualityHours: 12, qualityPoints: 37.5, gpa: 3.13)),
            GPARecord(semesterTitle: "2025 First",
                      semester: .init(earnedHours: 10, qualityHours: 10, qualityPoints: 34.5, gpa: 3.45),
                      cumulative: .init(earnedHours: 22, qualityHours: 22, qualityPoints: 72, gpa: 3.27)),
            GPARecord(semesterTitle: "2025 Second",
                      semester: .init(earnedHours: 10, qualityHours: 10, qualityPoints: 34.75, gpa: 3.48),
                      cumulative: .init(earnedHours: 32, qualityHours: 32, qualityPoints: 106.75, gpa: 3.34)),
        ]
        return Transcript(grades: grades, records: records, academicStanding: "Good")
    }()

    public static func exams(relativeTo now: Date, calendar: Calendar) -> [Exam] {
        func day(_ offset: Int) -> DateComponents {
            calendar.dateComponents([.year, .month, .day], from: calendar.date(byAdding: .day, value: offset, to: now)!)
        }
        return [
            Exam(courseCode: CourseCode("ENGL201"), date: day(3), start: TimeOfDay(hour: 8, minute: 0),
                 end: TimeOfDay(hour: 10, minute: 0), room: "Hall 101", source: .finalSchedulePDF),
            Exam(courseCode: CourseCode("MATH202"), date: day(5), start: TimeOfDay(hour: 11, minute: 0),
                 end: TimeOfDay(hour: 13, minute: 0), room: "Hall B204", source: .conflictSchedulePDF, isRescheduled: true),
            Exam(courseCode: CourseCode("PHYS102"), date: day(5), start: TimeOfDay(hour: 14, minute: 0),
                 end: TimeOfDay(hour: 16, minute: 0), room: "Hall 210", source: .finalSchedulePDF),
            Exam(courseCode: CourseCode("CS201"), date: day(8), start: TimeOfDay(hour: 8, minute: 0),
                 end: TimeOfDay(hour: 10, minute: 0), room: "Lab D2", source: .finalSchedulePDF),
        ]
    }
}

extension SampleData {
    /// Fictional announcements for previews and tests (no real mail).
    public static func announcements(relativeTo now: Date) -> [Announcement] {
        [
            Announcement(id: "s1", source: .email, sender: "شؤون الطلاب", title: "إنذار غياب ENGL201",
                         body: "نسبة الغياب في المقرر بلغت 15%.", receivedAt: now.addingTimeInterval(-3600),
                         courseCode: CourseCode("ENGL201"), category: .academicWarning, priority: .urgent,
                         summary: "غيابك في ENGL201 وصل 15%."),
            Announcement(id: "s2", source: .classroom, sender: "Physics 1", title: "محاضرة اليوم أونلاين",
                         body: "رابط المحاضرة https://meet.google.com/abc-defg-hij", receivedAt: now.addingTimeInterval(-7200),
                         courseCode: CourseCode("PHYS102"), category: .onlineClass, priority: .important,
                         summary: "محاضرة PHYS102 اليوم عن بعد."),
            Announcement(id: "s3", source: .email, sender: "عمادة القبول", title: "فتح التسجيل للفصل الثاني",
                         body: "يبدأ التسجيل يوم الأحد.", receivedAt: now.addingTimeInterval(-86_400),
                         category: .registration, priority: .important, summary: "التسجيل يبدأ الأحد.", isRead: true),
        ]
    }

    public static func assignments(relativeTo now: Date) -> [Assignment] {
        [
            Assignment(id: "w1", courseCode: CourseCode("PHYS102"), title: "Lab report 3", dueDate: now.addingTimeInterval(86_400 * 2),
                       state: .assigned, link: nil),
            Assignment(id: "w2", courseCode: CourseCode("ENGL201"), title: "Essay draft", dueDate: now.addingTimeInterval(-86_400),
                       state: .turnedIn, link: nil),
        ]
    }
}
