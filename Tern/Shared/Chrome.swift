import SwiftUI

/// What the toolbar, the search panel and the page menu are made of: plain light or dark,
/// with a hint of the site's own color rising from the bottom.
struct ChromeFill: View {
    var tint: UIColor?

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        Color(white: isDark ? 0.115 : 0.955)
            .overlay {
                if let tint {
                    LinearGradient(colors: [Color(uiColor: tint).opacity(isDark ? 0.08 : 0.04), Color(uiColor: tint).opacity(isDark ? 0.3 : 0.2)],
                                   startPoint: .top, endPoint: .bottom)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: tint)
    }
}

extension View {
    /// The quiet gray shape behind every button and row on the toolbar and panels.
    func chromeShape(_ shape: some InsettableShape = .capsule) -> some View {
        background(.primary.opacity(0.085), in: shape)
            .overlay { shape.strokeBorder(.primary.opacity(0.06), lineWidth: 0.75) }
    }
}

/// A panel that rises over a dimmed page. Search and the page menu share it. The new tab button turns into the
/// capsule at its top on the way up, and dragging the panel down turns the capsule back into the button.
struct BottomPanel<Top: View, Content: View>: View {
    let layout: WindowLayout
    var tint: UIColor?
    var showsGrabber = false
    /// Nil when there's nothing to go back to.
    let onDismiss: (() -> Void)?
    /// False while something inside the panel needs the drag.
    var canDrag = true
    /// True when the content is taller than its space, so a drag there also scrolls.
    var contentScrolls = false
    @ViewBuilder let top: Top
    @ViewBuilder let content: Content

    @Environment(BrowserState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var height: CGFloat = 0
    @State private var isDragging = false

    private static var topPadding: CGFloat { 18 }
    private static var capsuleHeight: CGFloat { 48 }

    /// Beside a fold the panel keeps to one half. Elsewhere it spans the page.
    private var isCard: Bool { layout.searchAlignment != .center }
    /// How far the capsule travels from the button. Leaves out the keyboard, which moves the panel by itself.
    private var travel: CGFloat {
        let open = layout.size.height - layout.insets.bottom - height + Self.topPadding + Self.capsuleHeight / 2
        return max(state.newTabButton.midY - open, 120)
    }

    var body: some View {
        Growing(value: state.panelGrowth) { growth in
            let open = min(max(growth, 0), 1)
            ZStack(alignment: .bottom) {
                Color.black.opacity(onDismiss == nil ? 0 : 0.28 * open)
                    .ignoresSafeArea()
                    .contentShape(.rect)
                    .onTapGesture { onDismiss?() }
                    .accessibilityHidden(true)
                panel(growth: reduceMotion ? 1 : growth)
                    .opacity(reduceMotion ? open : 1)
                    .frame(width: isCard ? layout.searchWidth : nil)
                    .frame(maxWidth: .infinity, alignment: layout.searchAlignment)
            }
        }
        // On its way out it no longer takes touches.
        .allowsHitTesting(state.isPanelOpen)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { onDismiss?() }
    }

    private func panel(growth: CGFloat) -> some View {
        VStack(spacing: 14) {
            PanelCapsule(growth: growth, button: state.newTabButton, content: top)
                .frame(minHeight: Self.capsuleHeight)
                .padding(.horizontal, 16)
                .highPriorityGesture(dragGesture)
            content
                .opacity(min(max(growth * 2.2 - 0.2, 0), 1))
                // Goes ahead of the buttons, or letting go after a drag would press the one under the finger.
                .highPriorityGesture(dragGesture, isEnabled: !contentScrolls)
                .simultaneousGesture(dragGesture, isEnabled: contentScrolls)
        }
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .padding(.top, Self.topPadding)
        // Solid early, so the page's words never show between the panel's.
        .background { background.opacity(min(max(growth * 8, 0), 1)) }
        .contentShape(.rect)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { new in
            let isFirst = height == 0
            height = new
            if isFirst { state.growPanel() }
        }
        // Text fields and lists would otherwise run ahead of the panel while the keyboard closes.
        .geometryGroup()
        .offset(y: (1 - growth) * travel)
        .gesture(dragGesture)
    }

    private var background: some View {
        ChromeFill(tint: tint)
            .clipShape(.rect(topLeadingRadius: 38, topTrailingRadius: 38, style: .continuous))
            .overlay {
                UnevenRoundedRectangle(topLeadingRadius: 38, topTrailingRadius: 38, style: .continuous)
                    .strokeBorder(.primary.opacity(0.07), lineWidth: 0.75)
            }
            .overlay(alignment: .top) {
                if showsGrabber { Capsule().fill(.primary.opacity(0.18)).frame(width: 36, height: 5).padding(.top, 6) }
            }
            // Covers the gap when the spring overshoots.
            .padding(.bottom, -60)
            .ignoresSafeArea(edges: .bottom)
            .shadow(color: .black.opacity(0.12), radius: 24)
    }

    /// The panel stays under the finger all the way down to the button.
    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged { value in
                let down = value.translation.height
                guard canDrag, onDismiss != nil, isDragging || down > abs(value.translation.width) else { return }
                isDragging = true
                state.panelGrowth = down > 0 ? max(1 - down / travel, 0) : 1 + min(-down / travel, 1) * 0.08
            }
            .onEnded { value in
                guard isDragging else { return }
                isDragging = false
                if value.predictedEndTranslation.height > 140 { onDismiss?() } else { state.growPanel() }
            }
    }
}

