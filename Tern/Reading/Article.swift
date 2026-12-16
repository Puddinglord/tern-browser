import SwiftUI
import WebKit

/// The readable part of a web page.
struct Article: Codable, Equatable {
    struct Block: Codable, Equatable {
        enum Kind: String, Codable { case heading, subheading, paragraph, item, quote, code, image }
        var kind: Kind
        var runs: [Run] = []
        var source: URL?
        var number: Int?
    }

    struct Run: Codable, Equatable {
        var text: String
        var link: URL?
        var bold = false
        var italic = false
    }

    var title: String
    var byline: String?
    var site: String
    var blocks: [Block]
    /// All visible text on the page, used when it doesn't look like an article.
    var pageText: String

    var text: String {
        blocks.map { $0.runs.map(\.text).joined() }.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    var isReadable: Bool { text.count >= 600 }

    /// What to summarize: the article when there is one, otherwise the whole page.
    var summaryText: String { isReadable ? text : pageText }

    static func extract(from webView: WKWebView) async -> Article? {
        guard let file = Bundle.main.url(forResource: "ArticleExtractor", withExtension: "js"),
              let script = try? String(contentsOf: file, encoding: .utf8),
              let json = try? await webView.callAsyncJavaScript(script, contentWorld: .defaultClient) as? String
        else { return nil }
        return try? JSONDecoder().decode(Article.self, from: Data(json.utf8))
    }
}

extension Article.Block {
    var attributedText: AttributedString {
        runs.reduce(into: AttributedString()) { result, run in
            var part = AttributedString(run.text)
            part.link = run.link
            var intent: InlinePresentationIntent = []
            if run.bold { intent.insert(.stronglyEmphasized) }
            if run.italic { intent.insert(.emphasized) }
            if !intent.isEmpty { part.inlinePresentationIntent = intent }
            result += part
        }
    }
}
