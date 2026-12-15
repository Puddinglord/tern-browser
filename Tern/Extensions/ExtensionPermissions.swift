import WebKit

/// What an extension can do, in plain words.
enum ExtensionPermissions {
    static func summary(of webExtension: WKWebExtension) -> String {
        let wishes = [describe(webExtension.allRequestedMatchPatterns)].compactMap(\.self) + describe(webExtension.requestedPermissions)
        guard !wishes.isEmpty else { return String(localized: "It doesn't ask for access to anything. It stays out of private tabs.") }
        return String(localized: "It will be able to:") + "\n\n" + wishes.joined(separator: "\n") + "\n\n"
            + String(localized: "It stays out of private tabs. Only add extensions from people you trust.")
    }

    static func describe(_ patterns: Set<WKWebExtension.MatchPattern>) -> String? {
        guard !patterns.isEmpty else { return nil }
        if patterns.contains(where: { $0.matchesAllHosts || $0.matchesAllURLs }) {
            return String(localized: "Read and change every page you visit")
        }
        let hosts = Set(patterns.compactMap(\.host).map { $0.replacing("*.", with: "") }).sorted()
        let shown = hosts.prefix(4) + (hosts.count > 4 ? [String(localized: "\(hosts.count - 4) more")] : [])
        return String(localized: "Read and change pages on \(Array(shown).formatted())")
    }

    /// Leaves out permissions that don't touch anything of yours, such as keeping its own settings.
    static func describe(_ permissions: Set<WKWebExtension.Permission>) -> [String] {
        let words: [(WKWebExtension.Permission, String)] = [
            (.activeTab, String(localized: "Read and change a page when you use it there")),
            (.tabs, String(localized: "See your open tabs")),
            (.webNavigation, String(localized: "See which pages you visit")),
            (.webRequest, String(localized: "See what pages load")),
            (.declarativeNetRequest, String(localized: "Block or change what pages load")),
            (.cookies, String(localized: "Read and change cookies")),
            (.clipboardWrite, String(localized: "Copy to your clipboard")),
        ]
        return words.filter { permissions.contains($0.0) }.map(\.1)
    }
}
