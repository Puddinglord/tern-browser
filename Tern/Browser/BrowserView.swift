import SwiftUI
import TipKit

/// The page, its toolbar, and the tab switcher.
struct BrowserView: View {
    let layout: WindowLayout

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    @State private var cycles = 0
    /// Hides the blank frame WebKit shows when a web view returns to the screen.
    @State private var coveredTab: UUID?

    private var page: PageController? { store.selected?.page }
    private var hasPanel: Bool { state.isPanelOpen }
    private var deck: TabDeck { state.deck }
    private var geometry: DeckGeometry { DeckGeometry(layout: layout) }
    private var isToolbarSmall: Bool { layout.rail == nil && page?.isToolbarSmall == true && !deck.isActive }
    private var isStripVisible: Bool { deck.isActive && store.tabs.count >= 2 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(.systemBackground)

            railBackground
            if deck.isActive {
                TabStack(geometry: geometry).transition(.opacity)
            }
            livePage
            startSky

            if let image = state.fold.image, let tab = state.fold.tab {
                SummaryView(layout: layout, image: image, tab: tab)
            }
            controls.frame(width: layout.size.width, height: layout.size.height, alignment: barAlignment)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .clipped()
        .statusBarText(on: deck.isActive || store.selected == nil || state.isBrowsing || state.fold.isShowing ? nil : statusBarColor)
        .sensoryFeedback(.impact(weight: .light), trigger: cycles + deck.steps)
        .sensoryFeedback(.impact(weight: .medium), trigger: store.recentlyClosed.count) { $1 > $0 }
        .sensoryFeedback(.selection, trigger: deck.focusedIndex) { _, _ in deck.isOpen }
        .onChange(of: store.selectedID) { _, id in
            if state.fold.isShowing { state.fold.reset() }
            if id == nil { deck.dismiss() }
            coveredTab = id
            Task {
                try? await Task.sleep(for: .milliseconds(120))
                if coveredTab == id { coveredTab = nil }
            }
        }
        .onChange(of: state.search != nil) { _, isSearching in
            guard isSearching, let id = store.selectedID else { return }
            Task {
                // Taking a picture of the page holds up the app, so let the panel open first.
                try? await Task.sleep(for: .milliseconds(450))
                if store.selectedID == id { await store.captureSnapshot() }
            }
        }
        .onChange(of: page?.pinch) { _, pinch in
            if let pinch, let tab = store.selected, !deck.isActive { state.fold.follow(pinch, on: tab) }
        }
        .onChange(of: state.fold.isOpen) { if state.fold.isOpen { state.summary = nil } }
    }

    // MARK: Pages

    private var livePage: some View {
        currentPage
            .modifier(LiftedPage(geometry: geometry))
            .fadesBesideRail(layout, isOn: deck.isActive)
            .animation(nil) { $0.opacity(deck.hidesPage ? 0 : 1) }
            .allowsHitTesting(!deck.isActive)
            .accessibilityHidden(store.selected == nil || deck.isOpen || hasPanel || state.fold.isOpen)
    }

    /// Behind the bird while no tabs are open. Fades off a page that's just been opened.
    private var startSky: some View {
        ZStack {
            if store.selected == nil { Sky().transition(.opacity) }
        }
        .allowsHitTesting(false)
        .animation(Motion.fade, value: store.selected == nil)
    }

    private var currentPage: some View {
        ZStack {
            Color(uiColor: page?.pageColor ?? .systemBackground)
            PageHost(webView: page?.webView, bars: .init(current: isToolbarSmall ? layout.smallBarHeight : layout.barHeight,
                                                         smallest: layout.smallBarHeight, largest: layout.barHeight))
                // The rail is beside the page, so the page must not stretch under it.
                .ignoresSafeArea(edges: layout.rail == nil ? .all : .vertical)
            if layout.rail == nil { statusBar }
            if let tab = store.selected {
                if page?.needsCover == true || coveredTab == tab.id {
                    TabSnapshot(tab: tab, showsPlaceholder: false).allowsHitTesting(false)
                }
                if let error = page?.loadError { errorView(error) }
            }
        }
        .clipShape(besideRail)
    }

    /// Rounds the page's corners next to the rail, so a dark page beside a light rail looks like a card and not a cut.
    private var besideRail: UnevenRoundedRectangle {
        let leading = layout.rail == .leading ? 28.0 : 0, trailing = layout.rail == .trailing ? 28.0 : 0
        return UnevenRoundedRectangle(topLeadingRadius: leading, bottomLeadingRadius: leading,
                                      bottomTrailingRadius: trailing, topTrailingRadius: trailing, style: .continuous)
    }

