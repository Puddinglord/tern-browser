import SwiftData
import SwiftUI

/// Everything you can do with the current page, in a panel that rises from the toolbar.
struct PageMenu: View {
    let layout: WindowLayout

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state
    @Environment(AppSettings.self) private var settings
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme
    @Query private var favorites: [Favorite]
    @Query private var reading: [ReadingItem]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var height: CGFloat?
    /// Stays the way it was left.
    @AppStorage("showsDisplayOptions") private var showsDisplayOptions = true
    @State private var favoritesAdded = 0

    private var tab: Tab? { store.selected }
    private var url: URL? { tab?.url }
    private var favorite: Favorite? { favorites.first { $0.url == url } }

    var body: some View {
        BottomPanel(layout: layout, tint: tab?.isPrivate == true ? .systemIndigo : SiteIcons.shared.tint(for: url?.displayHost),
                    showsGrabber: true, onDismiss: dismiss, contentScrolls: (height ?? 0) > room) {
            addressBar
        } content: {
            ScrollView {
                main
                .padding(.horizontal, 16)
                .padding(.bottom, layout.insets.bottom > 0 ? 2 : 16)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { new in
                    if height == nil { height = new } else { withAnimation(reduceMotion ? Motion.fade : Motion.release) { height = new } }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .frame(height: min(height ?? 400, room))
        }
        // The menu belongs to the page, so it's light or dark with it.
        .environment(\.colorScheme, tab?.page?.scheme ?? colorScheme)
        .sensoryFeedback(.success, trigger: favoritesAdded)
    }

    /// The most the part under the address can take up.
    private var room: CGFloat { layout.size.height - layout.insets.top - layout.insets.bottom - 110 }

    private var main: some View {
        VStack(spacing: 14) {
            tiles
            displayOptions
            extensionRows
            // Not at the bottom, where a second tap on the toolbar would land on it.
            if let host = url?.displayHost, settings.blocksContent { blockingRow(host) }
            HStack(spacing: 12) {
                half(isSaved ? "Saved" : "Read Later", icon: .readLater, action: toggleReading)
                half("Settings", icon: .settings) { afterDismissing { state.sheet = .settings } }
            }
        }
    }

    /// Opens in place, so everything stays on one panel with no way back to look for.
    private var displayOptions: some View {
        group {
            Button { withAnimation(reduceMotion ? Motion.fade : Motion.settle) { showsDisplayOptions.toggle() } } label: {
                HStack(spacing: 8) {
                    Label("Display Options", icon: .display).frame(maxWidth: .infinity, alignment: .leading)
                    Icon.forward.image.font(.footnote).foregroundStyle(.icon)
                        .rotationEffect(.degrees(showsDisplayOptions ? 90 : 0))
                }
                .modifier(RowLayout())
                .contentShape(.rect)
            }
            .buttonStyle(PressFeedback())
            .accessibilityValue(showsDisplayOptions ? "Expanded" : "Collapsed")
            if showsDisplayOptions {
                VStack(spacing: 0) {
                    Divider()
                    translateRow
                    Divider()
                    // Reader has its own button above when there's no Summarize.
                    if Summarizer.isAvailable(isPrivate: tab?.isPrivate == true) {
                        row("Reader", icon: .reader, action: openReader)
                        Divider()
                    }
                    zoomRow
                    Divider()
                    desktopRow
                    if systemIsDark, settings.darkensPages, let host = url?.displayHost {
                        Divider()
                        darkRow(host)
                    }
                    Divider()
                    row("Open in Another App", icon: .openElsewhere, action: openElsewhere)
                }
                .transition(.opacity)
            }
        }
        .clipShape(Self.rowShape)
    }

    private static let rowShape = RoundedRectangle(cornerRadius: 20, style: .continuous)

    /// The phone's own setting, since the menu itself follows the page.
    private var systemIsDark: Bool { colorScheme == .dark }

    private var tiles: some View {
        HStack(alignment: .top, spacing: 12) {
            tile("Find on Page", icon: .find) { [page = tab?.page] in afterDismissing { page?.find() } }
            if Summarizer.isAvailable(isPrivate: tab?.isPrivate == true) {
                tile("Summarize", icon: .summarize) { afterDismissing { if let tab { state.fold.open(tab) } } }
            } else {
                tile("Reader", icon: .reader, action: openReader)
            }
            tile(favorite == nil ? "Favorite" : "Favorited", icon: favorite == nil ? .favorite : .favoriteFilled, action: toggleFavorite)
            tile("Share", icon: .share) { if let url { afterDismissing { state.share(url) } } }
        }
    }

    private func tile(_ title: LocalizedStringKey, icon: Icon, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                icon.image.font(.title2)
                    .foregroundStyle(icon == .favoriteFilled ? Color.accentColor : Color.icon)
                    .keyframeAnimator(initialValue: 1.0, trigger: icon) { [reduceMotion] view, scale in
                        view.scaleEffect(reduceMotion ? 1 : scale)
                    } keyframes: { _ in
                        CubicKeyframe(1.22, duration: 0.11)
                        SpringKeyframe(1, duration: 0.24, spring: .bouncy)
                    }
                    .frame(maxWidth: .infinity).frame(height: 76)
                    .chromeShape(.rect(cornerRadius: 22, style: .continuous))
                Text(title).font(.caption).lineLimit(1).minimumScaleFactor(0.7)
            }
            .contentShape(.rect)
        }
        .buttonStyle(PressFeedback())
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// Half a row, for things that aren't about how the page looks.
    private func half(_ title: LocalizedStringKey, icon: Icon, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                icon.image.foregroundStyle(.icon)
                Text(title).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .chromeShape(Self.rowShape)
            .contentShape(.rect)
        }
        .buttonStyle(PressFeedback())
    }

