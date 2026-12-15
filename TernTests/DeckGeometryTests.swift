import SwiftUI
import Testing
@testable import Tern

@MainActor
struct DeckGeometryTests {
    private let phone = DeckGeometry(layout: WindowLayout(
        size: CGSize(width: 402, height: 874), insets: EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)))
    private let foldedDuo = DeckGeometry(layout: WindowLayout(
        size: CGSize(width: 466, height: 678), insets: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 84), rail: .trailing))

    private let openDuo = DeckGeometry(layout: WindowLayout(size: CGSize(width: 951, height: 669), insets: EdgeInsets(top: 24, leading: 0, bottom: 20, trailing: 0)))
    private let iPad = DeckGeometry(layout: WindowLayout(size: CGSize(width: 1032, height: 1376), insets: EdgeInsets(top: 24, leading: 0, bottom: 20, trailing: 0)))
    private var everyScreen: [DeckGeometry] { [phone, foldedDuo, openDuo, iPad] }

    @Test func pageFillsTheWindowUntilLifted() {
        for geometry in [phone, foldedDuo] {
            #expect(geometry.frame(distance: 0, lift: 0) == geometry.layout.pageFrame)
        }
    }

    @Test func neighborsWaitJustOffScreen() {
        #expect(phone.frame(distance: 1, lift: 0).minX >= 402)
        #expect(phone.frame(distance: -1, lift: 0).maxX <= 0)
        #expect(foldedDuo.frame(distance: 1, lift: 0).minX >= 382)
        #expect(foldedDuo.frame(distance: -1, lift: 0).maxX <= 0)
    }

    @Test func cardsStayClearOfTheClockAndControls() {
        for geometry in everyScreen {
            let card = geometry.frame(distance: 0, lift: 1)
            #expect(card.minY - DeckGeometry.headerHeight >= geometry.layout.insets.top)
            #expect(card.maxY <= geometry.layout.size.height - geometry.controlsHeight)
        }
    }

    @Test func stackRunsSidewaysOnEveryScreen() {
        for geometry in everyScreen {
            let cards = (-3...1).map { geometry.frame(distance: CGFloat($0), lift: 1) }
            #expect(cards.map(\.minX) == cards.map(\.minX).sorted())
            #expect(cards.allSatisfy { abs($0.midY - cards[0].midY) < 0.5 && $0.minX >= geometry.layout.pageFrame.minX })
        }
    }
}
