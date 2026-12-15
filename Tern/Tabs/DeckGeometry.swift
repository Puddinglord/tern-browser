import SwiftUI

/// Where each page sits while swiping between tabs and lifting them into the stack.
///
/// The stack always runs sideways, on every screen. `distance` counts tabs from the middle of the stack,
/// negative for older ones. `lift` runs from 0, with the page filling the window, to 1, with the cards laid out.
struct DeckGeometry: Equatable {
    static let headerHeight: CGFloat = 44
    static let stripThickness: CGFloat = 44
    /// Room for the flock's name.
    static let titleHeight: CGFloat = 34

    let layout: WindowLayout

    private var page: CGRect { layout.pageFrame }

    /// The space under the cards for the flock's name and site icons, and for the toolbar where it's at the bottom.
    var controlsHeight: CGFloat {
        max(layout.insets.bottom - 6, 10) + Self.stripThickness + Self.titleHeight
            + (layout.rail == nil ? WindowLayout.barThickness + 12 : 0)
    }

    /// The part of the window that cards may fill, between the status bar and the controls.
    private var room: CGRect {
        let top = max(layout.insets.top, 12) + Self.headerHeight
        return CGRect(x: page.minX, y: top, width: page.width, height: max(page.height - top - controlsHeight - 12, 80))
    }

    var cardScale: CGFloat { min(room.height / page.height, layout.rail == nil ? 0.68 : 0.6) }
    var cardSize: CGSize { CGSize(width: page.width * cardScale, height: page.height * cardScale) }

    /// How far a finger moves to take the page all the way into its card, so the page's edge stays under it.
    var liftDistance: CGFloat { max(page.maxY - cardFrame(distance: 0).maxY, 120) }

    /// How far the open stack rests from its newest card toward the one before, so both are in easy reach.
    /// Beside the rail there's less room to the side.
    var restingOffset: CGFloat { layout.rail == nil ? 0.45 : 0.2 }

    /// How much of a card shows before the next one covers it.
    func visibleWidth(distance: CGFloat, lift: CGFloat) -> CGFloat {
        let card = frame(distance: distance, lift: lift)
        return min(frame(distance: distance + 1, lift: lift).minX - card.minX, card.width)
    }

    /// How much further pages slide than a finger on the toolbar. In iPhone Duo's rail, at the very edge
    /// of the screen, a thumb has little room to move sideways.
    var barReach: CGFloat { layout.rail == nil ? 1 : 2.6 }

    /// How far the cards move to pass one tab.
    func spacing(lift: CGFloat) -> CGFloat {
        let pages = page.width + 16
        let cards = cardSize.width * 0.9
        return pages + (cards - pages) * min(max(lift, 0), 1)
    }

    func frame(distance: CGFloat, lift: CGFloat) -> CGRect {
        let full = page.offsetBy(dx: distance * spacing(lift: 0), dy: 0)
        let card = cardFrame(distance: distance)
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * lift }
        return CGRect(x: mix(full.minX, card.minX), y: mix(full.minY, card.minY),
                      width: mix(full.width, card.width), height: mix(full.height, card.height))
    }

    /// Newer cards lie clear of the middle one. Older ones tuck behind it, closer and closer together.
    private func cardFrame(distance: CGFloat) -> CGRect {
        let lead = max(room.width - cardSize.width, 0) * 0.62
        let depth = max(-distance, 0)
        let scale = 1 - 0.05 * min(depth, 4)
        let edge = distance >= 0 ? lead + distance * (cardSize.width + 12) : lead - lead * 0.92 * (1 - pow(0.42, depth))
        let size = CGSize(width: cardSize.width * scale, height: cardSize.height * scale)
        return CGRect(x: page.minX + edge, y: room.midY - size.height / 2, width: size.width, height: size.height)
    }
}
