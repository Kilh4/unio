import Foundation
import UnioDomain
import UnioNetworking

/// Strategy B: authenticated web session + HTML parsing. Read-only GETs only.
public struct SISWebDataSource: SISDataSource {
    private let client: any HTTPClient
    private let baseURL: URL
    private let selectors: SISSelectors

    public init(client: any HTTPClient, baseURL: URL = URL(string: "https://sis.alasala.edu.sa")!,
                selectors: SISSelectors = .current) {
        self.client = client
        self.baseURL = baseURL
        self.selectors = selectors
    }

    public func fetchSemesters() async throws -> Partial<(all: [Semester], current: Semester?)> {
        let html = try await get(selectors.scheduleFormPath)
        let parsed = try map { try SemesterOptionsParser(selectors: selectors).parse(html: html) }
        return Partial(value: SISMapper.semesters(parsed.value), warnings: parsed.warnings)
    }

    public func fetchSchedule(semester: Semester) async throws -> Partial<SemesterSchedule> {
        let html = try await get(selectors.schedulePrintPath, query: [("semester_id", "\(semester.id)"), ("schedule_type", "2")])
        let parsed = try map { try ScheduleParser(selectors: selectors).parse(html: html) }
        let mapped = SISMapper.schedule(parsed.value, semester: semester)
        return Partial(value: mapped.value, warnings: parsed.warnings + mapped.warnings)
    }

    public func fetchTranscript() async throws -> Partial<Transcript> {
        let html = try await get(selectors.transcriptPath)
        let parsed = try map { try TranscriptParser(selectors: selectors).parse(html: html) }
        let mapped = SISMapper.transcript(parsed.value)
        return Partial(value: mapped.value, warnings: parsed.warnings + mapped.warnings)
    }

    public func fetchStudent() async throws -> Partial<Student> {
        let html = try await get(selectors.transcriptPath)
        let parsed = try map { try TranscriptParser(selectors: selectors).parse(html: html) }
        guard let student = SISMapper.student(fromInfo: parsed.value.studentInfo) else {
            throw UnioError.serverChanged(page: "transcript header")
        }
        return Partial(value: student, warnings: parsed.warnings)
    }

    private func get(_ path: String, query: [(String, String)] = []) async throws -> String {
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { components.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) } }
        do {
            return try await client.send(HTTPRequest(url: components.url!)).text
        } catch let error as NetworkError {
            throw error.asDomainError
        }
    }

    private func map<T>(_ parse: () throws -> T) throws -> T {
        do { return try parse() } catch SISParseError.loginPage {
            throw UnioError.sessionExpired
        } catch SISParseError.structureChanged(let page, _) {
            throw UnioError.serverChanged(page: page)
        } catch let error as UnioError {
            throw error
        } catch {
            throw UnioError.parsing(details: "\(type(of: error))")
        }
    }
}

extension NetworkError {
    var asDomainError: UnioError {
        switch self {
        case .sessionExpired: .sessionExpired
        case .offline: .offline
        case .rateLimited: .rateLimited
        case .hostNotAllowed: .unauthorized
        case .http(let status): .unknown(message: "HTTP \(status)")
        case .transport(let message): .unknown(message: message)
        }
    }
}
