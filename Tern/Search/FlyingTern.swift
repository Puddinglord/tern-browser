import SwiftUI

/// Tern's bird over a low sun. Drag around it and let go to spin it, tap it for a loop, or pull it about.
struct FlyingTern: UIViewRepresentable {
    /// Width over height of the artwork.
    static let ratio: CGFloat = 320 / 208

    /// True once it has the screen to itself. It swings a little on arrival, to show that it moves.
    let isResting: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeUIView(context: Context) -> FlyingTernView { FlyingTernView() }

    func updateUIView(_ view: FlyingTernView, context: Context) {
        view.isStill = reduceMotion
        view.isResting = isResting
    }
}

/// How the bird turns: a weight on a wheel. It swings upright when slow and goes over the top when fast.
nonisolated struct TernSpin {
    /// Clockwise from upright, in radians.
    var angle: Double = 0
    /// Radians a second.
    var speed: Double = 0

    static let topSpeed: Double = 42
    private static let pull: Double = 12

    /// 0 at rest, 1 at a good spin.
    var rush: Double { min(abs(speed) / 24, 1) }
    var isAtRest: Bool { abs(speed) < 0.02 && abs(sin(angle / 2)) < 0.002 }

    mutating func step(_ time: Double, damped: Bool = false) {
        // Small steps keep fast spins steady when a frame runs late.
        let steps = max(Int((time / 0.004).rounded(.up)), 1), slice = time / Double(steps)
        for _ in 0..<steps {
            // Loses little while it's quick, and settles without swinging on for long.
            let drag = damped ? 8 : 0.4 + 2.2 * exp(-abs(speed) / 4)
            speed += (-Self.pull * sin(angle) - drag * speed) * slice
            speed = min(max(speed, -Self.topSpeed), Self.topSpeed)
            angle += speed * slice
        }
    }
}

final class FlyingTernView: UIView {
    var isStill = false { didSet { if isStill != oldValue { updateIdle() } } }
    var isResting = false {
        didSet {
            guard isResting, !oldValue, !isStill else { return }
            spin.speed += 2.2
            start()
        }
    }

    // Places in the artwork, as fractions of its size.
    private static let birdCenter = CGPoint(x: 156.0 / 320, y: 84.0 / 208)
    private static let sunCenter = CGPoint(x: 191.0 / 320, y: 81.0 / 208)
    private static let shoulder = CGPoint(x: 170.0 / 320, y: 74.0 / 208)

    private let scene = UIView()
    private let glow = CAGradientLayer()
    private let sun = UIImageView(image: UIImage(named: "FlightSun"))
    private let sea = UIImageView(image: UIImage(named: "FlightSea"))
    private let bird = UIView()
    private let farWing = UIImageView(image: UIImage(named: "FlightFarWing"))
    private let wing = UIImageView(image: UIImage(named: "FlightWing"))
    private let body = UIImageView(image: UIImage(named: "FlightBody"))

    private var spin = TernSpin()
    private var flap: Double = 0
    /// How far it's been pulled from its place, and how fast it's going.
    private var offset = CGVector.zero, drift = CGVector.zero
    private var link: CADisplayLink?
    private var lastFrame: CFTimeInterval = 0

    private var isHeld = false
    private var lastTouch = CGPoint.zero
    private var ticks = 0
    private var lastTick: CFTimeInterval = 0
    private let tickFeedback = UISelectionFeedbackGenerator()
    private let tapFeedback = UIImpactFeedbackGenerator(style: .soft)

