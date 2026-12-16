import UIKit

/// Pictures of tabs for the switcher. Saved in Caches, except for private tabs, which stay in memory.
final class Snapshots {
    static let shared = Snapshots()

    private let cache = NSCache<NSUUID, UIImage>()
    private var privateImages: [UUID: UIImage] = [:]
    private let folder: URL

    private init() {
        cache.countLimit = 12
        folder = URL.cachesDirectory.appending(path: "Snapshots", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func save(_ image: UIImage, for tab: Tab) {
        if tab.isPrivate {
            privateImages[tab.id] = image
        } else {
            cache.setObject(image, forKey: tab.id as NSUUID)
            let file = file(for: tab.id)
            Task.detached(priority: .utility) {
                try? image.jpegData(compressionQuality: 0.7)?.write(to: file, options: .atomic)
            }
        }
        tab.snapshotVersion += 1
    }

    func cached(_ id: UUID) -> UIImage? {
        privateImages[id] ?? cache.object(forKey: id as NSUUID)
    }

    func load(_ id: UUID) async -> UIImage? {
        if let image = cached(id) { return image }
        let file = file(for: id)
        let image = await Task.detached(priority: .userInitiated) {
            UIImage(contentsOfFile: file.path())?.preparingForDisplay()
        }.value
        if let image { cache.setObject(image, forKey: id as NSUUID) }
        return image
    }

    func remove(_ id: UUID) {
        privateImages[id] = nil
        cache.removeObject(forKey: id as NSUUID)
        try? FileManager.default.removeItem(at: file(for: id))
    }

    /// Deletes files left behind by tabs that no longer exist.
    func removeAll(except ids: Set<UUID>) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let names = Set(ids.map(\.uuidString))
        for file in files where !names.contains(file.deletingPathExtension().lastPathComponent) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func file(for id: UUID) -> URL {
        folder.appending(path: "\(id.uuidString).jpg")
    }
}
