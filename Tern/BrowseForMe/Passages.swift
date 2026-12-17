import Foundation
import NaturalLanguage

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

    /// What the pages have in common besides the search itself, from 0 to 1 by how many of them mention it.
    ///
    /// Pages about brownies keep coming back to "fudgy" and "cakey", and that's what the choice is about.
    /// Only things and qualities count, so this needs no list of words to skip in every language.
    static func themes(in pages: [String], for query: String) -> [String: Double] {
        let asked = Set(words(in: query))
        var counts: [String: Int] = [:]
        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        for page in pages {
            let page = String(page.prefix(20_000))
            var found = Set<String>()
            tagger.string = page
            tagger.enumerateTags(in: page.startIndex..<page.endIndex, unit: .word, scheme: .lexicalClass,
                                 options: [.omitPunctuation, .omitWhitespace]) { tag, range in
                if tag == .noun || tag == .adjective || tag == .otherWord { found.formUnion(words(in: String(page[range]))) }
                return true
            }
            for word in found.subtracting(asked) { counts[word, default: 0] += 1 }
        }
        return counts.filter { $0.value > 1 }.mapValues { Double($0) / Double(pages.count) }
    }

    /// Cut short, so "texture" and "textures" are the same.
    private static func words(in text: String) -> [String] {
        text.lowercased().split { !$0.isLetter }.filter { $0.count > 3 }.map { String($0.prefix(6)) }
    }

    /// Where a page explains or compares, rather than lists. Other languages do without.
    private static let reasons = [
        "because", "if you", "instead", " than ", "rather", "unlike", "while ", "whereas", "but ", "depends", "differen", "prefer",
        "avoid", "don't", "don’t", "mistake", "secret", "tip", "best for", "ideal", "worth", "which means", "that's why", "so that", " vs",
    ]

    /// The passages that help the most with the search, in the order they're on the page.
    /// - Parameter themes: From `themes(in:for:)`. Each passage it takes makes the same themes count for less, so it covers more of them.
    static func select(from text: String, for query: String, themes: [String: Double] = [:], limit: Int) -> String {
        guard text.count > limit else { return text }
        let terms = terms(in: query)
        var seen = Set<String>()
        var left = split(text).enumerated().compactMap { index, passage -> (index: Int, text: String, words: Set<String>, score: Double)? in
            // Page descriptions are often the first paragraph again.
            guard passage.count > 24, seen.insert(String(passage.prefix(60))).inserted else { return nil }
            let lower = passage.lowercased()
            let hits = Double(terms.filter { lower.contains($0) }.count) / Double(max(terms.count, 1))
            let explains = Double(min(reasons.filter { lower.contains($0) }.count, 3))
            // Pages tend to open with what they're about.
            let score = hits * 1.2 + explains * 0.45 + (passage.contains(where: \.isNumber) ? 0.25 : 0) + 1.5 / Double(index + 1)
            return (index, passage, Set(words(in: passage)), score)
        }
        var chosen: [(index: Int, text: String)] = [], room = limit, covered: [String: Int] = [:]
        while room > 80, let best = left.indices.max(by: { value(left[$0]) < value(left[$1]) }) {
            let passage = left.remove(at: best)
            guard passage.text.count < room else { continue }
            chosen.append((passage.index, passage.text))
            room -= passage.text.count + 1
            for word in passage.words { covered[word, default: 0] += 1 }
        }
        return chosen.sorted { $0.index < $1.index }.map(\.text).joined(separator: "\n")

        func value(_ passage: (index: Int, text: String, words: Set<String>, score: Double)) -> Double {
            let news = passage.words.reduce(0) { $0 + (themes[$1] ?? 0) / Double(1 + covered[$1, default: 0]) }
            return passage.score + min(news, 4) * 0.6
        }
    }

    /// Paragraphs, with long ones split between sentences and headings kept with what follows them.
    private static func split(_ text: String) -> [String] {
        var passages: [String] = [], heading = ""
        for line in text.split(whereSeparator: \.isNewline) {
            let line = line.trimmingCharacters(in: .whitespaces)
            if line.count < 45 {
                heading = line
                continue
            }
            var passage = heading.isEmpty ? "" : heading + ": "
            heading = ""
            let sentences = NLTokenizer(unit: .sentence)
            sentences.string = line
            for range in sentences.tokens(for: line.startIndex..<line.endIndex) {
                if !passage.isEmpty, passage.count + line[range].count > 340 {
                    passages.append(passage.trimmingCharacters(in: .whitespaces))
                    passage = ""
                }
                passage += line[range]
            }
            passages.append(passage.trimmingCharacters(in: .whitespaces))
        }
        return passages
    }
}

