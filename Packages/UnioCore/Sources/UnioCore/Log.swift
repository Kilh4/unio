import Foundation
#if canImport(OSLog)
import OSLog
#endif

/// Thin logging facade. Never log HTML bodies, tokens, cookies or personal data.
public struct Log: Sendable {
    public let category: String

    public init(_ category: String) { self.category = category }

    public func info(_ message: @autoclosure () -> String) {
        #if canImport(OSLog)
        let text = message()
        Logger(subsystem: Log.subsystem, category: category).info("\(text, privacy: .private)")
        #endif
    }

    public func error(_ message: @autoclosure () -> String) {
        #if canImport(OSLog)
        let text = message()
        Logger(subsystem: Log.subsystem, category: category).error("\(text, privacy: .private)")
        #endif
    }

    public func debug(_ message: @autoclosure () -> String) {
        #if canImport(OSLog) && DEBUG
        let text = message()
        Logger(subsystem: Log.subsystem, category: category).debug("\(text, privacy: .private)")
        #endif
    }

    public static let subsystem = "app.unio.ios"
}
