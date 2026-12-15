import Foundation

/// A group of tabs. Flocks form by themselves when a link opens in a new tab, and can be changed by hand.
@Observable
final class Flock: Identifiable {
    let id: UUID
    var name: String
    /// Named or put together on purpose, so it stays even with one tab left.
    var isKept: Bool

    init(id: UUID = UUID(), name: String, isKept: Bool = false) {
        self.id = id
        self.name = name
        self.isKept = isKept
    }

    /// The topic of the tab a flock grew from: what was searched for, or the page title without the site's name.
    static func name(for url: URL?, title: String) -> String {
        if let url, let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
           url.path().count <= 8, let query = items.first(where: { $0.name == "q" })?.value, !query.isEmpty {
            return query.replacing("+", with: " ").localizedCapitalized
        }
        let parts = [" | ", " — ", " – ", " · "].reduce(title) { $0.replacing($1, with: " - ") }.components(separatedBy: " - ")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            // A front page calls itself "Home", which says nothing about the flock.
            .filter { !$0.isEmpty && !["home", "homepage", "home page", "index", "welcome"].contains($0.lowercased()) }
        return parts.first.map { String($0.prefix(40)) } ?? url?.displayHost ?? String(localized: "New Flock")
    }
}

/// Tabs shown together: a flock, or the loose tabs that aren't in one.
struct TabGroup: Identifiable {
    let flock: Flock?
    var tabs: [Tab]

    var id: String { flock?.id.uuidString ?? "loose" }
    var name: String { flock?.name ?? String(localized: "Loose Tabs") }
}
