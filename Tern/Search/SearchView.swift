import SwiftData
import SwiftUI

/// The search field above the keyboard, with favorites or suggestions above it.
struct SearchView: View {
    let layout: WindowLayout
    let request: BrowserState.Search

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state
    @Environment(AppSettings.self) private var settings
    @Query(sort: \Favorite.position) private var favorites: [Favorite]

    @State private var text = ""
    @State private var isPrivate = false
    @State private var joinsFlock = false
    @State private var localResults: [Suggestion] = []
    @State private var remoteResults: [String] = []
    @State private var clipboard: ClipboardContent?
    @State private var drag: CGFloat = 0
    @FocusState private var isFocused: Bool

    private enum ClipboardContent { case link, text }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canDismiss: Bool { store.selected != nil }
    var body: some View {
        ZStack(alignment: .bottom) {
            background
            VStack(spacing: 12) {
                if trimmed.isEmpty || isUnedited {
                    if !canDismiss { emptyState }
                    GlassEffectContainer {
                        HStack(spacing: 10) {
                            if let flock, !request.replacesCurrentPage { flockToggle(flock) }
                            if let clipboard { pasteButton(clipboard) }
                        }
                        .padding(.horizontal, 12)
                    }
                    favoritesRow
                } else {
                    suggestionList
                }
                field
            }
            .padding(.bottom, 10)
            .frame(width: layout.searchWidth)
            .frame(maxWidth: .infinity, alignment: layout.searchAlignment)
            .offset(y: max(drag, 0))
        }
        .simultaneousGesture(dismissGesture)
        .onAppear {
            text = request.text
            isPrivate = store.selected?.isPrivate == true
            joinsFlock = request.joinsFlock
            if settings.opensKeyboard || request.replacesCurrentPage { isFocused = true }
        }
        .task { await checkClipboard() }
        .task(id: text) { await updateSuggestions() }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { dismiss() }
    }

    /// True while the field still shows the address it opened with.
    private var isUnedited: Bool { request.replacesCurrentPage && text == request.text }

    private var background: some View {
        Rectangle()
            .fill(canDismiss ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(Color(.systemBackground)))
            .ignoresSafeArea()
            .contentShape(.rect)
            .onTapGesture { if canDismiss { dismiss() } else { isFocused = false } }
            .accessibilityHidden(true)
    }

    // MARK: Field

