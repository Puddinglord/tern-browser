import SwiftUI

/// The tabs of one flock as a stack of cards, side by side.
struct TabStack: View {
    let geometry: DeckGeometry

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state
    @State private var isDragging = false

    private var deck: TabDeck { state.deck }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(.secondarySystemBackground)
                .onTapGesture { if let tab = store.selected { deck.choose(tab, geometry.layout) } }
                .accessibilityHidden(true)
            let shown = deck.isOpen ? deck.indices(of: deck.flock) : store.tabs.indices
            ZStack(alignment: .topLeading) {
                ForEach(Array(store.tabs.enumerated()), id: \.element.id) { index, tab in
                    DeckCard(tab: tab, geometry: geometry,
                             distance: CGFloat(index) - deck.position, lift: deck.fades ? 1 : deck.lift,
                             isNear: abs(CGFloat(index) - deck.position) < 5, isOpen: deck.isOpen && shown.contains(index)) {
                        deck.choose(tab, geometry.layout)
                    } onClose: {
                        deck.close([tab], geometry.layout)
                    }
                    // The live page covers its own card until there's a fresh picture of it.
                    .opacity(!deck.hidesPage && tab.id == store.selectedID || !shown.contains(index) ? 0 : 1)
                    .allowsHitTesting(shown.contains(index))
                    .zIndex(Double(index))
                }
            }
            .fadesBesideRail(geometry.layout)
        }
        .contentShape(.rect)
        .simultaneousGesture(dragGesture)
        .background { DeckProbe(deck: deck, position: deck.position, lift: deck.lift) }
        .opacity(deck.fades ? deck.lift : 1)
        .allowsHitTesting(deck.isOpen)
        .accessibilityScrollAction { edge in
            let isForward = edge == .trailing || edge == .bottom
            deck.settleStack(at: CGFloat(deck.focusedIndex + (isForward ? 1 : -1)))
        }
        .accessibilityHidden(!deck.isOpen)
    }

    /// Drags along the stack move through it. Pulling down opens the middle card.
    /// Each card handles being flicked away itself.
    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged { value in
                if !isDragging {
                    let (along, down) = (value.translation.width, value.translation.height)
                    let opens = down > abs(along) * 1.2
                    guard deck.isOpen, opens || abs(along) >= abs(down) else { return }
                    isDragging = true
                    deck.beginDrag(isLifting: opens)
                }
                deck.drag(value.translation, in: geometry)
            }
            .onEnded { value in
                guard isDragging else { return }
                isDragging = false
                deck.endDrag(value, startedOnTabButton: false, in: geometry)
            }
    }
}

/// Reports where animations have got to, so the next touch can pick up from there.
private struct DeckProbe: View, Animatable {
    let deck: TabDeck
    var position: CGFloat
    var lift: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(position, lift) }
        set { (position, lift) = (newValue.first, newValue.second) }
    }

    var body: some View {
        let _ = deck.onScreen = (position, lift)
        Color.clear
    }
}

/// Animates by its place in the stack rather than by its frame, so cards follow the stack's curve.
private struct DeckCard: View, Animatable {
    let tab: Tab
    let geometry: DeckGeometry
    var distance: CGFloat
    var lift: CGFloat
    /// Cards further away don't load their pictures.
    let isNear: Bool
    let isOpen: Bool
    let onOpen: () -> Void
    let onClose: () -> Void

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(distance, lift) }
        set { (distance, lift) = (newValue.first, newValue.second) }
    }

    var body: some View {
        let frame = geometry.frame(distance: distance, lift: lift)
        let size = geometry.cardSize
        let scale = frame.width / size.width
        TabCard(tab: tab, size: size, closeAxis: .vertical,
                headerOpacity: min(max(lift * 2 - 1, 0), 1),
                headerWidth: max(geometry.visibleWidth(distance: distance, lift: lift) / scale - 6, 40),
                showsClose: distance > -0.4 && distance < 0.7,
                cornerRadius: TabCard.cornerRadius * min(max(lift * 3, 0), 1), loadsPicture: isNear,
                onOpen: onOpen, onClose: onClose)
            .scaleEffect(scale, anchor: .topLeading)
            .offset(x: frame.minX, y: frame.minY - DeckGeometry.headerHeight * scale)
            // Older cards fade into the back of the stack.
            .opacity(min(max(distance + 4.5, 0), 1))
            .accessibilityHidden(!isOpen || abs(distance) > 1.6)
    }
}

