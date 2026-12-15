import SwiftUI

/// Drives tab switching as one movement: swipe the toolbar sideways to slide between tabs, pull it up to
/// lift the page into the stack, and let go on the one you want.
@Observable
final class TabDeck {
    /// The middle of the stack, as a position in `TabStore.tabs`. Falls between two tabs during a swipe.
    private(set) var position: CGFloat = 0
    private(set) var lift: CGFloat = 0
    /// True from the first touch until a page fills the window again.
    private(set) var isActive = false
    /// The tabs are laid out as a stack to choose from.
    private(set) var isOpen = false
    /// Cards stand in for the live page once there's a fresh picture of it.
    private(set) var hidesPage = false
    /// With Reduce Motion on, taps fade the cards in and out instead of moving the page.
    private(set) var fades = false
    /// Counts tabs passed, for haptics.
    private(set) var steps = 0

    /// Where an animation has got to, so a finger can catch the cards mid-flight.
    @ObservationIgnored var onScreen: (position: CGFloat, lift: CGFloat) = (0, 0)

    @ObservationIgnored private let store: TabStore
    @ObservationIgnored private var start: (position: CGFloat, lift: CGFloat) = (0, 0)
    @ObservationIgnored private var startedOpen = false
    @ObservationIgnored private var isLifting = false
    /// How much further the cards move than the finger.
    @ObservationIgnored private var reachScale: CGFloat = 1
    /// The tab an unfinished animation is heading for, and the one it left.
    @ObservationIgnored private var landing: (tab: Tab, origin: Tab?, settles: Bool)?
    /// Changes with every new movement, so an older animation's completion is ignored.
    @ObservationIgnored private var movement = 0

    init(store: TabStore) { self.store = store }

