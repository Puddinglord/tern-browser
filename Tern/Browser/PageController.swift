import SwiftUI
import WebKit

/// Owns one live web view and turns what WebKit reports into observable state.
@Observable
final class PageController: NSObject {
    let webView: WKWebView

    private(set) var progress = 0.0
    private(set) var isLoading = false
    private(set) var canGoBack = false
    private(set) var canGoForward = false
    private(set) var loadError: String?
    private(set) var pageColor: UIColor?
    /// True while a saved picture should stand in for a page that is being reloaded.
    private(set) var needsCover = false
    /// True after scrolling down, when the bottom toolbar shrinks out of the way.
    var isToolbarSmall = false
    var isTranslated = false
    /// True when Tern has darkened a light page.
    private(set) var isDarkened = false
    private(set) var showsDesktopSite = UIDevice.current.userInterfaceIdiom == .pad
    private(set) var zoom = 1.0
    /// Two fingers closing on a page that can't get any smaller.
    struct Pinch: Equatable {
        var scale: CGFloat
        var velocity: CGFloat
        var isEnded: Bool

        var commits: Bool { scale < 0.75 || (scale < 0.94 && velocity < -1) }
        var progress: CGFloat { min(max((1 - scale) * 1.45, 0), 0.76) }
    }
    private(set) var pinch: Pinch?

    /// False until a new page shows something, so a blank page never replaces a good picture.
    @ObservationIgnored private var hasPainted = false
    @ObservationIgnored private var commits = 0
    @ObservationIgnored private unowned let tab: Tab
    @ObservationIgnored private weak var store: TabStore?
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var lastScrollOffset = 0.0
    @ObservationIgnored private var scrollTravel = 0.0
    @ObservationIgnored private var failedURL: URL?
    @ObservationIgnored private var lastRecordedURL: URL?
    @ObservationIgnored private var canFold = false
    /// Taken as soon as two fingers land, so the page can fold without a wait.
    @ObservationIgnored private(set) var foldPicture: Task<UIImage?, Never>?
    @ObservationIgnored private var topColorTask: Task<Void, Never>?
    @ObservationIgnored private var needsTopColor = false

