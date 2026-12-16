import SwiftUI
import TipKit

/// One tip at a time, on a small card beside the toolbar. Tips as popovers would swallow the next
/// tap, so this leaves the rest of the screen usable and goes away by itself.
struct TipCard: View {
    @State private var tips = TipGroup(.firstAvailable) {
        SwipeBarTip()
        FlickBackTip()
        PinchTip()
    }

    var body: some View {
        if let tip = tips.currentTip {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    tip.title.font(.subheadline.weight(.semibold))
                    tip.message?.font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button { tip.invalidate(reason: .tipClosed) } label: {
                    Icon.close.image.font(.footnote).foregroundStyle(.secondary).frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close tip")
                .padding(-10)
            }
            .padding(16)
            .frame(maxWidth: 320)
            .readableGlass(in: .rect(cornerRadius: 24))
            .transition(.opacity)
            .task(id: tip.id) {
                try? await Task.sleep(for: .seconds(8))
                if !Task.isCancelled { tip.invalidate(reason: .displayCountExceeded) }
            }
        }
    }
}

struct SwipeBarTip: Tip {
    @Parameter static var tabCount: Int = 0

    var title: Text { Text("Swipe the bar to switch tabs") }
    var message: Text? { Text("Slide sideways to move through tabs. Pull up to see the stack.") }
    var rules: [Rule] { #Rule(Self.$tabCount) { $0 >= 3 } }
}

struct FlickBackTip: Tip {
    @Parameter static var hasSwitchedTabs: Bool = false

    var title: Text { Text("Flick to jump back") }
    var message: Text? { Text("Flick the tab button up to return to the last tab you used.") }
    var rules: [Rule] { #Rule(Self.$hasSwitchedTabs) { $0 } }
}

struct PinchTip: Tip {
    @Parameter static var isLongArticle: Bool = false

    var title: Text { Text("Pinch to summarize") }
    var message: Text? { Text("Pinch in on a long page for a short version.") }
    var rules: [Rule] { #Rule(Self.$isLongArticle) { $0 } }
}