/// What each page said, made ready for checking against, as that happens over and over while the answer is written.
nonisolated struct BrowseEvidence {
    struct Page {
        /// The first line, which names the page.
        let title: String
        let text: String
        let numbers: Set<String>
    }

    let pages: [Page]
    let numbers: Set<String>

    init(_ texts: [String]) {
        pages = texts.map { text in
            let text = text.lowercased()
            return Page(title: text.split(separator: "\n").first.map(String.init) ?? "", text: text, numbers: Self.numbers(in: text))
        }
        numbers = pages.reduce(into: []) { $0.formUnion($1.numbers) }
    }

    /// Small models make up numbers more than anything else, and those are easy to check.
    static func numbers(in text: String) -> Set<String> { Set(text.matches(of: /\d+/).map { String($0.0) }) }
    func supports(_ text: String) -> Bool { Self.numbers(in: text).isSubset(of: numbers) }
}

/// What the model wrote, once it's been checked, with each point tied to the page it came from.
nonisolated struct BrowseAnswer: Equatable {
    struct Point: Equatable, Identifiable {
        var id: Int
        var title: String
        var detail: String
        /// The source's place in the list, from 0.
        var source: Int

        /// Pages often say the same thing, and the model likes to list it once for each.
        func repeats(_ other: Point) -> Bool {
            if !title.isEmpty, title.localizedCaseInsensitiveCompare(other.title) == .orderedSame { return true }
            let words = { (point: Point) in Set(point.detail.lowercased().split { !$0.isLetter && !$0.isNumber }) }
            let mine = words(self), theirs = words(other)
            guard !mine.isEmpty, !theirs.isEmpty else { return false }
            return Double(mine.intersection(theirs).count) > 0.7 * Double(min(mine.count, theirs.count))
        }
    }

    /// The big picture, in a few sentences.
    var overview = ""
    /// What the different ways to go have in common, like "Pick your texture".
    var heading = ""
    var ways: [Point] = []
    var picks: [Point] = []
    var tips: [Point] = []
    /// Searches that go deeper.
    var next: [String] = []

    var isEmpty: Bool { self == BrowseAnswer() }

    init() {}

    /// - Parameters:
    ///   - written: What the model wrote for each question so far.
    ///   - evidence: What each page said. A point that no page backs up is left out.
    ///   - isComplete: False while the last one is being written, when its last line isn't finished yet.
    init(_ written: [BrowseQuestion: String], evidence: BrowseEvidence, isComplete: Bool) {
        let last = BrowseQuestion.allCases.last { written[$0] != nil }
        func lines(_ question: BrowseQuestion) -> [Substring] {
            (written[question] ?? "").split(whereSeparator: \.isNewline).dropLast(isComplete || question != last ? 0 : 1)
        }
        overview = (written[.overview] ?? "").split(whereSeparator: \.isNewline)
            .map { Self.supported(Self.plain(String($0)), by: evidence) }.filter { !$0.isEmpty }.joined(separator: "\n\n")
        if isComplete || last != .overview { overview = Self.finished(overview) }

        let isItem = { (line: Substring) in line.contains(/^\s*(?:[-*•]|\d+[.)])\s/) }
        if let first = lines(.ways).first, !isItem(first) {
            let text = Self.plain(String(first)).trimmingCharacters(in: CharacterSet(charactersIn: "#:. "))
            if text.count < 48 { heading = text }
        }
        ways = Self.points(lines(.ways).filter(isItem), evidence: evidence, needsDetail: true)
        // Something it already described doesn't need to be picked as well.
        picks = Self.points(lines(.picks).filter(isItem), evidence: evidence, needsDetail: true, besides: ways)
        tips = Self.points(lines(.tips).filter(isItem), evidence: evidence, besides: ways + picks)
        for line in lines(.next).filter(isItem) {
            let text = Self.plain(Self.withoutBullet(line)).split(separator: ":").first.map(String.init) ?? ""
            let search = text.trimmingCharacters(in: CharacterSet(charactersIn: " .\"“”"))
            if (4...60).contains(search.count), !next.contains(search) { next.append(search) }
        }
        next = Array(next.prefix(3))
    }

    private static func points(_ lines: [Substring], evidence: BrowseEvidence, needsDetail: Bool = false, besides others: [Point] = []) -> [Point] {
        var points: [Point] = []
        for line in lines {
            let cited = line.matches(of: /\[(?:[Pp]ages? )?(\d+)/).last.flatMap { Int($0.1) }.map { $0 - 1 }
            let written = withoutCitations(withoutBullet(line))
            var title = "", detail = written
            if let named = written.wholeMatch(of: /\*\*(.+?)\s*:?\s*\*\*\s*[:–—-]?\s*(.*)/) {
                (title, detail) = (String(named.1), String(named.2))
            } else if needsDetail, let colon = written.firstMatch(of: /\s*:\s+/) {
                (title, detail) = (String(written[..<colon.range.lowerBound]), String(written[colon.range.upperBound...]))
            }
            title = plain(title)
            guard evidence.supports(title) else { continue }
            detail = finished(supported(plain(detail), by: evidence))
            // A name on its own is only a link, and this is meant to say more than that.
            guard !detail.isEmpty, let source = source(of: detail, named: title, cited: cited, in: evidence) else { continue }
            let point = Point(id: points.count, title: title, detail: detail, source: source)
            if !(points + others).contains(where: { $0.repeats(point) }) { points.append(point) }
        }
        return points
    }

    /// The page a point really came from. The model often has the fact right and the page number wrong.
    /// Nil when no page backs it up.
    static func source(of detail: String, named title: String = "", cited: Int?, in evidence: BrowseEvidence) -> Int? {
        func words(_ text: String) -> Set<Substring> {
            Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }.filter { $0.count > 3 }.map { $0.prefix(6) })
        }
        let text = title + " " + detail
        let name = words(title), words = words(text)
        guard !words.isEmpty else { return nil }
        let numbers = BrowseEvidence.numbers(in: text)
        let matches = evidence.pages.map { page -> Double in
            let match = Double(words.filter { page.text.contains($0) }.count) / Double(words.count)
            // Its numbers are somewhere, so the page that has them is likelier than one that doesn't.
            return numbers.isSubset(of: page.numbers) ? match : match * 0.6
        }
        // Something named like a page is most likely that page.
        let ranks = matches.indices.map { index -> Double in
            guard matches[index] >= 0.35 else { return 0 }
            let shared = name.filter { evidence.pages[index].title.contains($0) }
            return matches[index] + (name.isEmpty ? 0 : 0.4 * Double(shared.count) / Double(name.count))
        }
        guard let best = ranks.indices.max(by: { ranks[$0] < ranks[$1] }), ranks[best] > 0 else { return nil }
        // Pages on one subject share most of their words, so a close call goes to the page it cited.
        if let cited, ranks.indices.contains(cited), ranks[cited] > 0, ranks[cited] > ranks[best] - 0.12 { return cited }
        return best
    }

    /// Leaves out sentences with a number no page gave. The rest still stands.
    static func supported(_ text: String, by evidence: BrowseEvidence) -> String {
        guard !evidence.supports(text) else { return text }
        let sentences = NLTokenizer(unit: .sentence)
        sentences.string = text
        return sentences.tokens(for: text.startIndex..<text.endIndex).map { String(text[$0]) }
            .filter(evidence.supports).joined().trimmingCharacters(in: .whitespaces)
    }

    /// Drops a last sentence that was cut off when the model ran out of room.
    static func finished(_ text: String) -> String {
        guard let last = text.last, !".!?…。！？)\"”".contains(last) else { return text }
        guard let end = text.lastIndex(where: { ".!?。！？".contains($0) }) else { return text }
        return String(text[...end])
    }

    private static func withoutBullet(_ line: Substring) -> String {
        String(line.replacing(/^\s*(?:(?:[-*•]|\d+[.)])\s+)+/, with: ""))
    }

    private static func plain(_ text: String) -> String {
        withoutCitations(text).replacing("**", with: "").replacing(/(^|\s)\*(\S[^*]*)\*/) { "\($0.1)\($0.2)" }
    }

    static func withoutCitations(_ text: String) -> String {
        // Takes a leftover like "[none]" out, then "page", "found in" and the like with it, when that's what led up to the number.
        text.replacing(/\s*\[\D{1,40}\]\s*$/, with: "").replacing(/(?:(?:,\s*(?:as )?(?:featured|found|listed|seen|shown|described|mentioned|noted)(?: in| on| by)?|\s+(?:featured|found|listed|seen|described|mentioned) (?:in|on|by)))?(?:,?(?:\s+(?:on|in|from))?\s+[Pp]ages?)?\s*[—–]?\s*(?:\[(?:[Pp]ages? |[Ss]ources? )?\d{1,2}(?:\s*,\s*\d{1,2})*\]|\((?:[Pp]ages? |[Ss]ources? )?\d(?:\s*,\s*\d)*\))/, with: "")
            // What's left of "like this [1], [2]."
            .replacing(/(?:\s*,)+\s*(?=[.!?]|$)/, with: "")
            .trimmingCharacters(in: .whitespaces)
    }
}
