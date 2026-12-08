import Foundation
import UnioDomain

/// Converts raw DTOs into domain entities. All interpretation of SIS text formats lives here.
public enum SISMapper {
    public static func schedule(_ dto: ScheduleDTO, semester: Semester) -> Partial<SemesterSchedule> {
        var warnings: [String] = []
        var instructors: [CourseCode: String] = [:]
        for meeting in dto.meetings where !meeting.instructor.isEmpty {
            instructors[CourseCode(meeting.code)] = meeting.instructor
        }

        let sections: [CourseSection] = dto.listings.compactMap { listing in
            let code = CourseCode(listing.code)
            guard !code.rawValue.isEmpty else { warnings.append("listing without course code"); return nil }
            let credits = Int(listing.creditHours) ?? 0
            return CourseSection(sessionID: listing.sessionID.replacingOccurrences(of: ".", with: ""),
                           course: Course(code: code, title: listing.title, creditHours: credits),
                           instructor: instructors[code])
        }
        let sessionByCode = Dictionary(sections.map { ($0.course.code, $0.sessionID) }, uniquingKeysWith: { first, _ in first })

        let meetings: [ClassMeeting] = dto.meetings.compactMap { raw in
            guard let weekday = Weekday(englishName: raw.day) else { warnings.append("unknown day \(raw.day)"); return nil }
            let parts = raw.time.components(separatedBy: "-").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, let start = TimeOfDay(parsing: parts[0]), let end = TimeOfDay(parsing: parts[1]) else {
                warnings.append("bad time format"); return nil
            }
            let code = CourseCode(raw.code)
            let (room, mode) = room(from: raw.room)
            return ClassMeeting(sessionID: sessionByCode[code] ?? code.rawValue, courseCode: code, weekday: weekday,
                                start: start, end: end, room: room, instructor: raw.instructor.isEmpty ? nil : raw.instructor,
                                mode: mode)
        }
        return Partial(value: SemesterSchedule(semester: semester, sections: sections, meetings: meetings), warnings: warnings)
    }

    /// `Online - L4` means an online meeting (link comes later from Classroom/email); anything else is a room.
    static func room(from raw: String) -> (String?, DeliveryMode) {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.lowercased().hasPrefix("online") { return (trimmed, .online(url: nil)) }
        return (trimmed.isEmpty ? nil : trimmed, .inPerson)
    }

    public static func semesters(_ options: [SemesterOptionDTO]) -> (all: [Semester], current: Semester?) {
        let all = options.compactMap { option -> Semester? in
            guard let id = Int(option.value) else { return nil }
            return semester(id: id, title: option.title)
        }
        let selected = options.first(where: \.isSelected).flatMap { Int($0.value) }
        return (all, all.first { $0.id == selected } ?? all.last)
    }

    static func semester(id: Int, title: String) -> Semester {
        let lower = title.lowercased()
        let term: Semester.Term = lower.contains("first") ? .first : lower.contains("second") ? .second
            : lower.contains("summer") ? .summer : .unknown
        let year = title.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.first { $0 > 2000 }
        return Semester(id: id, title: title, year: year, term: term)
    }

    public static func transcript(_ dto: TranscriptDTO) -> Partial<Transcript> {
        var warnings: [String] = []
        let grades: [Grade] = dto.rows.map { row in
            let letter = LetterGrade(rawValue: row.letter.uppercased())
            if letter == nil, !row.letter.isEmpty { warnings.append("unknown grade mark \(row.letter)") }
            return Grade(semesterTitle: semesterTitle(fromCode: row.semester),
                         course: Course(code: CourseCode(row.code), title: row.title, creditHours: Int(row.credits) ?? 0),
                         letter: letter)
        }
        let records: [GPARecord] = dto.summaries.compactMap { summary in
            guard let semester = totals(summary.semesterValues), let cumulative = totals(summary.cumulativeValues) else {
                return nil
            }
            return GPARecord(semesterTitle: semesterTitle(fromCode: summary.semester), semester: semester, cumulative: cumulative)
        }
        let standing = dto.summaries.last?.standing ?? dto.studentInfo["Academic Standing"]
        return Partial(value: Transcript(grades: grades, records: records, academicStanding: standing), warnings: warnings)
    }

    public static func student(fromInfo info: [String: String]) -> Student? {
        guard let id = info["Student ID"], let name = info["Student Name"] ?? info["Name"] else { return nil }
        return Student(studentID: id, fullName: name, major: info["Major"] ?? info["Degree - Major"])
    }

    static func totals(_ values: [String]) -> GPARecord.Totals? {
        let numbers = values.compactMap(Double.init)
        guard numbers.count == 4 else { return nil }
        return .init(earnedHours: numbers[0], qualityHours: numbers[1], qualityPoints: numbers[2], gpa: numbers[3])
    }

    /// `20242` -> `2024 Second`, `20251` -> `2025 First`, `20253` -> `2025 Summer`.
    static func semesterTitle(fromCode code: String) -> String {
        guard code.count == 5, let year = Int(code.prefix(4)), let term = code.last else { return code }
        let name = switch term { case "1": "First"; case "2": "Second"; case "3": "Summer"; default: String(term) }
        return "\(year) \(name)"
    }
}
