import SwiftUI
import TipKit

/// Three controls on glass. Runs along the bottom, or upright in iPhone Duo's rail.
/// With the tabs open, the outer two become All Flocks, or Archive once there, and Settings.
struct Toolbar: View {
    let geometry: DeckGeometry
    /// Shrinks to the site's name while reading, like a tab bar.
    let isSmall: Bool
    let onCycle: (Int) -> Void

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state
    @State private var isDragging = false

    /// The bar itself stands upright in iPhone Duo's rail. The tabs it moves still run sideways.
    private var axis: Axis { geometry.layout.rail == nil ? .horizontal : .vertical }
    private var deck: TabDeck { state.deck }

    var body: some View {
        Group {
            if isSmall { siteName.transition(.blurReplace) } else { buttons.transition(.blurReplace) }
        }
        .overlay(alignment: axis == .horizontal ? .top : .leading) { progressLine }
        .clipShape(.capsule)
        .barGlass(isPrivate: store.selected?.isPrivate == true && !deck.isOpen)
        .contentShape(Rectangle().inset(by: isSmall ? -8 : 0))
        .highPriorityGesture(dragGesture)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Next tab") { onCycle(1) }
        .accessibilityAction(named: "Previous tab") { onCycle(-1) }
    }

    private var siteName: some View {
        Button { store.selected?.page?.isToolbarSmall = false } label: {
            Text(store.selected?.url?.displayHost ?? "")
                .font(.footnote.weight(.medium))
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(minWidth: 72, maxWidth: 220, minHeight: WindowLayout.smallBarThickness)
                .fixedSize()
                .contentShape(Rectangle().inset(by: -8))
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onHover { if $0 { store.selected?.page?.isToolbarSmall = false } }
        .accessibilityHint("Shows the toolbar")
    }

    private var buttons: some View {
        BarStack(axis: axis) {
            ZStack {
                if deck.showsAll {
                    Icon.archive.image.barButton("Library", action: { state.sheet = .library })
                        .transition(.blurReplace)
                } else if deck.isOpen {
                    Icon.tabs.image.barButton("All flocks", action: { deck.showAll(geometry.layout) })
                        .transition(.blurReplace)
                } else {
                    TabButton()
                        .barButton("Tabs", value: "\(store.tabs.count) open", action: { deck.toggle(geometry.layout) })
                        .accessibilityAction(named: "Previous tab used") { store.selectPrevious() }
                        .transition(.blurReplace)
                }
            }
            Icon.newTab.image
                .barButton("New search", action: { state.search = .init(joinsFlock: deck.isOpen && !deck.showsAll) }, longPress: { state.sheet = .voice })
                .accessibilityAction(named: "Voice search") { state.sheet = .voice }
            ZStack {
                if deck.isOpen {
                    Icon.settings.image.barButton("Settings", action: { state.sheet = .settings })
                        .transition(.blurReplace)
                } else {
                    Icon.menu.image
                        .barButton("Page menu", action: { state.sheet = .menu }, longPress: share)
                        .accessibilityAction(named: "Share", share)
                        .transition(.blurReplace)
                }
            }
        }
    }

    private var progressLine: some View {
        let page = store.selected?.page
        let progress = page?.isLoading == true ? max(page?.progress ?? 0, 0.08) : 1
        return GeometryReader { proxy in
            Rectangle()
                .fill(.tint)
                .frame(width: axis == .horizontal ? proxy.size.width * progress : 2.5,
                       height: axis == .horizontal ? 2.5 : proxy.size.height * progress)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: axis == .horizontal ? .topLeading : .bottomLeading)
        }
        .opacity(page?.isLoading == true && !deck.isOpen ? 1 : 0)
        .animation(.easeOut(duration: 0.2), value: progress)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func share() {
        if let url = store.selected?.url { state.share(url) }
    }

    /// Sideways slides between tabs. Up lifts the page into the stack. A quick flick up from the tab button
    /// jumps back to the previous tab.
    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                if !isDragging {
                    guard store.selected != nil, !deck.showsAll else { return }
                    isDragging = true
                    deck.beginDrag(isLifting: abs(value.translation.height) > abs(value.translation.width), scale: geometry.barReach)
                }
                deck.drag(value.translation, in: geometry)
            }
            .onEnded { value in
                guard isDragging else { return }
                isDragging = false
                let start = axis == .horizontal ? value.startLocation.x : value.startLocation.y
                deck.endDrag(value, startedOnTabButton: start < 76, in: geometry)
            }
    }
}

/// Lays out equal 44-point-plus targets along a bar.
struct BarStack<Content: View>: View {
    let axis: Axis
    @ViewBuilder let content: Content

    var body: some View {
        let layout = axis == .horizontal ? AnyLayout(HStackLayout(spacing: 4)) : AnyLayout(VStackLayout(spacing: 4))
        layout { content }
            .padding(axis == .horizontal ? .horizontal : .vertical, 8)
            .frame(width: axis == .vertical ? WindowLayout.barThickness : nil,
                   height: axis == .horizontal ? WindowLayout.barThickness : nil)
    }
}

extension View {
    func barButton(_ label: LocalizedStringKey, value: String = "", action: @escaping () -> Void,
                   longPress: (() -> Void)? = nil) -> some View {
        modifier(BarButton(label: label, value: value, action: action, longPress: longPress))
    }

    func barGlass(isPrivate: Bool = false) -> some View {
        readableGlass(tint: isPrivate ? .indigo.opacity(0.35) : nil, isInteractive: true)
    }
}

/// Uses gestures rather than Button, so a long press doesn't also count as a tap.
private struct BarButton: ViewModifier {
    let label: LocalizedStringKey
    let value: String
    let action: () -> Void
    let longPress: (() -> Void)?
    @State private var longPresses = 0

    func body(content: Content) -> some View {
        content
            // Icons stop growing here so three still fit the bar at the largest text sizes.
            .font(.title3)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(width: 64, height: 48)
            .contentShape(.rect)
            .contentShape(.hoverEffect, .capsule)
            .hoverEffect(.highlight)
            .onTapGesture(perform: action)
            .onLongPressGesture(minimumDuration: 0.35) {
                guard let longPress else { return action() }
                longPresses += 1
                longPress()
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: longPresses)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityValue(value)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, action)
    }
}

/// Small stacked pictures of the two previous tabs, with a count.
private struct TabButton: View {
    @Environment(TabStore.self) private var store

    var body: some View {
        let recent = Array(store.tabs.filter { $0.id != store.selectedID }.suffix(2))
        ZStack {
            if recent.isEmpty {
                Icon.tabs.image
            } else {
                ForEach(Array(recent.enumerated()), id: \.element.id) { index, tab in
                    let isFront = index == recent.count - 1
                    TabSnapshot(tab: tab)
                        .frame(width: 22, height: 29)
                        .clipShape(.rect(cornerRadius: 5))
                        .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.18)) }
                        .rotationEffect(.degrees(isFront ? 4 : -8))
                        .offset(x: isFront ? 2 : -5)
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if store.tabs.count > 1 {
                Text(store.tabs.count, format: .number)
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(Color(.systemBackground))
                    .fixedSize()
                    .padding(.horizontal, 4)
                    .frame(minWidth: 17, minHeight: 17)
                    .background(.tint, in: .capsule)
                    .offset(x: 11, y: -6)
            }
        }
    }
}
