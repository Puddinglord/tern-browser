import Foundation
import SwiftData

struct Suggestion: Identifiable, Equatable {
    enum Action: Equatable {
        case switchTo(UUID)
        case open(URL)
        case search(String)
        case browseForMe(String)
    }

    var title: String
    var detail: String?
    var icon: Icon
    var url: URL?
    var action: Action

    var id: String { "\(action)" }
}

enum Suggestions {
    /// Matches from this device, with open tabs and saved pages above history.
    static func local(for text: String, store: TabStore, isPrivate: Bool = false) -> [Suggestion] {
        let text = text.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return [] }

        func matches(_ title: String, _ address: String) -> Bool {
            title.localizedStandardContains(text) || address.localizedStandardContains(text)
        }

        var results: [Suggestion] = store.tabs.reversed()
            .filter { $0.isPrivate == isPrivate && $0.id != store.selectedID && matches($0.title, $0.url?.absoluteString ?? "") }
            .prefix(2)
            .map { Suggestion(title: $0.displayTitle, detail: "Switch to tab", icon: .tabs, url: $0.url, action: .switchTo($0.id)) }

        if isPrivate { return results }

        let favorites = (try? store.context.fetch(FetchDescriptor<Favorite>(sortBy: [SortDescriptor(\.position)]))) ?? []
        results += favorites.filter { matches($0.title, $0.url.absoluteString) }.prefix(3)
            .map { Suggestion(title: $0.title, detail: $0.url.displayHost, icon: .favorite, url: $0.url, action: .open($0.url)) }

        let reading = (try? store.context.fetch(FetchDescriptor<ReadingItem>(
            sortBy: [SortDescriptor(\.addedAt, order: .reverse)]))) ?? []
        results += reading.lazy.filter { matches($0.title, $0.url.absoluteString) }.prefix(2).map {
            Suggestion(title: $0.title.isEmpty ? $0.url.displayHost : $0.title, detail: "Reading List · " + $0.url.displayHost,
                       icon: .readLater, url: $0.url, action: .open($0.url))
        }

        var descriptor = FetchDescriptor<HistoryItem>(
            predicate: #Predicate { $0.title.localizedStandardContains(text) || $0.address.localizedStandardContains(text) },
            sortBy: [SortDescriptor(\.visits, order: .reverse), SortDescriptor(\.lastVisit, order: .reverse)])
        descriptor.fetchLimit = 5
        results += ((try? store.context.fetch(descriptor)) ?? []).compactMap { item in
            URL(string: item.address).map {
                Suggestion(title: item.title.isEmpty ? $0.displayHost : item.title, detail: $0.displayHost,
                           icon: .history, url: $0, action: .open($0))
            }
        }

        var seen: Set<URL> = []
        return results.filter { $0.url.map { seen.insert($0).inserted } ?? true }
    }

    /// The last few pages visited, for an empty search field. Leaves out the one that's open.
    static func recent(store: TabStore) -> [Suggestion] {
        var descriptor = FetchDescriptor<HistoryItem>(sortBy: [SortDescriptor(\.lastVisit, order: .reverse)])
        descriptor.fetchLimit = 12
        return ((try? store.context.fetch(descriptor)) ?? []).lazy
            .compactMap { item in URL(string: item.address).map { (item, $0) } }
            .filter { $0.1 != store.selected?.url }
            .prefix(6)
            .map { item, url in
                if let tab = store.tabs.last(where: { !$0.isPrivate && $0.url == url }) {
                    return Suggestion(title: tab.displayTitle, icon: .tabs, url: url, action: .switchTo(tab.id))
                }
                return Suggestion(title: item.title.isEmpty ? url.displayHost : item.title,
                                  detail: url.displayHost, icon: .history, url: url, action: .open(url))
            }
    }

    /// Ephemeral, so what people type is never cached on disk.
    private static let session = URLSession(configuration: .ephemeral)

    /// Suggestions from the chosen search engine.
    static func remote(for text: String, engine: SearchEngine) async -> [String] {
        guard let url = engine.suggestionsURL(for: text) else { return [] }
        var request = URLRequest(url: url, timeoutInterval: 4)
        request.httpShouldHandleCookies = false
        guard let (data, _) = try? await session.data(for: request) else { return [] }
        return parse(data)
    }

    /// Engines answer in the OpenSearch format: `["query", ["first", "second"], ...]`.
    static func parse(_ data: Data) -> [String] {
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        guard let response = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [Any], response.count > 1,
              let suggestions = response[1] as? [String] else { return [] }
        return suggestions
    }
}
