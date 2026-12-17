import SwiftUI

/// Every open tab as a stack of cards, side by side.
struct TabStack: View {
    let geometry: DeckGeometry

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state
    @State private var isDragging = false

    private var deck: TabDeck { state.deck }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Sky()
                .onTapGesture { if let tab = store.selected { deck.choose(tab) } }
                .accessibilityHidden(true)
            ZStack(alignment: .topLeading) {
                ForEach(Array(store.tabs.enumerated()), id: \.element.id) { index, tab in
                    DeckCard(tab: tab, index: index, geometry: geometry).zIndex(Double(index))
                }
            }
            .fadesBesideRail(geometry.layout)
        }
        .contentShape(.rect)
        .onAppear { deck.stackAppeared() }
        .simultaneousGesture(dragGesture)
        .background { DeckProbe() }
        .modifier(DeckFade { [deck] lift in deck.fades ? lift : 1 })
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

// The views below read the deck themselves and move content that's already built. Reading it any higher up
// would build every card, or the whole browser, again for each step of a drag or an animation.

/// Reports where animations have got to, so the next touch can pick up from there.
private struct DeckProbe: View {
    @Environment(BrowserState.self) private var state

    var body: some View { Probe(deck: state.deck, position: state.deck.position, lift: state.deck.lift) }

    private struct Probe: View, Animatable {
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
}

/// Fades content as the page lifts into the stack.
struct DeckFade: ViewModifier {
    let opacity: (_ lift: CGFloat) -> CGFloat
    @Environment(BrowserState.self) private var state

    func body(content: Content) -> some View { content.modifier(Fade(lift: state.deck.lift, opacity: opacity)) }

    private struct Fade: ViewModifier, Animatable {
        var lift: CGFloat
        let opacity: (CGFloat) -> CGFloat

        var animatableData: CGFloat {
            get { lift }
            set { lift = newValue }
        }

        func body(content: Content) -> some View { content.opacity(min(max(opacity(lift), 0), 1)) }
    }
}

/// A card's place in the stack. The place exists for every tab, so a card built halfway through an animation
/// shows up where it should be by then.
private struct DeckCard: View {
    let tab: Tab
    let index: Int
    let geometry: DeckGeometry

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state

    var body: some View {
        let deck = state.deck, size = geometry.cardSize
        let distance = CGFloat(index) - deck.position
        ZStack {
            if deck.drawn.contains(index) {
                TabCard(tab: tab, index: index, geometry: geometry).transition(.identity)
            }
        }
        .frame(width: size.width, height: size.height + DeckGeometry.headerHeight)
        .modifier(Placement(geometry: geometry, distance: distance, lift: deck.fades ? 1 : deck.lift))
        // The live page covers its own card until there's a fresh picture of it.
        .animation(nil) { $0.opacity(!deck.hidesPage && tab.id == store.selectedID ? 0 : 1) }
        .accessibilityHidden(!deck.isOpen || abs(distance) > 1.6)
    }

    /// Animates by place in the stack rather than by frame, so cards follow the stack's curve.
    private struct Placement: ViewModifier, Animatable {
        let geometry: DeckGeometry
        var distance: CGFloat
        var lift: CGFloat

        var animatableData: AnimatablePair<CGFloat, CGFloat> {
            get { AnimatablePair(distance, lift) }
            set { (distance, lift) = (newValue.first, newValue.second) }
        }

        func body(content: Content) -> some View {
            let frame = geometry.frame(distance: distance, lift: lift)
            let scale = frame.width / geometry.cardSize.width
            content
                .scaleEffect(scale, anchor: .topLeading)
                .offset(x: frame.minX, y: frame.minY - DeckGeometry.headerHeight * scale)
                // Older cards fade into the back of the stack.
                .opacity(min(max(distance + 4.5, 0), 1))
        }
    }
}

extension View {
    /// Cards slide out of sight at iPhone Duo's rail, clear of the clock and the toolbar.
    @ViewBuilder
    func fadesBesideRail(_ layout: WindowLayout, isOn: Bool = true) -> some View {
        if layout.rail != nil {
            mask(alignment: .topLeading) {
                if isOn {
                    let isLeading = layout.rail == .leading
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 14 / layout.pageFrame.width)],
                                   startPoint: isLeading ? .leading : .trailing, endPoint: isLeading ? .trailing : .leading)
                        .frame(width: layout.pageFrame.width, height: layout.size.height)
                        .offset(x: layout.pageFrame.minX)
                } else {
                    Rectangle().frame(width: layout.size.width, height: layout.size.height)
                }
            }
        } else {
            // Even a mask that hides nothing makes the GPU draw the whole window twice.
            self
        }
    }
}

/// Puts the live page where its card would be, so it lifts off the screen under the finger.
struct LiftedPage: ViewModifier {
    let geometry: DeckGeometry

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state

    func body(content: Content) -> some View {
        let deck = state.deck, moves = deck.isActive && !deck.fades
        content.modifier(Placement(geometry: geometry, distance: moves ? CGFloat(store.selectedIndex ?? 0) - deck.position : 0,
                                   lift: deck.fades ? 0 : deck.lift))
    }

    private struct Placement: ViewModifier, Animatable {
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
}

/// Every tab as a site icon. Run a thumb along it to fly through the stack.
struct TabStrip: View {
    let length: CGFloat

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state

    private static let inset: CGFloat = 22
    private var count: Int { store.tabs.count }
    private var spacing: CGFloat { count > 1 ? min((length - Self.inset * 2) / CGFloat(count - 1), 34) : 0 }
    private var stripLength: CGFloat { spacing * CGFloat(count - 1) + Self.inset * 2 }
    /// With many tabs only every so many get an icon, so the icons stay big enough to recognize.
    private var step: Int { spacing > 0 ? max(Int((13 / spacing).rounded(.up)), 1) : 1 }

    var body: some View {
        let position = state.deck.position, focused = state.deck.focusedIndex
        ZStack {
            ForEach(Array(store.tabs.enumerated()), id: \.element.id) { index, tab in
                // Distances in icons, not tabs, so the swell looks the same however many there are.
                let distance = abs(CGFloat(index) - position) / CGFloat(step)
                if index == focused || (index.isMultiple(of: step) && (step == 1 || distance > 0.6)) {
                    SiteIcon(url: tab.url, size: 30)
                        // Icons swell near the thumb, so one is always easy to make out.
                        .scaleEffect(max(min(spacing * CGFloat(step) * 0.8, 22) / 30, 1 - 0.3 * distance))
                        .opacity(index == focused ? 1 : 0.75)
                        .offset(x: (CGFloat(index) - CGFloat(count - 1) / 2) * spacing)
                        .zIndex(-distance)
                }
            }
        }
        .frame(width: stripLength, height: DeckGeometry.stripThickness)
        .readableGlass(isInteractive: true)
        .contentShape(.capsule)
        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
            guard state.deck.isOpen, spacing > 0 else { return }
            state.deck.scrub(to: (value.location.x - Self.inset) / spacing)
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
        return String(localized: "\(store.tabs[index].displayTitle), \(index + 1) of \(count)")
    }
}
