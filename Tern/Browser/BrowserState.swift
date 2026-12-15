import SwiftUI
import Translation

/// What is on screen besides the page.
@Observable
final class BrowserState {
    enum Sheet: Identifiable {
        case menu, summary, settings, library, voice
        case browseForMe(String)

        var id: String {
            switch self {
            case .menu: "menu"
            case .summary: "summary"
            case .settings: "settings"
            case .library: "library"
            case .voice: "voice"
            case .browseForMe: "browseForMe"
            }
        }
    }

    struct Search: Equatable {
        var text = ""
        /// Editing the current page's address loads in the same tab. A new search opens a new one.
        var replacesCurrentPage = false
        /// Starts with the new tab set to join the flock on screen.
        var joinsFlock = false
    }

    /// The window's current layout, for actions that start from the menu bar.
    var layout = WindowLayout(size: .zero, insets: EdgeInsets())
    var search: Search?
    var sheet: Sheet?
    var article: Article?
    var translation: TranslationSession.Configuration?
    let deck: TabDeck

    static let transition = Animation.spring(duration: 0.3, bounce: 0.1)

    init(store: TabStore) { deck = TabDeck(store: store) }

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
