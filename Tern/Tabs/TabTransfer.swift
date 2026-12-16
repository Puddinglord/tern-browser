import Foundation

/// Plain links work with browser exports, notes and the system share sheet.
enum TabTransfer {
    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    static func canTransfer(_ url: URL) -> Bool {
        url.isWebPage && url.host()?.isEmpty == false && url.user() == nil && url.password() == nil
    }

    /// Keep paths, queries and fragments intact, including different sections of the same page.
    private static func key(_ url: URL) -> String {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url.absoluteString }
        parts.scheme = parts.scheme?.lowercased()
        parts.host = parts.host?.lowercased()
        if parts.path.isEmpty { parts.path = "/" }
        return parts.string ?? url.absoluteString
    }

    static func links(in text: String) -> [URL] {
        guard let detector else { return [] }
        // Data detectors also recognize bare words like file names. Only accept explicit web links.
        let matches = detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
        return matches.compactMap { match in
            guard let range = Range(match.range, in: text),
                  text[range].lowercased().hasPrefix("http://") || text[range].lowercased().hasPrefix("https://"),
                  let url = match.url, canTransfer(url) else { return nil }
            return url
        }
    }

    static func newLinks(_ links: [URL], among tabs: [Tab]) -> [URL] {
        var seen = Set(tabs.filter { !$0.isPrivate }.compactMap(\.url).map(key))
        return links.filter { canTransfer($0) && seen.insert(key($0)).inserted }
    }

    static func export(_ tabs: [Tab]) -> String {
        tabs.reversed().compactMap { tab in
            guard !tab.isPrivate, let url = tab.url, canTransfer(url) else { return nil }
            return url.absoluteString
        }.joined(separator: "\n")
    }
}
