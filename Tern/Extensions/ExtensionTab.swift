import WebKit

/// How extensions see one window. Private tabs are left out.
final class ExtensionWindow: NSObject, WKWebExtensionWindow {
    weak var store: TabStore?
    var tabs: [ExtensionTab]
    weak var active: ExtensionTab?

    init(store: TabStore, tabs: [ExtensionTab], active: ExtensionTab?) {
        self.store = store
        self.tabs = tabs
        self.active = active
    }

    func tabs(for context: WKWebExtensionContext) -> [any WKWebExtensionTab] { tabs }
    func activeTab(for context: WKWebExtensionContext) -> (any WKWebExtensionTab)? { active }
    func isPrivate(for context: WKWebExtensionContext) -> Bool { false }
}

/// How extensions see one tab, whether or not its page is loaded.
final class ExtensionTab: NSObject, WKWebExtensionTab {
    private(set) weak var tab: Tab?
    weak var window: ExtensionWindow?

    init(tab: Tab) { self.tab = tab }

    private var page: PageController? { tab?.page }

    func window(for context: WKWebExtensionContext) -> (any WKWebExtensionWindow)? { window }
    func indexInWindow(for context: WKWebExtensionContext) -> Int { window?.tabs.firstIndex { $0 === self } ?? NSNotFound }
    func webView(for context: WKWebExtensionContext) -> WKWebView? { page?.webView }
    func title(for context: WKWebExtensionContext) -> String? { tab?.title }
    func url(for context: WKWebExtensionContext) -> URL? { tab?.url }
    func isLoadingComplete(for context: WKWebExtensionContext) -> Bool { page?.isLoading != true }
    func isSelected(for context: WKWebExtensionContext) -> Bool { window?.active === self }

    func activate(for context: WKWebExtensionContext) async throws {
        if let tab { window?.store?.select(tab) }
    }

    func close(for context: WKWebExtensionContext) async throws {
        if let tab { window?.store?.close(tab) }
    }

    func loadURL(_ url: URL, for context: WKWebExtensionContext) async throws {
        if let page { page.load(url) } else { tab?.url = url }
    }

    func reload(fromOrigin: Bool, for context: WKWebExtensionContext) async throws { page?.reload() }
    func goBack(for context: WKWebExtensionContext) async throws { page?.webView.goBack() }
    func goForward(for context: WKWebExtensionContext) async throws { page?.webView.goForward() }
}
