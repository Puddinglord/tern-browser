import SwiftUI

/// Drives tab switching as one movement: swipe the toolbar sideways to slide between tabs, pull it up to
/// lift the page into the stack, and let go on the one you want.
@Observable
final class TabDeck {
    /// A picture of the page moving between full size and its card in the grid.
    struct Hero: Equatable {
        var tabID: UUID
        var image: UIImage?
        var frame: CGRect
        var cornerRadius: CGFloat
    }

    /// The middle of the stack, as a position in `TabStore.tabs`. Falls between two tabs during a swipe.
    private(set) var position: CGFloat = 0
    private(set) var lift: CGFloat = 0
    /// True from the first touch until a page fills the window again.
    private(set) var isActive = false
    /// All tabs are laid out to choose from, as the stack of one flock or every flock at once.
    private(set) var isOpen = false
    /// Cards stand in for the live page once there's a fresh picture of it.
    private(set) var hidesPage = false
    /// With Reduce Motion on, taps fade the cards in and out instead of moving the page.
    private(set) var fades = false
    /// Shows every flock at once, instead of the stack of one.
    private(set) var showsAll = false
    private(set) var isAllVisible = false
    /// The flock whose stack is open. Nil for the loose tabs.
    private(set) var flock: Flock?
    /// Pulled far enough past the stack to let go for all flocks.
    private(set) var isPastStack = false
    /// Counts tabs passed, for haptics.
    private(set) var steps = 0
    private(set) var hero: Hero?

    /// Where an animation has got to, so a finger can catch the cards mid-flight.
    @ObservationIgnored var onScreen: (position: CGFloat, lift: CGFloat) = (0, 0)
    /// Grid card frames in window coordinates. Not observed: they change on every scroll.
    @ObservationIgnored var cardFrames: [UUID: CGRect] = [:]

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
    /// The positions to move between: one group's tabs in the open stack, every tab while swiping between pages.
    private var reach: ClosedRange<CGFloat> {
        let indices = isOpen && !showsAll ? indices(of: flock) : store.tabs.indices
        return CGFloat(indices.lowerBound)...CGFloat(max(indices.upperBound - 1, indices.lowerBound))
    }
    private var selectedPosition: CGFloat { CGFloat(store.selectedIndex ?? 0) }

    /// Where a group's tabs are in `TabStore.tabs`. They're always side by side.
    func indices(of flock: Flock?) -> Range<Int> {
        var start = 0
        for group in store.groups {
            if group.flock?.id == flock?.id { return start..<start + group.tabs.count }
            start += group.tabs.count
        }
        return 0..<0
    }

    /// The group the middle of the stack belongs to.
    var focusedGroup: TabGroup? {
        store.tabs.indices.contains(focusedIndex) ? store.group(of: store.tabs[focusedIndex]) : nil
    }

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
            isPastStack = raw > 1.5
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

        if isPastStack {
            isPastStack = false
            showAll(geometry.layout)
        } else if startedOpen {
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
            openStack(at: stayed ? restingPosition(geometry) : expectedPosition.rounded(), speed: speed, liftSpeed: liftSpeed, geometry)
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
        max(selectedPosition - geometry.restingOffset, CGFloat(indices(of: store.group(of: store.selected)?.flock).lowerBound))
    }

    private func clamp(_ position: CGFloat) -> CGFloat { min(max(position, reach.lowerBound), reach.upperBound) }

    // MARK: Opening and closing

