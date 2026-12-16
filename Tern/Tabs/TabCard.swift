import SwiftUI

/// A picture of a tab with its name above it.
struct TabCard: View {
    static let cornerRadius: CGFloat = 24

    let tab: Tab
    let size: CGSize
    var headerOpacity: CGFloat = 1
    /// The part of the header that other cards don't cover. Only the site icon shows when it's narrow.
    var headerWidth: CGFloat?
    var cornerRadius = Self.cornerRadius
    var loadsPicture = true
    let onOpen: () -> Void
    let onClose: () -> Void

    @State private var drag: CGFloat = 0
    @State private var isClosingDrag: Bool?
    /// Fingers flick a card away. A pointer gets a button.
    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                SiteIcon(url: tab.url, size: 20)
                Text(tab.displayTitle).font(.subheadline.weight(.medium)).lineLimit(1)
                    .opacity(headerWidth.map { min(max(($0 - 80) / 40, 0), 1) } ?? 1)
                if tab.isPrivate { Icon.privateTab.image.font(.caption).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
                Button(action: onClose) {
                    Icon.close.image.font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .glassEffect(.regular.interactive(), in: .circle)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
                .opacity(isHovering ? 1 : 0)
                .animation(.easeOut(duration: 0.15), value: isHovering)
                .allowsHitTesting(isHovering)
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .padding(.leading, 10)
            .padding(.trailing, -4)
            .frame(width: headerWidth.map { min($0, size.width) }, height: DeckGeometry.headerHeight - 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(headerOpacity)

            Group {
                if loadsPicture { TabSnapshot(tab: tab) } else { SnapshotImage(image: nil, placeholderURL: tab.url) }
            }
                .frame(width: size.width, height: size.height)
                .clipShape(.rect(cornerRadius: cornerRadius))
                .contentShape(.contextMenuPreview, .rect(cornerRadius: cornerRadius))
                .contextMenu { TabActions(tab: tab) }
                .overlay { RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(.primary.opacity(0.08)) }
                .shadow(color: .black.opacity(0.14), radius: 14, y: 6)
        }
        .frame(width: size.width)
        .offset(y: drag)
        .opacity(1 - min(abs(drag) / (size.height * 1.2), 0.7))
        .contentShape(.rect)
        .onHover { isHovering = $0 }
        .onTapGesture(perform: onOpen)
        .simultaneousGesture(closeGesture)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tab.displayTitle)
        .accessibilityValue(tab.isPrivate ? "Private" : "")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, onOpen)
        .accessibilityAction(named: "Close tab", onClose)
    }

    /// Flicking a card up closes it.
    private var closeGesture: some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { value in
                let move = value.translation
                if isClosingDrag == nil { isClosingDrag = move.height < 0 && abs(move.height) > abs(move.width) * 1.2 }
                if isClosingDrag == true { drag = min(move.height, 0) }
            }
            .onEnded { value in
                let wasClosing = isClosingDrag == true
                isClosingDrag = nil
                guard wasClosing else { return }
                if value.predictedEndTranslation.height < -size.height * 0.4 {
                    withAnimation(.snappy(duration: 0.2)) {
                        drag = -size.height * 1.4
                    } completion: {
                        onClose()
                    }
                } else {
                    withAnimation(BrowserState.transition) { drag = 0 }
                }
            }
    }
}

/// Everything that can be done to a tab from its card.
struct TabActions: View {
    let tab: Tab

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state

    var body: some View {
        if let url = tab.url {
            Button { state.share(url) } label: { Label("Share", icon: .share) }
            Button { UIPasteboard.general.url = url } label: { Label("Copy Link", icon: .copy) }
            Divider()
        }
        Button(role: .destructive) { state.deck.close([tab]) } label: { Label("Close Tab", icon: .close) }
        if let host = tab.url?.displayHost {
            let sameSite = store.tabs.filter { $0.url?.displayHost == host }
            if sameSite.count > 1, sameSite.count < store.tabs.count {
                Button("Close \(sameSite.count) Tabs from \(host)", role: .destructive) { state.deck.close(sameSite) }
            }
        }
        if store.tabs.count > 1 {
            Button("Close Other Tabs", role: .destructive) { state.deck.close(store.tabs.filter { $0.id != tab.id }) }
            Button("Close All \(store.tabs.count) Tabs", role: .destructive) { state.deck.close(store.tabs) }
        }
    }
}

struct UndoToast: View {
    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state

    var body: some View {
        let closed = store.recentlyClosed.map(\.tab)
        HStack(spacing: 14) {
            Group {
                if closed.count == 1, let tab = closed.first {
                    Text("Closed \(tab.displayTitle)")
                } else {
                    Text("Closed \(closed.count) tabs")
                }
            }
            .font(.subheadline).lineLimit(1)
            Button("Undo") { state.deck.undoClose() }
                .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 44)
        .readableGlass()
        .padding(.horizontal, 24)
        .task(id: closed.map(\.id)) {
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { withAnimation { store.discardRecentlyClosed() } }
        }
    }
}
