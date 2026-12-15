import Foundation
import SwiftData

@Model
final class SavedTab {
    @Attribute(.unique) var id: UUID
    var url: URL
    var title: String
    var lastActive: Date
    var position: Int
    /// The window the tab belongs to. iPad and iPhone Duo can show several.
    var windowID: String
    var flockID: UUID?
    var flockName: String?
    var isFlockKept: Bool?

    init(id: UUID, url: URL, title: String, lastActive: Date, position: Int, windowID: String) {
        self.windowID = windowID
        self.id = id
        self.url = url
        self.title = title
        self.lastActive = lastActive
        self.position = position
    }
}

extension SavedTab {
    @MainActor func setFlock(_ flock: Flock?) {
        flockID = flock?.id
        flockName = flock?.name
        isFlockKept = flock?.isKept
    }
}

@Model
final class ArchivedTab {
    var url: URL
    var title: String
    var archivedAt: Date

    init(url: URL, title: String, archivedAt: Date = .now) {
        self.url = url
        self.title = title
        self.archivedAt = archivedAt
    }
}

// The models below sync through iCloud, which asks for a default for every value and can't keep them unique.

@Model
final class Favorite {
    var url: URL = URL.blank
    var title: String = ""
    var position: Int = 0

    init(url: URL, title: String, position: Int) {
        self.url = url
        self.title = title
        self.position = position
    }
}

/// A page saved to read later.
@Model
final class ReadingItem {
    var url: URL = URL.blank
    var title: String = ""
    var addedAt: Date = Date.distantPast
    var isRead: Bool = false

    init(url: URL, title: String, addedAt: Date = .now) {
        self.url = url
        self.title = title
        self.addedAt = addedAt
    }
}

/// The tabs open on one device, for the others to see.
@Model
final class DeviceTabs {
    var deviceID: String = ""
    var name: String = ""
    var updatedAt: Date = Date.distantPast
    var tabs: [SharedTab] = []

    init(deviceID: String, name: String) {
        self.deviceID = deviceID
        self.name = name
    }
}

nonisolated struct SharedTab: Codable, Hashable {
    var url: URL
    var title: String
    var flock: String?
}

@Model
final class HistoryItem {
    @Attribute(.unique) var address: String
    var title: String
    var lastVisit: Date
    var visits: Int

    init(address: String, title: String) {
        self.address = address
        self.title = title
        lastVisit = .now
        visits = 1
    }
}

enum Storage {
    private static let onDevice = Schema([SavedTab.self, ArchivedTab.self, HistoryItem.self])
    private static let shared = Schema([Favorite.self, ReadingItem.self, DeviceTabs.self])

    static func container(inMemory: Bool = false) -> ModelContainer {
        if !inMemory {
            if let cloud = CloudTabs.container, let container = try? make(sync: .private(cloud)) { return container }
            if let container = try? make(sync: .none) { return container }
        }
        // If the store on disk can't be opened, browsing still works for this session.
        do {
            return try ModelContainer(for: everything, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        } catch {
            fatalError("Could not create the data store: \(error)")
        }
    }

    private static var everything: Schema { Schema([SavedTab.self, ArchivedTab.self, HistoryItem.self, Favorite.self, ReadingItem.self, DeviceTabs.self]) }

    private static func make(sync: ModelConfiguration.CloudKitDatabase) throws -> ModelContainer {
        try ModelContainer(for: everything, configurations:
            ModelConfiguration("Browser", schema: onDevice, cloudKitDatabase: .none),
            ModelConfiguration("Shared", schema: shared, cloudKitDatabase: sync))
    }
}

extension URL {
    nonisolated static let blank = URL(string: "about:blank")!

    /// The host without "www.", for showing to people and for per-site settings.
    var displayHost: String {
        if isExtensionPage { return String(localized: "Extension") }
        let host = host()?.lowercased() ?? absoluteString
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// A page that belongs to a web extension, such as its settings.
    var isExtensionPage: Bool { scheme?.lowercased() == "webkit-extension" }

    var isWebPage: Bool { ["http", "https"].contains(scheme?.lowercased()) }
}
