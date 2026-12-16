import Foundation
import SwiftUI
import Testing
@testable import Tern

struct WindowLayoutTests {
    private func layout(_ width: CGFloat, _ height: CGFloat, top: CGFloat = 0, leading: CGFloat = 0,
                        bottom: CGFloat = 0, trailing: CGFloat = 0, rail: HorizontalEdge? = nil) -> WindowLayout {
        WindowLayout(size: CGSize(width: width, height: height),
                     insets: EdgeInsets(top: top, leading: leading, bottom: bottom, trailing: trailing), rail: rail)
    }

    @Test func regularPhoneUsesTheBottom() {
        let phone = layout(402, 874, top: 62, bottom: 34)
        #expect(!phone.isWide)
        #expect(phone.pageFrame == CGRect(x: 0, y: 0, width: 402, height: 874))
        #expect(phone.barHeight > phone.insets.bottom + WindowLayout.barButtonHeight)
        #expect(phone.smallBarHeight > phone.insets.bottom && phone.smallBarHeight < phone.barHeight)
    }

    @Test func foldedDuoUsesTheRail() {
        let folded = layout(466, 678, trailing: 84, rail: .trailing)
        #expect(folded.pageFrame.width == 382)
        #expect(folded.barHeight == 0)
        #expect(!folded.isWide)
    }

    @Test func openDuoKeepsSearchOffTheFold() {
        var open = layout(951, 669, trailing: 84, rail: .trailing)
        open.fold = CGRect(x: 465, y: 0, width: 20, height: 669)
        #expect(open.isWide)
        #expect(open.pageFrame.maxX - open.searchWidth > 475)
    }

    @Test func turnedDuoIgnoresASidewaysFold() {
        var open = layout(669, 951, trailing: 84, rail: .trailing)
        open.fold = CGRect(x: 0, y: 465, width: 669, height: 20)
        #expect(open.searchWidth > 400)
    }

    @Test func onlyWideWindowsCountAsWide() {
        #expect(layout(1032, 1376, top: 32, bottom: 20).isWide)
        #expect(!layout(375, 1032, top: 32, bottom: 20).isWide)
    }
}

struct TextTests {
    @Test func splitsAtParagraphs() {
        #expect(TextChunker.split("aaaa\nbbbb\ncccc", limit: 9) == ["aaaa\nbbbb", "cccc"])
        #expect(TextChunker.split("short", limit: 100) == ["short"])
    }

    @Test func neverExceedsTheLimitOrLosesWords() {
        let text = (0..<400).map { "word\($0)" }.joined(separator: " ")
        let chunks = TextChunker.split(text, limit: 100)
        #expect(chunks.allSatisfy { $0.count <= 100 })
        #expect(chunks.joined(separator: " ").split(separator: " ") == text.split(separator: " "))
        #expect(TextChunker.split(String(repeating: "x", count: 250), limit: 100).map(\.count) == [100, 100, 50])
    }

    @Test func groupsArchiveByDay() {
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 9))!
        func group(_ day: Int, _ hour: Int = 23) -> ArchiveGroup {
            ArchiveGroup(date: calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!, now: now, calendar: calendar)
        }
        #expect(group(15, 1) == .today)
        #expect(group(14) == .yesterday)
        #expect(group(9) == .thisWeek)
        #expect(group(8) == .older)

        let dates = [15, 14, 14, 8, 3].map { calendar.date(from: DateComponents(year: 2026, month: 12, day: $0))! }
        let groups = ArchiveGroup.split(dates, by: { $0 }, now: now, calendar: calendar)
        #expect(groups.map(\.group) == [.today, .yesterday, .older])
        #expect(groups.map(\.items.count) == [1, 2, 2])
        #expect(ArchiveGroup.split([Date](), by: { $0 }).isEmpty)
    }
}
