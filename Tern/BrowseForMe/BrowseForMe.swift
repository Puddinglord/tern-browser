import FoundationModels
import ImageIO
import SwiftUI
import WebKit

/// Reads the top results for a search and writes one answer, with Apple's model on this device.
/// Only the search engine and the sites themselves are asked for anything. Nothing here is saved.
///
/// This depends on the layout of search engines' results pages, so an engine can break it at any time.
/// To remove it, delete this folder and the few places that mention `BrowseForMe`.
@Observable
final class BrowseForMe {
    struct Source: Identifiable, Equatable {
        enum State { case loading, read, skipped }

        var url: URL
        var title: String
        /// The site's name, known before a search engine's link has been followed.
        var host: String
        /// What the search engine says about it, for when the page itself can't be read.
        var snippet = ""
        var state = State.loading
        var picture: UIImage?
        let id = UUID()
    }

    enum Phase: Equatable { case searching, reading, writing, done, failed(Problem) }
    enum Problem: Error, Equatable { case noResults, other(String) }

    private struct Page {
        var url: URL
        var text: String
        var picture: URL?
        var userAgent = ""
    }

    static var isAvailable: Bool { SystemLanguageModel.default.isAvailable }

    let query: String
    private(set) var phase = Phase.searching
    private(set) var sources: [Source] = []
    private(set) var answer = BrowseAnswer()
    @ObservationIgnored private var finished: Date?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private let pictures = URLSession(configuration: .ephemeral)

    init(query: String) { self.query = query }

    var isBusy: Bool { phase == .searching || phase == .reading || phase == .writing }

    /// Whether asking again would likely say the same. News and prices don't keep for long.
    var isFresh: Bool { phase == .done && finished.map { -$0.timeIntervalSinceNow < 3600 } == true }

    func start(searchURL: URL) {
        work?.cancel()
        (phase, sources, answer) = (.searching, [], BrowseAnswer())
        work = Task { await run(searchURL) }
    }

    func stop() { work?.cancel() }

    /// With links, for pasting somewhere else.
    var plainText: String {
        func list(_ points: [BrowseAnswer.Point]) -> String {
            points.map { point in
                let text = [point.title, point.detail].filter { !$0.isEmpty }.joined(separator: ": ")
                return "- \(text)\n  \(sources[point.source].url.absoluteString)"
            }.joined(separator: "\n")
        }
        return [query, answer.overview, answer.heading, list(answer.ways), list(answer.picks), list(answer.tips)]
            .filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    // MARK: Steps

    private func run(_ searchURL: URL) async {
        do {
            // Also gets the model loaded while the pages are.
            async let kind = kind()
            // Making a web view holds up the screen, so the answer page finishes opening first.
            try await Task.sleep(for: .milliseconds(350))
            await ContentBlocker.shared.prepare()
            let store = WKWebsiteDataStore.nonPersistent()
            let found = try await results(on: searchURL, in: store)
            withAnimation(Motion.settle) { (sources, phase) = (found, .reading) }
            let evidence = await readPages(in: store)
            try Task.checkCancellation()
            guard !evidence.isEmpty else { throw Problem.noResults }
            phase = .writing
            try await write(from: evidence, kind: await kind)
            try Task.checkCancellation()
            guard !answer.overview.isEmpty || !answer.ways.isEmpty else { throw Problem.noResults }
            finished = .now
            withAnimation(Motion.settle) { phase = .done }
        } catch {
            guard !Task.isCancelled else { return }
            withAnimation(Motion.settle) { phase = .failed(error as? Problem ?? .other(LanguageEngine.message(for: error, isPage: false))) }
        }
    }

    private func results(on url: URL, in store: WKWebsiteDataStore) async throws -> [Source] {
        guard let file = Bundle.main.url(forResource: "SearchResults", withExtension: "js"),
              let script = try? String(contentsOf: file, encoding: .utf8) else { throw Problem.noResults }
        let page = await HiddenPage.make(in: store)
        let found = await page.load(url, within: .seconds(8)) { webView -> [Source]? in
            guard let json = try? await webView.callAsyncJavaScript(script, contentWorld: .defaultClient) as? String,
                  let items = try? JSONDecoder().decode([[String: String]].self, from: Data(json.utf8)) else { return nil }
            let sources = items.compactMap { item -> Source? in
                guard let url = item["url"].flatMap(URL.init), url.isWebPage else { return nil }
                return Source(url: url, title: item["title"] ?? url.displayHost, host: item["host"] ?? url.displayHost, snippet: item["snippet"] ?? "")
            }
            return sources.isEmpty ? nil : sources
        }
        try Task.checkCancellation()
        guard let found else { throw Problem.noResults }
        return Array(found.prefix(5))
    }

    /// Reads the pages side by side. After a few seconds three are enough, so one slow site doesn't hold up the answer.
    /// - Returns: What each source says, by its place in `sources`.
    private func readPages(in store: WKWebsiteDataStore) async -> [Int: String] {
        let urls = sources.map(\.url)
        var pages: [Int: Page] = [:]
        await withTaskGroup(of: (index: Int, page: Page?)?.self) { group in
            for (index, url) in urls.enumerated() {
                group.addTask {
                    // Google turns away its own links when they're all opened at the same instant.
                    try? await Task.sleep(for: .milliseconds(200 * index))
                    return (index, await Self.read(url, in: store))
                }
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(5))
                return nil
            }
            var left = urls.count, isLate = false
            for await result in group {
                if let result {
                    left -= 1
                    pages[result.index] = result.page
                    withAnimation(Motion.settle) { sources[result.index].state = result.page == nil ? .skipped : .read }
                    if let page = result.page {
                        // Where the link really led.
                        sources[result.index].url = page.url
                        sources[result.index].host = page.url.displayHost
                        showPicture(of: page, for: sources[result.index].id)
                    }
                } else {
                    isLate = true
                }
                if left == 0 || isLate && pages.count >= 3 { break }
            }
            group.cancelAll()
        }
        var evidence: [Int: String] = [:]
        for index in sources.indices {
            if let page = pages[index] {
                evidence[index] = page.text
            } else {
                sources[index].state = .skipped
                // The search engine's own few lines still say something about it.
                if sources[index].snippet.count > 60 { evidence[index] = sources[index].snippet }
            }
        }
        return evidence
    }

