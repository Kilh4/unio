import Foundation

/// A campus the app serves. Shared features (course libraries, lecturers, community, market) work for
/// every university; schedule/grades sync needs a portal adapter written for that university's system.
public struct University: Hashable, Sendable, Codable, Identifiable {
    /// Which student-portal adapter syncs schedule, grades and finance. `.none` = shared features only.
    public enum Portal: String, Sendable, Codable {
        case alasalaSIS
        case none
    }

    /// Stable slug, also the `universities.id` primary key on the server.
    public let id: String
    public let nameAR: String
    public let nameEN: String
    public let portal: Portal

    public init(id: String, nameAR: String, nameEN: String, portal: Portal = .none) {
        self.id = id
        self.nameAR = nameAR
        self.nameEN = nameEN
        self.portal = portal
    }

    public var hasPortalSync: Bool { portal != .none }

    /// UserDefaults key holding the chosen university id (read by the app, the hub client and background refresh).
    public static let storageKey = "settings.university"
}

/// Universities the app knows about. Keep in sync with the `universities` table (migration 08).
/// To add portal sync for one of them, see CONTRIBUTING.md → "Adding a university".
public enum UniversityCatalog {
    public static let alasala = University(id: "alasala", nameAR: "كليات الأصالة", nameEN: "Al-Asala Colleges", portal: .alasalaSIS)

    public static let all: [University] = [
        alasala,
        University(id: "ksu", nameAR: "جامعة الملك سعود", nameEN: "King Saud University"),
        University(id: "kau", nameAR: "جامعة الملك عبدالعزيز", nameEN: "King Abdulaziz University"),
        University(id: "kfupm", nameAR: "جامعة الملك فهد للبترول والمعادن", nameEN: "King Fahd University of Petroleum and Minerals"),
        University(id: "iau", nameAR: "جامعة الإمام عبدالرحمن بن فيصل", nameEN: "Imam Abdulrahman Bin Faisal University"),
        University(id: "imamu", nameAR: "جامعة الإمام محمد بن سعود الإسلامية", nameEN: "Imam Mohammad Ibn Saud Islamic University"),
        University(id: "pnu", nameAR: "جامعة الأميرة نورة بنت عبدالرحمن", nameEN: "Princess Nourah bint Abdulrahman University"),
        University(id: "uqu", nameAR: "جامعة أم القرى", nameEN: "Umm Al-Qura University"),
        University(id: "qu", nameAR: "جامعة القصيم", nameEN: "Qassim University"),
        University(id: "kku", nameAR: "جامعة الملك خالد", nameEN: "King Khalid University"),
        University(id: "taibahu", nameAR: "جامعة طيبة", nameEN: "Taibah University"),
        University(id: "kfu", nameAR: "جامعة الملك فيصل", nameEN: "King Faisal University"),
        University(id: "tu", nameAR: "جامعة الطائف", nameEN: "Taif University"),
    ]

    /// The saved university, falling back to Al-Asala (the app's original campus) for existing installs.
    public static func university(id: String?) -> University {
        all.first { $0.id == id } ?? alasala
    }

    /// Case- and diacritic-insensitive search over Arabic and English names.
    public static func search(_ query: String) -> [University] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return all }
        return all.filter {
            $0.nameAR.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil
                || $0.nameEN.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil
                || $0.id.contains(q.lowercased())
        }
    }
}
