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
        webView.frame = view.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(webView)
    }
}
