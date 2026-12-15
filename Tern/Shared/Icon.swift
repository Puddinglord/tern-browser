import SwiftUI

/// Every icon in the app. Each case has a matching symbol in Assets.xcassets/Icons, named "tern.<case>".
enum Icon: String, CaseIterable {
    case mark
    case newTab, menu, search, voice, close, undo
    case back, forward, reload, share, find, copy, edit, paste, openElsewhere
    case favorite, favoriteFilled, reader, summarize, browseForMe
    case privateTab, shield, shieldOff, archive, settings, history, tabs, warning
    case translate, textSize, desktop

    var image: Image { Image("tern.\(rawValue)") }
}

extension Label where Title == Text, Icon == Image {
    init(_ title: LocalizedStringKey, icon: Tern.Icon) {
        self.init { Text(title) } icon: { icon.image }
    }
}
