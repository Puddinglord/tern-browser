import SwiftData
import SwiftUI

/// A panel over the page: the search field on top, and favorites, recent pages or suggestions below it.
struct SearchView: View {
    let layout: WindowLayout
    let request: BrowserState.Search

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state
    @Environment(AppSettings.self) private var settings
    @Environment(\.colorScheme) private var colorScheme
    @Query(sort: \Favorite.position) private var favorites: [Favorite]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var text = ""
    @State private var atTop = true
    @State private var localResults: [Suggestion] = []
    @State private var remoteResults: [String] = []
    @State private var recent: [Suggestion] = []
    @State private var clipboard: ClipboardContent?
    @FocusState private var isFocused: Bool
    @State private var panelAnchor = ViewAnchor()
    @State private var privateAnchor = ViewAnchor()

    private enum ClipboardContent { case link, text }

    private var isPrivate: Bool { state.searchIsPrivate }
    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var hasPage: Bool { store.selected != nil }
    private var opensKeyboard: Bool { settings.opensKeyboard || request.replacesCurrentPage }

    var body: some View {
        ZStack {
            BottomPanel(layout: layout, tint: tint, coversPage: hasPage, onDismiss: dismiss, canDrag: atTop, contentScrolls: true,
                        waitsForKeyboard: opensKeyboard, anchor: panelAnchor) {
                field
            } content: {
                ScrollView { results.padding(.bottom, 4) }
                    .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y <= -$0.contentInsets.top + 1 } action: { _, top in
                        atTop = top
                    }
                    .id(isResting)
                    // One height for everything, so the panel holds still while typing.
                    .frame(height: layout.size.height < 500 ? 96 : min(250, layout.size.height * 0.29))
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollDismissesKeyboard(.never)
                    .scrollIndicators(.hidden)
            }
            .onPreferenceChange(PanelHeight.self) { [state] in state.searchPanelHeight = $0 }
            .sensoryFeedback(.selection, trigger: isPrivate)
            // Private searches look different from the first moment.
            .environment(\.colorScheme, isPrivate ? .dark : colorScheme)
        }
        .onAppear {
            text = request.text
            if opensKeyboard { isFocused = true }
        }
        .task { await checkClipboard() }
        .task(id: SearchKey(text: text, isPrivate: isPrivate, engine: settings.searchEngine,
                            showsSuggestions: settings.showsSearchSuggestions, sheet: state.sheet?.id)) {
            if state.sheet == nil { await updateSuggestions() }
        }
    }

    private struct SearchKey: Equatable {
        let text: String
        let isPrivate: Bool
        let engine: SearchEngine
        let showsSuggestions: Bool
        let sheet: String?
    }

    private var tint: UIColor? {
        isPrivate ? .systemIndigo : SiteIcons.shared.tint(for: store.selected?.url?.displayHost)
    }

    private var results: some View {
        VStack(spacing: 0) {
            if isResting {
                if !hasPage, !store.recentlyClosed.isEmpty { UndoToast().padding(.bottom, 6) }
                if let clipboard { pasteRow(clipboard) }
                if isPrivate {
                    hint("Private search", "History and search suggestions are off. Close private tabs to end the session.", .privateTab)
                } else {
                    if !favorites.isEmpty { favoritesRow.padding(.vertical, 8) }
                    if settings.browseForMe, let answer = state.browse, answer.phase == .done {
                        SuggestionRow(suggestion: Suggestion(title: answer.query, detail: String(localized: "Back to your last answer"),
                                                             icon: .browseForMe, action: .browseForMe(answer.query))) {
                            perform(.browseForMe(answer.query))
                        }
                    }
                    ForEach(recent) { suggestion in
                        SuggestionRow(suggestion: suggestion) { perform(suggestion.action) }
                    }
                    if favorites.isEmpty && recent.isEmpty && store.recentlyClosed.isEmpty {
                        startActions
                    }
                }
            } else {
                ForEach(suggestions) { suggestion in
                    SuggestionRow(suggestion: suggestion, typed: trimmed, onBrowse: browse(for: suggestion)) { perform(suggestion.action) }
                }
            }
        }
        .transition(.opacity)
        .animation(Motion.fade, value: isResting)
    }

    private func hint(_ title: LocalizedStringKey, _ subtitle: LocalizedStringKey, _ icon: Icon) -> some View {
        HStack(spacing: 14) {
            icon.image.font(.title3).foregroundStyle(.tint).frame(width: 40, height: 40)
                .background(.tint.opacity(0.1), in: .circle)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(subtitle).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .multilineTextAlignment(.leading)
        .padding(14)
        .contentShape(.rect)
    }

    private var startActions: some View {
        VStack(spacing: 10) {
            Button { state.sheet = .importTabs } label: {
                hint("Import tabs", "Bring over a list of links from another browser.", .tabs)
            }
            .chromeShape(.rect(cornerRadius: 22))
            Button { state.sheet = .library } label: {
                hint("Library", "Find your reading list, history and archived tabs.", .readLater)
            }
            .chromeShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(PressFeedback())
        .padding(.horizontal, 16)
    }

    /// Nothing typed yet, or the field still shows the address it opened with.
    private var isResting: Bool { trimmed.isEmpty || isUnedited }
    private var isUnedited: Bool { request.replacesCurrentPage && text == request.text }

    // MARK: Field

    private var field: some View {
        HStack(spacing: 0) {
            Icon.search.image.font(.subheadline).foregroundStyle(.icon)
                .padding(.trailing, 10).accessibilityHidden(true)
            TextField(isPrivate ? "Search privately" : "Search or enter address", text: $text)
                .focused($isFocused)
                .keyboardType(.webSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .onSubmit(submit)
                .accessibilityIdentifier("searchField")
                .frame(maxHeight: .infinity)

            if text.isEmpty {
                Button { state.sheet = .voice(isPrivate: isPrivate) } label: { Icon.voice.image.foregroundStyle(.icon).frame(width: 44, height: 48).contentShape(.rect) }
                    .accessibilityLabel("Voice search")
                Button(action: togglePrivate) {
                    Icon.privateTab.image
                        .foregroundStyle(isPrivate ? AnyShapeStyle(.tint) : AnyShapeStyle(.icon))
                        .frame(width: 44, height: 48).contentShape(.rect)
                        .anchored(by: privateAnchor)
                }
                .accessibilityLabel("Private tab")
                .accessibilityValue(isPrivate ? "On" : "Off")
            } else {
                Button { text = "" } label: { Icon.close.image.font(.subheadline).foregroundStyle(.icon).frame(width: 44, height: 48).contentShape(.rect) }
                    .accessibilityLabel("Clear text")
            }
        }
        .buttonStyle(PressFeedback())
        .font(.body)
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .frame(minHeight: 48)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Below the field

    private var favoritesRow: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 8) {
                if #available(iOS 27.0, *) {
                    ForEach(favorites, content: favoriteButton).reorderable()
                } else {
                    ForEach(favorites, content: favoriteButton)
                }
            }
            .padding(.horizontal, 12)
            .reordersFavorites(favorites)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    private func favoriteButton(_ favorite: Favorite) -> some View {
        Button { open(favorite.url) } label: {
            VStack(spacing: 6) {
                SiteIcon(url: favorite.url, size: 48)
                Text(favorite.title).font(.caption2).lineLimit(1)
            }
            .frame(width: 72)
        }
        .buttonStyle(PressFeedback())
        .contextMenu {
            Button("Move Left") { move(favorite, by: -1) }.disabled(favorite.id == favorites.first?.id)
            Button("Move Right") { move(favorite, by: 1) }.disabled(favorite.id == favorites.last?.id)
            Button("Remove", role: .destructive) { store.context.delete(favorite) }
        }
    }

    private func pasteRow(_ content: ClipboardContent) -> some View {
        SuggestionRow(suggestion: Suggestion(title: String(localized: content == .link ? "Paste and Go" : "Paste and Search"),
                                             icon: .paste, action: .search("")), action: paste)
    }

    /// Opens an answer instead of results, on devices that can write one.
    private func browse(for suggestion: Suggestion) -> (() -> Void)? {
        guard case .search(let query) = suggestion.action, settings.browseForMe, BrowseForMe.isAvailable, !isPrivate else { return nil }
        return { perform(.browseForMe(query)) }
    }

    private var suggestions: [Suggestion] {
        var results = localResults
        switch AddressInput(trimmed) {
        case .url(let url):
            results.insert(Suggestion(title: trimmed, detail: "Go to site", icon: .openElsewhere, action: .open(url)), at: 0)
        case .search(let query):
            results.insert(Suggestion(title: query, detail: settings.searchEngine.name, icon: .search, action: .search(query)), at: 0)
        case nil:
            break
        }
        results += remoteResults
            .filter { $0.localizedCaseInsensitiveCompare(trimmed) != .orderedSame }
            .prefix(6)
            .map { Suggestion(title: $0, icon: .search, action: .search($0)) }
        var seen: Set<String> = []
        return results.filter { seen.insert($0.id).inserted }
    }

    private func updateSuggestions() async {
        remoteResults = []
        guard !trimmed.isEmpty, !isUnedited else {
            recent = isPrivate ? [] : Suggestions.recent(store: store)
            localResults = []
            return
        }
        localResults = Suggestions.local(for: trimmed, store: store, isPrivate: isPrivate)
        guard settings.showsSearchSuggestions, !isPrivate, case .search(let query) = AddressInput(trimmed) else {
            return
        }
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        let results = await Suggestions.remote(for: query, engine: settings.searchEngine)
        if !Task.isCancelled { remoteResults = results }
    }

    // MARK: Actions

    /// Night spreads over the panel from the icon, and draws back into it.
    private func togglePrivate() {
        guard !reduceMotion else { return withAnimation(Motion.fade) { state.searchIsPrivate.toggle() } }
        Reveal.run(in: panelAnchor, from: privateAnchor, cornerRadius: panelCornerRadius,
                   glow: UIColor(red: 0.62, green: 0.55, blue: 1, alpha: 1), spreads: !isPrivate) {
            state.searchIsPrivate.toggle()
        }
    }

    private func submit() {
        switch AddressInput(text) {
        case .url(let url): open(url)
        case .search(let query): open(settings.searchURL(for: query))
        case nil: dismiss()
        }
    }

    private func perform(_ action: Suggestion.Action) {
        switch action {
        case .switchTo(let id):
            if let tab = store.tabs.first(where: { $0.id == id }) { store.select(tab) }
            finish()
        case .open(let url): open(url)
        case .search(let query): open(settings.searchURL(for: query))
        case .browseForMe(let query):
            isFocused = false
            state.browse(for: query, searchURL: settings.searchURL(for: query))
            state.closePanel()
        }
    }

    private func open(_ url: URL) {
        if request.replacesCurrentPage, store.selected?.isPrivate == isPrivate, let page = store.selected?.page {
            page.load(url)
        } else {
            store.open(url, isPrivate: isPrivate)
        }
        finish()
    }

    private func finish() {
        isFocused = false
        state.deck.dismiss()
        state.closePanel()
    }

    private func dismiss() {
        isFocused = false
        state.closePanel()
    }

    private func checkClipboard() async {
        // Asking what kind of content is there doesn't read it, so iOS shows no paste prompt.
        let pasteboard = UIPasteboard.general
        guard pasteboard.hasStrings || pasteboard.hasURLs else { return }
        let patterns = try? await pasteboard.detectedPatterns(for: [\.probableWebURL])
        clipboard = pasteboard.hasURLs || patterns?.isEmpty == false ? .link : .text
    }

    private func paste() {
        guard let content = UIPasteboard.general.string ?? UIPasteboard.general.url?.absoluteString else { return }
        text = content
        submit()
    }

    private func move(_ favorite: Favorite, by offset: Int) {
        guard let index = favorites.firstIndex(where: { $0.id == favorite.id }),
              favorites.indices.contains(index + offset) else { return }
        var reordered = favorites
        reordered.swapAt(index, index + offset)
        for (position, item) in reordered.enumerated() { item.position = position }
    }
}

private extension View {
    /// Drag to reorder needs iOS 27. The menu on each favorite does the same on earlier versions.
    @ViewBuilder
    func reordersFavorites(_ favorites: [Favorite]) -> some View {
        if #available(iOS 27.0, *) {
            reorderContainer(for: Favorite.self) { difference in
                let moved = favorites.filter { difference.sources.contains($0.id) }
                var order = favorites.filter { !difference.sources.contains($0.id) }
                let index = switch difference.destination.position {
                case .before(let id): order.firstIndex { $0.id == id } ?? order.endIndex
                case .end: order.endIndex
                }
                order.insert(contentsOf: moved, at: index)
                for (position, favorite) in order.enumerated() { favorite.position = position }
            }
        } else {
            self
        }
    }
}

