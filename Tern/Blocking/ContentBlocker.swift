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

    // A restored tab can start navigating before the first window finishes appearing.
    // All windows and navigations share one compilation.
    @ObservationIgnored private lazy var preparation = Task { await compile() }

    func prepare() async {
        if !isReady { await preparation.value }
    }

    private func compile() async {
        guard let store = WKContentRuleListStore.default() else { return }
        // Side by side, since the first page waits for all of them.
        let loading = Self.names.map { name in Task { await Self.list(name, from: store) } }
        var ready: [WKContentRuleList] = []
        for list in loading { if let list = await list.value { ready.append(list) } }
        lists = ready
        isReady = true
        Task { await removeOldLists(from: store) }
    }

    private static func list(_ name: String, from store: WKContentRuleListStore) async -> WKContentRuleList? {
        let identifier = "\(name)-\(version)"
        if let list = try? await store.contentRuleList(forIdentifier: identifier) { return list }
        guard let file = Bundle.main.url(forResource: name, withExtension: "json"), let rules = await read(file) else { return nil }
        do {
            return try await store.compileContentRuleList(forIdentifier: identifier, encodedContentRuleList: rules)
        } catch {
            print("Blocking list \(name) did not compile: \(error)")
            return nil
        }
    }

    func apply(to controller: WKUserContentController, host: String?) {
        // Only these, because extensions add lists of their own.
        lists.forEach(controller.remove)
        guard AppSettings.shared.blocksContent(on: host) else { return }
        lists.forEach(controller.add)
    }

    private func removeOldLists(from store: WKContentRuleListStore) async {
        for identifier in await store.availableIdentifiers() ?? []
        where Self.names.contains(where: { identifier.hasPrefix($0 + "-") }) && !identifier.hasSuffix(Self.version) {
            try? await store.removeContentRuleList(forIdentifier: identifier)
        }
    }

    @concurrent private static func read(_ file: URL) async -> String? {
        try? String(contentsOf: file, encoding: .utf8)
    }
}
