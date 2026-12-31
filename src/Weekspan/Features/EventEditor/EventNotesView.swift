import SwiftUI
import WebKit

struct EventNotesView: View {
    let notes: String
    var title: LocalizedStringKey = "Notes"
    @State private var expanded = false
    @State private var height: CGFloat = 1
    @State private var failed = false
    @State private var loaded = false

    static func isHTML(_ text: String) -> Bool {
        text.range(of: #"(?i)<(?:!doctype|html|body|div|p|br|hr|a|b|strong|i|em|span|font|ul|ol|li|table|h[1-6]|blockquote|pre|style|img)\b[^>]*>"#, options: .regularExpression) != nil
    }

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    // EventKit often gives us flattened Outlook notes, e.g. "Join: URL<Safe Links URL>".
    // Separate the brackets during detection without changing the visible text or its UTF-16 offsets.
    static func linkedText(_ notes: String) -> AttributedString {
        let scan = notes.replacingOccurrences(of: "<", with: " ").replacingOccurrences(of: ">", with: " ")
        let result = NSMutableAttributedString(string: notes)
        let range = NSRange(location: 0, length: result.length)
        for match in detector?.matches(in: scan, range: range) ?? [] {
            guard let url = match.url, canOpen(url) else { continue }
            result.addAttribute(.link, value: url, range: match.range)
        }
        return AttributedString(result)
    }

    static func canOpen(_ url: URL) -> Bool {
        ["https", "http", "mailto", "tel"].contains(url.scheme?.lowercased() ?? "")
    }

    var body: some View {
        let html = Self.isHTML(notes) && !failed
        let longText = notes.count > 150 || notes.components(separatedBy: .newlines).count > 7
        Section(title) {
            if html {
                FormattedNotes(html: notes, height: $height, failed: $failed, loaded: $loaded)
                    .frame(height: loaded ? (expanded ? height : min(175, height)) : 72)
                    .overlay { if !loaded { ProgressView("Loading notes…") } }
                    .clipped()
            } else {
                Text(Self.linkedText(notes))
                    .lineLimit(expanded || !longText ? nil : 7)
                    .textSelection(.enabled)
                    .tint(.blue)
            }
            if html ? height > 175 : longText {
                Button(LocalizedStringKey(expanded ? "Show Less" : "Show All Notes")) { expanded.toggle() }
            }
        }
    }
}

private struct FormattedNotes: UIViewRepresentable {
    let html: String
    @Binding var height: CGFloat
    @Binding var failed: Bool
    @Binding var loaded: Bool
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var appearance
    @Environment(\.dynamicTypeSize) private var typeSize

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.dataDetectorTypes = [.link]
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: config)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.isScrollEnabled = false
        view.navigationDelegate = context.coordinator
        context.coordinator.observation = view.scrollView.observe(\.contentSize, options: [.new]) { [weak coordinator = context.coordinator] _, change in
            guard let coordinator, let size = change.newValue, size.height > 0 else { return }
            Task { @MainActor in coordinator.parent.height = ceil(size.height) }
        }
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        let document = """
        <!doctype html><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        :root { color-scheme: \(appearance == .dark ? "dark" : "light"); }
        body { margin:0; font: -apple-system-body; overflow-wrap:anywhere; }
        body,body * { color: CanvasText !important; background:transparent !important; max-width:100% !important; }
        a[href],a[href] * { color: -apple-system-blue !important; text-decoration: underline !important; } pre { white-space:pre-wrap; }
        table { table-layout:fixed; width:100%; } img,iframe,form,object,video { display:none !important; }
        </style><body>\(html)</body>
        """
        guard coordinator.document != document || coordinator.typeSize != typeSize else { return }
        coordinator.document = document
        coordinator.typeSize = typeSize
        view.loadHTMLString(document, baseURL: nil)
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
        var parent: FormattedNotes
        var document: String?
        var typeSize: DynamicTypeSize?
        var observation: NSKeyValueObservation?
        init(parent: FormattedNotes) { self.parent = parent }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let url = action.request.url
            if action.navigationType == .other, url?.absoluteString == "about:blank" {
                decisionHandler(.allow)
                return
            }
            decisionHandler(.cancel)
            if action.navigationType == .linkActivated, let url,
               EventNotesView.canOpen(url) {
                parent.openURL(url)
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            parent.height = max(44, ceil(webView.scrollView.contentSize.height))
            parent.loaded = true
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            parent.failed = true
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            parent.failed = true
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            parent.failed = true
        }
    }
}
