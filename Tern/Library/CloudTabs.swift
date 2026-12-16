import CloudKit
import SwiftData
import UIKit

/// Shares this device's open tabs through the person's own iCloud, and cleans up after syncing.
/// Private tabs, history and the archive never leave the device.
enum CloudTabs {
    /// The iCloud container, in builds signed for one. See "iCloud" in the README.
    static let container: String? = {
        let name = Bundle.main.object(forInfoDictionaryKey: "TernCloudContainer") as? String ?? ""
        return name.isEmpty ? nil : name
    }()

    static func hasAccount() async -> Bool {
        guard let container else { return false }
        return (try? await CKContainer(identifier: container).accountStatus()) == .available
    }

    static let deviceID = UIDevice.current.identifierForVendor?.uuidString ?? "this-device"
    /// Devices that haven't been heard from for this long are left out.
    static let staleAfter: TimeInterval = 30 * 24 * 3600
    private static let limit = 200
    private static var waiting: Task<Void, Never>?

    /// Shares soon, so a burst of changes goes out once.
    static func publishSoon(from context: ModelContext) {
        waiting?.cancel()
        // A context doesn't keep its storage open, and using one after that's gone is a crash.
        let storage = context.container
        waiting = Task {
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { withExtendedLifetime(storage) { publish(from: context) } }
        }
    }

    /// Shares the saved tabs of every window. Private tabs are never saved, so they can't be shared.
    static func publish(from context: ModelContext, deviceID: String = deviceID, now: Date = .now) {
        let saved = (try? context.fetch(FetchDescriptor<SavedTab>(sortBy: [SortDescriptor(\.lastActive, order: .reverse)]))) ?? []
        let tabs = saved.prefix(limit).map { SharedTab(url: $0.url, title: $0.title) }
        let records = (try? context.fetch(FetchDescriptor<DeviceTabs>(predicate: #Predicate { $0.deviceID == deviceID }))) ?? []
        records.dropFirst().forEach(context.delete)
        let record = records.first ?? DeviceTabs(deviceID: deviceID, name: UIDevice.current.model)
        guard records.isEmpty || record.tabs != tabs || now.timeIntervalSince(record.updatedAt) > 24 * 3600 else { return }
        if records.isEmpty { context.insert(record) }
        record.name = UIDevice.current.model
        record.tabs = tabs
        record.updatedAt = now
        try? context.save()
    }

    /// Two devices can add the same page before they hear from each other. Keeps one of each.
    static func removeDuplicates(in context: ModelContext) {
        var seen = Set<URL>()
        for item in (try? context.fetch(FetchDescriptor<Favorite>(sortBy: [SortDescriptor(\.position), SortDescriptor(\.title)]))) ?? []
        where !seen.insert(item.url).inserted { context.delete(item) }
        seen = []
        for item in (try? context.fetch(FetchDescriptor<ReadingItem>(sortBy: [SortDescriptor(\.addedAt)]))) ?? []
        where !seen.insert(item.url).inserted { context.delete(item) }
        if context.hasChanges { try? context.save() }
    }

    /// Saves a page to the reading list, or moves it back to the top as unread.
    static func addToReadingList(_ url: URL, title: String, in context: ModelContext) {
        if let item = readingItem(for: url, in: context) {
            item.addedAt = .now
            item.isRead = false
        } else {
            context.insert(ReadingItem(url: url, title: title))
        }
        try? context.save()
    }

    static func readingItem(for url: URL, in context: ModelContext) -> ReadingItem? {
        try? context.fetch(FetchDescriptor<ReadingItem>(predicate: #Predicate { $0.url == url })).first
    }
}
