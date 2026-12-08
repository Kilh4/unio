#if os(iOS)
import SwiftUI
import WebKit

/// Shows the university's own login page. The student types the password into the university page;
/// Unio never reads form fields. After the redirect away from `/login/`, only the SIS cookies are handed back.
public struct SISLoginWebView: UIViewRepresentable {
    public static let loginURL = URL(string: "https://sis.alasala.edu.sa/login/index.php")!
    private let onSession: @MainActor ([HTTPCookie]) -> Void

    public init(onSession: @escaping @MainActor ([HTTPCookie]) -> Void) { self.onSession = onSession }

    public func makeCoordinator() -> Coordinator { Coordinator(onSession: onSession) }

    public func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent() // session lives only in our Keychain vault
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.load(URLRequest(url: Self.loginURL))
        return webView
    }

    public func updateUIView(_ webView: WKWebView, context: Context) {}

    @MainActor
    public final class Coordinator: NSObject, WKNavigationDelegate {
        private let onSession: @MainActor ([HTTPCookie]) -> Void
        private var delivered = false

        init(onSession: @escaping @MainActor ([HTTPCookie]) -> Void) { self.onSession = onSession }

        public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            // Stay on the SIS host; anything else opens nowhere.
            let host = navigationAction.request.url?.host
            decisionHandler(host == nil || host == "sis.alasala.edu.sa" ? .allow : .cancel)
        }

        public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !delivered, let url = webView.url, url.host == "sis.alasala.edu.sa", !url.path.hasPrefix("/login") else { return }
            delivered = true
            let store = webView.configuration.websiteDataStore.httpCookieStore
            Task { @MainActor in
                let sis = await store.allCookies().filter { $0.domain.hasSuffix("sis.alasala.edu.sa") }
                self.onSession(sis)
            }
        }
    }
}
#endif