    private func errorView(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Can't open this page", icon: .warning)
        } description: {
            Text(message)
        } actions: {
            Button("Try Again") { page?.reload() }.buttonStyle(.glassProminent)
        }
        .background(Color(.systemBackground))
    }

    /// Continues the page's color behind the rail when the clock would stay readable on it.
    @ViewBuilder
    private var railBackground: some View {
        if layout.rail != nil, let color = page?.pageColor, color.isDark == (colorScheme == .dark) {
            Color(uiColor: color)
                .frame(width: layout.size.width, height: layout.size.height)
                .animation(.easeInOut(duration: 0.2), value: color)
        }
    }

    /// Solid, so the page doesn't show above its own header.
    private var statusBar: some View {
        Color(uiColor: statusBarColor)
            .animation(.easeInOut(duration: 0.2), value: statusBarColor)
            // Another tab's color belongs to another page, so it doesn't blend.
            .id(store.selectedID)
            .frame(height: layout.insets.top)
            .frame(maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var statusBarColor: UIColor {
        guard page?.loadError == nil else { return .systemBackground }
        let color = store.selected?.topColor ?? page?.pageColor ?? .systemBackground
        if #available(iOS 27.0, *) { return color }
        // Before iOS 27 the clock only follows light and dark mode, so skip colors it can't be read on.
        return color.isDark == (colorScheme == .dark) ? color : .systemBackground
    }

    // MARK: Toolbar

    private var barAlignment: Alignment {
        switch layout.rail {
        case .leading: .bottomLeading
        case .trailing: .bottomTrailing
        case nil: .bottom
        }
    }

    private var controls: some View {
        ZStack(alignment: barAlignment) {
            if let rail = layout.rail {
                VStack(spacing: 4) { stackControls }
                    .padding(.bottom, max(layout.insets.bottom - 6, 10))
                    .frame(width: layout.pageFrame.width)
                    .padding(rail == .leading ? .leading : .trailing, layout.railWidth)
                bar.frame(width: layout.railWidth).padding(.bottom, max(layout.insets.bottom, 18))
            } else {
                VStack(spacing: 12) {
                    stackControls
                    bar
                }
            }

            Group {
                if !store.recentlyClosed.isEmpty, !hasPanel, !state.fold.isShowing, store.message == nil {
                    UndoToast().transition(.opacity)
                } else if store.selected != nil, !hasPanel, !deck.isActive, !isToolbarSmall, !state.fold.isShowing, state.sheet == nil, store.message == nil {
                    TipCard()
                }
            }
            .padding(.bottom, noticeInset)
            .padding(layout.rail == .leading ? .leading : .trailing, layout.railWidth)
            .padding(.horizontal, 12)
        }
        .allowsHitTesting(!hasPanel)
        .accessibilityHidden(hasPanel)
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: isToolbarSmall)
        .animation(reduceMotion ? Motion.fade : Motion.release, value: deck.isOpen)
        .animation(reduceMotion ? Motion.fade : Motion.settle, value: state.fold.isOpen)
    }

    @ViewBuilder
    private var bar: some View {
        if state.fold.isOpen {
            SummaryBar(layout: layout).transition(.blurReplace)
        } else {
            Toolbar(geometry: geometry, isSmall: isToolbarSmall, onCycle: cycle)
                // The bar is part of the page, so it's light or dark with it.
                .environment(\.colorScheme, barScheme)
                .transition(.blurReplace)
        }
    }

    private var barScheme: ColorScheme {
        guard layout.rail == nil, !deck.isActive, !state.fold.isShowing else { return colorScheme }
        return page?.scheme ?? colorScheme
    }

    /// The strip of site icons under the cards.
    @ViewBuilder
    private var stackControls: some View {
        if isStripVisible {
            // Comes and goes with the cards, so it never sits on top of a page.
            TabStrip(length: min(layout.pageFrame.width - 32, 520)).modifier(DeckFade { $0 * 2 - 1 })
        }
    }

    /// Keeps tips and messages clear of the controls.
    private var noticeInset: CGFloat {
        if deck.isOpen { return geometry.controlsHeight }
        return layout.rail == nil ? layout.barHeight + 12 : 24
    }

    private func cycle(by offset: Int) {
        if deck.isOpen { return deck.settleStack(at: CGFloat(deck.focusedIndex + offset)) }
        guard let neighbor = store.neighbor(offset) else { return }
        store.select(neighbor, settles: false)
        cycles += 1
    }
}

private extension View {
    /// Keeps the clock readable on a color. Nil follows light and dark mode.
    @ViewBuilder
    func statusBarText(on color: UIColor?) -> some View {
        if #available(iOS 27.0, *) {
            toolbarColorScheme(color.map { $0.isDark ? .dark : .light }, for: .statusBar)
        } else {
            self
        }
    }
}

extension UIColor {
    var isDark: Bool {
        var (red, green, blue): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
        guard getRed(&red, green: &green, blue: &blue, alpha: nil) else { return false }
        return 0.299 * red + 0.587 * green + 0.114 * blue < 0.5
    }
}
