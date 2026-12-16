import SwiftUI
import TipKit

private let barCircleDiameter: CGFloat = 38

/// Open tabs on the left, a new search in the middle, the page menu on the right. Runs along the bottom edge,
/// or stands upright in iPhone Duo's rail. With the tabs open, the outer two become Library and Settings.
struct Toolbar: View {
    let geometry: DeckGeometry
    /// Slides away to the site's name while reading.
    let isSmall: Bool
    let onCycle: (Int) -> Void

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDragging = false

    private var layout: WindowLayout { geometry.layout }
    /// The bar itself stands upright in iPhone Duo's rail. The tabs it moves still run sideways.
    private var axis: Axis { layout.rail == nil ? .horizontal : .vertical }
    private var deck: TabDeck { state.deck }
    /// In the stack, or with no tabs at all, the outer buttons have no page to act on.
    private var hasNoPage: Bool { deck.isOpen || store.selected == nil }
    /// With no tabs, Library and Settings are above Search until it's put away.
    private var isBesideStart: Bool { store.selected == nil && state.isPanelOpen }

    var body: some View {
        Group {
            if axis == .horizontal { bar } else { VStack(spacing: 14) { buttons }.padding(.vertical, 8) }
        }
        .contentShape(.rect)
        .highPriorityGesture(dragGesture)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Next tab") { onCycle(1) }
        .accessibilityAction(named: "Previous tab") { onCycle(-1) }
    }

    private var bar: some View {
        BarRow(layout: layout) { buttons }
            .opacity(isSmall ? 0 : 1)
            .scaleEffect(isSmall && !reduceMotion ? 0.92 : 1)
            .offset(y: isSmall && !reduceMotion ? 14 : 0)
            .allowsHitTesting(!isSmall)
            .accessibilityHidden(isSmall)
            .frame(height: isSmall ? layout.smallBarHeight : layout.barHeight, alignment: .top)
            .overlay(alignment: .top) { siteName }
            .background(alignment: .bottom) {
                ChromeFill(tint: tint)
                    .overlay(alignment: .top) { Rectangle().fill(.primary.opacity(0.08)).frame(height: 0.5) }
                    // The bar belongs to the page, so it goes when the page becomes a card.
                    .modifier(DeckFade { 1 - $0 * 3 })
                    .opacity(store.selected == nil ? 0 : 1)
            }
            .clipped()
            .overlay(alignment: .top) { progressLine }
    }

    private var tint: UIColor? {
        store.selected?.isPrivate == true ? .systemIndigo : SiteIcons.shared.tint(for: store.selected?.url?.displayHost)
    }

    private var siteName: some View {
        Button { store.selected?.page?.isToolbarSmall = false } label: {
            Text(store.selected?.url?.displayHost ?? "")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.icon)
                .lineLimit(1)
                .padding(.top, 7)
                .frame(maxWidth: .infinity, minHeight: layout.smallBarHeight, alignment: .top)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .onHover { if $0 { store.selected?.page?.isToolbarSmall = false } }
        .opacity(isSmall ? 1 : 0)
        .allowsHitTesting(isSmall)
        .accessibilityHidden(!isSmall)
        .accessibilityHint("Shows the toolbar")
    }

