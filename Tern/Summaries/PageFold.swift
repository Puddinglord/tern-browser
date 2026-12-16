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

    var isShowing: Bool { tab != nil }
    private var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }

    func follow(_ pinch: PageController.Pinch, on tab: Tab) {
        guard !isOpen else { return }
        if !isFollowing {
            guard !pinch.isEnded else { return }
            isFollowing = true
            begin(tab, picture: tab.page?.foldPicture)
        }
        if pinch.isEnded {
            if pinch.commits { open(tab, speed: -pinch.velocity) } else { close() }
        } else if !reduceMotion {
            fold = pinch.progress
        }
    }

    // A slow snapshot can arrive on either side of release.
    @ObservationIgnored private var speed: CGFloat = 0

    private func begin(_ tab: Tab, picture: Task<UIImage?, Never>? = nil) {
        movement += 1
        let current = movement
        self.tab = tab
        if image != nil { return }
        Task {
            let picture = if let picture { await picture.value } else { await tab.page?.snapshot(isFullSize: true) }
            guard current == movement else { return }
            image = picture ?? Snapshots.shared.cached(tab.id) ?? UIImage()
        }
    }

    func open(_ tab: Tab, speed: CGFloat = 0) {
        guard !isOpen else { return }
        self.speed = speed
        if !isFollowing { begin(tab) }
        isOpen = true
        isFollowing = false
        PinchTip().invalidate(reason: .actionPerformed)
    }

    /// Wait for the page to be on screen at its initial angle before finishing the fold.
    func unfoldCard() {
        guard isOpen, image != nil, fold < 2 else { return }
        let turn = Animation.interpolatingSpring(duration: 0.56, bounce: 0.06, initialVelocity: min(max(speed, 0), 4))
        withAnimation(reduceMotion ? Motion.fade : turn) { fold = 2 }
    }

    func close() {
        isFollowing = false
        movement += 1
        let current = movement
        withAnimation(reduceMotion ? Motion.fade : .spring(duration: isOpen ? 0.42 : 0.24, bounce: 0)) {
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
            let scale = max(0.08, fold < 1 ? 1 - 0.1 * down : 0.9 + (card.width / page.width - 0.9) * up)
            // Slow at first, so a small pinch only bends the page.
            let angle = fold < 1 ? 88 * pow(down, 1.18) : 88 * (1 - up)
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
                    .overlay {
                        LinearGradient(colors: [.clear, .black.opacity(0.21 * max(angle, 0) / 88)],
                                       startPoint: .center, endPoint: .bottom)
                    }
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
