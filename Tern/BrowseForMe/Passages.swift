import Foundation

/// Picks the parts of a page that have to do with a search, since the model on the device can only read a few pages' worth.
nonisolated enum Passages {
    private static let common: Set<String> = [
        "the", "and", "for", "are", "was", "what", "how", "who", "why", "when", "where", "which", "does", "did", "can", "with",
        "from", "that", "this", "you", "your", "best", "good", "top", "much", "many", "between", "near",
    ]

    /// The words that matter in a search, shortened so "recipes" also finds "recipe".
    static func terms(in query: String) -> [String] {
        let words = query.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        let useful = words.filter { ($0.count > 2 || $0.contains(where: \.isNumber)) && !common.contains($0) }
        return (useful.isEmpty ? words : useful).map { $0.count > 4 && $0.hasSuffix("s") ? String($0.dropLast()) : $0 }
    }

    /// The best passages for the search, in the order they're on the page.
    static func select(from text: String, for query: String, limit: Int) -> String {
        guard text.count > limit else { return text }
        let terms = terms(in: query)
        let passages = TextChunker.split(text, limit: 320).enumerated().map { index, passage in
            let lower = passage.lowercased()
            let hits = terms.filter { lower.contains($0) }.count
            // Facts tend to come with numbers, and pages tend to open with what they're about.
            let hasNumber = passage.contains(where: \.isNumber)
            let isProse = passage.count > 80
            let score = Double(hits) / Double(max(terms.count, 1)) * 3
                + (hasNumber ? 0.5 : 0) + (isProse ? 0.6 : 0) + 1.2 / Double(index + 1)
            return (index: index, text: passage, score: score)
        }
        var chosen: [(index: Int, text: String)] = []
        var room = limit
        for passage in passages.sorted(by: { $0.score > $1.score }) where passage.text.count < room {
            chosen.append((passage.index, passage.text))
            room -= passage.text.count + 1
        }
        return chosen.sorted { $0.index < $1.index }.map(\.text).joined(separator: "\n")
    }
}

/// What the model wrote, once it's been checked, with each find tied to where it came from.
nonisolated struct BrowseAnswer: Equatable {
    struct Find: Equatable, Identifiable {
        var id: Int
        var title: String
        var detail: String
        /// The source's place in the list, from 0.
        var source: Int

        /// Pages often say the same thing, and the model likes to list it once for each.
        func repeats(_ other: Find) -> Bool {
            if !title.isEmpty, title.localizedCaseInsensitiveCompare(other.title) == .orderedSame { return true }
            let words = { (find: Find) in Set(find.detail.lowercased().split { !$0.isLetter && !$0.isNumber }) }
            let mine = words(self), theirs = words(other)
            guard !mine.isEmpty, !theirs.isEmpty else { return false }
            return Double(mine.intersection(theirs).count) > 0.7 * Double(min(mine.count, theirs.count))
        }
    }

    var summary = ""
    var finds: [Find] = []

    init() {}

    /// - Parameters:
    ///   - finds: Lines like "- **Name**: Details. [1]".
    ///   - evidence: What each page said. A find that no page backs up is left out.
    ///   - isComplete: False while it's being written, when the last line isn't finished yet.
    init(summary: String, finds text: String, evidence: [String], isComplete: Bool) {
        self.summary = Self.withoutCitations(summary)
        if isComplete, !Self.isSupported(self.summary, by: evidence.joined(separator: "\n")) { self.summary = "" }
        for line in text.split(separator: "\n").dropLast(isComplete ? 0 : 1) {
            guard line.contains(/^\s*(?:[-*•]|\d+[.)])\s/) else { continue }
            let cited = line.matches(of: /\[(?:[Pp]ages? )?(\d+)/).last.flatMap { Int($0.1) }.map { $0 - 1 }
            let written = Self.withoutCitations(String(line).replacing(/^\s*(?:[-*•]|\d+[.)])\s+/, with: ""))
            let plain = written.replacing("**", with: "")
            let parts: [String] = if let named = written.wholeMatch(of: /\*\*(.+?)\s*:?\s*\*\*\s*[:–—-]?\s*(.*)/) {
                [String(named.1), String(named.2).replacing("**", with: "")]
            } else {
                plain.split(separator: /\s*:\s+/, maxSplits: 1).map(String.init)
            }
            guard let source = Self.source(of: plain, cited: cited, in: evidence) else { continue }
            // Without a name it's still a fact worth showing, and the other way around.
            let find = Find(id: finds.count, title: parts.count > 1 ? parts[0] : "", detail: parts.last ?? "", source: source)
            guard !plain.isEmpty, !finds.contains(where: { $0.repeats(find) }) else { continue }
            finds.append(find)
        }
    }

    /// The page a find really came from. The model often has the fact right and the page number wrong.
    /// Nil when no page backs it up.
    static func source(of text: String, cited: Int?, in evidence: [String]) -> Int? {
        let words = Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }.filter { $0.count > 3 }.map { $0.prefix(6) })
        guard !words.isEmpty else { return nil }
        let matches = evidence.indices.map { index -> Double in
            guard isSupported(text, by: evidence[index]) else { return 0 }
            let page = evidence[index].lowercased()
            return Double(words.filter { page.contains($0) }.count) / Double(words.count)
        }
        guard let best = matches.indices.max(by: { matches[$0] < matches[$1] }), matches[best] >= 0.4 else { return nil }
        // Pages on one subject share most of their words, so a close call goes to the page it named.
        if let cited, matches.indices.contains(cited), matches[cited] >= 0.4, matches[cited] > matches[best] - 0.12 { return cited }
        return best
    }

    static func withoutCitations(_ text: String) -> String {
        // Takes "page", "found in" and the like with it, when that's what led up to the number.
        text.replacing(/(?:(?:,\s*(?:as )?(?:featured|found|listed|seen|shown|described|mentioned|noted)(?: in| on| by)?|\s+(?:featured|found|listed|seen|described|mentioned) (?:in|on|by)))?(?:,?(?:\s+(?:on|in|from))?\s+[Pp]ages?)?\s*(?:\[(?:[Pp]ages? |[Ss]ources? )?\d{1,2}(?:\s*,\s*\d{1,2})*\]|\((?:[Pp]ages? |[Ss]ources? )?\d(?:\s*,\s*\d)*\))/, with: "")
            // What's left of "like this [1], [2]."
            .replacing(/(?:\s*,)+\s*(?=[.!?]|$)/, with: "")
            .trimmingCharacters(in: .whitespaces)
    }

    /// Small models make up numbers more than anything else, and those are easy to check.
    static func isSupported(_ text: String, by evidence: String) -> Bool {
        let known = Set(evidence.matches(of: /\d+/).map { String($0.0) })
        return text.matches(of: /\d+/).allSatisfy { known.contains(String($0.0)) }
    }
}