/// Builds its content again for every step of an animation, so everything follows from how far along it is.
private struct Growing<Content: View>: View, Animatable {
    var value: CGFloat
    @ViewBuilder let content: (CGFloat) -> Content

    var animatableData: CGFloat {
        get { value }
        set { value = newValue }
    }

    var body: some View { content(value) }
}

/// The new tab button on its way to becoming a panel's top row.
private struct PanelCapsule<Content: View>: View {
    let growth: CGFloat
    let button: CGRect
    let content: Content

    var body: some View {
        let open = min(max(growth, 0), 1)
        // Widens early, so it's a full row before the panel arrives.
        let width = 1 - pow(1 - open, 2.4)
        content
            .opacity(min(max(open * 2.5 - 0.7, 0), 1))
            .background {
                GeometryReader { proxy in
                    let full = proxy.size
                    ZStack {
                        Color.clear.chromeShape()
                        Icon.newTab.image.font(.title3).foregroundStyle(.icon).opacity(1 - min(open * 4, 1))
                    }
                    .frame(width: button.width + (full.width - button.width) * width, height: button.height + (full.height - button.height) * width)
                    .position(x: full.width / 2 + (button.midX - proxy.frame(in: .global).midX) * (1 - width), y: full.height / 2)
                }
            }
    }
}

/// The sky behind tabs and summaries: morning light in light mode, dusk in dark mode.
struct Sky: View {
    /// Bold and moving while a page is being read, calm behind cards and text.
    var isBusy = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var colors: [Color] {
        let hexes = colorScheme == .dark
            ? [0x16222F, 0x1D3146, 0x16222F, 0x2C4A69, 0x4A4A6E, 0x7A4F5E, 0x101923, 0x1A2A3B, 0x22303F]
            : [0xDCE9F5, 0xC3D9EE, 0xE6EEF7, 0x8DB4DA, 0xB7B9E0, 0xF6B9A6, 0xDDE8F4, 0xF5DCD3, 0xEAF1F8]
        return hexes.map { Color(red: Double($0 >> 16) / 255, green: Double($0 >> 8 & 255) / 255, blue: Double($0 & 255) / 255) }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isBusy || reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let x = Float(0.5 + 0.28 * sin(time * 0.9)), y = Float(0.42 + 0.14 * cos(time * 0.7))
            let left = Float(0.45 + 0.18 * sin(time * 0.6)), right = Float(0.5 + 0.2 * cos(time * 0.8))
            MeshGradient(width: 3, height: 3, points: [
                [0, 0], [0.5, 0], [1, 0], [0, left], [x, y], [1, right], [0, 1], [0.5, 1], [1, 1],
            ], colors: colors)
        }
        .overlay { Color(.systemBackground).opacity(isBusy ? 0 : 0.5) }
        .animation(.easeInOut(duration: 0.8), value: isBusy)
        .accessibilityHidden(true)
    }
}