private struct SuggestionRow: View {
    let suggestion: Suggestion
    var typed = ""
    var onBrowse: (() -> Void)?
    let action: () -> Void

    private var isOpenTab: Bool { if case .switchTo = suggestion.action { true } else { false } }

    var body: some View {
        HStack(spacing: 8) {
            Button(action: action) {
                HStack(spacing: 12) {
                    if suggestion.url != nil {
                        SiteIcon(url: suggestion.url, size: 24)
                    } else {
                        suggestion.icon.image.foregroundStyle(.icon).frame(width: 24)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).font(.body).lineLimit(suggestion.url == nil ? 2 : 1)
                        if let detail = suggestion.detail, !isOpenTab {
                            Text(detail).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    if isOpenTab { pill("Switch to Tab") }
                }
                .frame(minHeight: 50)
                .contentShape(.rect)
            }
            if let onBrowse { Button(action: onBrowse) { pill("Browse for Me") } }
        }
        .buttonStyle(PressFeedback())
        .padding(.leading, 22)
        .padding(.trailing, 16)
    }

    private func pill(_ title: LocalizedStringKey) -> some View {
        Text(title).font(.footnote.weight(.semibold)).lineLimit(1).fixedSize()
            .padding(.horizontal, 10)
            .frame(minHeight: 32)
            .chromeShape(.rect(cornerRadius: 11))
            .contentShape(Rectangle().inset(by: -8))
    }

    /// What's already typed steps back, so the new words stand out.
    private var title: AttributedString {
        var title = AttributedString(suggestion.title)
        guard suggestion.url == nil, suggestion.title.count > typed.count,
              let range = title.range(of: typed, options: [.anchored, .caseInsensitive]) else { return title }
        title[range].foregroundColor = .secondary
        return title
    }
}
