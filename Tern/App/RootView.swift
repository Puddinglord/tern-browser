import SwiftUI

/// One window: the browser, the search screen over it, and any sheet.
struct RootView: View {
    @Environment(TabStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.scenePhase) private var scenePhase
    @State private var state: BrowserState
    @State private var rail: HorizontalEdge?

    init(store: TabStore) { _state = State(initialValue: BrowserState(store: store)) }

    var body: some View {
        @Bindable var state = state
        ZStack {
            GeometryReader { proxy in
                let layout = WindowLayout(
                    size: CGSize(width: proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing,
                                 height: proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom),
                    insets: proxy.safeAreaInsets,
                    rail: rail,
                    fold: fold(in: proxy))
                BrowserView(layout: layout)
                    .ignoresSafeArea()
                    .onChange(of: layout, initial: true) { state.layout = layout }
            }
            .ignoresSafeArea(.keyboard)
            .onToolbarEdgeChange { rail = $0 }

            if store.selected == nil { StartView() }
            switch state.panel {
            case .menu: PageMenu(layout: state.layout).transition(.identity)
            case .search(let search): SearchView(layout: state.layout, request: search).transition(.identity)
            case nil: EmptyView()
            }
            if state.isBrowsing, let browse = state.browse {
                BrowseForMeView(layout: state.layout, model: browse) { show($0) }
                    .id(ObjectIdentifier(browse))
                    .transition(UIAccessibility.isReduceMotionEnabled ? .opacity : .opacity.combined(with: .offset(y: 40)))
            }
            if let message = store.message { MessageToast(message: message) }
            if needsCover { privacyCover }
        }
        .tint(settings.accent.color)
        .translatesPages()
        .focusedSceneValue(\.browser, BrowserActions(store: store, state: state))
        .sheet(item: $state.sheet) { sheet in
            content(for: sheet)
                .overlay { if needsCover { privacyCover } }
                .sheetBesidePage(state.layout)
                .tint(settings.accent.color)
        }
        .fullScreenCover(item: $state.article) { article in
            ReaderView(article: article, isPrivate: store.selected?.isPrivate == true) { url in
                if let tab = store.selected { store.openLink(url, from: tab) }
            }
                .tint(settings.accent.color)
                .overlay { if needsCover { privacyCover } }
                .crossfadesWhenMotionIsReduced()
        }
        .onOpenURL(perform: openFromOutside)
        .onChange(of: store.selected == nil, initial: true) { _, isEmpty in
            if isEmpty, state.search == nil || !state.isPanelOpen { state.openSearch() }
        }
        .onChange(of: store.tabs.count, initial: true) { _, count in
            SwipeBarTip.tabCount = count
            if count >= 2 { FlickBackTip.hasSwitchedTabs = true }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .inactive { Task { await store.captureSnapshot() } }
            if phase == .background { store.prepareForBackground() }
            if phase == .active { store.archiveOldTabs() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            store.handleMemoryWarning()
        }
        .task {
            CloudTabs.removeDuplicates(in: store.context)
            await ContentBlocker.shared.prepare()
        }
        // Last, so the sheets above get it too.
        .environment(state)
    }

    private func fold(in proxy: GeometryProxy) -> CGRect? {
        guard #available(iOS 27.1, *),
              let region = proxy.reservedRegions(kind: .division, options: .includeInactive).first else { return nil }
        return region.frame.offsetBy(dx: proxy.safeAreaInsets.leading, dy: proxy.safeAreaInsets.top)
    }

    @ViewBuilder
    private func content(for sheet: BrowserState.Sheet) -> some View {
        switch sheet {
        case .settings: SettingsView()
        case .library: LibraryView()
        case .importTabs:
            NavigationStack {
                ImportTabsView().toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { state.sheet = nil } }
                }
            }
        case .voice(let isPrivate):
            VoiceSearchView { text in
                state.sheet = nil
                guard !text.isEmpty else { return }
                show(settings.searchURL(for: text), isPrivate: isPrivate)
            }
            .presentationDetents([.height(320)])
        }
    }

    /// Opens a page in a new tab and clears whatever is over it.
    private func show(_ url: URL, isPrivate: Bool = false) {
        store.open(url, isPrivate: isPrivate)
        state.deck.dismiss()
        state.closePanel()
        if state.isBrowsing { state.closeBrowse() }
    }

    private func openFromOutside(_ url: URL) {
        guard url.isWebPage else { return }
        state.sheet = nil
        state.article = nil
        show(url)
    }

    private var needsCover: Bool {
        // A private preview can also appear in the stack or the toolbar's miniature cards.
        scenePhase != .active && (store.tabs.contains(where: \.isPrivate)
            || (state.search != nil && state.searchIsPrivate))
    }

    /// Keeps private pages out of the app switcher.
    private var privacyCover: some View {
        Color(.systemBackground)
            .overlay { Icon.privateTab.image.font(.largeTitle).foregroundStyle(.secondary) }
            .ignoresSafeArea()
    }
}

private extension View {
    func crossfadesWhenMotionIsReduced() -> some View {
        modifier(ReducedMotionTransition())
    }
}

private struct ReducedMotionTransition: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if #available(iOS 27.0, *), reduceMotion {
            content.navigationTransition(.crossFade)
        } else {
            content
        }
    }
}

extension Article: Identifiable {
    var id: String { title + site }
}

private struct MessageToast: View {
    let message: String
    @Environment(TabStore.self) private var store

    var body: some View {
        Text(message)
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .readableGlass()
            .padding(.horizontal, 24)
            .padding(.bottom, 64)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .allowsHitTesting(false)
            .transition(.opacity)
            .task(id: message) {
                AccessibilityNotification.Announcement(message).post()
                try? await Task.sleep(for: .seconds(2.5))
                if !Task.isCancelled { withAnimation { store.message = nil } }
            }
    }
}
