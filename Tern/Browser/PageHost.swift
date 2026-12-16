import SwiftUI
import WebKit

/// Shows whichever web view is current.
struct PageHost: UIViewControllerRepresentable {
    let webView: WKWebView?
    /// The toolbar's height at the bottom, now and at its smallest and largest.
    struct Bars: Equatable { var current, smallest, largest: CGFloat }
    let bars: Bars

    func makeUIViewController(context: Context) -> PageHostController { PageHostController() }

    func updateUIViewController(_ controller: PageHostController, context: Context) {
        controller.bars = bars
        controller.show(webView)
    }
}

final class PageHostController: UIViewController {
    private var current: WKWebView?
    var bars = PageHost.Bars(current: 0, smallest: 0, largest: 0) {
        didSet { if bars != oldValue { makeRoomForBars() } }
    }

    /// Keeps the end of the page, and anything a site pins to the bottom, above the toolbar.
    private func makeRoomForBars() {
        guard let current else { return }
        let scrollView = current.scrollView, change = bars.current - current.obscuredContentInsets.bottom
        let end = scrollView.contentSize.height + scrollView.adjustedContentInset.bottom - scrollView.bounds.height
        // At the end of a page the bar grows back, so move the last lines out from under it.
        let isAtEnd = change > 0 && end > 0 && scrollView.contentOffset.y > end - 8
        defer { if isAtEnd { scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: end + change), animated: true) } }
        func inset(_ height: CGFloat) -> UIEdgeInsets { UIEdgeInsets(top: 0, left: 0, bottom: height, right: 0) }
        current.obscuredContentInsets = inset(bars.current)
        current.setMinimumViewportInset(inset(bars.smallest), maximumViewportInset: inset(bars.largest))
    }

    func show(_ webView: WKWebView?) {
        guard webView !== current || webView?.superview !== view else { return }
        if current?.superview === view { current?.removeFromSuperview() }
        current = webView
        guard let webView else { return }
        view.addSubview(webView)
        placeWebView()
        makeRoomForBars()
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