    init(tab: Tab, store: TabStore, configuration: WKWebViewConfiguration) {
        self.tab = tab
        self.store = store
        // A popup shares its opener's content controller, which would share blocking rules too.
        configuration.userContentController = WKUserContentController()
        // Some sites send a reduced page to browsers that don't identify as Safari.
        configuration.applicationNameForUserAgent = UIDevice.current.userInterfaceIdiom == .pad
            ? "Version/\(Self.safariVersion) Safari/605.1.15" : "Version/\(Self.safariVersion) Mobile/15E148 Safari/604.1"
        configuration.allowsInlineMediaPlayback = true
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 800), configuration: configuration)
        super.init()

        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.scrollView.delegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.isFindInteractionEnabled = true
        #if DEBUG
        webView.isInspectable = true
        #endif

        let refresh = UIRefreshControl()
        refresh.addAction(UIAction { [weak self] _ in self?.reload() }, for: .valueChanged)
        webView.scrollView.refreshControl = refresh

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch))
        pinch.delegate = self
        webView.addGestureRecognizer(pinch)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        webView.addGestureRecognizer(tap)

        observe()
        webView.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { [weak self] (_: WKWebView, _) in
            Task {
                await self?.updateDarkening()
                self?.followTopColor()
            }
        }
    }

    private func observe() {
        func watch<Value>(_ keyPath: KeyPath<WKWebView, Value>, _ update: @escaping @MainActor @Sendable (PageController) -> Void) {
            observations.append(webView.observe(keyPath, options: [.initial]) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    if let self { update(self) }
                }
            })
        }
        watch(\.estimatedProgress) { $0.progress = $0.webView.estimatedProgress }
        watch(\.isLoading) { page in
            page.isLoading = page.webView.isLoading
            ExtensionStore.shared.tabChanged(page.tab, .loading)
        }
        watch(\.canGoBack) { $0.canGoBack = $0.webView.canGoBack }
        watch(\.canGoForward) { $0.canGoForward = $0.webView.canGoForward }
        watch(\.underPageBackgroundColor) { $0.updatePageColor() }
        watch(\.title) { page in
            if let title = page.webView.title, !title.isEmpty { page.tab.title = title }
            ExtensionStore.shared.tabChanged(page.tab, .title)
        }
        watch(\.url) { page in
            if let url = page.webView.url, page.loadError == nil { page.tab.url = url }
            ExtensionStore.shared.tabChanged(page.tab, .URL)
        }
    }

    // MARK: Actions

    func restore(url: URL?, interactionState: Any?, hasSnapshot: Bool) {
        needsCover = hasSnapshot
        if let interactionState {
            webView.interactionState = interactionState
        } else if let url {
            load(url)
        }
    }

    func load(_ url: URL) {
        loadError = nil
        webView.load(URLRequest(url: url))
    }

    func reload() {
        if let failedURL {
            load(failedURL)
        } else {
            webView.reload()
        }
    }

    func stop() {
        webView.stopLoading()
        webView.pauseAllMediaPlayback()
    }

    static let zoomLevels = [0.5, 0.75, 0.85, 1, 1.15, 1.25, 1.5, 1.75, 2, 2.5, 3]
    private static let safariVersion = "\(ProcessInfo.processInfo.operatingSystemVersion.majorVersion).0"

    /// Steps the zoom up or down, and remembers it for this site.
    func changeZoom(by step: Int) {
        guard let index = Self.zoomLevels.firstIndex(of: zoom), Self.zoomLevels.indices.contains(index + step) else { return }
        setZoom(Self.zoomLevels[index + step])
        guard !tab.isPrivate, let host = webView.url?.displayHost else { return }
        AppSettings.shared.zoomByHost[host] = zoom == 1 ? nil : zoom
    }

    private func setZoom(_ level: Double) {
        zoom = level
        webView.pageZoom = level
    }

    func toggleDesktopSite() {
        showsDesktopSite.toggle()
        // The user agent has to change before the page is asked for again.
        webView.customUserAgent = showsDesktopSite && UIDevice.current.userInterfaceIdiom != .pad
            ? "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/\(Self.safariVersion) Safari/605.1.15"
            : nil
        reload()
    }

    func find() {
        webView.findInteraction?.presentFindNavigator(showingReplace: false)
    }

    func snapshot(isFullSize: Bool = false) async -> UIImage? {
        guard webView.window != nil, webView.bounds.width > 0, loadError == nil, hasPainted else { return nil }
        let configuration = WKSnapshotConfiguration()
        configuration.snapshotWidth = NSNumber(value: webView.bounds.width * (isFullSize ? 1 : 0.6))
        configuration.afterScreenUpdates = false
        guard let image = try? await webView.takeSnapshot(configuration: configuration) else { return nil }
        let height = statusBarHeight * image.size.width / webView.bounds.width
        guard height > 0 else { return image }
        let color = (tab.topColor ?? pageColor ?? .systemBackground).resolvedColor(with: webView.traitCollection)
        return await Self.addStatusBar(to: image, height: height, color: color)
    }

    // MARK: Status bar color

    /// Looks at the top edge now, and again once menus and animations have settled.
    func followTopColor() {
        Task { [weak self] in
            for delay in [0, 350, 900] {
                try? await Task.sleep(for: .milliseconds(delay))
                self?.updateTopColor()
            }
        }
    }

    /// Matches the status bar to whatever the page shows right below it. Safe to call on every scroll step.
    private func updateTopColor() {
        needsTopColor = true
        guard topColorTask == nil else { return }
        topColorTask = Task { [weak self] in
            while self?.needsTopColor == true {
                self?.needsTopColor = false
                await self?.readTopColor()
                // Each look holds up scrolling a little, and the color takes this long to blend anyway.
                try? await Task.sleep(for: .milliseconds(160))
            }
            self?.topColorTask = nil
        }
    }

    private func readTopColor() async {
        let scrollView = webView.scrollView
        let offset = scrollView.contentOffset.y + scrollView.adjustedContentInset.top
        // While the page is pulled down, the edge shows the space above it.
        guard webView.window != nil, statusBarHeight > 0, webView.bounds.width > 0, hasPainted, loadError == nil, offset > -1,
              scrollView.zoomScale > scrollView.minimumZoomScale - 0.01 else { return }
        let configuration = WKSnapshotConfiguration()
        // Tall enough to see past a thin reading progress line.
        configuration.rect = CGRect(x: 0, y: 0, width: webView.bounds.width, height: 12)
        configuration.afterScreenUpdates = false
        let current = commits
        guard let image = try? await webView.takeSnapshot(configuration: configuration).cgImage, current == commits else { return }
        let pixels = EdgeColor.pixels(in: image)
        guard !pixels.isEmpty else { return }
        // A photo at the top of a page gets its average. One scrolling past would only make the color flicker.
        let color = EdgeColor.color(of: pixels, mixed: offset < 40).map { UIColor($0) }
        if tab.topColor != color { tab.topColor = color }
    }

    /// The space above the page that the status bar covers.
    private var statusBarHeight: CGFloat { webView.frame.minY }

    /// Adds the status bar's color above a saved picture, so cards look like the window did.
    /// Drawing the whole picture again takes several frames, and this runs while the tabs open.
    @concurrent
    nonisolated private static func addStatusBar(to image: UIImage, height: CGFloat, color: UIColor) async -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        format.opaque = true
        let size = CGSize(width: image.size.width, height: image.size.height + height)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            image.draw(at: CGPoint(x: 0, y: height))
        }
    }

    @objc private func handleTap() { followTopColor() }

    // MARK: Dark pages

    private static let darkScript = script(named: "DarkPage")

    /// Darkens a light page while the phone is in dark mode, or puts it back.
    func updateDarkening() async {
        let current = commits
        let isOn = webView.traitCollection.userInterfaceStyle == .dark && AppSettings.shared.darkens(webView.url?.displayHost)
        guard isOn || isDarkened else { return }
        let result = try? await webView.callAsyncJavaScript(Self.darkScript, arguments: ["enabled": isOn], contentWorld: .defaultClient) as? Bool
        guard current == commits else { return }
        isDarkened = result == true
        updatePageColor()
    }

    /// Whether the page is a light or a dark one, for the bars around it.
    var scheme: ColorScheme? {
        guard loadError == nil else { return nil }
        return tab.isPrivate ? .dark : pageColor.map { $0.isDark ? .dark : .light }
    }

    private func updatePageColor() {
        pageColor = isDarkened ? UIColor(white: 0.09, alpha: 1) : webView.underPageBackgroundColor
    }

    private static func script(named name: String) -> String {
        Bundle.main.url(forResource: name, withExtension: "js").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }

    // MARK: Translation

    func language() async -> String? {
        let script = "return document.documentElement.lang || document.querySelector('meta[http-equiv=\"content-language\" i]')?.content || ''"
        let language = try? await webView.callAsyncJavaScript(script, contentWorld: .defaultClient) as? String
        return language?.isEmpty == false ? language : nil
    }

    func collectText() async throws -> [String] {
        let result = try await runTextScript("collect") as? [String: Any]
        return result?["texts"] as? [String] ?? []
    }

    func replaceText(_ replacements: [(Int, String)]) async {
        _ = try? await runTextScript("replace", replacements.map { [$0.0, $0.1] as [Any] })
    }

    func showOriginalText() async {
        isTranslated = false
        _ = try? await runTextScript("restore")
    }

    private static let textScript = script(named: "PageText")

    private func runTextScript(_ action: String, _ replacements: [[Any]] = []) async throws -> Any? {
        try await webView.callAsyncJavaScript(Self.textScript, arguments: ["action": action, "replacements": replacements],
                                              contentWorld: .defaultClient)
    }

    @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
        let scrollView = webView.scrollView
        switch recognizer.state {
        case .began:
            // Pinching in on a zoomed page zooms out, so only follow it at the smallest size.
            canFold = Summarizer.isAvailable(isPrivate: tab.isPrivate) && loadError == nil && scrollView.zoomScale <= scrollView.minimumZoomScale + 0.01
            pinch = nil
            guard canFold else { return }
            // The page folds instead of shrinking past its smallest size.
            scrollView.bouncesZoom = false
            foldPicture = Task { await snapshot(isFullSize: true) }
        case .changed where canFold:
            if pinch == nil {
                if recognizer.scale > 1.03 { canFold = false; scrollView.bouncesZoom = true }
                guard recognizer.scale < 0.97 else { return }
            }
            pinch = Pinch(scale: recognizer.scale, velocity: recognizer.velocity, isEnded: false)
        case .ended, .cancelled, .failed:
            scrollView.bouncesZoom = true
            foldPicture = nil
            guard let last = pinch, !last.isEnded else { return }
            let isCancelled = recognizer.state != .ended
            pinch = Pinch(scale: isCancelled ? 1 : last.scale, velocity: isCancelled ? 0 : last.velocity, isEnded: true)
        default: break
        }
    }

    private func fail(_ error: Error, url: URL?) {
        let error = error as NSError
        needsCover = false
        webView.scrollView.refreshControl?.endRefreshing()
        let isCancelled = error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled
        let isPolicyChange = error.domain == WKError.errorDomain || error.domain == "WebKitErrorDomain"
        guard !isCancelled, !isPolicyChange else { return }
        failedURL = (error.userInfo[NSURLErrorFailingURLErrorKey] as? URL) ?? url
        if let failedURL { tab.url = failedURL }
        loadError = error.localizedDescription
        isToolbarSmall = false
    }
}

