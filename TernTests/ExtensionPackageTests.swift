import Foundation
import Testing
@testable import Tern

struct ExtensionPackageTests {
    /// A zip with m/manifest.json (deflated) and m/a.txt (stored), made with Python's zipfile.
    private let archive = Data(base64Encoded: "UEsDBBQAAAAIAAAAIVy8Fz5BUwAAAFwAAAAPAAAAbS9tYW5pZmVzdC5qc29uPcoxDoAgEAXRu/yamBg7ruEBCOBKEAGzKBaEu0tlOXnTEHXyO5VbVeLic4JcBJKOBIlVx+skCPyGeZTRNjjOT9ogGwpx9ZbUmzkQj8W46Sjo/QNQSwMEFAAAAAAAAAAhXIamEDYFAAAABQAAAAcAAABtL2EudHh0aGVsbG9QSwECFAMUAAAACAAAACFcvBc+QVMAAABcAAAADwAAAAAAAAAAAAAAgAEAAAAAbS9tYW5pZmVzdC5qc29uUEsBAhQDFAAAAAAAAAAhXIamEDYFAAAABQAAAAcAAAAAAAAAAAAAAIABgAAAAG0vYS50eHRQSwUGAAAAAAIAAgByAAAAqgAAAAAA")!

    @Test func readsStoredAndCompressedFiles() throws {
        let files = try ExtensionPackage.entries(of: archive)
        #expect(files.keys.sorted() == ["m/a.txt", "m/manifest.json"])
        #expect(files["m/a.txt"] == Data("hello".utf8))
    }

    @Test func skipsChromesSignature() throws {
        let files = try ExtensionPackage.entries(of: Data("Cr24 some signature bytes".utf8) + archive)
        #expect(files["m/a.txt"] == Data("hello".utf8))
    }

    @Test func refusesOtherFiles() {
        #expect(throws: (any Error).self) { try ExtensionPackage.entries(of: Data(repeating: 7, count: 500)) }
        #expect(throws: (any Error).self) { try ExtensionPackage.entries(of: archive.dropFirst(40)) }
    }

    @Test func unpacksFromTheManifestsFolderAndRunsWorkersAsScripts() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString), file = folder.appendingPathExtension("zip")
        try archive.write(to: file)
        try await ExtensionPackage.unpack(file, to: folder)
        let manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appending(path: "manifest.json"))) as? [String: Any]
        let background = manifest?["background"] as? [String: Any]
        #expect(background?["scripts"] as? [String] == ["bg.js"])
        #expect(background?["service_worker"] == nil)
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: "a.txt").path()))
    }
}