    private static func read(_ url: URL, in store: WKWebsiteDataStore) async -> Page? {
        let page = await HiddenPage.make(in: store)
        var tries = 0
        return await page.load(url, within: .seconds(8)) { webView -> Page? in
            guard let article = await Article.extract(from: webView) else { return nil }
            tries += 1
            // Some pages fill in their text a moment after they open.
            guard article.isReadable || article.pageText.count > (tries < 6 ? 1_500 : 300) else { return nil }
            let script = """
            const meta = name => document.querySelector(`meta[property="${name}"], meta[name="${name}"]`)?.content?.trim() ?? '';
            return [meta('og:description') || meta('description'), meta('og:image') && new URL(meta('og:image'), location.href).href, navigator.userAgent];
            """
            let about = (try? await webView.callAsyncJavaScript(script, contentWorld: .defaultClient) as? [String]) ?? []
            // Kept in memory only, as these pages aren't in history either.
            await SiteIcons.shared.update(from: webView, isPrivate: true)
            return Page(url: webView.url ?? url, text: [about.first ?? "", article.summaryText].filter { !$0.isEmpty }.joined(separator: "\n"),
                        picture: about.dropFirst().first.flatMap(URL.init).flatMap { $0.isWebPage ? $0 : nil }, userAgent: about.last ?? "")
        }
    }

    private func showPicture(of page: Page, for id: UUID) {
        guard let picture = page.picture else { return }
        var request = URLRequest(url: picture)
        request.setValue(page.userAgent, forHTTPHeaderField: "User-Agent")
        Task {
            guard let (data, _) = try? await pictures.data(for: request), let image = await Self.thumbnail(data),
                  let index = sources.firstIndex(where: { $0.id == id }) else { return }
            withAnimation(Motion.settle) { sources[index].picture = image }
        }
    }