// MARK: - Navigation

extension PageController: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        guard let url = action.request.url, let scheme = url.scheme?.lowercased() else { return (.cancel, preferences) }
        guard ["http", "https", "about", "blob", "data", "webkit-extension"].contains(scheme) else {
            // Links such as mailto: and tel: belong to other apps. Only follow them from a tap.
            if action.navigationType == .linkActivated { openOutside(url) }
            return (.cancel, preferences)
        }
        if action.targetFrame?.isMainFrame == true {
            preferences.preferredContentMode = showsDesktopSite ? .desktop : .mobile
            if url.isWebPage, AppSettings.shared.blocksContent(on: url.displayHost) {
                await ContentBlocker.shared.prepare()
            }
            ContentBlocker.shared.apply(to: webView.configuration.userContentController, host: url.displayHost)
            if #available(iOS 27.0, *) {
                // Global Privacy Control asks sites not to sell or share personal data.
                preferences.globalPrivacyControlEnabled = AppSettings.shared.blocksContent(on: url.displayHost)
            }
            if action.navigationType == .linkActivated { store?.settle() }
        }
        return (.allow, preferences)
    }

    private func openOutside(_ url: URL) {
        UIApplication.shared.open(url, options: [:]) { [weak self] opened in
            if !opened { self?.store?.message = "No app can open this link" }
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if response.isForMainFrame, !tab.isPrivate, let url = response.response.url, ExtensionStore.isExtension(response.response) {
            Task {
                await ExtensionStore.shared.add(fromLink: url)
                // A tab opened just for the file has nothing to show.
                if webView.backForwardList.currentItem == nil { store?.close(tab) }
            }
            return .cancel
        }
        if response.canShowMIMEType { return .allow }
        if response.isForMainFrame { store?.message = "Tern can't download files" }
        return .cancel
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation?) {
        loadError = nil
        isToolbarSmall = false
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation?) {
        failedURL = nil
        isTranslated = false
        setZoom(webView.url.flatMap { AppSettings.shared.zoomByHost[$0.displayHost] } ?? 1)
        commits += 1
        isDarkened = false
        updatePageColor()
        Task { await revealWhenPainted() }
        Task { await updateDarkening() }
    }

    /// Shows the live page once it has drawn something.
    private func revealWhenPainted() async {
        hasPainted = false
        let current = commits
        let script = """
        await new Promise(done => {
          const check = () => performance.getEntriesByName('first-contentful-paint').length ? done() : requestAnimationFrame(check);
          setTimeout(done, 3000);
          check();
        });
        """
        _ = try? await webView.callAsyncJavaScript(script, contentWorld: .defaultClient)
        guard current == commits else { return }
        hasPainted = true
        needsCover = false
        followTopColor()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) {
        // Look again now that the styles are in.
        Task {
            await updateDarkening()
            followTopColor()
        }
        webView.scrollView.refreshControl?.endRefreshing()
        store?.save()
        guard let url = webView.url, !tab.isPrivate else { return }
        if url != lastRecordedURL {
            lastRecordedURL = url
            store?.recordVisit(to: url, title: webView.title ?? "")
        }
        Task { await SiteIcons.shared.update(from: webView, isPrivate: tab.isPrivate) }
        Task { await updatePinchTip() }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation?, withError error: any Error) {
        fail(error, url: webView.url)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation?, withError error: any Error) {
        fail(error, url: webView.url)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    private func updatePinchTip() async {
        guard Summarizer.isAvailable(isPrivate: tab.isPrivate) else { return }
        let length = try? await webView.callAsyncJavaScript(
            "return document.body ? document.body.innerText.length : 0", contentWorld: .defaultClient) as? Int
        PinchTip.isLongArticle = (length ?? 0) > 8_000
    }
}

// MARK: - Windows, alerts and link menus

extension PageController: WKUIDelegate {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        store?.openWindow(with: configuration, from: tab)
    }

    func webViewDidClose(_ webView: WKWebView) {
        store?.close(tab)
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async {
        _ = await showAlert(message, from: frame, hasCancel: false)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await showAlert(message, from: frame, hasCancel: true) != nil
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? {
        await showAlert(prompt, from: frame, hasCancel: true, text: defaultText ?? "")
    }

    /// Returns nil when cancelled, otherwise the text entered, if any.
    private func showAlert(_ message: String, from frame: WKFrameInfo, hasCancel: Bool, text: String? = nil) async -> String? {
        guard var presenter = webView.window?.rootViewController else { return nil }
        while let next = presenter.presentedViewController { presenter = next }
        return await withCheckedContinuation { continuation in
            let alert = UIAlertController(title: frame.securityOrigin.host, message: message, preferredStyle: .alert)
            if let text { alert.addTextField { $0.text = text } }
            if hasCancel {
                alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in continuation.resume(returning: nil) })
            }
            alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak alert] _ in
                continuation.resume(returning: alert?.textFields?.first?.text ?? "")
            })
            presenter.present(alert, animated: true)
        }
    }

    func webView(_ webView: WKWebView, contextMenuConfigurationFor element: WKContextMenuElementInfo) async -> UIContextMenuConfiguration? {
        guard let url = element.linkURL, url.isWebPage else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] suggested in
            let open = UIAction(title: "Open in New Tab", image: UIImage(named: "tern.openElsewhere")) { _ in
                self?.openLink(url, inBackground: false)
            }
            let background = UIAction(title: "Open in Background", image: UIImage(named: "tern.tabs")) { _ in
                self?.openLink(url, inBackground: true)
            }
            let later = UIAction(title: "Add to Reading List", image: UIImage(named: "tern.readLater")) { _ in
                self?.store?.saveForLater(url)
            }
            return UIMenu(children: [open, background, later] + suggested)
        }
    }

    private func openLink(_ url: URL, inBackground: Bool) {
        store?.openLink(url, from: tab, inBackground: inBackground)
    }
}

// MARK: - Scrolling and pinching

extension PageController: UIScrollViewDelegate, UIGestureRecognizerDelegate {
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        lastScrollOffset = scrollView.contentOffset.y
        scrollTravel = 0
        store?.settle()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateTopColor()
        let offset = scrollView.contentOffset.y
        let change = offset - lastScrollOffset
        lastScrollOffset = offset
        guard scrollView.isDragging || scrollView.isDecelerating else { return }

        let insets = scrollView.adjustedContentInset
        let isAtTop = offset <= -insets.top
        let isAtEnd = offset + scrollView.bounds.height - insets.bottom >= scrollView.contentSize.height - 4
        if isAtTop || isAtEnd {
            setToolbarSmall(false)
            return
        }
        // Count travel in one direction, so small wobbles don't flip the toolbar.
        scrollTravel = (scrollTravel < 0) == (change < 0) ? scrollTravel + change : change
        if scrollTravel > 24 { setToolbarSmall(true) }
        if scrollTravel < -16 { setToolbarSmall(false) }
    }

    private func setToolbarSmall(_ isSmall: Bool) {
        if isToolbarSmall != isSmall { isToolbarSmall = isSmall }
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }
}
