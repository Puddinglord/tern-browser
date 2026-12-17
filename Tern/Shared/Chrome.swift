import SwiftUI

/// What the toolbar, the search panel and the page menu are made of: plain light or dark,
/// with a hint of the site's own color rising from the bottom.
struct ChromeFill: View {
    var tint: UIColor?

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        Color(white: isDark ? 0.105 : 0.975)
            .overlay {
                if let tint {
                    LinearGradient(colors: [Color(uiColor: tint).opacity(isDark ? 0.05 : 0.02), Color(uiColor: tint).opacity(isDark ? 0.23 : 0.14)],
                                   startPoint: .top, endPoint: .bottom)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: tint)
    }
}

extension View {
    /// The quiet gray shape behind every button and row on the toolbar and panels.
    func chromeShape(_ shape: some InsettableShape = .capsule) -> some View {
        background(.primary.opacity(0.065), in: shape)
            .overlay { shape.strokeBorder(.primary.opacity(0.05), lineWidth: 0.75) }
    }
}

struct PanelHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

let panelCornerRadius: CGFloat = 38

/// A panel that rises over a dimmed page. Search and the page menu share it. The new tab button turns into the
/// capsule at its top on the way up, and dragging the panel down turns the capsule back into the button.
struct BottomPanel<Top: View, Content: View>: View {
    let layout: WindowLayout
    var tint: UIColor?
    var showsGrabber = false
    /// False when there's no page behind the panel, so what's there stays bright and in reach.
    var coversPage = true
    let onDismiss: () -> Void
    /// False while something inside the panel needs the drag.
    var canDrag = true
    /// True when the content is taller than its space, so a drag there also scrolls.
    var contentScrolls = false
    /// Bringing up the keyboard holds up the app for a few frames, so the panel lets that finish and they rise together.
    var waitsForKeyboard = false
    var anchor: ViewAnchor?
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
        ZStack(alignment: .bottom) {
            Color.black
                .ignoresSafeArea()
                .contentShape(.rect)
                .onTapGesture { onDismiss() }
                .modifier(PanelFade { [coversPage] in coversPage ? 0.24 * min($0, 1) : 0 })
                .allowsHitTesting(coversPage)
                .accessibilityHidden(true)
            panel
                .modifier(PanelFade { [reduceMotion] in reduceMotion ? max($0, 0.01) : 1 })
                .frame(width: isCard ? layout.searchWidth : nil)
                .frame(maxWidth: .infinity, alignment: layout.searchAlignment)
        }
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { _ in
            guard waitsForKeyboard else { return }
            Task {
                // The keyboard is set up over this frame and the next. Moving before that's done drops frames.
                try? await Task.sleep(for: .milliseconds(16))
                state.growPanel()
            }
        }
        .task {
            // In case the keyboard never comes.
            try? await Task.sleep(for: .milliseconds(200))
            if height > 0 { state.growPanel() }
        }
        // On its way out it no longer takes touches.
        .allowsHitTesting(state.isPanelOpen)
        .accessibilityAddTraits(coversPage ? .isModal : [])
        .accessibilityAction(.escape) { onDismiss() }
    }

    private var panel: some View {
        VStack(spacing: 14) {
            top
                .modifier(PanelFade { [reduceMotion] in reduceMotion ? 1 : $0 * 2.5 - 0.7 })
                .background { PanelCapsule() }
                .frame(minHeight: Self.capsuleHeight)
                .padding(.horizontal, 16)
                .highPriorityGesture(dragGesture)
            content
                // Never quite clear. A list that sits fully hidden while the keyboard gets ready sometimes stays empty.
                .modifier(PanelFade { [reduceMotion] in reduceMotion ? 1 : max($0 * 2.2 - 0.2, 0.01) })
                // Goes ahead of the buttons, or letting go after a drag would press the one under the finger.
                .highPriorityGesture(dragGesture, isEnabled: !contentScrolls)
                .simultaneousGesture(dragGesture, isEnabled: contentScrolls)
        }
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .padding(.top, Self.topPadding)
        // Solid early, so the page's words never show between the panel's.
        .anchored(by: anchor)
        .background { background.modifier(PanelFade { [reduceMotion] in reduceMotion ? 1 : $0 * 8 }) }
        .contentShape(.rect)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { new in
            let isFirst = height == 0
            height = new
            if isFirst, !waitsForKeyboard { state.growPanel() }
        }
        // Text fields and lists would otherwise run ahead of the panel while the keyboard closes.
        .preference(key: PanelHeight.self, value: height)
        .geometryGroup()
        .modifier(PanelRise(travel: reduceMotion ? 0 : travel))
        .gesture(dragGesture)
    }

    private var background: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: panelCornerRadius, topTrailingRadius: panelCornerRadius, style: .continuous)
        return ChromeFill(tint: tint)
            .clipShape(shape)
            .overlay { shape.strokeBorder(.primary.opacity(0.07), lineWidth: 0.75) }
            .overlay(alignment: .top) {
                if showsGrabber { Capsule().fill(.primary.opacity(0.18)).frame(width: 36, height: 5).padding(.top, 6) }
            }
            .background { shape.fill(.background.shadow(.drop(color: .black.opacity(0.12), radius: 24))) }
            // Covers the gap when the spring overshoots.
            .padding(.bottom, -60)
            .ignoresSafeArea(edges: .bottom)
    }

    /// The panel stays under the finger all the way down to the button.
    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged { value in
                let down = value.translation.height
                guard canDrag, isDragging || down > abs(value.translation.width) else { return }
                isDragging = true
                state.panelGrowth = down > 0 ? max(1 - down / travel, 0) : 1 + min(-down / travel, 1) * 0.08
            }
            .onEnded { value in
                guard isDragging else { return }
                isDragging = false
                let speed = value.velocity.height / travel
                if value.predictedEndTranslation.height > 140 || state.panelGrowth < 0.48 {
                    state.dismissSpeed = speed
                    onDismiss()
                } else {
                    state.growPanel(speed: -speed)
                }
            }
    }
}

