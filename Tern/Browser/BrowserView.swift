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
    private var deck: TabDeck { state.deck }
    private var geometry: DeckGeometry { DeckGeometry(layout: layout) }
    private var isToolbarSmall: Bool { layout.rail == nil && page?.isToolbarSmall == true && !deck.isActive }
    private var isStripVisible: Bool { deck.isActive && !deck.showsAll && (deck.focusedGroup?.tabs.count ?? 0) >= 2 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(.systemBackground)

            railBackground
            if deck.isActive, !deck.isAllVisible {
                TabStack(geometry: geometry).transition(.opacity)
            }
            livePage
            if deck.showsAll {
                Group {
                    if layout.isWide { TabGrid(layout: layout) } else { FlockList(layout: layout) }
                }
                .opacity(deck.isAllVisible ? 1 : 0)
            }
            if let hero = deck.hero { heroImage(hero) }

            if store.selected != nil {
                controls.frame(width: layout.size.width, height: layout.size.height, alignment: barAlignment)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .clipped()
        .statusBarText(on: deck.isActive || state.search != nil ? nil : statusBarColor)
        .sensoryFeedback(.impact(weight: .light), trigger: cycles + deck.steps)
        .sensoryFeedback(.impact(weight: .medium), trigger: store.recentlyClosed.count) { $1 > $0 }
        .sensoryFeedback(.selection, trigger: deck.focusedIndex) { _, _ in deck.isOpen && !deck.showsAll }
        .sensoryFeedback(.impact(weight: .medium), trigger: deck.isPastStack) { $1 }
        .onChange(of: store.selectedID) { _, id in
            coveredTab = id
            Task {
                try? await Task.sleep(for: .milliseconds(120))
                if coveredTab == id { coveredTab = nil }
            }
        }
        .onChange(of: state.search != nil) { _, isSearching in
            if isSearching { Task { await store.captureSnapshot() } }
        }
        .onChange(of: page?.pinchCount) { old, new in
            guard old != nil, new != nil, new != old, Summarizer.isAvailable else { return }
            PinchTip().invalidate(reason: .actionPerformed)
            state.sheet = .summary
        }
    }

    // MARK: Pages

    private var livePage: some View {
        let distance = deck.isActive && !deck.fades ? CGFloat(store.selectedIndex ?? 0) - deck.position : 0
        return currentPage
            .modifier(LiftedPage(geometry: geometry, distance: distance, lift: deck.fades ? 0 : deck.lift))
            .fadesBesideRail(layout, isOn: deck.isActive)
            .opacity(deck.hidesPage ? 0 : 1)
            .allowsHitTesting(!deck.isActive)
            .accessibilityHidden(deck.isOpen || state.search != nil)
    }

    private var currentPage: some View {
        ZStack {
            Color(uiColor: page?.pageColor ?? .systemBackground)
            PageHost(webView: page?.webView, toolbarHeight: isToolbarSmall ? 0 : layout.toolbarInset)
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

    private func heroImage(_ hero: TabDeck.Hero) -> some View {
        SnapshotImage(image: hero.image)
            .frame(width: hero.frame.width, height: hero.frame.height)
            .clipShape(.rect(cornerRadius: hero.cornerRadius))
            .offset(x: hero.frame.minX, y: hero.frame.minY)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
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
        let isVisible = state.search == nil
        return ZStack(alignment: barAlignment) {
            GlassEffectContainer(spacing: 8) {
                VStack(spacing: 12) {
                    if layout.rail == nil { stackControls }
                    Toolbar(geometry: geometry, isSmall: isToolbarSmall, onCycle: cycle)
                }
                .modifier(BarPlacement(layout: layout, isSmall: isToolbarSmall))
            }
            if layout.rail != nil {
                VStack(spacing: 4) { stackControls }
                    .padding(.bottom, max(layout.insets.bottom - 6, 10))
                    .frame(width: layout.pageFrame.width)
                    .padding(layout.rail == .leading ? .leading : .trailing, layout.railWidth)
            }

            Group {
                if !store.recentlyClosed.isEmpty, deck.isOpen {
                    UndoToast().transition(.opacity)
                } else if isVisible, !deck.isActive, !isToolbarSmall, state.sheet == nil, store.message == nil {
                    TipCard()
                }
            }
            .padding(.bottom, noticeInset)
            .padding(layout.rail == .leading ? .leading : .trailing, layout.railWidth)
            .padding(.horizontal, 12)
        }
        .opacity(isVisible ? 1 : 0)
        .allowsHitTesting(isVisible)
        .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: isToolbarSmall)
        .animation(.snappy(duration: 0.2), value: isVisible)
        .animation(.easeOut(duration: 0.2), value: isStripVisible)
        .animation(.snappy(duration: 0.25), value: deck.isOpen)
        .animation(.snappy(duration: 0.25), value: deck.showsAll)
    }

    /// The open flock's name and site icons, under its cards.
    @ViewBuilder
    private var stackControls: some View {
        if deck.isOpen, !deck.showsAll { FlockTitle(layout: layout).padding(.bottom, -8).transition(.opacity) }
        if isStripVisible { TabStrip(length: min(layout.pageFrame.width - 32, 520)).transition(.opacity) }
    }

    /// Keeps tips and messages clear of the controls.
    private var noticeInset: CGFloat {
        if deck.isOpen, !deck.showsAll { return geometry.controlsHeight }
        return layout.rail == nil ? max(layout.insets.bottom - 6, 10) + WindowLayout.barThickness + 12 : 24
    }

    private func cycle(by offset: Int) {
        if deck.isOpen { return deck.settleStack(at: CGFloat(deck.focusedIndex + offset)) }
        guard let neighbor = store.neighbor(offset) else { return }
        store.select(neighbor, settles: false)
        cycles += 1
    }
}

/// Puts a bar at the bottom of the screen, or upright in the rail.
struct BarPlacement: ViewModifier {
    let layout: WindowLayout
    /// The small bar stays above the safe area, so reaching for it doesn't swipe the app away.
    var isSmall = false

    func body(content: Content) -> some View {
        if layout.rail == nil {
            content.padding(.bottom, isSmall ? max(layout.insets.bottom, 12) : max(layout.insets.bottom - 6, 10))
        } else {
            content
                .frame(width: layout.railWidth)
                .padding(.bottom, max(layout.insets.bottom, 18))
        }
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
