import SwiftUI
import Translation

/// What is on screen besides the page.
@Observable
final class BrowserState {
    enum Sheet: Identifiable {
        case settings, library, voice
        case browseForMe(String)

        var id: String {
            switch self {
            case .settings: "settings"
            case .library: "library"
            case .voice: "voice"
            case .browseForMe: "browseForMe"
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
    /// Changes whenever a panel opens or closes, so an older animation's completion is ignored.
    @ObservationIgnored private var panelChanges = 0
    var search: Search? { if case .search(let search) = panel { search } else { nil } }
    var sheet: Sheet?
    var article: Article?
    var translation: TranslationSession.Configuration?
    let deck: TabDeck
    let fold = PageFold()
    /// The finished summary, for copying.
    var summary: String?

    static let transition = Animation.spring(duration: 0.3, bounce: 0.1)

    init(store: TabStore) { deck = TabDeck(store: store) }

    // MARK: Panels

    func openSearch(_ request: Search = Search()) { show(.search(request)) }
    func openMenu() { show(.menu) }

    private func show(_ next: Panel) {
        panelChanges += 1
        isPanelOpen = true
        if panel == nil {
            // With no tabs there's no toolbar for it to grow from.
            panelGrowth = newTabButton.isEmpty ? 1 : 0
            panel = next
        } else {
            panel = next
            growPanel()
        }
    }

    func growPanel() {
        guard isPanelOpen, panelGrowth != 1 else { return }
        withAnimation(.spring(duration: 0.42, bounce: 0.16)) { panelGrowth = 1 }
    }

    func closePanel() {
        guard panel != nil else { return }
        isPanelOpen = false
        panelChanges += 1
        let current = panelChanges
        withAnimation(.spring(duration: 0.36, bounce: 0)) {
            panelGrowth = 0
        } completion: {
            if current == self.panelChanges { self.panel = nil }
        }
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
