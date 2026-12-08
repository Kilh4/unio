#if canImport(FoundationModels)
import Foundation
import FoundationModels

/// Uses Apple's on-device model (iOS 26+, Apple Intelligence). Runs fully on the phone; falls back to extractive.
@available(iOS 26.0, macOS 26.0, *)
public struct OnDeviceSummarizer: AnnouncementSummarizer {
    private let fallback = ExtractiveSummarizer()
    public init() {}

    public func summarize(title: String, body: String) async -> String? {
        guard case .available = SystemLanguageModel.default.availability else {
            return await fallback.summarize(title: title, body: body)
        }
        let session = LanguageModelSession(instructions: """
        لخّص إعلان جامعي في جملة عربية واحدة قصيرة (أقل من 25 كلمة). اذكر المادة والموعد والمطلوب إن وُجد. بدون مقدمات.
        """)
        do {
            let response = try await session.respond(to: "العنوان: \(title)\n\n\(body.prefix(4000))")
            let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? await fallback.summarize(title: title, body: body) : text
        } catch {
            return await fallback.summarize(title: title, body: body)
        }
    }
}
#endif
