import SwiftData
import SwiftUI

/// Pages to come back to: the reading list, tabs open on other devices, and archived tabs.
struct LibraryView: View {
    enum Shelf: String, CaseIterable, Identifiable {
        case reading, devices, archive

        var id: Self { self }
        var title: LocalizedStringKey {
            switch self {
            case .reading: "Reading List"
            case .devices: "Devices"
            case .archive: "Archive"
            }
        }
    }

    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ArchivedTab.archivedAt, order: .reverse) private var archived: [ArchivedTab]
    @Query(sort: \ReadingItem.addedAt, order: .reverse) private var reading: [ReadingItem]
    @Query(sort: \DeviceTabs.updatedAt, order: .reverse) private var allDevices: [DeviceTabs]
    @AppStorage("libraryShelf") private var shelf = Shelf.reading
    @State private var query = ""

    private var devices: [DeviceTabs] {
        allDevices.filter { $0.deviceID != CloudTabs.deviceID && -$0.updatedAt.timeIntervalSinceNow < CloudTabs.staleAfter && !$0.tabs.isEmpty }
    }

    var body: some View {
        NavigationStack {
            List {
                switch shelf {
                case .reading: readingList
                case .devices: deviceList
                case .archive: archiveList
                }
            }
            .listStyle(.insetGrouped)
            .overlay { emptyMessage }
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

    private func matches(_ title: String, _ url: URL) -> Bool {
        query.isEmpty || title.localizedStandardContains(query) || url.absoluteString.localizedStandardContains(query)
    }

    // MARK: Shelves

    @ViewBuilder
    private var readingList: some View {
        let items = reading.filter { matches($0.title, $0.url) }
        ForEach([false, true], id: \.self) { isRead in
            let part = items.filter { $0.isRead == isRead }
            if !part.isEmpty {
                Section(isRead ? "Read" : "To Read") {
                    ForEach(part) { item in
                        row(item.title, item.url) {
                            item.isRead = true
                            open(item.url)
                        }
                        .swipeActions { Button("Delete", role: .destructive) { store.context.delete(item) } }
                        .swipeActions(edge: .leading) {
                            Button(isRead ? "Mark Unread" : "Mark Read") { item.isRead.toggle() }.tint(.accentColor)
                        }
                    }
                }
            }
        }
    }

    private var deviceList: some View {
        ForEach(devices) { device in
            let tabs = device.tabs.filter { matches($0.title, $0.url) }
            if !tabs.isEmpty {
                Section {
                    ForEach(Array(tabs.enumerated()), id: \.offset) { _, tab in
                        row(tab.title, tab.url, detail: tab.flock) { open(tab.url) }
                    }
                } header: {
                    Text("\(device.name), \(device.updatedAt.formatted(.relative(presentation: .named)))")
                }
            }
        }
    }

    private var archiveList: some View {
        ForEach(ArchiveGroup.allCases) { group in
            let items = archived.filter { ArchiveGroup(date: $0.archivedAt) == group && matches($0.title, $0.url) }
            if !items.isEmpty {
                Section(group.title) {
                    ForEach(items) { item in
                        row(item.title, item.url) {
                            open(item.url)
                            store.context.delete(item)
                        }
                        .swipeActions { Button("Delete", role: .destructive) { store.context.delete(item) } }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var emptyMessage: some View {
        let hasMatches = switch shelf {
        case .reading: reading.contains { matches($0.title, $0.url) }
        case .devices: devices.contains { $0.tabs.contains { matches($0.title, $0.url) } }
        case .archive: archived.contains { matches($0.title, $0.url) }
        }
        if !hasMatches {
            if !query.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                switch shelf {
                case .reading: empty("Nothing to read yet", "Save a page from its menu, or by holding a link.")
                case .devices: empty("No tabs from other devices", CloudTabs.container == nil
                    ? "This copy of Tern was built without iCloud." : "Tabs open in Tern on your other devices show here when they use the same iCloud account.")
                case .archive: empty("Nothing archived yet", "Tabs you haven't used for a while move here.")
                }
            }
        }
    }

    private func empty(_ title: LocalizedStringKey, _ description: LocalizedStringKey) -> some View {
        ContentUnavailableView {
            Image("EmptyFlight").resizable().scaledToFit().frame(maxWidth: 160)
            Text(title)
        } description: {
            Text(description)
        }
    }

    // MARK: Rows

    private func row(_ title: String, _ url: URL, detail: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                SiteIcon(url: url, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title.isEmpty ? url.displayHost : title).lineLimit(1)
                    Text([url.displayHost, detail].compactMap(\.self).joined(separator: " · "))
                        .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func open(_ url: URL) {
        store.open(url)
        state.deck.dismiss()
        state.search = nil
        dismiss()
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
}
