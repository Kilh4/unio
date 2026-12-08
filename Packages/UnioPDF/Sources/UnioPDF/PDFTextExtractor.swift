import Foundation
#if canImport(PDFKit)
import PDFKit
#endif

/// Extracts the text layer of a PDF on-device (never uploaded anywhere).
public enum PDFTextExtractor {
    public static func text(from data: Data) -> String? {
        #if canImport(PDFKit)
        guard let document = PDFDocument(data: data) else { return nil }
        return (0..<document.pageCount).compactMap { document.page(at: $0)?.string }.joined(separator: "\n")
        #else
        return nil
        #endif
    }
}
