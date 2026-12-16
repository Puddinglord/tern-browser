import SwiftUI

/// Common timings for direct manipulation, control feedback and whole surfaces.
enum Motion {
    static let fade = Animation.easeOut(duration: 0.16)
    static let respond = Animation.snappy(duration: 0.18, extraBounce: 0.03)
    static let settle = Animation.spring(duration: 0.26, bounce: 0.05)
    static let release = Animation.spring(duration: 0.22, bounce: 0)

    static func panel(velocity: CGFloat = 0, closing: Bool = false) -> Animation {
        if UIAccessibility.isReduceMotionEnabled { return fade }
        return .interpolatingSpring(duration: closing ? 0.21 : 0.26, bounce: closing ? 0 : 0.04,
                                    initialVelocity: min(max(velocity, -8), 8))
    }
}

struct PressFeedback: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.965 : 1)
            .opacity(configuration.isPressed ? 0.72 : 1)
            .animation(reduceMotion ? Motion.fade : Motion.respond, value: configuration.isPressed)
    }
}
