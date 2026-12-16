import WebKit

/// A web view that is never shown and keeps nothing after it's gone.
final class HiddenPage: NSObject, WKNavigationDelegate {
    let webView: WKWebView
    private var hasFailed = false

    /// Pictures, fonts and video aren't read, and leaving them out makes a page ready much sooner.
    private static let textOnly = Task { await compile(#"[{"trigger":{"url-filter":".*","resource-type":["image","font","media"]},"action":{"type":"block"}}]"#) }

    private static func compile(_ rules: sending String) async -> WKContentRuleList? {
        try? await WKContentRuleListStore.default()?
            .compileContentRuleList(forIdentifier: "browse-text-only", encodedContentRuleList: rules)
    }

    /// - Parameter store: Shared by one search, so a site sees one visitor. Gone when the search is.
    static func make(in store: WKWebsiteDataStore) async -> HiddenPage { HiddenPage(store: store, textOnly: await textOnly.value) }

    private init(store: WKWebsiteDataStore, textOnly: WKContentRuleList?) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = store
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.applicationNameForUserAgent = "Version/27.0 Mobile/15E148 Safari/604.1"
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 2_000), configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        ContentBlocker.shared.apply(to: configuration.userContentController, host: nil)
        if let textOnly { webView.configuration.userContentController.add(textOnly) }
    }

    /// Opens the page and asks `read` for what it needs, again and again while the page fills in.
    /// Doesn't wait for the last ad or script, only for `read` to find something.
    func load<Result>(_ url: URL, within limit: Duration, read: (WKWebView) async -> Result?) async -> Result? {
        defer { webView.stopLoading() }
        let deadline = ContinuousClock.now + limit
        webView.load(URLRequest(url: url))
        while !hasFailed, ContinuousClock.now < deadline, (try? await Task.sleep(for: .milliseconds(250))) != nil {
            guard let state = try? await webView.evaluateJavaScript("document.readyState") as? String,
                  state != "loading", webView.url?.isWebPage == true else { continue }
            if let result = await read(webView) { return result }
        }
        return nil
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation?, withError error: any Error) { fail(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation?, withError error: any Error) { fail(error) }

    private func fail(_ error: any Error) {
        // A page that sends you on to another one cancels its own load.
        if (error as? URLError)?.code != .cancelled { hasFailed = true }
    }

    /// Only web pages. A result can't start a download or open another app.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .cancel }
        return url.isWebPage || url.scheme == "about" ? .allow : .cancel
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        response.canShowMIMEType ? .allow : .cancel
    }
}
