import SwiftData
import SwiftUI
import WebKit

/// Owns the open tabs of one window. `tabs` runs from least to most recently used, like the iPhone app switcher.
@Observable
final class TabStore {
    private(set) var tabs: [Tab] = []
    private(set) var selectedID: UUID?
    /// The last tabs closed together, with the positions they had.
    private(set) var recentlyClosed: [(tab: Tab, index: Int)] = []
    /// A short message for the person, such as why a link didn't open.
    var message: String?

    let settings: AppSettings
    @ObservationIgnored let context: ModelContext
    @ObservationIgnored let windowID: String
    @ObservationIgnored private var privateDataStore = WKWebsiteDataStore.nonPersistent()
    @ObservationIgnored private var undoTimeout: Task<Void, Never>?
    @ObservationIgnored private var closedSelection: UUID?
    @ObservationIgnored private var waitingSave: Task<Void, Never>?
    private let livePageLimit = 4

    /// - Parameter openWindowIDs: Every window the system knows about, including those not on screen.
    init(context: ModelContext, settings: AppSettings, windowID: String = "main", openWindowIDs: Set<String> = []) {
        self.context = context
        self.settings = settings
        self.windowID = windowID
        restore(openWindowIDs: openWindowIDs)
    }

    var selected: Tab? { tabs.first { $0.id == selectedID } }

    /// The tab used just before the current one.
    var previous: Tab? { tabs.filter { $0.id != selectedID }.max { $0.lastActive < $1.lastActive } }

    // MARK: Opening and selecting

    @discardableResult
    func open(_ url: URL, isPrivate: Bool = false, inBackground: Bool = false) -> Tab {
        let tab = Tab(url: url, isPrivate: isPrivate)
        if inBackground, let selectedIndex {
            tabs.insert(tab, at: selectedIndex)
            // Start loading now, so the page is ready when someone gets to it.
            makeLive(tab)
            trimLivePages()
            save()
        } else {
            settle()
            tabs.append(tab)
            select(tab)
        }
        return tab
    }

    /// Newest first in the export. Keep the current page and load the rest only when chosen.
    @discardableResult
    func importTabs(_ links: [URL]) -> Int {
        let incoming = TabTransfer.newLinks(links, among: tabs).reversed().map { Tab(url: $0) }
        guard let first = incoming.last else { return 0 }
        tabs.insert(contentsOf: incoming, at: selectedIndex ?? tabs.endIndex)
        if selectedID == nil { select(first) }
        save()
        return incoming.count
    }

    /// Opens a link from a page.
    func openLink(_ url: URL, from opener: Tab, inBackground: Bool = false) {
        open(url, isPrivate: opener.isPrivate, inBackground: inBackground)
    }

    /// Opens a tab for a web page that asked for a new window. WebKit loads it.
    func openWindow(with configuration: WKWebViewConfiguration, from opener: Tab) -> WKWebView {
        let tab = Tab(url: nil, isPrivate: opener.isPrivate)
        let page = PageController(tab: tab, store: self, configuration: configuration)
        tab.page = page
        settle()
        tabs.append(tab)
        select(tab)
        return page.webView
    }

    /// - Parameter settles: Pass false while swiping through tabs, so the order holds still
    ///   until the person starts using the page they stopped on.
    func select(_ tab: Tab, settles: Bool = true) {
        guard tabs.contains(where: { $0.id == tab.id }) else { return }
        selected?.lastActive = .now
        selectedID = tab.id
        tab.lastActive = .now
        if settles { settle() }
        makeLive(tab)
        trimLivePages()
        ExtensionStore.shared.sync(self)
        saveSoon()
    }

    /// Moves a tab, the current one unless another is given, to the most recent position.
    func settle(_ tab: Tab? = nil) {
        guard let index = tabs.firstIndex(where: { $0.id == tab?.id ?? selectedID }) else { return }
        if index != tabs.count - 1 { tabs.append(tabs.remove(at: index)) }
    }

    func neighbor(_ offset: Int) -> Tab? {
        guard let index = selectedIndex, tabs.indices.contains(index + offset) else { return nil }
        return tabs[index + offset]
    }

    func selectPrevious() {
        settle()
        if let previous { select(previous) }
    }

    var selectedIndex: Int? { tabs.firstIndex { $0.id == selectedID } }

    // MARK: Closing

    func close(_ tab: Tab) { close([tab]) }

