import SwiftUI
import Translation

/// What is on screen besides the page.
@Observable
final class BrowserState {
    enum Sheet: Identifiable {
        case settings, library, importTabs
        case voice(isPrivate: Bool)

        var id: String {
            switch self {
            case .settings: "settings"
            case .library: "library"
            case .voice: "voice"
            case .importTabs: "importTabs"
            }
        }
    }

    enum Panel: Equatable {
        case menu
        case search(Search)
    }

    struct Search: Equatable {
        var text = ""
        /// Editing the current page's address loads in the same tab. A new search opens a new one.
        var replacesCurrentPage = false
    }

    /// The window's current layout, for actions that start from the menu bar.
    var layout = WindowLayout(size: .zero, insets: EdgeInsets())
    /// The panel over the page. It starts as the new tab button and turns back into it.
    private(set) var panel: Panel?
    /// 0 while the panel is still the button, 1 once it's open. Follows a finger in between.
    var panelGrowth: CGFloat = 0
    private(set) var isPanelOpen = false
    /// Where the new tab button is, in the window.
    var newTabButton = CGRect.zero
    /// How much of the window the search panel takes, for what shows above it.
    var searchPanelHeight: CGFloat = 330
    /// Changes whenever a panel opens or closes, so an older animation's completion is ignored.
    @ObservationIgnored private var panelChanges = 0
    var search: Search? { if case .search(let search) = panel { search } else { nil } }
    var sheet: Sheet?
    /// The last answer. It stays until the next one, so it's still there after opening one of its pages. Never saved.
    private(set) var browse: BrowseForMe?
    private(set) var isBrowsing = false
    /// The answers that led to this one, for going back.
    private var earlierBrowses: [BrowseForMe] = []
    var article: Article?
    var translation: TranslationSession.Configuration?
    let deck: TabDeck
    let fold = PageFold()
    /// The finished summary, for copying.
    var summary: String?

    static var transition: Animation { UIAccessibility.isReduceMotionEnabled ? Motion.fade : Motion.settle }
    @ObservationIgnored var dismissSpeed: CGFloat = 0

    private let store: TabStore
    var searchIsPrivate = false

    init(store: TabStore) {
        self.store = store
        deck = TabDeck(store: store)
    }

    func undoClose() {
        let wasEmpty = store.tabs.isEmpty
        deck.undoClose()
        if wasEmpty, store.selected != nil { closePanel() }
    }

    // MARK: Panels

    func openSearch(_ request: Search = Search()) {
        searchIsPrivate = store.selected?.isPrivate == true
        show(.search(request))
    }
    func openMenu() { show(.menu) }

    private func show(_ next: Panel) {
        panelChanges += 1
        isPanelOpen = true
        if panel == nil {
            // At launch the toolbar isn't there yet for it to grow from.
            panelGrowth = newTabButton.isEmpty ? 1 : 0
            panel = next
        } else {
            panel = next
            growPanel()
        }
    }

    func growPanel(speed: CGFloat = 0) {
        guard isPanelOpen, panelGrowth != 1 else { return }
        withAnimation(Motion.panel(velocity: speed / max(1 - panelGrowth, 0.1))) { panelGrowth = 1 }
    }

    func closePanel(completion: (() -> Void)? = nil) {
        guard panel != nil else { return }
        isPanelOpen = false
        panelChanges += 1
        let current = panelChanges
        let speed = dismissSpeed / max(panelGrowth, 0.1)
        dismissSpeed = 0
        withAnimation(Motion.panel(velocity: speed, closing: true)) {
            panelGrowth = 0
        } completion: {
            guard current == self.panelChanges else { return }
            self.panel = nil
            completion?()
        }
    }

    // MARK: Browse for Me

    func browse(for query: String, searchURL: URL) {
        if browse?.query != query || browse?.isFresh != true {
            browse?.stop()
            earlierBrowses = []
            browse = BrowseForMe(query: query)
            browse?.start(searchURL: searchURL)
        }
        withAnimation(Self.transition) { isBrowsing = true }
    }

    /// Follows up on the answer that's open, which stays to come back to.
    func browseDeeper(for query: String, searchURL: URL) {
        guard let current = browse else { return browse(for: query, searchURL: searchURL) }
        current.stop()
        let next = BrowseForMe(query: query)
        next.start(searchURL: searchURL)
        withAnimation(Self.transition) {
            earlierBrowses.append(current)
            browse = next
        }
    }

    var canGoBackToBrowse: Bool { !earlierBrowses.isEmpty }

    func goBackToBrowse() {
        guard let last = earlierBrowses.popLast() else { return }
        browse?.stop()
        withAnimation(Self.transition) { browse = last }
    }

    func closeBrowse() {
        if browse?.phase != .done { browse?.stop() }
        withAnimation(Self.transition) { isBrowsing = false }
    }

    func forgetBrowse() {
        browse?.stop()
        (browse, isBrowsing, earlierBrowses) = (nil, false, [])
    }

    /// Shares from the toolbar, as a sheet on iPhone and a popover on iPad.
    func share(_ url: URL) {
        guard let presenter = UIApplication.shared.topPresenter, let window = presenter.viewIfLoaded?.window else { return }
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let popover = controller.popoverPresentationController {
            popover.sourceView = window
            let x = switch layout.rail {
            case .leading: layout.railWidth / 2
            case .trailing: layout.size.width - layout.railWidth / 2
            case nil: layout.size.width / 2
            }
            popover.sourceRect = CGRect(x: x, y: layout.size.height - 90, width: 1, height: 1)
        }
        presenter.present(controller, animated: true)
    }

    func openReader(_ store: TabStore) async {
        guard let webView = store.selected?.page?.webView else { return }
        if let article = await Article.extract(from: webView), article.isReadable {
            self.article = article
        } else {
            store.message = "Reader isn't available for this page"
        }
    }
}
