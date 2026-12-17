import Foundation
import SwiftData
import Testing
@testable import Tern

@MainActor
struct InteractionTests {
    private let container = Storage.container(inMemory: true)
    private let settings = AppSettings(defaults: UserDefaults(suiteName: UUID().uuidString)!)
    private var store: TabStore { TabStore(context: container.mainContext, settings: settings) }
    private func link(_ i: Int) -> URL { URL(string: "https://example.org/article/\(i)")! }

    @Test func importsOnlyExplicitWebLinks() {
        let links = TabTransfer.links(in: """
        Pages I saved
        • Example https://example.org/article/1
        [Other](https://example.org/article/2)
        ftp://example.org www.example.com https://name:pass@example.org/
        """)
        #expect(links == [link(1), link(2)])
    }

    @Test func importPreservesSelectionAndAvoidsLoadingEveryPage() {
        let tabs = store
        let original = tabs.open(link(0))
        #expect(tabs.importTabs((0...20).map(link) + [link(3)]) == 20)
        #expect(tabs.selected === original)
        #expect(tabs.tabs.filter { $0.page != nil }.count == 1)
        #expect(tabs.importTabs([link(2)]) == 0)
        #expect(store.tabs.count == 21)
    }

    @Test func privateTabsDoNotAffectExportOrImport() {
        let tabs = store
        tabs.open(link(2), isPrivate: true)
        #expect(TabTransfer.export(tabs.tabs).isEmpty)
        #expect(tabs.importTabs([link(2), link(3)]) == 2)
        #expect(TabTransfer.links(in: TabTransfer.export(tabs.tabs)) == [link(2), link(3)])
    }

    @Test func searchSeparatesPrivateAndNormalTabs() {
        let tabs = store
        let one = tabs.open(link(1))
        let two = tabs.open(link(2), isPrivate: true)
        tabs.open(link(3))
        tabs.recordVisit(to: link(1), title: "One")
        tabs.recordVisit(to: link(4), title: "Four")
        #expect(Suggestions.local(for: "example", store: tabs, isPrivate: true).map(\.action) == [.switchTo(two.id)])
        #expect(Suggestions.local(for: "example", store: tabs).map(\.action) == [.switchTo(one.id), .open(link(4))])
        #expect(Suggestions.recent(store: tabs).contains { $0.action == .switchTo(one.id) })
    }

    @Test func findsSavedLinksWithoutTitles() {
        let tabs = store
        tabs.saveForLater(link(2))
        #expect(Suggestions.local(for: "article", store: tabs).first?.title == "example.org")
        #expect(Suggestions.local(for: "article", store: tabs, isPrivate: true).isEmpty)
    }

    @Test func quickPinchWaitsForTheFoldedView() async throws {
        let fold = PageFold()
        let tab = Tab(url: link(1))
        fold.follow(.init(scale: 0.85, velocity: -1, isEnded: false), on: tab)
        fold.follow(.init(scale: 0.68, velocity: -2, isEnded: true), on: tab)
        #expect(fold.isOpen)
        for _ in 0..<20 where fold.image == nil { await Task.yield() }
        try #require(fold.image != nil)
        fold.unfoldCard()
        #expect(fold.fold == 2)
        fold.reset()
        #expect(!fold.isShowing)
    }

    @Test func followingUpOnAnAnswerKeepsItToComeBackTo() {
        let state = BrowserState(store: store)
        let page = URL(string: "about:blank")!
        state.browse(for: "brownie recipes", searchURL: page)
        let first = state.browse
        #expect(!state.canGoBackToBrowse)
        state.browseDeeper(for: "fudgy brownies", searchURL: page)
        #expect(state.browse?.query == "fudgy brownies")
        state.goBackToBrowse()
        #expect(state.browse === first)
        #expect(!state.canGoBackToBrowse)
        state.browseDeeper(for: "cakey brownies", searchURL: page)
        state.forgetBrowse()
        #expect(state.browse == nil && !state.canGoBackToBrowse)
    }

    @Test func closeAllCanBeUndoneFromSearch() {
        let tabs = store
        let state = BrowserState(store: tabs)
        let first = tabs.open(link(1))
        tabs.open(link(2))
        tabs.select(first, settles: false)
        state.deck.close(tabs.tabs)
        state.openSearch()
        state.undoClose()
        #expect(!state.isPanelOpen)
        #expect(tabs.selected === first)
        #expect(tabs.tabs.count == 2)
    }

    @Test func pinchThresholdsAndCancellation() {
        typealias Pinch = PageController.Pinch
        #expect(Pinch(scale: 0.74, velocity: 0, isEnded: true).commits)
        #expect(Pinch(scale: 0.88, velocity: -2, isEnded: true).commits)
        #expect(!Pinch(scale: 0.88, velocity: -0.2, isEnded: true).commits)
        #expect(!Pinch(scale: 1, velocity: 0, isEnded: true).commits)
        #expect(Pinch(scale: 1.2, velocity: 0, isEnded: false).progress == 0)
    }

    @Test func privateSummariesStayOnDevice() {
        #expect(LanguageEngine.available(isPrivate: true).allSatisfy { $0 == .onDevice })
    }

    @Test(arguments: [2.0, -11, 42]) func birdAlwaysEndsUpright(speed: Double) {
        var spin = TernSpin(speed: speed)
        var highest = 0.0, time = 0.0
        while !spin.isAtRest, time < 30 {
            spin.step(1.0 / 120)
            highest = max(highest, abs(spin.angle))
            time += 1.0 / 120
        }
        #expect(time < 30)
        #expect(abs(spin.angle.remainder(dividingBy: 2 * .pi)) < 0.01)
        // A nudge only swings it. A tap takes it all the way around.
        #expect((highest > 2 * .pi) == (abs(speed) > 10))
    }

    @Test func buildsOnlyCardsNearTheStacksPath() {
        let tabs = store
        tabs.open(link(0))
        tabs.importTabs((1...40).map(link))
        let deck = BrowserState(store: tabs).deck
        deck.beginDrag(isLifting: true)
        #expect(deck.drawn.contains(40))
        #expect(deck.drawn.count < 10)
        // Every card it passes on the way has to be there.
        deck.settleStack(at: 25)
        #expect(deck.drawn.contains(40) && deck.drawn.contains(25))
        #expect(!deck.drawn.contains(10))
    }
}