    private var field: some View {
        HStack(spacing: 4) {
            Button { isPrivate.toggle() } label: {
                Icon.privateTab.image
                    .foregroundStyle(isPrivate ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Private tab")
            .accessibilityValue(isPrivate ? "On" : "Off")
            .disabled(request.replacesCurrentPage)

            TextField(isPrivate ? "Search privately" : "Search or enter address", text: $text)
                .focused($isFocused)
                .keyboardType(.webSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .onSubmit(submit)
                .accessibilityIdentifier("searchField")

            if text.isEmpty {
                Button { state.sheet = .voice } label: {
                    Icon.voice.image.foregroundStyle(.secondary).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Voice search")
            } else {
                Button { text = "" } label: {
                    Icon.close.image.foregroundStyle(.secondary).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Clear text")
            }
        }
        .buttonStyle(.plain)
        .font(.body)
        .padding(.horizontal, 6)
        .frame(minHeight: 54)
        .readableGlass(in: .rect(cornerRadius: 27), tint: isPrivate ? .indigo.opacity(0.3) : nil)
        .padding(.horizontal, 12)
    }

    // MARK: Above the field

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
        .frame(height: favorites.isEmpty ? 0 : nil)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func favoriteButton(_ favorite: Favorite) -> some View {
        Button { open(favorite.url) } label: {
            VStack(spacing: 6) {
                SiteIcon(url: favorite.url, size: 48)
                Text(favorite.title).font(.caption2).lineLimit(1)
            }
            .frame(width: 72)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Move Left") { move(favorite, by: -1) }.disabled(favorite.id == favorites.first?.id)
            Button("Move Right") { move(favorite, by: 1) }.disabled(favorite.id == favorites.last?.id)
            Button("Remove", role: .destructive) { store.context.delete(favorite) }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            Image("EmptyFlight").resizable().scaledToFit().frame(maxWidth: 170).accessibilityHidden(true)
            Spacer(minLength: 0)
            GlassEffectContainer {
                HStack(spacing: 12) {
                    Button { state.sheet = .library } label: { Label("Library", icon: .archive) }
                    Button { state.sheet = .settings } label: { Label("Settings", icon: .settings) }
                }
                .buttonStyle(.glass)
            }
        }
    }

    /// The flock on screen, which a new tab can join.
    private var flock: Flock? {
        state.deck.isOpen ? state.deck.flock : store.group(of: store.selected)?.flock
    }

    private func flockToggle(_ flock: Flock) -> some View {
        Toggle(isOn: $joinsFlock) {
            Text(joinsFlock ? "In \(flock.name)" : "Add to \(flock.name)").font(.subheadline.weight(.medium)).lineLimit(1).padding(.horizontal, 6)
        }
        .toggleStyle(.button)
        .buttonStyle(.glass)
    }

    private func pasteButton(_ content: ClipboardContent) -> some View {
        Button(action: paste) {
            Label(content == .link ? "Paste and Go" : "Paste and Search", icon: .paste)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 6)
        }
        .buttonStyle(.glass)
    }

    private var suggestionList: some View {
        ScrollView {
            // Reversed, so the best match sits next to the field and the thumb.
            VStack(spacing: 0) {
                ForEach(suggestions.reversed()) { suggestion in
                    SuggestionRow(suggestion: suggestion) { perform(suggestion.action) }
                }
            }
        }
        .defaultScrollAnchor(.bottom)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.never)
        .scrollIndicators(.hidden)
    }

    private var suggestions: [Suggestion] {
        var results = localResults
        switch AddressInput(trimmed) {
        case .url(let url):
            results.insert(Suggestion(title: trimmed, detail: "Go to site", icon: .openElsewhere, action: .open(url)), at: 0)
        case .search(let query):
            results.append(Suggestion(title: query, detail: "Search \(settings.searchEngine.name)", icon: .search, action: .search(query)))
            if settings.browseForMe, BrowseForMe.isAvailable, !isPrivate {
                results.append(Suggestion(title: query, detail: "Browse for me", icon: .browseForMe, action: .browseForMe(query)))
            }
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
        guard !trimmed.isEmpty, !isUnedited else {
            localResults = []
            remoteResults = []
            return
        }
        localResults = Suggestions.local(for: trimmed, store: store)
        guard settings.showsSearchSuggestions, !isPrivate, case .search(let query) = AddressInput(trimmed) else {
            remoteResults = []
            return
        }
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        let results = await Suggestions.remote(for: query, engine: settings.searchEngine)
        if !Task.isCancelled { remoteResults = results }
    }

    // MARK: Actions

    private func submit() {
        switch AddressInput(text) {
        case .url(let url): open(url)
        case .search(let query): open(settings.searchURL(for: query))
        case nil: if canDismiss { dismiss() }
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
            state.sheet = .browseForMe(query)
        }
    }

    private func open(_ url: URL) {
        if request.replacesCurrentPage, let page = store.selected?.page {
            page.load(url)
        } else {
            store.open(url, isPrivate: isPrivate, in: joinsFlock ? flock : nil)
        }
        finish()
    }

    private func finish() {
        isFocused = false
        state.deck.dismiss()
        withAnimation(.snappy(duration: 0.2)) { state.search = nil }
    }

    private func dismiss() {
        guard canDismiss else { return }
        isFocused = false
        withAnimation(.snappy(duration: 0.2)) { state.search = nil }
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

    private var dismissGesture: some Gesture {
        DragGesture(minimumDistance: 20)
            .onChanged { value in
                // A drag over suggestions scrolls them instead.
                guard canDismiss, trimmed.isEmpty || isUnedited else { return }
                if value.translation.height > abs(value.translation.width) { drag = value.translation.height }
            }
            .onEnded { value in
                if drag > 0, value.predictedEndTranslation.height > 160 {
                    dismiss()
                } else {
                    withAnimation(BrowserState.transition) { drag = 0 }
                }
            }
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
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if suggestion.url != nil {
                    SiteIcon(url: suggestion.url, size: 26)
                } else {
                    suggestion.icon.image.foregroundStyle(.secondary).frame(width: 26)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(suggestion.title).font(.body).lineLimit(1)
                    if let detail = suggestion.detail {
                        Text(detail).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 7)
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
