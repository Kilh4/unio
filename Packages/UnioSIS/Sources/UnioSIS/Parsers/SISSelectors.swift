import Foundation

/// Every CSS selector and URL the SIS parsers depend on, versioned in one place.
/// When the university changes its markup, add `v2` here and bump `SISSelectors.current`.
public struct SISSelectors: Sendable {
    public let version: Int

    // Endpoints (relative to https://sis.alasala.edu.sa)
    public let schedulePrintPath: String
    public let scheduleFormPath: String
    public let transcriptPath: String

    // Schedule (print, day-wise = schedule_type 2)
    public let scheduleDayRows: String
    public let scheduleBlockCells: String
    public let scheduleCode: String
    public let scheduleTime: String
    public let scheduleRoom: String
    public let scheduleListingRows: String
    public let studentInfoTerms: String
    public let semesterSelect: String

    // Transcript
    public let transcriptTables: String

    /// Marker of the login page (session expired).
    public let loginForm: String

    public static let v1 = SISSelectors(
        version: 1,
        schedulePrintPath: "/sis/students/printstudschedule/",
        scheduleFormPath: "/sis/students/studentschedule",
        transcriptPath: "/sis/students/gradestranscript",
        scheduleDayRows: "table.schedule-info > tbody > tr",
        scheduleBlockCells: "table.schedule-table-block td",
        scheduleCode: "span.engs:not(.stronger)",
        scheduleTime: "span.numbered",
        scheduleRoom: "span.stronger",
        scheduleListingRows: "table.listing > tbody > tr",
        studentInfoTerms: "dl.list-side-by-side > dt",
        semesterSelect: "select[name=semester_id] option",
        transcriptTables: "table.transcript",
        loginForm: "form#sis-login-form, form#login"
    )

    public static let current = v1
}