    @concurrent
    nonisolated private static func thumbnail(_ data: Data) async -> UIImage? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: 600] as CFDictionary
        return CGImageSourceCreateWithData(data as CFData, nil)
            .flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, options) }
            .map { UIImage(cgImage: $0) }
    }

    private func kind() async -> BrowseQuestion.Kind {
        let session = LanguageEngine.onDevice.session(instructions: BrowseQuestion.Kind.instructions)
        let reply = try? await session.respond(to: "\(query):", options: GenerationOptions(temperature: 0, maximumResponseTokens: 5))
        return BrowseQuestion.Kind(reply: reply?.content ?? "")
    }

    /// What the model gets to see. Sorting through whole pages takes a while, so it's done away from the screen.
    private struct Material {
        var text: String
        var evidence: BrowseEvidence
        var instructions: String
    }

    @concurrent
    nonisolated private static func material(from pages: [(title: String, text: String)], for query: String, room: Int) async -> Material {
        let themes = Passages.themes(in: pages.map(\.text), for: query)
        var parts = pages.map { _ in "" }, left = room
        // Pages with little to say leave room for the rest.
        for (done, index) in pages.indices.sorted(by: { pages[$0].text.count < pages[$1].text.count }).enumerated() {
            parts[index] = Passages.select(from: pages[index].text, for: query, themes: themes, limit: left / (pages.count - done))
            left -= parts[index].count
        }
        // The model sees 1, 2, 3 without gaps. Gaps make it count wrong.
        let text = pages.indices.map { "[\($0 + 1)] \(pages[$0].title)\n\(parts[$0])" }.joined(separator: "\n\n")
        return Material(text: text, evidence: BrowseEvidence(pages.indices.map { "\(pages[$0].title)\n\(parts[$0])" }),
                        instructions: BrowseQuestion.instructions(for: parts.joined(separator: "\n")))
    }

    private func write(from evidence: [Int: String], kind: BrowseQuestion.Kind) async throws {
        let order = evidence.keys.sorted()
        let pages = order.map { (title: sources[$0].title, text: evidence[$0]!) }
        // The answer is longer than a summary, so it needs more of the model's room.
        var room = try await LanguageEngine.onDevice.characterLimit() * 5 / 6
        var material = await Self.material(from: pages, for: query, room: room)
        var session = LanguageEngine.onDevice.session(instructions: material.instructions)
        var written: [BrowseQuestion: String] = [:]
        var isNew = true, shown = ContinuousClock.now

        var questions = kind.questions[...]
        while let question = questions.first {
            do {
                let prompt = question.prompt(for: query, kind: kind, material: isNew ? material.text : nil)
                let options = GenerationOptions(temperature: 0.3, maximumResponseTokens: question.maximumTokens)
                var lines = 0
                for try await partial in session.streamResponse(to: prompt, options: options) {
                    written[question] = partial.content
                    if question == .overview {
                        // Words arrive faster than anyone reads.
                        guard ContinuousClock.now - shown > .milliseconds(120) else { continue }
                        shown = .now
                    } else {
                        // Points appear once their line is done, so there's nothing new to check before that.
                        let count = partial.content.utf8.count { $0 == UInt8(ascii: "\n") }
                        guard count != lines else { continue }
                        lines = count
                    }
                    await show(written, evidence: material.evidence, isComplete: false, order: order)
                }
                isNew = false
            } catch where LanguageEngine.isTooLong(error) && room > 1_500 {
                // Some languages take far more of the model's room than others. Asks the same thing again with less to read.
                room /= 2
                material = await Self.material(from: pages, for: query, room: room)
                session = LanguageEngine.onDevice.session(instructions: material.instructions)
                isNew = true
                continue
            } catch {
                try Task.checkCancellation()
                // What's already there is worth more than an error.
                guard question != .overview else { throw error }
            }
            questions.removeFirst()
            await show(written, evidence: material.evidence, isComplete: questions.isEmpty, order: order)
            try Task.checkCancellation()
        }
        #if DEBUG
        rawText = "\(kind)\n" + BrowseQuestion.allCases.compactMap { written[$0] }.joined(separator: "\n~\n")
        #endif
    }

    /// - Parameter order: The place in `sources` of each page the model was given.
    private func show(_ written: [BrowseQuestion: String], evidence: BrowseEvidence, isComplete: Bool, order: [Int]) async {
        let next = await Self.checked(written, evidence: evidence, isComplete: isComplete, order: order)
        if !Task.isCancelled, next != answer { withAnimation(.smooth(duration: 0.4)) { answer = next } }
    }

    /// Checking every word against the pages takes longer than a frame, so it's done away from the screen.
    @concurrent
    nonisolated private static func checked(_ written: [BrowseQuestion: String], evidence: BrowseEvidence, isComplete: Bool, order: [Int]) async -> BrowseAnswer {
        var next = BrowseAnswer(written, evidence: evidence, isComplete: isComplete)
        for list in [\BrowseAnswer.ways, \.picks, \.tips] {
            for index in next[keyPath: list].indices { next[keyPath: list][index].source = order[next[keyPath: list][index].source] }
        }
        return next
    }

    #if DEBUG
    /// What the model wrote before it was taken apart, for trying out prompts.
    @ObservationIgnored private(set) var rawText = ""
    #endif
}