    @ViewBuilder
    private var buttons: some View {
        ZStack(alignment: axis == .horizontal ? .leading : .center) {
            if isBesideStart {
                Color.clear.frame(width: barCircleDiameter, height: barCircleDiameter)
            } else if hasNoPage {
                Icon.archive.image.barCircle().barButton("Library", action: { state.sheet = .library })
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.88).combined(with: .opacity))
            } else {
                TabButton()
                    .barButton("Tabs", value: "\(store.tabs.count) open", action: { deck.toggle(layout) })
                    .accessibilityAction(named: "Previous tab used") { store.selectPrevious() }
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.88).combined(with: .opacity))
            }
        }
        // Keep the plus centered while the outer buttons change with the deck.
        .frame(minWidth: axis == .horizontal ? 0 : nil, maxWidth: axis == .horizontal ? .infinity : nil, alignment: .leading)

        Icon.newTab.image.font(.title3)
            .frame(width: axis == .horizontal ? 80 : 52, height: axis == .horizontal ? WindowLayout.barButtonHeight : 52)
            .chromeShape()
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if !isSmall { state.newTabButton = $0 } }
            // A panel draws the button itself while it grows out of it.
            .opacity(state.panel == nil ? 1 : 0)
            .barButton("New search", action: { state.openSearch() }, longPress: { state.sheet = .voice(isPrivate: store.selected?.isPrivate == true) })
            .accessibilityAction(named: "Voice search") { state.sheet = .voice(isPrivate: store.selected?.isPrivate == true) }
            .accessibilityHidden(state.panel != nil)

        ZStack(alignment: axis == .horizontal ? .trailing : .center) {
            if isBesideStart {
                Color.clear.frame(width: barCircleDiameter, height: barCircleDiameter)
            } else if hasNoPage {
                Icon.settings.image.barCircle().barButton("Settings", action: { state.sheet = .settings })
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.88).combined(with: .opacity))
            } else {
                Icon.menu.image.offset(y: -1.5).barCircle()
                    .barButton("Page menu", action: { state.openMenu() }, longPress: share)
                    .accessibilityAction(named: "Share", share)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.88).combined(with: .opacity))
            }
        }
        .frame(minWidth: axis == .horizontal ? 0 : nil, maxWidth: axis == .horizontal ? .infinity : nil, alignment: .trailing)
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
                    guard store.selected != nil else { return }
                    isDragging = true
                    deck.beginDrag(isLifting: abs(value.translation.height) > abs(value.translation.width), scale: geometry.barReach)
                }
                deck.drag(value.translation, in: geometry)
            }
            .onEnded { value in
                guard isDragging else { return }
                isDragging = false
                let start = axis == .horizontal ? value.startLocation.x : value.startLocation.y
                deck.endDrag(value, startedOnTabButton: start < 100, in: geometry)
            }
    }

    /// Light running along the top of the bar while a page loads.
    private var progressLine: some View {
        let page = store.selected?.page
        let progress = page?.isLoading == true ? max(page?.progress ?? 0, 0.08) : 1
        return GeometryReader { proxy in
            LinearGradient(colors: [.accentColor.opacity(0.15), .accentColor], startPoint: .leading, endPoint: .trailing)
                .frame(width: proxy.size.width * progress, height: 2.5)
                .background { Capsule().fill(.tint).frame(height: 5).blur(radius: 6).opacity(0.8) }
        }
        .frame(height: 2.5)
        .opacity(page?.isLoading == true && !deck.isOpen ? 1 : 0)
        .animation(.easeOut(duration: 0.2), value: progress)
        .animation(.easeOut(duration: 0.3), value: page?.isLoading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Places buttons along the bottom edge: the outer ones in the corners, the middle one centered.
struct BarRow<Content: View>: View {
    let layout: WindowLayout
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 0) { content }
            .frame(height: WindowLayout.barButtonHeight)
            // Clear of the curved corners, and of the resize handle in iPad windows.
            .padding(.horizontal, layout.isWide ? 36 : 30)
            .padding(.top, 12)
            .padding(.bottom, layout.barBottomPadding)
    }
}

extension View {
    func barButton(_ label: LocalizedStringKey, value: String = "", action: @escaping () -> Void,
                   longPress: (() -> Void)? = nil) -> some View {
        modifier(BarButton(label: label, value: value, action: action, longPress: longPress))
    }

    /// A round button's shape.
    func barCircle() -> some View {
        font(.body).frame(width: barCircleDiameter, height: barCircleDiameter).chromeShape(.circle)
    }
}

/// Uses gestures rather than Button, so a long press doesn't also count as a tap.
private struct BarButton: ViewModifier {
    let label: LocalizedStringKey
    let value: String
    let action: () -> Void
    let longPress: (() -> Void)?
    @State private var longPresses = 0
    @State private var pressing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .foregroundStyle(.icon)
            // Icons stop growing here so they still fit their shapes at the largest text sizes.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .contentShape(Rectangle().inset(by: -10))
            .contentShape(.hoverEffect, .capsule)
            .hoverEffect(.highlight)
            .onTapGesture(perform: action)
            .scaleEffect(pressing && !reduceMotion ? 0.91 : 1)
            .animation(reduceMotion ? nil : Motion.respond, value: pressing)
            .onLongPressGesture(minimumDuration: 0.35, perform: {
                guard let longPress else { return action() }
                longPresses += 1
                longPress()
            }, onPressingChanged: { pressing = $0 })
            .sensoryFeedback(.impact(weight: .medium), trigger: longPresses)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityValue(value)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, action)
    }
}

/// Keep the same two-page silhouette even before a second tab opens.
private struct TabButton: View {
    @Environment(TabStore.self) private var store

    var body: some View {
        let recent = store.tabs.reversed().lazy.filter { $0.id != store.selectedID }.prefix(2)
        let back = recent.dropFirst().first ?? (recent.isEmpty ? nil : store.selected)
        ZStack {
            page(back)
                .rotationEffect(.degrees(-17))
                .offset(x: -7, y: 4)
            page(recent.first ?? store.selected)
                .rotationEffect(.degrees(10))
                .offset(x: 7, y: -4)
        }
        .frame(width: barCircleDiameter, height: barCircleDiameter)
    }

    private func page(_ tab: Tab?) -> some View {
        let shape = RoundedRectangle(cornerRadius: 4.5)
        return Group {
            if let tab {
                if tab.isPrivate {
                    Color.indigo.overlay { Icon.privateTab.image.font(.caption2).foregroundStyle(.white) }
                } else {
                    TabSnapshot(tab: tab).id(tab.id)
                }
            } else {
                Color(.secondarySystemBackground)
            }
        }
        .frame(width: 26, height: 28)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.primary.opacity(0.14), lineWidth: 0.75) }
        .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
    }
}
