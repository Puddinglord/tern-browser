import SwiftData
import SwiftUI

/// Saved pages, visits, archived tabs and tabs from other devices.
struct LibraryView: View {
    enum Shelf: String, CaseIterable, Identifiable {
        case reading, history, archive, devices

        var id: Self { self }
        var title: LocalizedStringKey {
            switch self {
            case .reading: "Saved"
            case .history: "History"
            case .devices: "Devices"
            case .archive: "Archive"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @AppStorage("libraryShelf") private var shelf = Shelf.reading
    /// Follows `shelf`, so the glass in the control starts moving before the next list is built.
    @State private var shown: Shelf
    @State private var direction = ShelfSlide.Direction()
    @State private var query = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() { _shown = State(initialValue: _shelf.wrappedValue) }

    var body: some View {
        NavigationStack {
            // Each shelf loads only its own pages, and only while it's showing.
            ZStack {
                Group {
                    switch shown {
                    case .reading: ReadingShelf(query: query)
                    case .history: HistoryShelf(query: query)
                    case .devices: DeviceShelf(query: query)
                    case .archive: ArchiveShelf(query: query)
                    }
                }
                .id(shown)
                .transition(ShelfSlide(direction: direction, isStill: reduceMotion))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemGroupedBackground))
            .onChange(of: shelf) { _, next in
                let order = Shelf.allCases
                direction.isForward = order.firstIndex(of: next)! > order.firstIndex(of: shown)!
                withAnimation(reduceMotion ? Motion.fade : .spring(duration: 0.34, bounce: 0.06)) { shown = next }
            }
            .safeAreaInset(edge: .top) {
                Picker("Show", selection: $shelf) { ForEach(Shelf.allCases) { Text($0.title) } }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 480)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            }
            .navigationTitle("Library")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query)
            .toolbar {
                DefaultToolbarItem(kind: .search, placement: .bottomBar)
                ToolbarItem(placement: .confirmationAction) { Button("Done", role: .close) { dismiss() } }
            }
        }
    }
}

/// Slides shelves the way the glass moves in the control above them.
private struct ShelfSlide: Transition {
    /// A class, so the shelf on its way out also learns which way to go. Its transition was set when it came in.
    final class Direction { var isForward = true }

    let direction: Direction
    let isStill: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        let side: CGFloat = (phase == .willAppear) == direction.isForward ? 1 : -1
        content
            .offset(x: phase.isIdentity || isStill ? 0 : side * 120)
            .opacity(phase.isIdentity ? 1 : 0)
    }
}

// MARK: - Shelves

private struct ReadingShelf: View {
    let query: String
    @Query(sort: \ReadingItem.addedAt, order: .reverse) private var reading: [ReadingItem]
    @Environment(TabStore.self) private var store

    var body: some View {
        let items = query.isEmpty ? reading : reading.filter { matches(query, $0.title, $0.url.absoluteString) }
        ShelfList(query: query, isEmpty: items.isEmpty, title: "Nothing to read yet",
                  description: "Save a page from its menu, or by holding a link.") {
            ForEach([false, true], id: \.self) { isRead in
                let part = items.filter { $0.isRead == isRead }
                if !part.isEmpty {
                    Section(isRead ? "Read" : "To Read") {
                        ForEach(part) { item in
                            PageRow(title: item.title, url: item.url) { item.isRead = true }
                                .swipeToDelete { store.context.delete(item) }
                                .swipeActions(edge: .leading) {
                                    Button(isRead ? "Mark Unread" : "Mark Read") { item.isRead.toggle() }.tint(.accentColor)
                                }
                        }
                    }
                }
            }
        }
    }
}

private struct HistoryShelf: View {
    let query: String
    @Query(sort: \HistoryItem.lastVisit, order: .reverse) private var history: [HistoryItem]
    @Environment(TabStore.self) private var store

    var body: some View {
        let items = query.isEmpty ? history : history.filter { matches(query, $0.title, $0.address) }
        ShelfList(query: query, isEmpty: items.isEmpty, title: "No history yet",
                  description: "Pages you visit in regular tabs appear here.") {
            ForEach(ArchiveGroup.split(items, by: \.lastVisit), id: \.group) { group, items in
                Section(group.title) {
                    // One plain row for each visit. With a condition in here the list has to build all of them up front.
                    ForEach(items) { item in
                        PageRow(title: item.title, url: URL(string: item.address) ?? .blank)
                            .swipeToDelete { store.context.delete(item) }
                    }
                }
            }
        }
    }
}