    func close(_ closing: [Tab]) {
        let ids = Set(closing.map(\.id))
        let found = tabs.enumerated().filter { ids.contains($0.element.id) }.map { (tab: $0.element, index: $0.offset) }
        guard !found.isEmpty else { return }
        discardRecentlyClosed()
        tabs.removeAll { ids.contains($0.id) }
        found.forEach { tearDown($0.tab) }
        if found.contains(where: { $0.tab.isPrivate }) { resetPrivateDataIfUnused() }
        recentlyClosed = found
        closedSelection = selectedID
        // Closing the last card removes the stack. Its undo window must outlive that view.
        undoTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { withAnimation { self?.discardRecentlyClosed() } }
        }
        if let selectedID, ids.contains(selectedID) {
            self.selectedID = nil
            if let next = tabs.last { select(next) }
        }
        save()
    }

    func undoClose() {
        guard !recentlyClosed.isEmpty else { return }
        for (tab, index) in recentlyClosed { tabs.insert(tab, at: min(index, tabs.count)) }
        undoTimeout?.cancel()
        recentlyClosed = []
        if selectedID == nil, let next = tabs.first(where: { $0.id == closedSelection }) ?? tabs.last {
            select(next, settles: false)
        }
        save()
    }

    func discardRecentlyClosed() {
        guard !recentlyClosed.isEmpty else { return }
        undoTimeout?.cancel()
        recentlyClosed.forEach { Snapshots.shared.remove($0.tab.id) }
        recentlyClosed = []
    }

    /// Cookies and cache from private browsing last until the last private tab is gone.
    private func resetPrivateDataIfUnused() {
        if !tabs.contains(where: \.isPrivate) { privateDataStore = .nonPersistent() }
    }

    // MARK: Live web views

    private func makeLive(_ tab: Tab) {
        guard tab.page == nil else { return }
        let configuration = ExtensionStore.shared.configuration(for: tab.url, isPrivate: tab.isPrivate)
        configuration.websiteDataStore = tab.isPrivate ? privateDataStore : .default()
        let page = PageController(tab: tab, store: self, configuration: configuration)
        tab.page = page
        page.restore(url: tab.url, interactionState: tab.interactionState, hasSnapshot: tab.snapshotVersion > 0)
        tab.interactionState = nil
    }

    private func trimLivePages() {
        let live = tabs.filter { $0.page != nil && $0.id != selectedID }.sorted { $0.lastActive > $1.lastActive }
        live.dropFirst(livePageLimit - 1).forEach(tearDown)
    }

    private func tearDown(_ tab: Tab) {
        guard let page = tab.page else { return }
        tab.interactionState = page.webView.interactionState
        page.stop()
        tab.page = nil
    }

    /// Frees every web view except the one on screen.
    func handleMemoryWarning() {
        tabs.filter { $0.id != selectedID }.forEach(tearDown)
    }

    /// Updates the picture of the page on screen. Call it while the page is still showing.
    func captureSnapshot() async {
        guard let tab = selected, let image = await tab.page?.snapshot(), tabs.contains(where: { $0.id == tab.id }) else { return }
        Snapshots.shared.save(image, for: tab)
    }

    // MARK: Saving

    /// Switching tabs is animated, and writing to disk in the middle of that would show.
    private func saveSoon() {
        waitingSave?.cancel()
        waitingSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { self?.save() }
        }
    }

    func save() {
        waitingSave?.cancel()
        ExtensionStore.shared.sync(self)
        let windowID = windowID
        let saved = (try? context.fetch(FetchDescriptor<SavedTab>(predicate: #Predicate { $0.windowID == windowID }))) ?? []
        var remaining = Dictionary(saved.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for (position, tab) in tabs.enumerated() where !tab.isPrivate {
            guard let url = tab.url, !url.isExtensionPage else { continue }
            if let record = remaining.removeValue(forKey: tab.id) {
                // Avoid marking an entire imported stack dirty for one page's title change.
                if record.url != url { record.url = url }
                if record.title != tab.title { record.title = tab.title }
                if record.lastActive != tab.lastActive { record.lastActive = tab.lastActive }
                if record.position != position { record.position = position }
            } else {
                context.insert(SavedTab(id: tab.id, url: url, title: tab.title,
                                        lastActive: tab.lastActive, position: position, windowID: windowID))
            }
        }
        remaining.values.forEach(context.delete)
        try? context.save()
        CloudTabs.publishSoon(from: context)
    }

    private func restore(openWindowIDs: Set<String>) {
        let all = (try? context.fetch(FetchDescriptor<SavedTab>(sortBy: [SortDescriptor(\.position)]))) ?? []
        // Tabs from a window that no longer exists move to this one, so closing a window never loses them.
        let orphans = all.filter { $0.windowID != windowID && !openWindowIDs.contains($0.windowID) }
        let saved = orphans + all.filter { $0.windowID == windowID }
        orphans.forEach { $0.windowID = windowID }
        tabs = saved.map { record in
            let tab = Tab(id: record.id, url: record.url, title: record.title, lastActive: record.lastActive)
            tab.snapshotVersion = 1
            return tab
        }
        archiveOldTabs()
        Snapshots.shared.removeAll(except: Set(all.map(\.id)))
        if let last = tabs.last { select(last) }
    }

    // MARK: Archive and history

    func archiveOldTabs(now: Date = .now) {
        let old = tabs.filter { !$0.isPrivate && settings.archiveDelay.shouldArchive(lastActive: $0.lastActive, now: now) }
        guard !old.isEmpty else { return }
        for tab in old {
            if let url = tab.url { context.insert(ArchivedTab(url: url, title: tab.displayTitle, archivedAt: now)) }
            tab.page?.stop()
            tab.page = nil
            Snapshots.shared.remove(tab.id)
        }
        let oldIDs = Set(old.map(\.id))
        tabs.removeAll { oldIDs.contains($0.id) }
        if let selectedID, oldIDs.contains(selectedID) {
            self.selectedID = nil
            if let next = tabs.last { select(next) }
        }
        save()
    }

    func recordVisit(to url: URL, title: String) {
        guard url.isWebPage else { return }
        let address = url.absoluteString
        var descriptor = FetchDescriptor<HistoryItem>(predicate: #Predicate { $0.address == address })
        descriptor.fetchLimit = 1
        if let item = try? context.fetch(descriptor).first {
            item.visits += 1
            item.lastVisit = .now
            if !title.isEmpty { item.title = title }
        } else {
            context.insert(HistoryItem(address: address, title: title))
        }
    }

    /// Called when the app leaves the screen.
    func prepareForBackground() {
        selected?.lastActive = .now
        save()
        CloudTabs.publish(from: context)
    }

    // MARK: Reading list

    func saveForLater(_ tab: Tab) {
        if let url = tab.url { saveForLater(url, title: tab.displayTitle) }
    }

    func saveForLater(_ url: URL, title: String = "") {
        guard url.isWebPage else { return }
        CloudTabs.addToReadingList(url, title: title, in: context)
        message = String(localized: "Added to Reading List")
    }
}