    func toggle(_ layout: WindowLayout) {
        if isOpen, let tab = store.selected {
            choose(tab, layout)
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
        let geometry = DeckGeometry(layout: layout)
        openStack(at: restingPosition(geometry), geometry)
    }

    private func openStack(at target: CGFloat, speed: CGFloat = 0, liftSpeed: CGFloat = 0, _ geometry: DeckGeometry) {
        movement += 1
        hidesPage = true
        let index = min(max(Int(target.rounded()), 0), store.tabs.count - 1)
        let group = store.group(of: store.tabs[index])
        // A stack of one has nothing to choose from, so go straight to everything.
        if (group?.tabs.count ?? 0) < 2 { return showAll(geometry.layout) }
        flock = group?.flock
        isOpen = true
        withAnimation(Self.spring(from: position, to: target, speed: speed)) { position = target }
        withAnimation(Self.spring(from: lift, to: 1, speed: liftSpeed)) { lift = 1 }
    }

    /// Shows every flock, with the middle card flying to its place among them.
    func showAll(_ layout: WindowLayout) {
        guard !store.tabs.isEmpty, !showsAll else { return }
        movement += 1
        let current = movement
        let tab = isOpen ? store.tabs[focusedIndex] : store.selected ?? store.tabs[focusedIndex]
        let distance = CGFloat(store.tabs.firstIndex { $0.id == tab.id } ?? 0) - position
        let frame = DeckGeometry(layout: layout).frame(distance: distance, lift: lift)
        cardFrames = [:]
        if !reduceMotion {
            hero = Hero(tabID: tab.id, image: Snapshots.shared.cached(tab.id), frame: frame,
                        cornerRadius: TabCard.cornerRadius * min(lift * 3, 1))
        }
        showsAll = true
        Task {
            // The card reports its frame after the first layout pass.
            for _ in 0..<12 where cardFrames[tab.id] == nil { try? await Task.sleep(for: .milliseconds(8)) }
            guard current == movement else { return }
            withAnimation(BrowserState.transition) {
                isOpen = true
                isAllVisible = true
                lift = 1
                hero?.frame = cardFrames[tab.id] ?? frame.insetBy(dx: frame.width * 0.2, dy: frame.height * 0.2)
                hero?.cornerRadius = TabCard.cornerRadius * 0.5
            } completion: {
                if current == self.movement { self.hero = nil }
            }
        }
    }

    /// Goes from all flocks into the stack of one.
    func open(_ group: TabGroup, focusing tab: Tab? = nil) {
        movement += 1
        hero = nil
        flock = group.flock
        let target = (tab ?? group.tabs.last).flatMap { tab in store.tabs.firstIndex { $0.id == tab.id } }
        position = CGFloat(target ?? 0)
        fades = false
        withAnimation(BrowserState.transition) {
            showsAll = false
            isAllVisible = false
        }
    }

    /// Opens a card that was tapped.
    func choose(_ tab: Tab, _ layout: WindowLayout) {
        guard isOpen else { return }
        store.discardRecentlyClosed()
        fades = reduceMotion
        if showsAll, !reduceMotion, let frame = cardFrames[tab.id] {
            hero = Hero(tabID: tab.id, image: Snapshots.shared.cached(tab.id), frame: frame, cornerRadius: TabCard.cornerRadius * 0.5)
        }
        show(tab, to: layout.pageFrame)
    }

    /// Takes a tab to full size.
    /// - Parameter settles: Pass false when swiping between neighbors, so the order holds still.
    private func show(_ tab: Tab, speed: CGFloat = 0, liftSpeed: CGFloat = 0, settles: Bool = true, to frame: CGRect? = nil) {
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
            isAllVisible = false
            if let frame {
                hero?.frame = frame
                hero?.cornerRadius = 0
            }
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

    func close(_ tabs: [Tab], _ layout: WindowLayout) {
        // Keep the same card in the middle, or the one that takes its place.
        let focused = focusedIndex
        let offset = position - CGFloat(focused)
        let group = focusedGroup?.tabs ?? []
        let place = group.firstIndex { $0.id == store.tabs[focused].id } ?? 0
        let staying = (group[place...] + group[..<place].reversed()).first { tab in !tabs.contains { $0.id == tab.id } }
        let keepsOffset = staying?.id == store.tabs[focused].id
        withAnimation(BrowserState.transition) {
            store.close(tabs)
            guard let index = store.tabs.firstIndex(where: { $0.id == staying?.id }) else { return }
            position = CGFloat(index) + (keepsOffset ? offset : 0)
            if !showsAll, !indices(of: flock).isEmpty { position = clamp(position) }
        }
        if store.tabs.isEmpty {
            dismiss()
        } else if isOpen, indices(of: flock).isEmpty {
            showAll(layout)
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
        showsAll = false
        isAllVisible = false
        isPastStack = false
        hero = nil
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
