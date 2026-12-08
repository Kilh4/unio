import Foundation
import Testing
import UnioDomain
import UnioNetworking
@testable import UnioSIS

/// Contract tests: pin the parsers to the v1 page structure using anonymised fixtures.
@Suite("SIS parsers v1")
struct ParserContractTests {
    static func fixture(_ name: String) throws -> String {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "html", subdirectory: "Fixtures"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    @Test func dayWiseSchedule() throws {
        let result = try ScheduleParser().parse(html: Self.fixture("schedule_v1_daywise"))
        #expect(result.warnings.isEmpty)
        #expect(result.value.meetings.count == 6)
        #expect(result.value.listings.count == 4)
        #expect(result.value.totalCreditHours == "11")
        let first = try #require(result.value.meetings.first)
        #expect(first == .init(day: "Sunday", code: "ENGL201", time: "08.00 - 09.15", room: "B1204", instructor: "Dr. Alpha One"))
        #expect(result.value.studentInfo["Student ID"] == "10000001")
    }

    @Test func scheduleMapsToDomain() throws {
        let dto = try ScheduleParser().parse(html: Self.fixture("schedule_v1_daywise")).value
        let mapped = SISMapper.schedule(dto, semester: Semester(id: 27, title: "First 2026"))
        #expect(mapped.warnings.isEmpty)
        let schedule = mapped.value
        #expect(schedule.totalCreditHours == 11)
        #expect(schedule.sections.map(\.course.code.rawValue) == ["ENGL201", "MATH202", "PHYS102", "EE210"])
        #expect(schedule.section(for: CourseCode("MATH202"))?.sessionID == "MATH202202610012")
        #expect(schedule.section(for: CourseCode("ENGL201"))?.instructor == "Dr. Alpha One")

        let physics = try #require(schedule.meetings.first { $0.courseCode == CourseCode("PHYS102") })
        #expect(physics.weekday == .monday)
        #expect(physics.start == TimeOfDay(hour: 14, minute: 0))
        #expect(physics.mode == .online(url: nil))

        let lab = try #require(schedule.meetings.first { $0.courseCode == CourseCode("EE210") })
        #expect(lab.start == TimeOfDay(hour: 17, minute: 0)) // 24-hour clock confirmed on the live page
        #expect(lab.mode == .inPerson)
        #expect(ScheduleClashDetector.clashes(in: schedule.meetings).isEmpty)
    }

    @Test func semesterOptions() throws {
        let options = try SemesterOptionsParser().parse(html: Self.fixture("studentschedule_form_v1")).value
        let semesters = SISMapper.semesters(options)
        #expect(semesters.all.count == 5)
        #expect(semesters.current?.id == 27)
        #expect(semesters.current?.term == .first)
        #expect(semesters.current?.year == 2026)
    }

    @Test func transcript() throws {
        let result = try TranscriptParser().parse(html: Self.fixture("transcript_v1"))
        #expect(result.warnings.isEmpty)
        #expect(result.value.rows.count == 7)
        #expect(result.value.summaries.count == 3)
        #expect(result.value.studentInfo["Cumulative GPA"] == "3.21")

        let mapped = SISMapper.transcript(result.value)
        let transcript = mapped.value
        #expect(transcript.cumulativeGPA == 3.35)
        #expect(transcript.records.last?.semesterTitle == "2025 First")
        #expect(transcript.academicStanding == "Good")
        let writing = try #require(transcript.grades.first { $0.course.code == CourseCode("ENGL101") })
        #expect(writing.letter == .bPlus)
        #expect(transcript.grades.first { $0.course.code == CourseCode("ISLM101") }?.letter == .w)
        #expect(transcript.grades.first { $0.course.code == CourseCode("ENG1") }?.letter == .np)

        // Recomputing the 2024 Second semester from rows matches SIS's own GPA (3.30).
        let second = transcript.grades.filter { $0.semesterTitle == "2024 Second" }
            .compactMap { grade in grade.letter.map { GPACalculator.Item(creditHours: grade.course.creditHours, letter: $0) } }
        #expect(GPACalculator.gpa(of: second) == 3.3)
    }

    @Test func loginPageMeansSessionExpired() throws {
        #expect(throws: SISParseError.loginPage) { try ScheduleParser().parse(html: Self.fixture("login_page")) }
        #expect(throws: SISParseError.loginPage) { try TranscriptParser().parse(html: Self.fixture("login_page")) }
    }

    @Test func changedStructureIsReportedNotCrashed() {
        #expect(throws: SISParseError.structureChanged(page: "transcript", missing: "table.transcript")) {
            try TranscriptParser().parse(html: "<html><body><div>new layout</div></body></html>")
        }
        #expect(throws: SISParseError.self) { try ScheduleParser().parse(html: "<p>empty</p>") }
    }

    @Test func dataSourceEndToEnd() async throws {
        let schedule = try Self.fixture("schedule_v1_daywise")
        let transcript = try Self.fixture("transcript_v1")
        let form = try Self.fixture("studentschedule_form_v1")
        let mock = MockHTTPClient { request in
            switch request.url.path {
            case let path where path.hasPrefix("/sis/students/printstudschedule"): MockHTTPClient.ok(schedule)
            case "/sis/students/gradestranscript": MockHTTPClient.ok(transcript)
            case "/sis/students/studentschedule": MockHTTPClient.ok(form)
            default: HTTPResponse(status: 404, finalURL: nil, headers: [:], body: Data())
            }
        }
        let source = SISWebDataSource(client: mock)
        let semesters = try await source.fetchSemesters()
        let current = try #require(semesters.value.current)
        let fetched = try await source.fetchSchedule(semester: current)
        #expect(fetched.value.sections.count == 4)
        let student = try await source.fetchStudent()
        #expect(student.value.firstName == "Faisal")
        let requested = await mock.requests.map(\.url.absoluteString)
        #expect(requested.contains("https://sis.alasala.edu.sa/sis/students/printstudschedule/?semester_id=27&schedule_type=2"))
        #expect(await mock.requests.allSatisfy { $0.method == .get })
    }

    @Test func expiredSessionSurfacesAsDomainError() async throws {
        let login = try Self.fixture("login_page")
        let source = SISWebDataSource(client: MockHTTPClient { _ in MockHTTPClient.ok(login) })
        await #expect(throws: UnioError.sessionExpired) { try await source.fetchTranscript() }
    }
}
