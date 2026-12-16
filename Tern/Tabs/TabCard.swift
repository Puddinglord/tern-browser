import SwiftUI

/// A picture of a tab with its name above it.
struct TabCard: View {
    static let cornerRadius: CGFloat = 24

    let tab: Tab
    let index: Int
    let geometry: DeckGeometry

    @Environment(BrowserState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drag: CGFloat = 0
    @State private var isClosingDrag: Bool?
    /// Fingers flick a card away. A pointer gets a button.
    @State private var isHovering = false

    private var size: CGSize { geometry.cardSize }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                SiteIcon(url: tab.url, size: 20)
                Text(tab.displayTitle).font(.subheadline.weight(.medium)).lineLimit(1)
                    .modifier(HeaderRoom(index: index, geometry: geometry, part: .title))
                if tab.isPrivate { Icon.privateTab.image.font(.caption).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
                // Glass costs a lot to draw, so it's only there under a pointer.
                if isHovering { closeButton.transition(.opacity.animation(.easeOut(duration: 0.15))) }
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .padding(.leading, 10)
            .padding(.trailing, -4)
            .modifier(HeaderRoom(index: index, geometry: geometry, part: .row))
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(DeckFade { [deck = state.deck] lift in deck.fades ? 1 : lift * 2 - 1 })

            TabSnapshot(tab: tab)
                .frame(width: size.width, height: size.height)
                .modifier(CardEdge())
                .contentShape(.contextMenuPreview, .rect(cornerRadius: Self.cornerRadius))
                .contextMenu { TabActions(tab: tab) }
        }
        .frame(width: size.width)
        .scaleEffect(reduceMotion ? 1 : 1 - 0.07 * min(abs(drag) / size.height, 1))
        .offset(y: reduceMotion ? 0 : drag)
        .opacity(1 - min(abs(drag) / (size.height * 1.2), 0.7))
        .contentShape(.rect)
        .onHover { isHovering = $0 }
        .onTapGesture(perform: open)
        .simultaneousGesture(closeGesture)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tab.displayTitle)
        .accessibilityValue(tab.isPrivate ? "Private" : "")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, open)
        .accessibilityAction(named: "Close tab", close)
    }

    private func open() { state.deck.choose(tab) }
    private func close() { state.deck.close([tab]) }

    private var closeButton: some View {
        Button(action: close) {
            Icon.close.image.font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .glassEffect(.regular.interactive(), in: .circle)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHidden(true)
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
                    withAnimation(reduceMotion ? Motion.fade : .easeOut(duration: 0.18)) {
                        drag = -size.height * 1.4
                    } completion: {
                        close()
                    }
                } else {
                    withAnimation(BrowserState.transition) { drag = 0 }
                }
            }
    }
}

/// Keeps a card's header to the part the next card doesn't cover. Only the site icon shows when that's narrow.
private struct HeaderRoom: ViewModifier {
    enum Part { case row, title }

    let index: Int
    let geometry: DeckGeometry
    let part: Part
    @Environment(BrowserState.self) private var state

    func body(content: Content) -> some View {
        let deck = state.deck
        content.modifier(Room(geometry: geometry, part: part, distance: CGFloat(index) - deck.position, lift: deck.fades ? 1 : deck.lift))
    }

    private struct Room: ViewModifier, Animatable {
        let geometry: DeckGeometry
        let part: Part
        var distance: CGFloat
        var lift: CGFloat

        var animatableData: AnimatablePair<CGFloat, CGFloat> {
            get { AnimatablePair(distance, lift) }
            set { (distance, lift) = (newValue.first, newValue.second) }
        }

        func body(content: Content) -> some View {
            let card = geometry.cardSize.width
            let scale = geometry.frame(distance: distance, lift: lift).width / card
            let width = min(max(geometry.visibleWidth(distance: distance, lift: lift) / scale - 6, 40), card)
            content
                .frame(width: part == .row ? width : nil, height: part == .row ? DeckGeometry.headerHeight - 8 : nil)
                .opacity(part == .title ? min(max((width - 80) / 40, 0), 1) : 1)
        }
    }
}

/// Rounds a card's corners as it leaves the edges of the window.
private struct CardEdge: ViewModifier {
    @Environment(BrowserState.self) private var state

    func body(content: Content) -> some View { content.modifier(Edge(lift: state.deck.fades ? 1 : state.deck.lift)) }

    private struct Edge: ViewModifier, Animatable {
        var lift: CGFloat

        var animatableData: CGFloat {
            get { lift }
            set { lift = newValue }
        }

        func body(content: Content) -> some View {
            let shape = RoundedRectangle(cornerRadius: TabCard.cornerRadius * min(max(lift * 3, 0), 1))
            content
                .clipShape(shape)
                .overlay { shape.strokeBorder(.primary.opacity(0.08)) }
                // The shadow of a plain shape, which is much cheaper than one traced from the picture.
                .background { shape.fill(.background.shadow(.drop(color: .black.opacity(0.14), radius: 14, y: 6))) }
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
                if closed.count == 1, let tab = closed.first, !tab.isPrivate {
                    Text("Closed \(tab.displayTitle)")
                } else {
                    Text(closed.count == 1 ? "Closed private tab" : "Closed \(closed.count) tabs")
                }
            }
            .font(.subheadline).lineLimit(1)
            Button("Undo") { state.undoClose() }
                .font(.subheadline.weight(.semibold))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 44)
        .readableGlass()
        .padding(.horizontal, 24)
    }
}
