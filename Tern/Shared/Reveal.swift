import SwiftUI

/// Remembers where a view is, for UIKit work that starts from it. Asking only when it's needed is free,
/// while following a frame through SwiftUI would run on every step of an animation.
final class ViewAnchor {
    fileprivate weak var view: UIView?

    var window: UIWindow? { view?.window }
    /// In the window.
    var frame: CGRect? { view.flatMap { $0.window == nil ? nil : $0.convert($0.bounds, to: nil) } }
}

extension View {
    func anchored(by anchor: ViewAnchor?) -> some View {
        background { if let anchor { AnchorView(anchor: anchor).accessibilityHidden(true) } }
    }
}

private struct AnchorView: UIViewRepresentable {
    let anchor: ViewAnchor

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { anchor.view = view }
}

/// Changes how an area looks in a circle that spreads from a point, or draws back into it.
///
/// A picture of the old look lies on top of the new one and the circle is cut from it. Everything changes along the
/// same edge that way, text included, and Core Animation moves it without any help from the app.
enum Reveal {
    private static weak var current: UIView?

    /// - Parameter spreads: True when the new look grows out of the point. False when the old one shrinks back into it.
    static func run(in area: ViewAnchor, from origin: ViewAnchor, cornerRadius: CGFloat, glow: UIColor, spreads: Bool,
                    change: () -> Void) {
        guard let window = area.window, var frame = area.frame, let start = origin.frame else { return change() }
        // Down to the edge, past the safe area.
        frame.size.height = window.bounds.maxY - frame.minY
        guard frame.width > 0, frame.height > 0,
              let picture = window.resizableSnapshotView(from: frame, afterScreenUpdates: false, withCapInsets: .zero) else { return change() }
        // A second tap starts from a picture of the first one's circle, wherever it had got to.
        current?.removeFromSuperview()

        let cover = UIView(frame: frame)
        cover.isUserInteractionEnabled = false
        cover.clipsToBounds = true
        cover.layer.cornerRadius = cornerRadius
        cover.layer.cornerCurve = .continuous
        cover.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        picture.frame = cover.bounds
        cover.addSubview(picture)
        window.addSubview(cover)
        current = cover

        let center = CGPoint(x: start.midX - frame.minX, y: start.midY - frame.minY)
        let reach = hypot(max(center.x, frame.width - center.x), max(center.y, frame.height - center.y)) + 24
        func circle(_ radius: CGFloat) -> CGPath {
            CGPath(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2), transform: nil)
        }
        func hole(_ radius: CGFloat) -> CGPath {
            let path = CGMutablePath()
            path.addRect(cover.bounds.insetBy(dx: -1, dy: -1))
            path.addPath(circle(radius))
            return path
        }
        let (from, to) = spreads ? (CGFloat(1), reach) : (reach, CGFloat(1))

        let mask = CAShapeLayer()
        mask.frame = cover.bounds
        mask.fillRule = .evenOdd
        mask.path = spreads ? hole(to) : circle(to)
        picture.layer.mask = mask

        // Light on the moving edge.
        let edge = CAShapeLayer()
        edge.frame = cover.bounds
        edge.fillColor = nil
        edge.strokeColor = glow.cgColor
        edge.lineWidth = 2.5
        edge.shadowColor = glow.cgColor
        edge.shadowOpacity = 1
        edge.shadowRadius = 10
        edge.shadowOffset = .zero
        edge.path = circle(to)
        edge.opacity = 0
        cover.layer.addSublayer(edge)

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, change)

        let duration = spreads ? 0.65 : 0.45
        // Leaves the icon quickly and lands softly, or falls back in.
        let timing = spreads ? CAMediaTimingFunction(controlPoints: 0.3, 0.1, 0.2, 1) : CAMediaTimingFunction(controlPoints: 0.4, 0, 0.5, 1)
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak cover] in cover?.removeFromSuperview() }
        for (layer, start, end) in [(mask, spreads ? hole(from) : circle(from), mask.path), (edge, circle(from), edge.path)] {
            let move = CABasicAnimation(keyPath: "path")
            (move.fromValue, move.toValue) = (start, end)
            move.duration = duration
            move.timingFunction = timing
            layer.add(move, forKey: "move")
        }
        let shine = CAKeyframeAnimation(keyPath: "opacity")
        shine.values = [0.9, 0.7, 0]
        shine.keyTimes = [0, 0.4, 1]
        shine.duration = duration
        edge.add(shine, forKey: "shine")
        CATransaction.commit()
    }
}
