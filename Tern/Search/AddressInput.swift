import Foundation

/// What the person meant by the text in the search field.
enum AddressInput: Equatable {
    case url(URL)
    case search(String)

    init?(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        self = Self.url(from: text).map(Self.url) ?? .search(text)
    }

    /// Endings that look like a domain but are nearly always a file or library name.
    private static let fileExtensions: Set<String> = [
        "js", "ts", "jsx", "tsx", "css", "html", "htm", "json", "xml", "yml", "yaml", "txt", "pdf",
        "php", "cpp", "exe", "jpg", "jpeg", "png", "gif", "svg", "doc", "docx", "xls", "xlsx", "swift",
    ]

    private static func url(from text: String) -> URL? {
        guard !text.contains(where: \.isWhitespace) else { return nil }

        let lowercased = text.lowercased()
        if lowercased.hasPrefix("http://") || lowercased.hasPrefix("https://") {
            guard let url = URL(string: text), url.host()?.isEmpty == false else { return nil }
            return url
        }

        let authority = text.prefix { !"/?#".contains($0) }
        guard !authority.contains("@") else { return nil }
        let hasPath = authority.endIndex < text.endIndex

        if authority.hasPrefix("[") {
            guard authority.contains("]"), authority.contains(":") else { return nil }
            return URL(string: "http://" + text)
        }

        let parts = authority.split(separator: ":", omittingEmptySubsequences: false)
        guard let host = parts.first?.lowercased(), parts.count <= 2 else { return nil }
        if parts.count == 2 {
            guard let port = Int(parts[1]), (1...65_535).contains(port) else { return nil }
        }

        if host == "localhost" || isIPv4(host) {
            return URL(string: "http://" + text)
        }
        guard isDomain(host, allowFileExtension: hasPath || parts.count == 2) else { return nil }
        return URL(string: "https://" + text)
    }

    private static func isIPv4(_ host: String) -> Bool {
        let octets = host.split(separator: ".", omittingEmptySubsequences: false)
        return octets.count == 4 && octets.allSatisfy { UInt8($0) != nil }
    }

    private static func isDomain(_ host: String, allowFileExtension: Bool) -> Bool {
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, let ending = labels.last else { return false }
        let validLabels = labels.allSatisfy { label in
            !label.isEmpty && !label.hasPrefix("-") && !label.hasSuffix("-")
                && label.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
        }
        let validEnding = ending.hasPrefix("xn--") || (ending.count >= 2 && ending.allSatisfy(\.isLetter))
        return validLabels && validEnding
            && (allowFileExtension || !fileExtensions.contains(String(ending)))
    }
}
