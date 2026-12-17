import SwiftUI

/// What's there with no tabs open. Above Search it's a small scene with Library and Settings. With Search put
/// away the bird settles in the middle of the screen, where it can be spun.
struct StartView: View {
    @Environment(BrowserState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let above = max(size.height - state.searchPanelHeight, 0)
            let full = min(size.width * 0.8, size.height * 0.62, 420)
            ZStack {
                Color.clear.contentShape(.rect)
                    .onTapGesture(perform: putAwaySearch)
                    .allowsHitTesting(state.isPanelOpen)
                    .accessibilityHidden(true)
                FlyingTern(isResting: !state.isPanelOpen)
                    .frame(width: full, height: full / FlyingTern.ratio)
                    .offset(x: arrived ? 0 : -22, y: arrived ? 0 : 9)
                    .rotationEffect(.degrees(arrived ? 0 : -6))
                    .opacity(arrived ? 1 : 0)
                    .modifier(StartPlace(
                        small: min(size.width * 0.57, above * 0.95, 305) / max(full, 1), fits: above > 90,
                        above: CGPoint(x: size.width / 2, y: above * 0.54),
                        middle: CGPoint(x: size.width / 2, y: size.height * 0.46)))
                    .accessibilityHidden(true)
            }
            .overlay(alignment: .top) {
                // The toolbar has both once Search is out of its way.
                if state.panel != nil {
                    HStack {
                        Button { state.sheet = .library } label: { glassIcon(.archive) }
                            .accessibilityLabel("Library")
                        Spacer()
                        Button { state.sheet = .settings } label: { glassIcon(.settings) }
                            .accessibilityLabel("Settings")
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 18)
                    .padding(.top, 4)
                    .modifier(PanelFade { $0 * 2 - 1 })
                    .allowsHitTesting(state.isPanelOpen)
                }
            }
            .onAppear {
                withAnimation(reduceMotion ? nil : .spring(duration: 0.54, bounce: 0.1)) { arrived = true }
            }
        }
    }

    private func putAwaySearch() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        state.closePanel()
    }

    /// The system's glass button pads its label, which left a small icon adrift in a big circle.
    private func glassIcon(_ icon: Icon) -> some View {
        icon.image.font(.title2).foregroundStyle(.icon)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(width: 50, height: 50)
            .glassEffect(.regular.interactive(), in: .circle)
            .contentShape(.circle)
    }
}

/// Carries the bird between its place above Search and the middle of the screen, along with the panel.
private struct StartPlace: ViewModifier {
    /// Its size above the panel, next to its size in the middle.
    let small: CGFloat
    /// False on short screens, where Search leaves no room for it.
    let fits: Bool
    let above: CGPoint
    let middle: CGPoint
    @Environment(BrowserState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.modifier(Place(growth: state.panelGrowth, place: self, isStill: reduceMotion))
    }

    private struct Place: ViewModifier, Animatable {
        var growth: CGFloat
        let place: StartPlace
        let isStill: Bool

        var animatableData: CGFloat {
            get { growth }
            set { growth = newValue }
        }

        func body(content: Content) -> some View {
            // With Reduce Motion it fades out of one place and into the other.
            let way = isStill ? (growth > 0.5 ? 1 : 0) : growth
            content
                .scaleEffect(1 + (place.small - 1) * min(way, 1))
                .position(x: place.middle.x + (place.above.x - place.middle.x) * way,
                          y: place.middle.y + (place.above.y - place.middle.y) * way)
                .opacity((isStill ? abs(growth * 2 - 1) : 1) * (place.fits ? 1 : 1 - min(growth, 1)))
        }
    }
}
