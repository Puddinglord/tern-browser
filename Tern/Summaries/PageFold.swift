import SwiftUI

/// Follows two fingers pinching a page, folds it in half, and holds the summary open until it's closed.
@Observable
final class PageFold {
    /// A picture of the page, which stands in for it while it's folded. Nil when the page is as usual.
    private(set) var image: UIImage?
    private(set) var tab: Tab?
    /// 0 with the page open flat, 1 with it folded and seen from the edge, 2 with the folded page standing up.
    private(set) var fold: CGFloat = 0
    /// Folded all the way, with the summary below.
    private(set) var isOpen = false

    /// Changes with every new movement, so an older one's picture or completion is ignored.
    @ObservationIgnored private var movement = 0
    @ObservationIgnored private var isFollowing = false

    var isShowing: Bool { image != nil }
    private var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }

    func follow(_ pinch: PageController.Pinch, on tab: Tab) {
        guard !isOpen else { return }
        if !isFollowing {
            guard !pinch.isEnded else { return }
            isFollowing = true
            Task { await begin(tab, picture: tab.page?.foldPicture) }
        }
        if pinch.isEnded {
            isFollowing = false
            if pinch.scale < 0.75 || pinch.scale < 0.94 && pinch.velocity < -1 { open(tab) } else { close() }
        } else if !reduceMotion {
            withAnimation(.interactiveSpring(duration: 0.12)) { fold = min(max(1 - pinch.scale, 0) * 1.15, 0.72) }
        }
    }

    /// Takes the picture that folds.
    private func begin(_ tab: Tab, picture: Task<UIImage?, Never>? = nil) async {
        guard image == nil, self.tab == nil else { return }
        movement += 1
        let current = movement
        self.tab = tab
        let picture = if let picture { await picture.value } else { await tab.page?.snapshot(isFullSize: true) }
        guard current == movement else { return }
        image = picture ?? Snapshots.shared.cached(tab.id) ?? UIImage()
    }

    func open(_ tab: Tab) {
        guard !isOpen else { return }
        isOpen = true
        PinchTip().invalidate(reason: .actionPerformed)
        Task {
            await begin(tab)
            // The pinch may still be waiting for its picture.
            for _ in 0..<30 where image == nil { try? await Task.sleep(for: .milliseconds(10)) }
            guard isOpen, image != nil else { return }
            withAnimation(reduceMotion ? .easeInOut(duration: 0.25) : .spring(duration: 0.8, bounce: 0.2)) { fold = 2 }
        }
    }

    func close() {
        movement += 1
        let current = movement
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: isOpen ? 0.55 : 0.3, bounce: 0)) {
            isOpen = false
            fold = 0
        } completion: {
            if current == self.movement { self.reset() }
        }
    }

    /// Puts the page back at once, when another tab takes its place.
    func reset() {
        movement += 1
        (image, tab, fold, isOpen, isFollowing) = (nil, nil, 0, false, false)
    }
}

/// A page folding across the middle. Both halves tip back from the crease until only the edge shows,
/// then the folded page stands up in the place this view has been given.
struct FoldedPage: View, Animatable {
    let image: UIImage
    /// Where the open page is, in the window.
    let page: CGRect
    var fold: CGFloat
    /// A slight lean, in degrees.
    var lean: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(fold, lean) }
        set { (fold, lean) = (newValue.first, newValue.second) }
    }

    var body: some View {
        GeometryReader { proxy in
            let card = proxy.frame(in: .global)
            let down = min(max(fold, 0), 1), up = max(fold - 1, 0)
            let scale = fold < 1 ? 1 - 0.1 * down : 0.9 + (card.width / page.width - 0.9) * up
            // Slow at first, so a small pinch only bends the page.
            let angle = fold < 1 ? 88 * pow(down, 1.5) : 88 * (1 - up)
            let corner = min(down * 3, 1) * 16 / scale
            let half = page.height / 2

            ZStack {
                if up > 0 {
                    // The other half, behind this one with its edge showing.
                    side(.bottom)
                        .scaleEffect(y: -1)
                        .clipShape(.rect(topLeadingRadius: corner, topTrailingRadius: corner, style: .continuous))
                        .overlay { Color.black.opacity(0.12).clipShape(.rect(topLeadingRadius: corner, topTrailingRadius: corner, style: .continuous)) }
                        .scaleEffect(0.965, anchor: .bottom)
                        .offset(y: -half * 0.035 - 5 / scale)
                        .rotation3DEffect(.degrees(angle), axis: (1, 0, 0), anchor: .bottom, perspective: 0.4)
                        .offset(y: -half / 2)
                } else {
                    side(.bottom)
                        .overlay { LinearGradient(colors: [.black.opacity(0.28 * down), .black.opacity(0.1 * down)], startPoint: .top, endPoint: .bottom) }
                        .clipShape(.rect(bottomLeadingRadius: corner, bottomTrailingRadius: corner, style: .continuous))
                        .rotation3DEffect(.degrees(-angle), axis: (1, 0, 0), anchor: .top, perspective: 0.4)
                        .offset(y: half / 2)
                }
                side(.top)
                    .overlay { Color.black.opacity(0.06 * Double(angle) / 88) }
                    .clipShape(.rect(topLeadingRadius: corner, bottomLeadingRadius: 3 * min(up, 1) / scale,
                                     bottomTrailingRadius: 3 * min(up, 1) / scale, topTrailingRadius: corner, style: .continuous))
                    .shadow(color: .black.opacity(0.18 * min(up, 1)), radius: 14 / scale, y: 8 / scale)
                    .rotation3DEffect(.degrees(angle), axis: (1, 0, 0), anchor: .bottom, perspective: 0.4)
                    .offset(y: -half / 2)
            }
            .frame(width: page.width, height: page.height)
            .scaleEffect(scale)
            .rotationEffect(.degrees(lean * min(up, 1)))
            // The crease starts in the middle of the page and ends along the bottom of the card.
            .position(x: card.width / 2 + (page.midX - card.midX) * (1 - min(up, 1)),
                      y: card.height + (page.midY - card.maxY) * (1 - min(up, 1)))
        }
    }

    private func side(_ alignment: Alignment) -> some View {
        Image(uiImage: image).resizable().scaledToFill()
            .frame(width: page.width, height: page.height, alignment: .top)
            .frame(height: page.height / 2, alignment: alignment)
            .clipped()
    }
}

/// Slow-moving sky behind the summary: morning light in light mode, dusk in dark mode.
struct SummarySky: View {
    /// Bolder while the page is being read, calmer under text.
    let isBusy: Bool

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
