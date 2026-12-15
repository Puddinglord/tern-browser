import SwiftData
import SwiftUI

/// Everything you can do with the current page, in one compact sheet.
struct PageMenu: View {
    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme
    @Query private var favorites: [Favorite]
    @Query private var reading: [ReadingItem]

    @State private var height: CGFloat = 420
    @State private var favoritesAdded = 0

    private var tab: Tab? { store.selected }
    private var url: URL? { tab?.url }
    private var favorite: Favorite? { favorites.first { $0.url == url } }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                addressBar
                tiles
                group {
                    readingRow
                    Divider()
                    if Summarizer.isAvailable {
                        row("Summarize Page", icon: .summarize) { afterDismissing { if let tab { state.fold.open(tab) } } }
                        Divider()
                    }
                    translateRow
                    Divider()
                    zoomRow
                    Divider()
                    desktopRow
                    if colorScheme == .dark, settings.darkensPages, let host = url?.displayHost {
                        Divider()
                        darkRow(host)
                    }
                }
                group {
                    if let host = url?.displayHost, settings.blocksContent {
                        blockingRow(host)
                        Divider()
                    }
                    row("Open in Another App", icon: .openElsewhere, action: openElsewhere)
                }
                extensionRows
                group { row("Settings", icon: .settings) { state.sheet = .settings } }
            }
            .padding(.horizontal, 16)
            .padding(.top, 22)
            .padding(.bottom, 12)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.success, trigger: favoritesAdded)
    }

    private var tiles: some View {
        HStack(spacing: 10) {
            tile("Find", icon: .find) { [page = tab?.page] in afterDismissing { page?.find() } }
            tile("Reader", icon: .reader) { afterDismissing { Task { await state.openReader(store) } } }
            tile(favorite == nil ? "Favorite" : "Favorited", icon: favorite == nil ? .favorite : .favoriteFilled, action: toggleFavorite)
            tile("Share", icon: .share) { if let url { afterDismissing { state.share(url) } } }
        }
    }

    private func tile(_ title: LocalizedStringKey, icon: Icon, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                icon.image.font(.title2).foregroundStyle(.icon).frame(height: 28)
                Text(title).font(.caption).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 84)
            .background(.fill.tertiary, in: .rect(cornerRadius: 22))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    /// Where you are and how to move: buttons for what the edge swipes and pull to refresh do.
    private var addressBar: some View {
        HStack(spacing: 0) {
            barButton("Back", icon: .back, isEnabled: tab?.page?.canGoBack == true) { tab?.page?.webView.goBack(); dismiss() }
            barButton("Forward", icon: .forward, isEnabled: tab?.page?.canGoForward == true) { tab?.page?.webView.goForward(); dismiss() }
            Button(action: editAddress) {
                Text(url?.displayHost ?? "").font(.body.weight(.medium)).lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .contentShape(.rect)
            }
            .accessibilityHint("Edits the address")
            barButton("Copy address", icon: .copy) {
                UIPasteboard.general.url = url
                dismiss()
                store.message = String(localized: "Link copied")
            }
            barButton("Reload", icon: .reload) { tab?.page?.reload(); dismiss() }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 6)
        .background(.fill.tertiary, in: .capsule)
    }

    private func barButton(_ title: LocalizedStringKey, icon: Icon, isEnabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            icon.image.font(.title3).foregroundStyle(.icon).frame(width: 46, height: 52).contentShape(.rect)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityLabel(title)
    }

    private func group(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: 0) { content() }
            .background(.fill.tertiary, in: .rect(cornerRadius: 22))
    }

    private var readingRow: some View {
        let item = reading.first { $0.url == url }
        return Button {
            if let item { store.context.delete(item) } else if let tab { store.saveForLater(tab) }
            dismiss()
        } label: {
            Label(item == nil ? "Add to Reading List" : "Remove from Reading List", icon: .readLater)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(RowLayout())
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var translateRow: some View {
        let isTranslated = tab?.page?.isTranslated == true
        return row(isTranslated ? "Show Original" : "Translate", icon: .translate) { [page = tab?.page] in
            afterDismissing {
                Task { if isTranslated { await page?.showOriginalText() } else { await state.translate(store) } }
            }
        }
    }

    private var zoomRow: some View {
        let zoom = tab?.page?.zoom ?? 1
        let label = Label("Page Zoom", icon: .textSize).fixedSize()
        let controls = HStack(spacing: 0) {
            Button { tab?.page?.changeZoom(by: -1) } label: { Icon.zoomOut.image.foregroundStyle(.icon).frame(width: 44, height: 44).contentShape(.rect) }
                .disabled(zoom == PageController.zoomLevels.first)
                .accessibilityLabel("Zoom out")
            Text(zoom, format: .percent).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary).fixedSize().frame(minWidth: 48)
            Button { tab?.page?.changeZoom(by: 1) } label: { Icon.newTab.image.foregroundStyle(.icon).frame(width: 44, height: 44).contentShape(.rect) }
                .disabled(zoom == PageController.zoomLevels.last)
                .accessibilityLabel("Zoom in")
        }
        // At large text sizes the buttons go under the label.
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { label; Spacer(minLength: 8); controls }
            VStack(alignment: .leading, spacing: 0) { label; controls }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.body)
        .buttonStyle(.plain)
        .modifier(RowLayout())
    }

    private var desktopRow: some View {
        Toggle(isOn: Binding { tab?.page?.showsDesktopSite == true } set: { _ in tab?.page?.toggleDesktopSite() }) {
            Label("Desktop Site", icon: .desktop)
        }
        .modifier(RowLayout())
    }

    private func darkRow(_ host: String) -> some View {
        Toggle(isOn: Binding { settings.darkens(host) } set: { isOn in
            if isOn { settings.undarkenedHosts.remove(host) } else { settings.undarkenedHosts.insert(host) }
            Task { await tab?.page?.updateDarkening() }
        }) {
            Label("Darken Light Pages Here", icon: .darkPage)
        }
        .modifier(RowLayout())
    }

    private func blockingRow(_ host: String) -> some View {
        Toggle(isOn: Binding {
            settings.blocksContent(on: host)
        } set: { isOn in
            if isOn { settings.unblockedHosts.remove(host) } else { settings.unblockedHosts.insert(host) }
            tab?.page?.reload()
        }) {
            Label { Text("Block Ads and Trackers Here") } icon: {
                (settings.blocksContent(on: host) ? Icon.shield : .shieldOff).image
            }
        }
        .modifier(RowLayout())
    }

    @ViewBuilder
    private var extensionRows: some View {
        let items = ExtensionStore.shared.installed.filter(\.isOn)
        if let tab, !tab.isPrivate, !items.isEmpty {
            group {
                ForEach(items) { item in
                    if item.id != items.first?.id { Divider() }
                    ExtensionRow(item: item, tab: tab) { afterDismissing { ExtensionStore.shared.performAction(of: item, in: tab) } }
                        .modifier(RowLayout())
                }
            }
        }
    }

    private func row(_ title: LocalizedStringKey, icon: Icon, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, icon: icon)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(RowLayout())
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    // MARK: Actions

    private func toggleFavorite() {
        guard let tab, let url else { return }
        if let favorite {
            store.context.delete(favorite)
        } else {
            store.context.insert(Favorite(url: url, title: tab.displayTitle, position: (favorites.map(\.position).max() ?? -1) + 1))
            favoritesAdded += 1
        }
    }

    /// The find bar, share sheet and reader can only appear once this sheet is gone.
    private func afterDismissing(_ action: @escaping () -> Void) {
        dismiss()
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            action()
        }
    }

    private func editAddress() {
        dismiss()
        withAnimation(.snappy(duration: 0.2)) {
            state.search = .init(text: url?.absoluteString ?? "", replacesCurrentPage: true)
        }
    }

    /// Opens the site's own app when it has one, otherwise Safari.
    private func openElsewhere() {
        guard let url else { return }
        dismiss()
        UIApplication.shared.open(url, options: [.universalLinksOnly: true]) { opened in
            guard !opened, let safari = URL(string: "x-safari-" + url.absoluteString) else { return }
            openURL(safari)
        }
    }
}

private struct RowLayout: ViewModifier {
    func body(content: Content) -> some View {
        content
            .labelStyle(RowLabelStyle())
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .frame(minHeight: 52)
    }
}