// These follow how far along the panel is, and move what's already built. Only they run on each frame:
// building the panel's rows again every time is what used to make it stutter.

/// Fades content by how far the panel has grown.
struct PanelFade: ViewModifier {
    let opacity: (_ growth: CGFloat) -> CGFloat
    @Environment(BrowserState.self) private var state

    func body(content: Content) -> some View { content.modifier(Fade(growth: state.panelGrowth, opacity: opacity)) }

    private struct Fade: ViewModifier, Animatable {
        var growth: CGFloat
        let opacity: (CGFloat) -> CGFloat

        var animatableData: CGFloat {
            get { growth }
            set { growth = newValue }
        }

        func body(content: Content) -> some View { content.opacity(min(max(opacity(growth), 0), 1)) }
    }
}

/// Moves the panel up from the new tab button.
private struct PanelRise: ViewModifier {
    let travel: CGFloat
    @Environment(BrowserState.self) private var state

    func body(content: Content) -> some View { content.modifier(Rise(growth: state.panelGrowth, travel: travel)) }

    private struct Rise: ViewModifier, Animatable {
        var growth: CGFloat
        let travel: CGFloat

        var animatableData: CGFloat {
            get { growth }
            set { growth = newValue }
        }

        func body(content: Content) -> some View { content.offset(y: (1 - growth) * travel) }
    }
}