private struct ArchiveShelf: View {
    let query: String
    @Query(sort: \ArchivedTab.archivedAt, order: .reverse) private var archived: [ArchivedTab]
    @Environment(TabStore.self) private var store

    var body: some View {
        let items = query.isEmpty ? archived : archived.filter { matches(query, $0.title, $0.url.absoluteString) }
        ShelfList(query: query, isEmpty: items.isEmpty, title: "Nothing archived yet",
                  description: "Tabs you haven't used for a while move here.") {
            ForEach(ArchiveGroup.split(items, by: \.archivedAt), id: \.group) { group, items in
                Section(group.title) {
                    ForEach(items) { item in
                        PageRow(title: item.title, url: item.url) { store.context.delete(item) }
                            .swipeToDelete { store.context.delete(item) }
                    }
                }
            }
        }
    }
}

private struct DeviceShelf: View {
    let query: String
    @Query(sort: \DeviceTabs.updatedAt, order: .reverse) private var allDevices: [DeviceTabs]

    private var devices: [(device: DeviceTabs, tabs: [SharedTab])] {
        allDevices.filter { $0.deviceID != CloudTabs.deviceID && -$0.updatedAt.timeIntervalSinceNow < CloudTabs.staleAfter }
            .map { ($0, $0.tabs.filter { matches(query, $0.title, $0.url.absoluteString) }) }
            .filter { !$0.tabs.isEmpty }
    }

    var body: some View {
        let devices = devices
        ShelfList(query: query, isEmpty: devices.isEmpty, title: "No tabs from other devices",
                  description: CloudTabs.container == nil
                      ? "This copy of Tern was built without iCloud."
                      : "Tabs open in Tern on your other devices show here when they use the same iCloud account.") {
            ForEach(devices, id: \.device.id) { device, tabs in
                Section {
                    ForEach(Array(tabs.enumerated()), id: \.offset) { _, tab in PageRow(title: tab.title, url: tab.url) }
                } header: {
                    Text("\(device.name), \(device.updatedAt.formatted(.relative(presentation: .named)))")
                }
            }
        }
    }
}

private func matches(_ query: String, _ title: String, _ address: String) -> Bool {
    query.isEmpty || title.localizedStandardContains(query) || address.localizedStandardContains(query)
}

/// A shelf's pages, or what to say when there are none.
private struct ShelfList<Content: View>: View {
    let query: String
    let isEmpty: Bool
    let title: LocalizedStringKey
    let description: LocalizedStringKey
    @ViewBuilder let content: Content

    var body: some View {
        List { content }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .overlay {
                if isEmpty, !query.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else if isEmpty {
                    ContentUnavailableView {
                        Image("EmptyFlight").resizable().scaledToFit().frame(maxWidth: 160)
                        Text(title)
                    } description: {
                        Text(description)
                    }
                }
            }
    }
}

private struct PageRow: View {
    let title: String
    let url: URL
    /// Runs as the page opens.
    var onOpen: () -> Void = {}

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                SiteIcon(url: url, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title.isEmpty ? url.displayHost : title).lineLimit(1)
                    Text(url.displayHost)
                        .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func open() {
        let url = url
        onOpen()
        store.open(url)
        state.deck.dismiss()
        state.closePanel()
        state.sheet = nil
    }
}

enum ArchiveGroup: CaseIterable, Identifiable {
    case today, yesterday, thisWeek, older

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .today: "Today"
        case .yesterday: "Yesterday"
        case .thisWeek: "This week"
        case .older: "Older"
        }
    }

    /// "This week" means the last seven days.
    init(date: Date, now: Date = .now, calendar: Calendar = .current) {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        self = switch days {
        case ...0: .today
        case 1: .yesterday
        case 2..<7: .thisWeek
        default: .older
        }
    }

    /// Groups items sorted newest first. Finds where each day starts instead of checking every date,
    /// which takes most of a second with a long history.
    static func split<Item>(_ items: [Item], by date: (Item) -> Date, now: Date = .now,
                            calendar: Calendar = .current) -> [(group: Self, items: ArraySlice<Item>)] {
        var rest = items[...]
        return allCases.compactMap { group in
            var (low, high) = (rest.startIndex, rest.endIndex)
            while low < high {
                let middle = (low + high) / 2
                if Self(date: date(items[middle]), now: now, calendar: calendar) == group { low = middle + 1 } else { high = middle }
            }
            let part = rest[..<low]
            rest = rest[low...]
            return part.isEmpty ? nil : (group, part)
        }
    }
}
