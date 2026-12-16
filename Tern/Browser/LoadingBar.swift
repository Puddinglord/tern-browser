import SwiftUI

/// Light running along the top of the toolbar while a page loads. The line stays thin and everything around it is glow,
/// so it's lively without covering the page: colors flow through it, its tip throws sparks, and it flashes when the page
/// lands. When the page goes quiet a comet flies the full width, so a slow site never looks like a frozen app.
struct LoadingBar: View {
    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state
    @Environment(AppSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far the glow reaches above the line, over the page, and below it.
    static let above: CGFloat = 14, below: CGFloat = 20

    var body: some View {
        let tab = store.selected
        LoadingLight(progress: tab?.page?.progress ?? 0, isLoading: tab?.page?.isLoading == true,
                     isPrivate: tab?.isPrivate == true, accent: UIColor(settings.accent.color), reduceMotion: reduceMotion)
            // Another tab's progress belongs to another page, so it doesn't carry over.
            .id(tab?.id)
            .frame(height: Self.above + Self.below)
            .offset(y: -Self.above)
            .opacity(state.deck.isOpen ? 0 : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Core Animation draws this outside the app, so it stays smooth while a heavy page keeps the app busy.
private struct LoadingLight: UIViewRepresentable {
    let progress: Double
    let isLoading: Bool
    let isPrivate: Bool
    let accent: UIColor
    let reduceMotion: Bool

    func makeUIView(context: Context) -> LoadingLightView { LoadingLightView() }

    func updateUIView(_ view: LoadingLightView, context: Context) {
        view.isPrivate = isPrivate
        view.accent = accent
        view.reduceMotion = reduceMotion
        view.update(progress: progress, isLoading: isLoading)
    }
}

final class LoadingLightView: UIView {
    var isPrivate = false { didSet { if isPrivate != oldValue { applyColors() } } }
    var accent = UIColor.tintColor { didSet { if accent != oldValue { applyColors() } } }
    var reduceMotion = false { didSet { if reduceMotion != oldValue, isLoading { startMoving() } } }

    /// How long a page can go without progress before the comet appears.
    private static let patience = Duration.milliseconds(600)
    private static let lineHeight: CGFloat = 3
    private static let tail: CGFloat = 150
    private static let easeOut = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)

    private let light = CALayer()
    /// The colors. Twice as wide as the bar and repeating, so they can slide forever without a seam.
    private let flow = CAGradientLayer()
    /// Bright at the line, with a soft glow on both sides.
    private let glow = CAGradientLayer()
    private let colors = CALayer()
    private let loaded = CALayer()
    /// Uncovers the loaded part and fades its end into the tip.
    private let edge = CAGradientLayer()
    private let tip = CALayer()
    private let tipHalo = CAGradientLayer()
    private let tipCore = CALayer()
    private let sparks = CAEmitterLayer()
    /// Flies the full width while the page is stuck.
    private let comet = CALayer()
    private let cometTail = CAGradientLayer()
    private let cometHalo = CAGradientLayer()
    /// Lights up the whole line as the page lands.
    private let flash = CAGradientLayer()
    private let flashGlow = CAGradientLayer()

    private var isLoading = false
    private var progress = 0.0
    private var waiting: Task<Void, Never>?

    private var lineY: CGFloat { LoadingBar.above + Self.lineHeight / 2 }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        for gradient in [flow, edge, cometTail, flash] {
            gradient.startPoint = CGPoint(x: 0, y: 0.5)
            gradient.endPoint = CGPoint(x: 1, y: 0.5)
        }
        for halo in [tipHalo, cometHalo] {
            halo.type = .radial
            halo.startPoint = CGPoint(x: 0.5, y: 0.5)
            halo.endPoint = CGPoint(x: 1, y: 1)
        }
        for mask in [glow, flashGlow] { mask.colors = [0, 0.14, 0.42, 1, 1, 0.5, 0.16, 0].map { UIColor(white: 0, alpha: $0).cgColor } }
        edge.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
        edge.anchorPoint = CGPoint(x: 1, y: 0)
        tipCore.backgroundColor = UIColor.white.cgColor
        tipCore.cornerRadius = Self.lineHeight / 2
        sparks.emitterShape = .point
        sparks.birthRate = 0

        layer.addSublayer(light)
        light.opacity = 0
        light.addSublayer(loaded)
        loaded.mask = edge
        loaded.addSublayer(colors)
        colors.mask = glow
        colors.addSublayer(flow)
        light.addSublayer(comet)
        comet.opacity = 0
        comet.addSublayer(cometTail)
        comet.addSublayer(cometHalo)
        light.addSublayer(tip)
        tip.addSublayer(sparks)
        tip.addSublayer(tipHalo)
        tip.addSublayer(tipCore)
        layer.addSublayer(flash)
        flash.opacity = 0
        flash.mask = flashGlow
        applyColors()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: Self, _) in view.applyColors() }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) isn't used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard light.bounds.size != bounds.size else { return }
        withoutAnimation {
            let width = bounds.width, height = bounds.height
            light.frame = bounds
            loaded.frame = bounds
            colors.frame = bounds
            // The glow belongs to the whole bar, so it masks a layer that holds still while the colors slide.
            glow.frame = bounds
            flash.frame = bounds
            flashGlow.frame = bounds
            let top = LoadingBar.above / height, bottom = (LoadingBar.above + Self.lineHeight) / height
            let stops = [0, top * 0.55, top - 0.005, top, bottom, bottom + 0.005, bottom + (1 - bottom) * 0.45, 1].map { NSNumber(value: $0) }
            glow.locations = stops
            flashGlow.locations = stops
            flow.frame = CGRect(x: 0, y: 0, width: width * 2, height: height)
            edge.bounds = CGRect(x: 0, y: 0, width: width + 40, height: height)
            edge.locations = [0, NSNumber(value: 1 - 26 / (width + 40)), 1]
            tip.bounds = .zero
            tipHalo.frame = CGRect(x: -26, y: -13, width: 46, height: 26)
            tipCore.frame = CGRect(x: -13, y: -Self.lineHeight / 2, width: 15, height: Self.lineHeight)
            comet.position = CGPoint(x: -Self.tail, y: lineY)
            cometTail.frame = CGRect(x: -Self.tail, y: -Self.lineHeight / 2, width: Self.tail, height: Self.lineHeight)
            cometTail.cornerRadius = Self.lineHeight / 2
            cometHalo.frame = CGRect(x: -34, y: -12, width: 46, height: 24)
        }
        place(at: progress)
        if isLoading { startMoving() }
    }

    func update(progress: Double, isLoading: Bool) {
        if isLoading != self.isLoading {
            self.isLoading = isLoading
            if isLoading { begin() } else { finish() }
        }
        guard isLoading else { return }
        // WebKit counts back down when a page redirects. The bar only moves forward.
        let next = min(max(progress, 0.08, self.progress), 1)
        guard next > self.progress else { return }
        if next - self.progress > 0.06 { flare() }
        self.progress = next
        showComet(false)
        move(to: next, duration: 0.5)
        waitForProgress()
    }

    // MARK: Stages

    private func begin() {
        progress = 0
        place(at: 0)
        fade(light, to: 1, duration: 0.12)
        startMoving()
    }

    private func finish() {
        waiting?.cancel()
        showComet(false)
        progress = 1
        sparks.birthRate = 0
        move(to: 1.04, duration: 0.24)
        fade(light, to: 0, duration: 0.3, delay: 0.2)
        if !reduceMotion { flashLine() }
        // Nothing should keep moving behind an invisible bar.
        waiting = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { self?.stopMoving() }
        }
    }

    private func waitForProgress() {
        waiting?.cancel()
        waiting = Task { [weak self] in
            try? await Task.sleep(for: Self.patience)
            guard !Task.isCancelled, let self, self.isLoading else { return }
            self.showComet(true)
            // Creeps ahead while it waits, slower and slower, and leaves room for real progress.
            self.move(to: self.progress + (1 - self.progress) * 0.3, duration: 12)
        }
    }

    // MARK: Drawing

    private func applyColors() {
        func color(_ hex: Int) -> UIColor {
            UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        // Electric, with the person's own accent among them. Private pages stay in the violets.
        let palette = isPrivate ? [color(0x5B4BFF), color(0x7A5CFF), color(0xB45CFF), color(0xF04FD8)]
            : Self.inHueOrder([accent.resolvedColor(with: traitCollection).vivid, color(0x16C8FF), color(0x8A5CFF), color(0xFF4D9D), color(0xFF9A3C)])
        let line = palette.map(\.cgColor)
        let bright = isPrivate ? palette[2] : color(0x16C8FF), warm = isPrivate ? palette[3] : color(0xFF4D9D)
        withoutAnimation {
            // There and back again, since blending the last color into the first would pass through brown.
            let wave = line + line.dropFirst().dropLast().reversed()
            flow.colors = wave + wave + wave.prefix(1)
            flash.colors = line
            tipHalo.colors = [bright.withAlphaComponent(0.95), bright.withAlphaComponent(0.35), bright.withAlphaComponent(0)].map(\.cgColor)
            tipHalo.locations = [0, 0.35, 0.72]
            cometHalo.colors = [warm.withAlphaComponent(0.8), warm.withAlphaComponent(0.25), warm.withAlphaComponent(0)].map(\.cgColor)
            cometHalo.locations = [0, 0.35, 0.72]
            cometTail.colors = [bright.withAlphaComponent(0), bright, warm, .white].map(\.cgColor)
            cometTail.locations = [0, 0.45, 0.86, 1]
        }
        sparks.emitterCells = [bright, warm, palette[palette.count - 1]].map { color in
            let cell = CAEmitterCell()
            cell.contents = Self.spark
            cell.contentsScale = 3
            cell.color = color.cgColor
            cell.birthRate = 11
            cell.lifetime = 0.5
            cell.lifetimeRange = 0.25
            // Backwards and a little up or down, like a sparkler being carried along.
            cell.emissionLongitude = .pi
            cell.emissionRange = .pi * 0.75
            cell.velocity = 38
            cell.velocityRange = 26
            cell.yAcceleration = 26
            cell.scale = 0.42
            cell.scaleRange = 0.24
            cell.scaleSpeed = -0.55
            cell.alphaSpeed = -1.5
            return cell
        }
    }

    /// Neighbors on the color wheel, from cyan through violet and pink to orange, blend without turning gray.
    private static func inHueOrder(_ colors: [UIColor]) -> [UIColor] {
        func place(_ color: UIColor) -> CGFloat {
            var hue: CGFloat = 0
            color.getHue(&hue, saturation: nil, brightness: nil, alpha: nil)
            return (hue + 0.55).truncatingRemainder(dividingBy: 1)
        }
        return colors.sorted { place($0) < place($1) }
    }

    private static let spark: CGImage? = {
        let size = CGSize(width: 7, height: 7)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.cgContext.fillEllipse(in: CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5))
        }.cgImage
    }()

    private func startMoving() {
        stopMoving()
        guard bounds.width > 0 else { return }
        guard !reduceMotion else {
            // A slow pulse says the same without anything traveling.
            let pulse = CABasicAnimation(keyPath: "opacity")
            (pulse.fromValue, pulse.toValue) = (1, 0.55)
            pulse.autoreverses = true
            loop(pulse, duration: 0.9, on: loaded)
            return
        }
        let slide = CABasicAnimation(keyPath: "transform.translation.x")
        (slide.fromValue, slide.toValue) = (-bounds.width, 0)
        loop(slide, duration: 1.7, on: flow)

        let fly = CABasicAnimation(keyPath: "position.x")
        (fly.fromValue, fly.toValue) = (-20, bounds.width + Self.tail + 20)
        fly.timingFunction = CAMediaTimingFunction(controlPoints: 0.45, 0.05, 0.55, 0.95)
        loop(fly, duration: 1.2, on: comet)

        let shimmer = CABasicAnimation(keyPath: "opacity")
        (shimmer.fromValue, shimmer.toValue) = (1, 0.7)
        shimmer.autoreverses = true
        loop(shimmer, duration: 0.32, on: tipHalo)

        // Starts the sparks now. Without this the layer catches up on all the ones it thinks it missed.
        sparks.beginTime = sparks.convertTime(CACurrentMediaTime(), from: nil)
        sparks.birthRate = 1
    }

    private func stopMoving() {
        [loaded, flow, comet, tipHalo].forEach { $0.removeAnimation(forKey: "loop") }
        sparks.birthRate = 0
    }

    private func loop(_ animation: CABasicAnimation, duration: CFTimeInterval, on layer: CALayer) {
        animation.duration = duration
        animation.repeatCount = .infinity
        // Otherwise it's gone after a trip to the Home Screen.
        animation.isRemovedOnCompletion = false
        layer.add(animation, forKey: "loop")
    }

    private func showComet(_ isOn: Bool) { fade(comet, to: isOn && !reduceMotion ? 1 : 0, duration: 0.25) }

    /// The tip swells for a moment when a good part of the page arrives.
    private func flare() {
        guard !reduceMotion else { return }
        let swell = CAKeyframeAnimation(keyPath: "transform.scale")
        swell.values = [1, 1.55, 1]
        swell.keyTimes = [0, 0.3, 1]
        swell.duration = 0.45
        tipHalo.add(swell, forKey: "flare")
    }

    private func flashLine() {
        let start = flash.convertTime(CACurrentMediaTime(), from: nil) + 0.1
        let shine = CAKeyframeAnimation(keyPath: "opacity")
        shine.values = [0, 1, 0]
        shine.keyTimes = [0, 0.28, 1]
        shine.duration = 0.55
        shine.beginTime = start
        flash.add(shine, forKey: "flash")
    }

    private func place(at progress: Double) {
        [edge, tip].forEach { $0.removeAnimation(forKey: "progress") }
        withoutAnimation { setTip(progress) }
    }

    /// Picks up from wherever the bar is on screen.
    private func move(to progress: Double, duration: CFTimeInterval) {
        let starts = [edge, tip].map { ($0, $0.presentation()?.position.x ?? $0.position.x) }
        withoutAnimation { setTip(progress) }
        for (layer, start) in starts {
            let animation = CABasicAnimation(keyPath: "position.x")
            animation.fromValue = start
            animation.duration = duration
            animation.timingFunction = Self.easeOut
            layer.add(animation, forKey: "progress")
        }
    }

    private func setTip(_ progress: Double) {
        let x = bounds.width * progress
        edge.position = CGPoint(x: x + 4, y: 0)
        tip.position = CGPoint(x: x, y: lineY)
    }

    private func fade(_ layer: CALayer, to value: Float, duration: CFTimeInterval, delay: CFTimeInterval = 0) {
        guard layer.opacity != value else { return }
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = layer.presentation()?.opacity ?? layer.opacity
        animation.duration = duration
        animation.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + delay
        animation.fillMode = .backwards
        withoutAnimation { layer.opacity = value }
        layer.add(animation, forKey: "fade")
    }

    private func withoutAnimation(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}

private extension UIColor {
    /// The same hue, bright enough to pass for light.
    var vivid: UIColor {
        var (hue, saturation, brightness): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
        getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: nil)
        return UIColor(hue: hue, saturation: min(max(saturation, 0.6), 0.85), brightness: 1, alpha: 1)
    }
}
