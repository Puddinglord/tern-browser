import SwiftData
import SwiftUI
import WebKit

/// Owns the open tabs of one window. `tabs` runs from least to most recently used, like the iPhone app switcher,
/// with the tabs of each flock side by side.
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
    private let livePageLimit = 4

    /// - Parameter openWindowIDs: Every window the system knows about, including those not on screen.
    init(context: ModelContext, settings: AppSettings, windowID: String = "main", openWindowIDs: Set<String> = []) {
        self.context = context
        self.settings = settings
        self.windowID = windowID
        restore(openWindowIDs: openWindowIDs)
    }

    var selected: Tab? { tabs.first { $0.id == selectedID } }

    /// The tab used just before the current one, in any flock.
    var previous: Tab? { tabs.filter { $0.id != selectedID }.max { $0.lastActive < $1.lastActive } }

    // MARK: Opening and selecting

    @discardableResult
    func open(_ url: URL, isPrivate: Bool = false, inBackground: Bool = false, in flock: Flock? = nil) -> Tab {
        let tab = Tab(url: url, isPrivate: isPrivate)
        tab.flock = flock
        if inBackground, let selectedIndex {
            tabs.insert(tab, at: selectedIndex)
            arrange()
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

    /// Opens a link from a page. The two tabs fly together from then on.
    func openLink(_ url: URL, from opener: Tab, inBackground: Bool = false) {
        open(url, isPrivate: opener.isPrivate, inBackground: inBackground, in: flockForLinks(from: opener))
    }

    /// Opens a tab for a web page that asked for a new window. WebKit loads it.
    func openWindow(with configuration: WKWebViewConfiguration, from opener: Tab) -> WKWebView {
        let tab = Tab(url: nil, isPrivate: opener.isPrivate)
        tab.flock = flockForLinks(from: opener)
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
        save()
    }

    /// Moves a tab, the current one unless another is given, to the most recent position.
    func settle(_ tab: Tab? = nil) {
        guard let index = tabs.firstIndex(where: { $0.id == tab?.id ?? selectedID }) else { return }
        if index != tabs.count - 1 { tabs.append(tabs.remove(at: index)) }
        arrange()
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

    // MARK: Flocks

    /// Flocks and loose tabs, least to most recently used.
    var groups: [TabGroup] {
        let sizes = Dictionary(grouping: tabs.compactMap(\.flock), by: \.id).mapValues(\.count)
        var groups: [TabGroup] = []
        for tab in tabs.reversed() {
            // One tab isn't a flock, unless someone made it one.
            let flock = tab.flock.flatMap { $0.isKept || sizes[$0.id, default: 0] > 1 ? $0 : nil }
            if let index = groups.firstIndex(where: { $0.flock?.id == flock?.id }) {
                groups[index].tabs.insert(tab, at: 0)
            } else {
                groups.insert(TabGroup(flock: flock, tabs: [tab]), at: 0)
            }
        }
        return groups
    }

    func group(of tab: Tab?) -> TabGroup? {
        groups.first { group in group.tabs.contains { $0.id == tab?.id } }
    }

    func move(_ moving: [Tab], to flock: Flock?) {
        // A flock someone adds to is one they want to keep.
        flock?.isKept = true
        moving.forEach { $0.flock = flock }
        arrange()
        save()
    }

    @discardableResult
    func makeFlock(_ members: [Tab], named name: String? = nil) -> Flock {
        let source = members.first { !$0.isPrivate } ?? members.first
        let flock = Flock(name: name ?? Flock.name(for: source?.url, title: source?.title ?? ""), isKept: true)
        move(members, to: flock)
        return flock
    }

    func rename(_ flock: Flock, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        flock.name = name
        flock.isKept = true
        save()
    }

    private func flockForLinks(from opener: Tab) -> Flock {
        if let flock = group(of: opener)?.flock { return flock }
        let flock = Flock(name: Flock.name(for: opener.url, title: opener.title))
        opener.flock = flock
        return flock
    }

    /// Keeps each group's tabs side by side.
    private func arrange() {
        let arranged = groups.flatMap(\.tabs)
        if arranged.map(\.id) != tabs.map(\.id) { tabs = arranged }
    }

    // MARK: Closing

    func close(_ tab: Tab) { close([tab]) }

    func close(_ closing: [Tab]) {
        let ids = Set(closing.map(\.id))
        let found = tabs.enumerated().filter { ids.contains($0.element.id) }.map { (tab: $0.element, index: $0.offset) }
        guard !found.isEmpty else { return }
        discardRecentlyClosed()
        tabs.removeAll { ids.contains($0.id) }
        arrange()
        found.forEach { tearDown($0.tab) }
        recentlyClosed = found
        if let selectedID, ids.contains(selectedID) {
            self.selectedID = nil
            if let next = tabs.last { select(next) }
        }
        save()
    }

    func undoClose() {
        guard !recentlyClosed.isEmpty else { return }
        for (tab, index) in recentlyClosed { tabs.insert(tab, at: min(index, tabs.count)) }
        recentlyClosed = []
        arrange()
        if selectedID == nil, let last = tabs.last { select(last) }
        save()
    }

    func discardRecentlyClosed() {
        guard !recentlyClosed.isEmpty else { return }
        recentlyClosed.forEach { Snapshots.shared.remove($0.tab.id) }
        recentlyClosed = []
        resetPrivateDataIfUnused()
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
        guard let tab = selected, let image = await tab.page?.snapshot() else { return }
        Snapshots.shared.save(image, for: tab)
    }

    // MARK: Saving

    func save() {
        ExtensionStore.shared.sync(self)
        let windowID = windowID
        let saved = (try? context.fetch(FetchDescriptor<SavedTab>(predicate: #Predicate { $0.windowID == windowID }))) ?? []
        var remaining = Dictionary(saved.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for (position, tab) in tabs.enumerated() where !tab.isPrivate {
            guard let url = tab.url, !url.isExtensionPage else { continue }
            if let record = remaining.removeValue(forKey: tab.id) {
                record.url = url
                record.title = tab.title
                record.lastActive = tab.lastActive
                record.position = position
                record.setFlock(tab.flock)
            } else {
                let record = SavedTab(id: tab.id, url: url, title: tab.title,
                                      lastActive: tab.lastActive, position: position, windowID: windowID)
                record.setFlock(tab.flock)
                context.insert(record)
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
        orphans.forEach { $0.windowID = windowID }
        let saved = orphans + all.filter { $0.windowID == windowID && !orphans.contains($0) }
        var flocks: [UUID: Flock] = [:]
        tabs = saved.map { record in
            let tab = Tab(id: record.id, url: record.url, title: record.title, lastActive: record.lastActive)
            tab.snapshotVersion = 1
            if let id = record.flockID, let name = record.flockName {
                tab.flock = flocks[id] ?? Flock(id: id, name: name, isKept: record.isFlockKept == true)
                flocks[id] = tab.flock
            }
            return tab
        }
        arrange()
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
        arrange()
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