    /// Where you are and how to move: buttons for what the edge swipes and pull to refresh do.
    private var addressBar: some View {
        HStack(spacing: 0) {
            barButton("Back", icon: .back, isEnabled: tab?.page?.canGoBack == true) { tab?.page?.webView.goBack(); dismiss() }
            barButton("Forward", icon: .forward, isEnabled: tab?.page?.canGoForward == true) { tab?.page?.webView.goForward(); dismiss() }
            Button(action: editAddress) {
                Text(url?.displayHost ?? "").font(.body.weight(.medium)).lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(.rect)
            }
            .accessibilityHint("Edits the address")
            barButton("Copy address", icon: .copy) {
                UIPasteboard.general.url = url
                dismiss()
                store.message = String(localized: "Link copied")
            }
            if tab?.page?.isLoading == true {
                barButton("Stop loading", icon: .close) { tab?.page?.webView.stopLoading(); dismiss() }
            } else {
                barButton("Reload", icon: .reload) { tab?.page?.reload(); dismiss() }
            }
        }
        .buttonStyle(PressFeedback())
        .padding(.horizontal, 6)
    }

    private func barButton(_ title: LocalizedStringKey, icon: Icon, isEnabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            icon.image.font(.body).foregroundStyle(.icon).frame(width: 44, height: 48).contentShape(.rect)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityLabel(title)
    }

    private func group(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: 0) { content() }
            .chromeShape(Self.rowShape)
    }

    private var isSaved: Bool { reading.contains { $0.url == url } }

    private func toggleReading() {
        if let item = reading.first(where: { $0.url == url }) {
            store.context.delete(item)
        } else if let tab {
            store.saveForLater(tab)
        }
        dismiss()
    }

    private func openReader() { afterDismissing { Task { await state.openReader(store) } } }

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
        .frame(height: 36)
        .chromeShape(.rect(cornerRadius: 12, style: .continuous))
        // At large text sizes the buttons go under the label.
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { label; Spacer(minLength: 8); controls }
            VStack(alignment: .leading, spacing: 0) { label; controls }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.body)
        .buttonStyle(PressFeedback())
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

    /// What Tern took out of the page, and the way back for a site that breaks without it.
    private func blockingRow(_ host: String) -> some View {
        let isBlocking = settings.blocksContent(on: host)
        return Button {
            if isBlocking { settings.unblockedHosts.insert(host) } else { settings.unblockedHosts.remove(host) }
            tab?.page?.reload()
            dismiss()
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(isBlocking ? "Ads and trackers are blocked" : "Ads and trackers are allowed here").font(.subheadline.weight(.medium))
                    Text(isBlocking ? "Page not working? Tap to allow them here." : "Tap to block them again.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                (isBlocking ? Icon.shield : .shieldOff).image.foregroundStyle(.icon)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(minHeight: 56)
            .chromeShape(Self.rowShape)
            .contentShape(.rect)
        }
        .buttonStyle(PressFeedback())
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
            Label(title, icon: icon).frame(maxWidth: .infinity, alignment: .leading)
                .modifier(RowLayout())
                .contentShape(.rect)
        }
        .buttonStyle(PressFeedback())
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

    private func dismiss() { state.closePanel() }

    /// Lets the panel get out of the way first.
    private func afterDismissing(_ action: @escaping () -> Void) {
        state.closePanel(completion: action)
    }

    private func editAddress() {
        state.openSearch(.init(text: url?.absoluteString ?? "", replacesCurrentPage: true))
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
            .padding(.vertical, 2)
            .frame(minHeight: 48)
    }
}
