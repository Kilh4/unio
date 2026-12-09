import Foundation

/// Public links the app shares. Change them here when the app moves to the App Store or a landing page.
public enum UnioLinks {
    /// Where a friend gets the app today (the latest build). Replace with the App Store link once published.
    public static let download = URL(string: "https://github.com/Kilh4/unio/releases/download/latest/Unio.ipa")!

    /// Ready-made invitation texts. Short, specific and useful: people share what helps their friends.
    public enum Invite {
        public static let general = "أستخدم Unio لجدولي واختباراتي وأولدات المواد، مجاني للطلاب. جرّبه:"

        public static func course(_ code: String) -> String {
            "مكتبة \(code) على Unio فيها أولدات ومراجع وروابط القروبات. ادخل وأضف اللي عندك:"
        }

        public static func listing(title: String, price: String) -> String {
            "على حراج الجامعة في Unio: \(title) بـ \(price)."
        }
    }
}