    init() {
        super.init(frame: .zero)
        isOpaque = false
        glow.type = .radial
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        glow.colors = [0.75, 0.28, 0].map { UIColor(red: 1, green: 0.72, blue: 0.42, alpha: $0).cgColor }
        glow.opacity = 0
        addSubview(scene)
        scene.layer.addSublayer(glow)
        [sun, sea, bird].forEach(scene.addSubview)
        [farWing, wing, body].forEach(bird.addSubview)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(dragged))
        pan.maximumNumberOfTouches = 1
        addGestureRecognizer(pan)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard scene.bounds.size != bounds.size else { return }
        scene.frame = bounds
        place(bird, around: Self.birdCenter)
        place(sun, around: Self.sunCenter)
        place(sea, around: CGPoint(x: 0.5, y: 0.5))
        for part in [farWing, wing] { place(part, around: Self.shoulder) }
        place(body, around: CGPoint(x: 0.5, y: 0.5))
        let side = bounds.width * 0.9
        glow.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        glow.position = CGPoint(x: bounds.width * Self.sunCenter.x, y: bounds.height * Self.sunCenter.y)
        draw()
    }

    /// Every part fills the canvas and turns around its own point on it.
    private func place(_ part: UIView, around anchor: CGPoint) {
        part.layer.anchorPoint = anchor
        part.bounds = CGRect(origin: .zero, size: bounds.size)
        part.center = CGPoint(x: bounds.width * anchor.x, y: bounds.height * anchor.y)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { stop() } else { updateIdle() }
    }

    /// A slow rise and fall that costs the app nothing.
    private func updateIdle() {
        scene.layer.removeAnimation(forKey: "idle")
        guard window != nil, !isStill else { return }
        let idle = CABasicAnimation(keyPath: "transform.translation.y")
        idle.fromValue = -3
        idle.toValue = 3
        idle.duration = 2.2
        idle.autoreverses = true
        idle.repeatCount = .infinity
        idle.isRemovedOnCompletion = false
        idle.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        scene.layer.add(idle, forKey: "idle")
    }

    // MARK: Touch

    private var home: CGPoint { CGPoint(x: bounds.width * Self.birdCenter.x, y: bounds.height * Self.birdCenter.y) }

    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        guard !isStill else { return }
        tapFeedback.impactOccurred()
        // Enough for one loop. Tapping again before it lands makes it faster.
        spin.speed += (tap.location(in: self).x < home.x ? -1 : 1) * 11
        start()
    }

    @objc private func dragged(_ pan: UIPanGestureRecognizer) {
        let touch = pan.location(in: self)
        switch pan.state {
        case .began:
            isHeld = true
            lastTouch = touch
            spin.speed = 0
            drift = .zero
            tickFeedback.prepare()
            start()
        case .changed:
            spin.angle += turn(from: lastTouch, to: touch)
            lastTouch = touch
            let pull = pan.translation(in: self), length = hypot(pull.x, pull.y)
            // Gives less the further it's pulled.
            let give = 46 / (length + 120)
            offset = CGVector(dx: pull.x * give, dy: pull.y * give)
            tick()
        case .ended, .cancelled, .failed:
            isHeld = false
            let speed = pan.velocity(in: self)
            let arm = CGVector(dx: touch.x - home.x, dy: touch.y - home.y)
            let reach = max(hypot(arm.dx, arm.dy), 46)
            // A straight swipe ends far from the middle, where it would hardly turn a real wheel. This one is light.
            let thrown = 1.3 * (arm.dx * speed.y - arm.dy * speed.x) / (reach * min(reach, 90))
            spin.speed = isStill ? 0 : min(max(thrown, -TernSpin.topSpeed), TernSpin.topSpeed)
        default: break
        }
    }

    /// How far a finger went around the bird. Counts for less near the middle, where a small move is a big angle.
    private func turn(from old: CGPoint, to new: CGPoint) -> Double {
        let a = CGVector(dx: old.x - home.x, dy: old.y - home.y), b = CGVector(dx: new.x - home.x, dy: new.y - home.y)
        let angle = atan2(a.dx * b.dy - a.dy * b.dx, a.dx * b.dx + a.dy * b.dy)
        return angle * min(min(hypot(a.dx, a.dy), hypot(b.dx, b.dy)) / 46, 1)
    }

    // MARK: Motion

    private func start() {
        guard link == nil, window != nil else { return }
        lastFrame = 0
        let link = CADisplayLink(target: self, selector: #selector(frame(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    private func stop() {
        link?.invalidate()
        link = nil
        isHeld = false
    }

    @objc private func frame(_ link: CADisplayLink) {
        let time = lastFrame == 0 ? 1.0 / 120 : min(link.timestamp - lastFrame, 1.0 / 20)
        lastFrame = link.timestamp
        if !isHeld {
            spin.step(time, damped: isStill)
            // Springs back to its place.
            drift.dx += (-190 * offset.dx - 15 * drift.dx) * time
            drift.dy += (-190 * offset.dy - 15 * drift.dy) * time
            offset.dx += drift.dx * time
            offset.dy += drift.dy * time
            tick()
        }
        flap += (9 + 16 * spin.rush) * time
        if !isHeld, spin.isAtRest, hypot(offset.dx, offset.dy) < 0.1, hypot(drift.dx, drift.dy) < 1 {
            spin = TernSpin()
            offset = .zero
            stop()
        }
        draw()
    }

    private func draw() {
        let rush = isStill ? 0 : spin.rush
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bird.transform = CGAffineTransform(translationX: offset.dx, y: offset.dy).rotated(by: spin.angle)
        // The wings beat harder the faster it goes, one just behind the other.
        let beat = { (phase: Double) in rush * (0.55 + 0.45 * sin(phase)) }
        wing.transform = CGAffineTransform(rotationAngle: -0.3 * beat(flap)).scaledBy(x: 1, y: 1 - 0.34 * beat(flap))
        farWing.transform = CGAffineTransform(rotationAngle: 0.3 * beat(flap - 0.7)).scaledBy(x: 1 - 0.3 * beat(flap - 0.7), y: 1)
        sun.transform = CGAffineTransform(scaleX: 1 + 0.1 * rush, y: 1 + 0.1 * rush)
        glow.opacity = Float(rush)
        CATransaction.commit()
    }

    /// A light tick for every sixth of a turn, like a wheel going round.
    private func tick() {
        let now = Int((spin.angle / (.pi / 3)).rounded(.down)), time = CACurrentMediaTime()
        guard now != ticks else { return }
        ticks = now
        guard time - lastTick > 0.045, isHeld || abs(spin.speed) > 2.5 else { return }
        lastTick = time
        tickFeedback.selectionChanged()
    }
}
