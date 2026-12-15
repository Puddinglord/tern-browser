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

/// A panel that rises from the bottom edge over a dimmed page. Search and the page menu share it.
struct BottomPanel<Content: View>: View {
    let layout: WindowLayout
    var tint: UIColor?
    /// Nil when there's nothing to go back to.
    let onDismiss: (() -> Void)?
    /// False while something inside the panel needs the drag.
    var canDrag = true
    @ViewBuilder let content: Content

    @Environment(\.isPanelShown) private var isShown
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drag: CGFloat = 0

    /// Beside a fold the panel keeps to one half, as a card. Elsewhere it spans the page.
    private var isCard: Bool { layout.searchAlignment != .center }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(onDismiss == nil || !isShown ? 0 : 0.28)
                .ignoresSafeArea()
                .contentShape(.rect)
                .onTapGesture { onDismiss?() }
                .accessibilityHidden(true)
            content
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
                .background {
                    ChromeFill(tint: tint)
                        .clipShape(.rect(topLeadingRadius: 38, topTrailingRadius: 38, style: .continuous))
                        .overlay {
                            UnevenRoundedRectangle(topLeadingRadius: 38, topTrailingRadius: 38, style: .continuous)
                                .strokeBorder(.primary.opacity(0.07), lineWidth: 0.75)
                        }
                        // Covers the gap when the panel is pulled up or its spring overshoots.
                        .padding(.bottom, -60)
                        .ignoresSafeArea(edges: .bottom)
                        .shadow(color: .black.opacity(0.12), radius: 24)
                }
                .offset(y: drag)
                .visualEffect { [slides = !isShown && !reduceMotion] content, proxy in content.offset(y: slides ? proxy.size.height + 80 : 0) }
                .opacity(reduceMotion && !isShown ? 0 : 1)
                .frame(width: isCard ? layout.searchWidth : nil)
                .frame(maxWidth: .infinity, alignment: layout.searchAlignment)
                .simultaneousGesture(dragGesture)
        }
        // On its way out it no longer takes touches.
        .allowsHitTesting(isShown)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { onDismiss?() }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 16, coordinateSpace: .global)
            .onChanged { value in
                let down = value.translation.height
                guard canDrag, onDismiss != nil, drag != 0 || down > abs(value.translation.width) else { return }
                drag = max(down, 0)
            }
            .onEnded { value in
                guard drag > 0 else { return }
                if value.predictedEndTranslation.height > 140 { onDismiss?() } else { withAnimation(BrowserState.transition) { drag = 0 } }
            }
    }
}

extension EnvironmentValues {
    @Entry var isPanelShown = true
}

/// Lets the panel slide while the dimming behind it fades.
struct PanelTransition: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        content.environment(\.isPanelShown, phase.isIdentity)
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
