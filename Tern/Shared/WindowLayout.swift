import SwiftUI

/// Where things go in the current window. Always derived from the live window size, so one set of
/// rules covers every iPhone, iPhone Duo as it folds and opens, and iPad windows of any size.
struct WindowLayout: Equatable {
    var size: CGSize
    var insets: EdgeInsets
    /// The side that holds the camera and status area on iPhone Duo. The toolbar stands there,
    /// clear of the page. Nil on other devices, where the toolbar runs along the bottom.
    var rail: HorizontalEdge?
    /// Where the fold crosses the window, in window coordinates. Nil on phones that don't fold.
    var fold: CGRect?

    /// The height of the toolbar's buttons.
    static let barButtonHeight: CGFloat = 40

    var railWidth: CGFloat {
        switch rail {
        case .leading: insets.leading
        case .trailing: insets.trailing
        case nil: 0
        }
    }

    /// The web page's frame: everything except the rail.
    var pageFrame: CGRect {
        CGRect(x: rail == .leading ? railWidth : 0, y: 0, width: max(size.width - railWidth, 1), height: max(size.height, 1))
    }

    /// Room for panels beside the page, as on iPad and iPhone Duo's inner screen.
    var isWide: Bool { pageFrame.width >= 560 && size.height >= 500 }

    /// The fold's horizontal position, when it runs from top to bottom like the spine of a book.
    private var spine: CGFloat? {
        guard let fold, fold.height > fold.width, pageFrame.contains(CGPoint(x: fold.midX, y: pageFrame.midY)) else { return nil }
        return fold.midX
    }

    /// The search panel's width. With a spine it keeps to the half nearest the toolbar.
    var searchWidth: CGFloat {
        guard isWide else { return pageFrame.width }
        guard let spine else { return min(pageFrame.width - 48, 640) }
        return min((rail == .leading ? spine - pageFrame.minX : pageFrame.maxX - spine) - 8, 480)
    }

    /// Where the search panel sits within the page.
    var searchAlignment: Alignment {
        guard isWide, spine != nil else { return .center }
        return rail == .leading ? .leading : .trailing
    }

    /// Keeps the toolbar's buttons clear of the home indicator.
    var barBottomPadding: CGFloat { max(insets.bottom - 10, 12) }

    /// The toolbar's height along the bottom, with the space around the home indicator.
    var barHeight: CGFloat { rail == nil ? 12 + Self.barButtonHeight + barBottomPadding : 0 }

    /// Its height while reading, when only the site's name is left.
    var smallBarHeight: CGFloat { rail == nil ? max(insets.bottom + 12, 28) : 0 }
}

extension View {
    /// Liquid Glass with a light tint, so text on it stays readable over busy pages.
    func readableGlass(in shape: some Shape = .capsule, tint: Color? = nil, isInteractive: Bool = false) -> some View {
        glassEffect(.regular.tint(tint ?? Color(.systemBackground).opacity(0.4)).interactive(isInteractive), in: shape)
    }

    /// Reports the side iOS 27.1 uses for upright toolbars on iPhone Duo.
    func onToolbarEdgeChange(_ action: @escaping (HorizontalEdge?) -> Void) -> some View {
        modifier(ToolbarEdgeReader(action: action))
    }

    /// Opens sheets beside the page on a wide screen, next to the thumb, so the page stays visible.
    @ViewBuilder
    func sheetBesidePage(_ layout: WindowLayout) -> some View {
        if #available(iOS 27.0, *), layout.isWide {
            presentationPlacement(layout.rail == .leading ? .leading : .trailing)
        } else {
            self
        }
    }
}

private struct ToolbarEdgeReader: ViewModifier {
    let action: (HorizontalEdge?) -> Void

    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.background { Reader(action: action) }
        } else {
            content
        }
    }

    @available(iOS 27.1, *)
    private struct Reader: View {
        let action: (HorizontalEdge?) -> Void
        @Environment(\.toolbarVerticalEdge) private var edge

        var body: some View {
            Color.clear.onChange(of: edge, initial: true) { action(edge) }
        }
    }
}
