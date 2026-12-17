import SwiftUI

/// Every icon in the app. Each case has a matching symbol in Assets.xcassets/Icons, named "tern.<case>".
enum Icon: String, CaseIterable {
    case mark
    case newTab, menu, search, voice, close, undo, trash
    case back, forward, reload, share, find, copy, edit, paste, openElsewhere
    case favorite, favoriteFilled, reader, summarize, browseForMe
    case privateTab, shield, shieldOff, archive, settings, history, tabs, warning
    case translate, display, textSize, zoomOut, desktop
    case readLater, darkPage, extensions

    var image: Image { Image("tern.\(rawValue)") }
}

extension ShapeStyle where Self == Color {
    /// Icons are thick, so they're a soft slate rather than black. With Increase Contrast on they match the text.
    static var icon: Color {
        // SwiftUI may ask for the color from another thread.
        Color(uiColor: UIColor { @Sendable traits in
            if traits.accessibilityContrast == .high { return .label }
            return traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.73, green: 0.77, blue: 0.81, alpha: 1) : UIColor(red: 0.35, green: 0.39, blue: 0.44, alpha: 1)
        })
    }
}

/// A row's icon and title. Icons share one width, so titles line up.
struct RowLabelStyle: LabelStyle {
    @ScaledMetric(relativeTo: .body) private var width = 28

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.icon.foregroundStyle(.icon).frame(width: width)
            configuration.title
        }
    }
}

extension View {
    /// Swipe to delete, as the red trash circle iOS uses, so it's plain that it removes something.
    func swipeToDelete(_ title: LocalizedStringKey = "Delete", _ action: @escaping () -> Void) -> some View {
        swipeActions {
            Button(role: .destructive, action: action) { Label(title, icon: .trash).labelStyle(.iconOnly) }
                // The window's accent color would win otherwise.
                .tint(.red)
        }
    }
}

extension Label where Title == Text, Icon == Image {
    init(_ title: LocalizedStringKey, icon: Tern.Icon) {
        self.init { Text(title) } icon: { icon.image }
    }
}
