import Foundation
import UnioDomain
import UnioNetworking

/// Lecturer directory, anonymous ratings (الشرح، الدرجات، الأسلوب) and the community feed.
/// Aggregates come from SECURITY DEFINER RPCs so no rater ids ever leave the database.
extension SupabaseHub: CommunityService {
    private struct LecturerRow: Codable {
        let id: String, name: String, department: String, email: String?, phone: String?, office: String, office_hours: String
        var domain: Lecturer {
            Lecturer(id: id, name: name, department: department, email: email, phone: phone, office: office, officeHours: office_hours)
        }
    }

    public func lecturers() async throws -> [Lecturer] {
        let response = try await call(.get, "rest/v1/lecturers", query: [
            ("select", "id,name,department,email,phone,office,office_hours"), ("university_id", "eq.\(universityID())"),
            ("order", "name.asc"), ("limit", "1000"),
        ])
        return try decode([LecturerRow].self, response).map(\.domain)
    }

    public func saveLecturer(_ lecturer: Lecturer) async throws -> Lecturer {
        guard let user = session?.userID else { throw HubError.notSignedIn }
        func clean(_ s: String?) -> String? {
            guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            return t
        }
        var fields: [String: String?] = [
            "name": lecturer.name.trimmingCharacters(in: .whitespacesAndNewlines),
            "department": lecturer.department, "email": clean(lecturer.email), "phone": clean(lecturer.phone),
            "office": lecturer.office, "office_hours": lecturer.officeHours, "updated_by": user,
        ]
        let response: HTTPResponse
        if lecturer.id.isEmpty {
            fields["created_by"] = user
            fields["university_id"] = universityID()
            response = try await call(.post, "rest/v1/lecturers", json: fields, headers: ["Prefer": "return=representation"])
        } else {
            fields["updated_at"] = ISO8601DateFormatter().string(from: clock.now)
            response = try await call(.patch, "rest/v1/lecturers", query: [("id", "eq.\(lecturer.id)")], json: fields,
                                      headers: ["Prefer": "return=representation"])
        }
        guard let row = try decode([LecturerRow].self, response).first else { throw HubError.server("save lecturer") }
        return row.domain
    }

    private struct SummaryRow: Decodable {
        let lecturer_id: String, ratings: Int, explanation: Double, grading: Double, manner: Double
    }

    public func lecturerSummaries() async throws -> [String: LecturerSummary] {
        let response = try await call(.post, "rest/v1/rpc/university_lecturer_summaries", json: ["p_university": universityID()])
        let rows = try decode([SummaryRow].self, response)
        return Dictionary(uniqueKeysWithValues: rows.map {
            ($0.lecturer_id, LecturerSummary(lecturerID: $0.lecturer_id, count: $0.ratings, explanation: $0.explanation,
                                            grading: $0.grading, manner: $0.manner))
        })
    }

    private struct ReviewRow: Decodable {
        let explanation: Int, grading: Int, manner: Int, course_code: String?, comment: String, created_at: String
    }

    public func reviews(for lecturer: Lecturer) async throws -> [LecturerReview] {
        let response = try await call(.post, "rest/v1/rpc/lecturer_reviews", json: ["p_lecturer": lecturer.id])
        return try decode([ReviewRow].self, response).enumerated().map { index, row in
            LecturerReview(id: "\(lecturer.id)-\(index)",
                           scores: LecturerScores(explanation: row.explanation, grading: row.grading, manner: row.manner),
                           courseCode: row.course_code.map(CourseCode.init), comment: row.comment,
                           createdAt: Self.parseDate(row.created_at) ?? Date(timeIntervalSince1970: 0))
        }
    }

    public func rate(_ lecturer: Lecturer, scores: LecturerScores, courseCode: CourseCode?, comment: String) async throws {
        guard scores.isValid else { throw HubError.server("check") }
        guard let user = session?.userID else { throw HubError.notSignedIn }
        struct Row: Encodable {
            let lecturer_id: String, user_id: String, explanation: Int, grading: Int, manner: Int, course_code: String?, comment: String
        }
        // Upsert: one rating per student per lecturer; rating again replaces it.
        _ = try await call(.post, "rest/v1/lecturer_ratings", query: [("on_conflict", "lecturer_id,user_id")],
                           json: [Row(lecturer_id: lecturer.id, user_id: user, explanation: scores.explanation, grading: scores.grading,
                                      manner: scores.manner, course_code: courseCode?.rawValue, comment: String(comment.prefix(500)))],
                           headers: ["Prefer": "resolution=merge-duplicates"])
    }

    private struct PostRow: Decodable {
        let id: String, author_id: String, course_code: String?, body: String, created_at: String
    }

    public func posts(courseCode: CourseCode?, before: Date?) async throws -> [CommunityPost] {
        var query: [(String, String)] = [
            ("select", "id,author_id,course_code,body,created_at"), ("university_id", "eq.\(universityID())"),
            ("order", "created_at.desc"), ("limit", String(Self.pageSize)),
        ]
        if let courseCode { query.append(("course_code", "eq.\(courseCode.rawValue)")) }
        if let before { query.append(("created_at", "lt.\(Self.cursor(before))")) }
        let response = try await call(.get, "rest/v1/posts", query: query)
        let me = session?.userID
        return try decode([PostRow].self, response).map {
            CommunityPost(id: $0.id, courseCode: $0.course_code.map(CourseCode.init), body: $0.body,
                          createdAt: Self.parseDate($0.created_at) ?? Date(timeIntervalSince1970: 0), isMine: $0.author_id == me)
        }
    }

    public func publish(_ body: String, courseCode: CourseCode?) async throws -> CommunityPost {
        let text = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 1000 else { throw HubError.server("check") }
        let fields: [String: String?] = ["body": text, "course_code": courseCode?.rawValue, "university_id": universityID()]
        let response = try await call(.post, "rest/v1/posts", json: fields, headers: ["Prefer": "return=representation"])
        guard let row = try decode([PostRow].self, response).first else { throw HubError.server("publish") }
        return CommunityPost(id: row.id, courseCode: row.course_code.map(CourseCode.init), body: row.body,
                             createdAt: Self.parseDate(row.created_at) ?? clock.now, isMine: true)
    }

    public func deletePost(_ post: CommunityPost) async throws {
        _ = try await call(.delete, "rest/v1/posts", query: [("id", "eq.\(post.id)")])
    }

    public func reportPost(_ post: CommunityPost) async throws {
        _ = try await call(.post, "rest/v1/post_reports", json: ["post_id": post.id])
    }
}

extension UnavailableHub: CommunityService {
    public func lecturers() async throws -> [Lecturer] { [] }
    public func saveLecturer(_ lecturer: Lecturer) async throws -> Lecturer { throw HubError.notConfigured }
    public func lecturerSummaries() async throws -> [String: LecturerSummary] { [:] }
    public func reviews(for lecturer: Lecturer) async throws -> [LecturerReview] { [] }
    public func rate(_ lecturer: Lecturer, scores: LecturerScores, courseCode: CourseCode?, comment: String) async throws { throw HubError.notConfigured }
    public func posts(courseCode: CourseCode?, before: Date?) async throws -> [CommunityPost] { [] }
    public func publish(_ body: String, courseCode: CourseCode?) async throws -> CommunityPost { throw HubError.notConfigured }
    public func deletePost(_ post: CommunityPost) async throws { throw HubError.notConfigured }
    public func reportPost(_ post: CommunityPost) async throws { throw HubError.notConfigured }
}
