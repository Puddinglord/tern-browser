import Foundation

/// Unpacks extension files (.zip, .xpi and .crx are all zip archives) into a folder WebKit can load.
nonisolated enum ExtensionPackage {
    enum Failure: LocalizedError {
        case unreadable, noManifest

        var errorDescription: String? {
            switch self {
            case .unreadable: String(localized: "The file is damaged or isn't an extension.")
            case .noManifest: String(localized: "The file doesn't contain an extension.")
            }
        }
    }

    private static let sizeLimit = 300_000_000

    @concurrent static func unpack(_ file: URL, to folder: URL) async throws {
        let files = try entries(of: Data(contentsOf: file, options: .mappedIfSafe))
        // Some archives wrap everything in one outer folder.
        guard let manifest = files.keys.filter({ $0 == "manifest.json" || $0.hasSuffix("/manifest.json") }).min(by: { $0.count < $1.count }) else {
            throw Failure.noManifest
        }
        let root = manifest.dropLast("manifest.json".count)
        for (path, contents) in files where path.hasPrefix(root) {
            let path = String(path.dropFirst(root.count))
            let parts = path.split(separator: "/", omittingEmptySubsequences: false)
            guard !path.isEmpty, !parts.contains(".."), !parts.contains("") else { continue }
            let destination = folder.appending(path: path)
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try (path == "manifest.json" ? adapted(contents) : contents).write(to: destination)
        }
    }

    /// Apps can't run an extension's background service worker, but can run the same script in a background page.
    /// On iPhone that page also has to allow being put to sleep.
    static func adapted(_ manifest: Data) -> Data {
        guard var json = try? JSONSerialization.jsonObject(with: manifest, options: .json5Allowed) as? [String: Any],
              var background = json["background"] as? [String: Any] else { return manifest }
        if let worker = background.removeValue(forKey: "service_worker"), background["scripts"] == nil, background["page"] == nil {
            background["scripts"] = [worker]
        }
        background["persistent"] = false
        json["background"] = background
        return (try? JSONSerialization.data(withJSONObject: json)) ?? manifest
    }

    /// Reads the files in a zip archive. Offsets count from the archive's own start, because .crx files put a signature before it.
    static func entries(of data: Data) throws -> [String: Data] {
        let bytes = [UInt8](data)
        func number(_ offset: Int, _ size: Int) throws -> Int {
            guard offset >= 0, offset + size <= bytes.count else { throw Failure.unreadable }
            return (0..<size).reduce(0) { $0 | Int(bytes[offset + $1]) << (8 * $1) }
        }
        // The list of files is found from the end.
        guard bytes.count > 22, let end = stride(from: bytes.count - 22, through: max(0, bytes.count - 65_557), by: -1)
            .first(where: { bytes[$0] == 0x50 && bytes[$0 + 1] == 0x4B && bytes[$0 + 2] == 5 && bytes[$0 + 3] == 6 }) else { throw Failure.unreadable }
        let count = try number(end + 10, 2)
        var entry = try end - number(end + 12, 4)
        let start = try entry - number(end + 16, 4)

        var files: [String: Data] = [:]
        var total = 0
        for _ in 0..<count {
            guard try number(entry, 4) == 0x0201_4B50 else { throw Failure.unreadable }
            let method = try number(entry + 10, 2), packedSize = try number(entry + 20, 4), size = try number(entry + 24, 4)
            let nameLength = try number(entry + 28, 2), extraLength = try number(entry + 30, 2), commentLength = try number(entry + 32, 2)
            let header = try start + number(entry + 42, 4)
            guard entry + 46 + nameLength <= bytes.count else { throw Failure.unreadable }
            let name = String(decoding: bytes[(entry + 46)..<(entry + 46 + nameLength)], as: UTF8.self)
            entry += 46 + nameLength + extraLength + commentLength
            if name.hasSuffix("/") { continue }

            let contents = try header + 30 + number(header + 26, 2) + number(header + 28, 2)
            total += size
            guard total < sizeLimit, contents >= 0, contents + packedSize <= bytes.count else { throw Failure.unreadable }
            let packed = Data(bytes[contents..<(contents + packedSize)])
            switch method {
            case 0: files[name] = packed
            case 8: files[name] = size == 0 ? Data() : try (packed as NSData).decompressed(using: .zlib) as Data
            default: throw Failure.unreadable
            }
        }
        return files
    }
}
