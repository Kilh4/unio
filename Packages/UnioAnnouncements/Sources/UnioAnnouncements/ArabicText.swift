import Foundation

/// Normalisation so keyword rules match regardless of hamza forms, diacritics, or digit script.
public enum ArabicText {
    public static func normalize(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for scalar in text.lowercased().unicodeScalars {
            switch scalar.value {
            case 0x064B...0x065F, 0x0670, 0x0640: continue // tashkeel, superscript alef, tatweel
            case 0x0623, 0x0625, 0x0622, 0x0671: out.unicodeScalars.append("\u{0627}") // أإآٱ → ا
            case 0x0629: out.unicodeScalars.append("\u{0647}") // ة → ه
            case 0x0649: out.unicodeScalars.append("\u{064A}") // ى → ي
            case 0x0660...0x0669: out.unicodeScalars.append(Unicode.Scalar(scalar.value - 0x0660 + 0x30)!)
            case 0x06F0...0x06F9: out.unicodeScalars.append(Unicode.Scalar(scalar.value - 0x06F0 + 0x30)!)
            case 0x066A: out.unicodeScalars.append("%") // ٪
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out
    }
}
