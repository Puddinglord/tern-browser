import WebKit

/// Compiles the bundled filter lists once and applies them to web views.
@Observable
final class ContentBlocker {
    static let shared = ContentBlocker()

    /// Raise this after regenerating the lists, so devices compile the new ones.
    private static let version = "2026-12-15"
    private static let names = [
        "ads-network", "trackers-network", "cookies-network",
        "ads-hiding", "trackers-hiding", "cookies-hiding",
    ]

    private(set) var isReady = false
    @ObservationIgnored private var lists: [WKContentRuleList] = []

    func prepare() async {
        guard !isReady, let store = WKContentRuleListStore.default() else { return }
        var compiled: [WKContentRuleList] = []
        for name in Self.names {
            let identifier = "\(name)-\(Self.version)"
            if let list = try? await store.contentRuleList(forIdentifier: identifier) {
                compiled.append(list)
                continue
            }
            guard let file = Bundle.main.url(forResource: name, withExtension: "json"),
                  let rules = await Self.read(file) else { continue }
            do {
                if let list = try await store.compileContentRuleList(forIdentifier: identifier, encodedContentRuleList: rules) {
                    compiled.append(list)
                }
            } catch {
                print("Blocking list \(name) did not compile: \(error)")
            }
        }
        lists = compiled
        isReady = true
        await removeOldLists(from: store)
    }

    func apply(to controller: WKUserContentController, host: String?) {
        // Only these, because extensions add lists of their own.
        lists.forEach(controller.remove)
        guard AppSettings.shared.blocksContent(on: host) else { return }
        lists.forEach(controller.add)
    }

    private func removeOldLists(from store: WKContentRuleListStore) async {
        for identifier in await store.availableIdentifiers() ?? [] where !identifier.hasSuffix(Self.version) {
            try? await store.removeContentRuleList(forIdentifier: identifier)
        }
    }

    @concurrent private static func read(_ file: URL) async -> String? {
        try? String(contentsOf: file, encoding: .utf8)
    }
}