    private var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }
    private var selectedPosition: CGFloat { CGFloat(store.selectedIndex ?? 0) }

    /// The tab in the middle of the stack.
    var focusedIndex: Int { min(max(Int(position.rounded()), 0), max(store.tabs.count - 1, 0)) }

    // MARK: Following a finger

    /// - Parameter scale: How much further the cards slide than the finger does.
    func beginDrag(isLifting: Bool, scale: CGFloat = 1) {
        reachScale = scale
        movement += 1
        fades = false
        if isActive {
            position = onScreen.position
            lift = onScreen.lift
            finishLanding()
        } else {
            activate()
            Task { [movement] in
                await store.captureSnapshot()
                if movement == self.movement { hidesPage = true }
            }
        }
        startedOpen = isOpen
        start = (position, lift)
        self.isLifting = isLifting
    }

    func drag(_ translation: CGSize, in geometry: DeckGeometry) {
        let along = translation.width * reachScale, up = -translation.height
        // Thumbs drift, so a sideways swipe needs a clear pull before it starts to lift the page.
        if !isLifting, !startedOpen, up > 44 { isLifting = true; start.lift -= up / geometry.liftDistance }
        if isLifting {
            let raw = start.lift + up / geometry.liftDistance
            lift = raw > 1 ? 1 + (raw - 1) * 0.2 : max(raw, 0)
        }
        let raw = start.position - along / geometry.spacing(lift: lift)
        let nearest = clamp(raw)
        position = nearest + (raw - nearest) * 0.25
    }

    func endDrag(_ value: DragGesture.Value, startedOnTabButton: Bool, in geometry: DeckGeometry) {
        func parts(_ size: CGSize) -> (along: CGFloat, up: CGFloat) { (size.width * reachScale, -size.height) }
        let moved = parts(value.translation), predicted = parts(value.predictedEndTranslation), velocity = parts(value.velocity)
        let spacing = geometry.spacing(lift: lift)
        let speed = -velocity.along / spacing
        let liftSpeed = velocity.up / geometry.liftDistance
        let expectedLift = lift + (predicted.up - moved.up) / geometry.liftDistance
        let expectedPosition = position - (predicted.along - moved.along) / spacing

        if startedOpen {
            if isLifting, expectedLift < 0.5 {
                show(store.tabs[focusedIndex], speed: speed, liftSpeed: liftSpeed)
            } else {
                settleStack(at: expectedPosition.rounded(), speed: speed)
            }
        } else if isLifting, startedOnTabButton, velocity.up > 500, moved.up < 110, let previous = store.previous {
            steps += 1
            FlickBackTip().invalidate(reason: .actionPerformed)
            show(previous, speed: speed, liftSpeed: liftSpeed)
        } else if isLifting, expectedLift > 0.45, abs(predicted.along) < abs(predicted.up) * 1.6 || lift > 0.6 {
            let stayed = abs(moved.along) < spacing * 0.25
            openStack(at: stayed ? restingPosition(geometry) : expectedPosition.rounded(), speed: speed, liftSpeed: liftSpeed)
        } else {
            let direction: CGFloat = expectedPosition > start.position ? 1 : -1
            let passes = abs(predicted.along) > 110 && (position > start.position) == (direction > 0)
            let target = clamp(start.position.rounded() + (passes ? direction : 0))
            if target != selectedPosition {
                steps += 1
                SwipeBarTip().invalidate(reason: .actionPerformed)
            }
            show(store.tabs[Int(target)], speed: speed, liftSpeed: liftSpeed, settles: false)
        }
    }

    // MARK: Moving through the open stack

    /// Follows a thumb on the strip of site icons.
    func scrub(to target: CGFloat) {
        let target = clamp(target)
        guard target.rounded() != position.rounded() || abs(target - position) > 0.02 else { return }
        movement += 1
        withAnimation(.snappy(duration: 0.18)) { position = target }
    }

    func settleStack(at target: CGFloat, speed: CGFloat = 0) {
        movement += 1
        let target = clamp(target)
        withAnimation(Self.spring(from: position, to: target, speed: speed)) { position = target }
        withAnimation(BrowserState.transition) { lift = 1 }
    }

    /// Between the last two tabs, so both are in easy reach and one tap goes back.
    private func restingPosition(_ geometry: DeckGeometry) -> CGFloat {
        max(selectedPosition - geometry.restingOffset, 0)
    }

    private func clamp(_ position: CGFloat) -> CGFloat { min(max(position, 0), CGFloat(max(store.tabs.count - 1, 0))) }

    // MARK: Opening and closing

    func toggle(_ layout: WindowLayout) {
        if isOpen, let tab = store.selected {
            choose(tab)
        } else {
            Task { await open(layout) }
        }
    }

    func open(_ layout: WindowLayout) async {
        guard !isOpen, !isActive, store.selected != nil else { return }
        movement += 1
        activate()
        let current = movement
        await store.captureSnapshot()
        guard current == movement else { return }
        fades = reduceMotion
        openStack(at: restingPosition(DeckGeometry(layout: layout)))
    }

    private func openStack(at target: CGFloat, speed: CGFloat = 0, liftSpeed: CGFloat = 0) {
        movement += 1
        withAnimation(Self.spring(from: position, to: target, speed: speed)) { position = target }
        // All in one step. Starting an animation draws any change still waiting, and with a single tab,
        // whose position stays put, SwiftUI then missed the change to `lift`.
        withAnimation(Self.spring(from: lift, to: 1, speed: liftSpeed)) {
            lift = 1
            hidesPage = true
            isOpen = true
        }
    }

    /// Opens a card that was tapped.
    func choose(_ tab: Tab) {
        guard isOpen else { return }
        store.discardRecentlyClosed()
        fades = reduceMotion
        show(tab)
    }

    /// Takes a tab to full size.
    /// - Parameter settles: Pass false when swiping between neighbors, so the order holds still.
    private func show(_ tab: Tab, speed: CGFloat = 0, liftSpeed: CGFloat = 0, settles: Bool = true) {
        movement += 1
        let current = movement
        landing = (tab, store.selected, settles)
        hidesPage = true
        // Start loading a page that was put away while its card is still growing.
        if isOpen { store.select(tab, settles: false) }
        let target = CGFloat(store.tabs.firstIndex { $0.id == tab.id } ?? 0)
        withAnimation(Self.spring(from: position, to: target, speed: speed)) { position = target }
        withAnimation(Self.spring(from: lift, to: 0, speed: liftSpeed)) {
            lift = 0
            isOpen = false
        }
        Task {
            try? await Task.sleep(for: .seconds(Self.settlingTime))
            guard current == movement else { return }
            finishLanding()
            deactivate()
        }
    }

    private func finishLanding() {
        guard let (tab, origin, settles) = landing else { return }
        landing = nil
        let offset = position - CGFloat(store.tabs.firstIndex { $0.id == tab.id } ?? 0)
        // The tab just left goes next to this one, so a swipe or flick returns to it.
        if settles, let origin { store.settle(origin) }
        store.select(tab, settles: settles)
        position = selectedPosition + offset
    }

    /// Leaves without choosing a card, for a new search or a link from another app.
    func dismiss() {
        guard isActive else { return }
        movement += 1
        landing = nil
        store.discardRecentlyClosed()
        withAnimation(.easeInOut(duration: 0.15)) { deactivate() }
    }

    func close(_ tabs: [Tab]) {
        // Keep the same card in the middle, or the one that takes its place.
        let focused = focusedIndex
        let offset = position - CGFloat(focused)
        let staying = (store.tabs[focused...] + store.tabs[..<focused].reversed()).first { tab in !tabs.contains { $0.id == tab.id } }
        let keepsOffset = staying?.id == store.tabs[focused].id
        withAnimation(BrowserState.transition) {
            store.close(tabs)
            guard let index = store.tabs.firstIndex(where: { $0.id == staying?.id }) else { return }
            position = clamp(CGFloat(index) + (keepsOffset ? offset : 0))
        }
        if store.tabs.isEmpty { dismiss() }
    }

    /// Brings closed tabs back. One tab returns to the middle; several slot in around the card that's there.
    func undoClose() {
        let closed = store.recentlyClosed.map(\.tab.id)
        let middle = closed.count == 1 ? closed.first : store.tabs.indices.contains(focusedIndex) ? store.tabs[focusedIndex].id : nil
        withAnimation(BrowserState.transition) {
            store.undoClose()
            if let index = store.tabs.firstIndex(where: { $0.id == middle }) { position = CGFloat(index) }
        }
    }

    private func activate() {
        position = selectedPosition
        lift = 0
        hidesPage = false
        isActive = true
        fades = false
    }

    private func deactivate() {
        isActive = false
        isOpen = false
        hidesPage = false
        lift = 0
    }

    private static let duration = 0.3
    /// When the spring has come to rest, to the eye.
    private static let settlingTime = 0.4

    /// Carries on at the speed the finger left.
    private static func spring(from start: CGFloat, to end: CGFloat, speed: CGFloat) -> Animation {
        let distance = end - start
        let velocity = abs(distance) > 0.01 ? min(max(speed / distance, -12), 12) : 0
        return .interpolatingSpring(duration: duration, bounce: 0.08, initialVelocity: velocity)
    }
}