/// The new tab button on its way to becoming a panel's top row.
private struct PanelCapsule: View {
    @Environment(BrowserState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The row's middle in the window. The panel only moves up and down, so this holds still on the way.
    @State private var middle: CGFloat?

    var body: some View {
        GeometryReader { proxy in
            let button = state.newTabButton
            Shape(growth: reduceMotion ? 1 : state.panelGrowth, full: proxy.size, button: button.size,
                  shift: button.midX - (middle ?? button.midX))
        }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { middle = $0 }
    }

    private struct Shape: View, Animatable {
        var growth: CGFloat
        let full: CGSize
        let button: CGSize
        let shift: CGFloat

        var animatableData: CGFloat {
            get { growth }
            set { growth = newValue }
        }

        var body: some View {
            let open = min(max(growth, 0), 1)
            // Widens early, so it's a full row before the panel arrives.
            let width = 1 - pow(1 - open, 2.4)
            ZStack {
                Color.clear.chromeShape()
                Icon.newTab.image.font(.title3).foregroundStyle(.icon)
                    .rotationEffect(.degrees(open * 70)).opacity(1 - min(open * 3, 1))
            }
            .frame(width: button.width + (full.width - button.width) * width, height: button.height + (full.height - button.height) * width)
            .position(x: full.width / 2 + shift * (1 - width), y: full.height / 2)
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
            ? [0x09172E, 0x18396D, 0x0A183A, 0x154A66, 0x35437B, 0x8E5061, 0x07152C, 0x15274B, 0x151C3C]
            : [0xCDE8FE, 0xA9D4FF, 0xBFE9FA, 0x84C6FA, 0xFFE8D6, 0xFFB197, 0x82ABEA, 0xBFCFF9, 0xBACDF4]
        return hexes.map { Color(red: Double($0 >> 16) / 255, green: Double($0 >> 8 & 255) / 255, blue: Double($0 & 255) / 255) }
    }

    var body: some View {
        let colors = colors
        MeshGradient(width: 3, height: 3, points: [
            [0, 0], [0.5, 0], [1, 0], [0, 0.45], [0.5, 0.42], [1, 0.5], [0, 1], [0.5, 1], [1, 1],
        ], colors: colors)
        .overlay {
            if isBusy, !reduceMotion {
                SkyLights(left: UIColor(colors[3]), middle: UIColor(colors[4]), right: UIColor(colors[5])).transition(.opacity)
            }
        }
        .overlay { Color(.systemBackground).opacity(isBusy ? 0 : 0.28) }
        .animation(.easeInOut(duration: 0.8), value: isBusy)
        .accessibilityHidden(true)
    }
}

/// Soft lights drifting across the sky. Core Animation moves them, as the app has its hands full whenever they show:
/// a gradient drawn again for every frame stutters while pages load and the model writes.
private struct SkyLights: UIViewRepresentable {
    let left: UIColor
    let middle: UIColor
    let right: UIColor

    func makeUIView(context: Context) -> Lights { Lights() }
    func updateUIView(_ view: Lights, context: Context) { view.show([left, right, middle]) }

    final class Lights: UIView {
        /// Where each light drifts around, how far, how long a round takes, and its size. All in parts of the view.
        private static let paths: [(center: CGPoint, reach: CGSize, duration: Double, size: CGSize)] = [
            (CGPoint(x: 0.08, y: 0.45), CGSize(width: 0.16, height: 0.2), 9, CGSize(width: 1.5, height: 0.9)),
            (CGPoint(x: 0.95, y: 0.5), CGSize(width: 0.14, height: 0.22), 7.5, CGSize(width: 1.4, height: 0.85)),
            (CGPoint(x: 0.5, y: 0.42), CGSize(width: 0.3, height: 0.16), 6.5, CGSize(width: 1.2, height: 0.7)),
        ]
        private let lights = paths.map { _ in CAGradientLayer() }
        private var laidOut = CGSize.zero

        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            clipsToBounds = true
            for light in lights {
                light.type = .radial
                (light.startPoint, light.endPoint) = (CGPoint(x: 0.5, y: 0.5), CGPoint(x: 1, y: 1))
                layer.addSublayer(light)
            }
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        func show(_ colors: [UIColor]) {
            for (light, color) in zip(lights, colors) {
                light.colors = [1, 0.72, 0.28, 0].map { color.withAlphaComponent($0).cgColor }
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.width > 0, bounds.size != laidOut else { return }
            laidOut = bounds.size
            for (light, path) in zip(lights, Self.paths) {
                light.bounds.size = CGSize(width: bounds.width * path.size.width, height: bounds.height * path.size.height)
                light.position = CGPoint(x: bounds.width * path.center.x, y: bounds.height * path.center.y)
                let reach = CGSize(width: bounds.width * path.reach.width, height: bounds.height * path.reach.height)
                let drift = CAKeyframeAnimation(keyPath: "position")
                drift.path = CGPath(ellipseIn: CGRect(x: light.position.x - reach.width, y: light.position.y - reach.height,
                                                      width: reach.width * 2, height: reach.height * 2), transform: nil)
                drift.calculationMode = .paced
                drift.duration = path.duration
                drift.repeatCount = .infinity
                // Otherwise it would stand still after coming back to the app.
                drift.isRemovedOnCompletion = false
                light.add(drift, forKey: "drift")
            }
        }
    }
}