extension View {
    /// Cards slide out of sight at iPhone Duo's rail, clear of the clock and the toolbar.
    @ViewBuilder
    func fadesBesideRail(_ layout: WindowLayout, isOn: Bool = true) -> some View {
        mask(alignment: .topLeading) {
            if layout.rail != nil, isOn {
                let isLeading = layout.rail == .leading
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 14 / layout.pageFrame.width)],
                               startPoint: isLeading ? .leading : .trailing, endPoint: isLeading ? .trailing : .leading)
                    .frame(width: layout.pageFrame.width, height: layout.size.height)
                    .offset(x: layout.pageFrame.minX)
            } else {
                Rectangle().frame(width: layout.size.width, height: layout.size.height)
            }
        }
    }
}

/// Puts the live page where its card would be, so it lifts off the screen under the finger.
struct LiftedPage: ViewModifier, Animatable {
    let geometry: DeckGeometry
    var distance: CGFloat
    var lift: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(distance, lift) }
        set { (distance, lift) = (newValue.first, newValue.second) }
    }

    func body(content: Content) -> some View {
        let page = geometry.layout.pageFrame
        let frame = geometry.frame(distance: distance, lift: lift)
        let scale = frame.width / page.width
        content
            .frame(width: page.width, height: page.height)
            .clipShape(.rect(cornerRadius: TabCard.cornerRadius * min(max(lift * 3, 0), 1) / max(scale, 0.1)))
            .scaleEffect(scale, anchor: .topLeading)
            .offset(x: frame.minX, y: frame.minY)
    }
}

/// Names the open flock. Leads to all of them.
struct FlockTitle: View {
    let layout: WindowLayout

    @Environment(BrowserState.self) private var state

    var body: some View {
        if let group = state.deck.focusedGroup {
            Button { state.deck.showAll(layout) } label: {
                HStack(spacing: 6) {
                    Text(group.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(group.tabs.count, format: .number).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .padding(.horizontal, 12)
                .frame(minHeight: DeckGeometry.titleHeight)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows all flocks")
        }
    }
}

/// Every tab in the flock as a site icon. Run a thumb along it to fly through the stack.
struct TabStrip: View {
    let length: CGFloat

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state

    private static let inset: CGFloat = 22
    /// The tabs of the flock in the middle of the stack.
    private var range: Range<Int> { state.deck.indices(of: state.deck.focusedGroup?.flock) }
    private var count: Int { range.count }
    private var spacing: CGFloat { count > 1 ? min((length - Self.inset * 2) / CGFloat(count - 1), 34) : 0 }
    private var stripLength: CGFloat { spacing * CGFloat(count - 1) + Self.inset * 2 }

    var body: some View {
        ZStack {
            ForEach(Array(zip(range, store.tabs[range])), id: \.1.id) { index, tab in
                let distance = abs(CGFloat(index) - state.deck.position)
                let along = (CGFloat(index - range.lowerBound) - CGFloat(count - 1) / 2) * spacing
                SiteIcon(url: tab.url, size: 30)
                    // Icons swell near the thumb, so one is always easy to make out.
                    .scaleEffect(max(min(spacing * 0.8, 22) / 30, 1 - 0.3 * distance))
                    .opacity(distance < 0.5 ? 1 : 0.75)
                    .offset(x: along)
                    .zIndex(-distance)
            }
        }
        .frame(width: stripLength, height: DeckGeometry.stripThickness)
        .readableGlass(isInteractive: true)
        .contentShape(.capsule)
        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
            guard state.deck.isOpen, spacing > 0 else { return }
            state.deck.scrub(to: CGFloat(range.lowerBound) + (value.location.x - Self.inset) / spacing)
        }.onEnded { _ in
            guard state.deck.isOpen else { return }
            state.deck.settleStack(at: state.deck.position.rounded())
        })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tabs")
        .accessibilityValue(accessibilityValue)
        .accessibilityAdjustableAction { direction in
            state.deck.settleStack(at: CGFloat(state.deck.focusedIndex + (direction == .increment ? 1 : -1)))
        }
    }

    private var accessibilityValue: String {
        let index = state.deck.focusedIndex
        guard store.tabs.indices.contains(index) else { return "" }
        return String(localized: "\(store.tabs[index].displayTitle), \(index - range.lowerBound + 1) of \(count)")
    }
}
