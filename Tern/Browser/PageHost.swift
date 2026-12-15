import SwiftUI
import WebKit

/// Shows whichever web view is current.
struct PageHost: UIViewControllerRepresentable {
    let webView: WKWebView?
    /// Space at the bottom that the toolbar covers.
    let toolbarHeight: CGFloat

    func makeUIViewController(context: Context) -> PageHostController { PageHostController() }

    func updateUIViewController(_ controller: PageHostController, context: Context) {
        controller.show(webView)
        if controller.additionalSafeAreaInsets.bottom != toolbarHeight {
            controller.additionalSafeAreaInsets.bottom = toolbarHeight
        }
    }
}

final class PageHostController: UIViewController {
    private var current: WKWebView?

    func show(_ webView: WKWebView?) {
        guard webView !== current || webView?.superview !== view else { return }
        if current?.superview === view { current?.removeFromSuperview() }
        current = webView
        guard let webView else { return }
        view.addSubview(webView)
        placeWebView()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        placeWebView()
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        placeWebView()
    }

    /// The page starts below the status bar. Sites that draw edge to edge would otherwise put their header under the clock.
    private func placeWebView() {
        guard let current, current.superview === view else { return }
        let top = view.safeAreaInsets.top
        let frame = CGRect(x: 0, y: top, width: view.bounds.width, height: max(view.bounds.height - top, 0))
        if current.frame != frame { current.frame = frame }
    }
}
