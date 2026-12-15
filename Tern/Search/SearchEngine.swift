import Foundation

enum SearchEngine: String, CaseIterable, Identifiable {
    case duckDuckGo, google, bing, kagi, custom

    var id: Self { self }

    var name: String {
        switch self {
        case .duckDuckGo: "DuckDuckGo"
        case .google: "Google"
        case .bing: "Bing"
        case .kagi: "Kagi"
        case .custom: "Custom"
        }
    }

    /// `%s` stands for the search text.
    private var template: String? {
        switch self {
        case .duckDuckGo: "https://duckduckgo.com/?q=%s"
        case .google: "https://www.google.com/search?q=%s"
        case .bing: "https://www.bing.com/search?q=%s"
        case .kagi: "https://kagi.com/search?q=%s"
        case .custom: nil
        }
    }

    private var suggestionTemplate: String? {
        switch self {
        case .duckDuckGo: "https://duckduckgo.com/ac/?type=list&q=%s"
        case .google: "https://suggestqueries.google.com/complete/search?client=firefox&q=%s"
        case .bing: "https://api.bing.com/osjson.aspx?query=%s"
        case .kagi: "https://kagi.com/api/autosuggest?q=%s"
        case .custom: nil
        }
    }

    /// Falls back to DuckDuckGo when the custom template isn't usable.
    func searchURL(for query: String, customTemplate: String = "") -> URL {
        Self.fill(template ?? customTemplate, with: query)
            ?? Self.fill("https://duckduckgo.com/?q=%s", with: query)!
    }

    func suggestionsURL(for query: String) -> URL? {
        suggestionTemplate.flatMap { Self.fill($0, with: query) }
    }

    static func isValidTemplate(_ template: String) -> Bool {
        fill(template, with: "test") != nil
    }

    private static func fill(_ template: String, with query: String) -> URL? {
        let template = template.trimmingCharacters(in: .whitespaces)
        let unreserved = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        guard template.contains("%s"),
              let encoded = query.addingPercentEncoding(withAllowedCharacters: unreserved),
              let url = URL(string: template.replacingOccurrences(of: "%s", with: encoded)),
              ["http", "https"].contains(url.scheme?.lowercased()),
              url.host()?.isEmpty == false
        else { return nil }
        return url
    }
}
