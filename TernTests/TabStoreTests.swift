import Foundation
import SwiftData
import Testing
@testable import Tern

@MainActor
struct TabStoreTests {
    let container = Storage.container(inMemory: true)
    let settings = AppSettings(defaults: UserDefaults(suiteName: UUID().uuidString)!)

    private func makeStore(window: String = "main", open: Set<String> = []) -> TabStore {
        TabStore(context: container.mainContext, settings: settings, windowID: window, openWindowIDs: open)
    }

    private func url(_ name: String) -> URL { URL(string: "https://\(name).invalid/")! }

    private func names(_ store: TabStore) -> [String] { store.tabs.compactMap { $0.url?.host()?.replacing(".invalid", with: "") } }

    @Test func keepsTabsInOrderOfUse() {
        let store = makeStore()
        let first = store.open(url("a"))
        store.open(url("b"))
        store.open(url("c"))
        store.select(first)
        #expect(names(store) == ["b", "c", "a"])
        #expect(store.previous?.url == url("c"))
    }

    @Test func swipingHoldsTheOrderUntilThePageIsUsed() {
        let store = makeStore()
        ["a", "b", "c"].forEach { store.open(url($0)) }
        store.select(store.neighbor(-1)!, settles: false)
        store.select(store.neighbor(-1)!, settles: false)
        #expect(names(store) == ["a", "b", "c"])
        #expect(store.selected?.url == url("a"))
        store.settle()
        #expect(names(store) == ["b", "c", "a"])
    }

    @Test func flickingTogglesBetweenTwoTabs() {
        let store = makeStore()
        ["a", "b", "c"].forEach { store.open(url($0)) }
        store.selectPrevious()
        #expect(store.selected?.url == url("b"))
        store.selectPrevious()
        #expect(store.selected?.url == url("c"))
    }

    @Test func closingCanBeUndone() {
        let store = makeStore()
        ["a", "b"].forEach { store.open(url($0)) }
        store.close(store.tabs[0])
        #expect(names(store) == ["b"])
        store.undoClose()
        #expect(names(store) == ["a", "b"])
        store.tabs.forEach(store.close)
        #expect(store.selected == nil)
    }

    @Test func closingSeveralTabsIsUndoneTogether() {
        let store = makeStore()
        ["a", "b", "c", "d"].forEach { store.open(url($0)) }
        store.close([store.tabs[0], store.tabs[2], store.tabs[3]])
        #expect(names(store) == ["b"])
        #expect(store.selected?.url == url("b"))
        store.undoClose()
        #expect(names(store) == ["a", "b", "c", "d"])
        #expect(store.recentlyClosed.isEmpty)
    }

    @Test func linksFormFlocks() {
        let store = makeStore()
        store.open(url("a"))
        let opener = store.open(url("b"))
        opener.title = "Arctic tern - Wikipedia"
        store.openLink(url("c"), from: opener)
        #expect(store.groups.map(\.name) == ["Loose Tabs", "Arctic tern"])
        #expect(names(store) == ["a", "b", "c"])
        store.open(url("d"))
        #expect(names(store) == ["b", "c", "a", "d"])
        #expect(store.previous?.url == url("c"))
    }

    @Test func aFlockOfOneGoesLooseUnlessKept() {
        let store = makeStore()
        let opener = store.open(url("a"))
        store.openLink(url("b"), from: opener)
        store.close(store.tabs[1])
        #expect(store.groups.map(\.flock) .allSatisfy { $0 == nil })
        store.undoClose()
        #expect(store.groups.first?.flock != nil)
        store.rename(store.groups[0].flock!, to: "Birds")
        store.close(store.tabs[1])
        #expect(store.groups.map(\.name) == ["Birds"])
    }

    @Test func flocksSurviveARestart() {
        let store = makeStore()
        ["a", "b", "c"].forEach { store.open(url($0)) }
        store.makeFlock([store.tabs[0], store.tabs[2]], named: "Trip")
        let restored = makeStore()
        #expect(restored.groups.map(\.name) == ["Loose Tabs", "Trip"])
        #expect(restored.groups.last?.tabs.map(\.url) == [url("a"), url("c")])
    }

    @Test func namesFlocksAfterTheirTopic() {
        #expect(Flock.name(for: URL(string: "https://duckduckgo.com/?q=lisbon%20in+spring"), title: "x") == "Lisbon In Spring")
        #expect(Flock.name(for: url("a"), title: "Standing desks | The Shop") == "Standing desks")
        #expect(Flock.name(for: url("a"), title: "Home - Warhammer Community") == "Warhammer Community")
        #expect(Flock.name(for: url("a"), title: "Home") == "a.invalid")
        #expect(Flock.name(for: url("a"), title: "") == "a.invalid")
    }

    @Test func keepsFewWebViewsAlive() {
        let store = makeStore()
        (0..<10).forEach { store.open(url("\($0)")) }
        #expect(store.tabs.filter { $0.page != nil }.count == 4)
        #expect(store.selected?.page != nil)
    }

    @Test func restoresOpenTabsButNotPrivateOnes() {
        let store = makeStore()
        store.open(url("a"))
        store.open(url("secret"), isPrivate: true)
        store.open(url("b"))
        store.save()
        #expect(names(makeStore()) == ["a", "b"])
    }

    @Test func windowsKeepTheirOwnTabs() {
        let first = makeStore(window: "1", open: ["1", "2"])
        let second = makeStore(window: "2", open: ["1", "2"])
        first.open(url("a"))
        second.open(url("b"))
        first.save()
        second.save()
        #expect(names(makeStore(window: "1", open: ["1", "2"])) == ["a"])
        #expect(names(makeStore(window: "2", open: ["1", "2"])) == ["b"])
        // The second window was closed for good, so its tabs move over.
        #expect(Set(names(makeStore(window: "1", open: ["1"]))) == ["a", "b"])
    }

    @Test func archivesOldTabs() throws {
        let store = makeStore()
        store.open(url("old"))
        store.open(url("new"))
        store.tabs.first { $0.url == url("old") }?.lastActive = .now.addingTimeInterval(-3 * 24 * 3600)
        store.archiveOldTabs()
        #expect(names(store) == ["new"])
        #expect(try container.mainContext.fetch(FetchDescriptor<ArchivedTab>()).map(\.url) == [url("old")])
    }

    @Test(arguments: [
        (ArchiveDelay.twelveHours, 13.0, true), (.twelveHours, 11, false), (.oneDay, 25, true), (.oneDay, 23, false),
        (.oneWeek, 169, true), (.oneWeek, 167, false), (.never, 10_000, false),
    ])
    func followsArchiveDelay(delay: ArchiveDelay, hours: Double, expected: Bool) {
        #expect(delay.shouldArchive(lastActive: Date(timeIntervalSinceNow: -hours * 3600)) == expected)
    }

    @Test func countsRepeatVisits() throws {
        let store = makeStore()
        let page = URL(string: "https://example.com/")!
        store.recordVisit(to: page, title: "Example")
        store.recordVisit(to: page, title: "")
        let items = try container.mainContext.fetch(FetchDescriptor<HistoryItem>())
        #expect(items.count == 1)
        #expect(items.first?.visits == 2)
        #expect(items.first?.title == "Example")
        #expect(Suggestions.local(for: "exam", store: store).map(\.action) == [.open(page)])
    }
}
