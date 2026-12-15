import SwiftUI

struct SummaryView: View {
    let tab: Tab

    @State private var text = ""
    @State private var status: String? = "Reading the page"
    @State private var errorMessage: String?
    @State private var isPartial = false
    @State private var attempt = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Label("Summary", icon: .summarize).font(.subheadline.weight(.semibold)).foregroundStyle(.tint)
                Text(tab.displayTitle).font(.title2.bold()).accessibilityAddTraits(.isHeader)

                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.secondary)
                    Button("Try Again") { attempt += 1 }.buttonStyle(.glass)
                } else {
                    SummaryText(text: text)
                    if let status, text.isEmpty {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(status).foregroundStyle(.secondary)
                        }
                    }
                    if isPartial {
                        Text("This page is very long, so the summary covers the first part.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if status == nil {
                        Text("Written by Apple Intelligence. Check anything important.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task(id: attempt) { await run() }
    }

    private func run() async {
        (text, status, errorMessage, isPartial) = ("", "Reading the page", nil, false)
        guard let webView = tab.page?.webView, let article = await Article.extract(from: webView) else {
            errorMessage = "Tern couldn't read this page."
            return
        }
        do {
            isPartial = try await Summarizer.summarize(article.summaryText, title: article.title) { update in
                switch update {
                case .reading(let part, let total): status = "Reading part \(part) of \(total)"
                case .text(let content): text = content
                }
            }
            status = nil
        } catch is CancellationError {
        } catch is Summarizer.TooShort {
            errorMessage = "There isn't enough text on this page to summarize."
        } catch {
            errorMessage = LanguageEngine.message(for: error)
        }
    }
}

/// Model output with "- " lines shown as a list.
struct SummaryText: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(text.split(separator: "\n").enumerated()), id: \.offset) { _, line in
                if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("• ") {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Circle().fill(.tint).frame(width: 5, height: 5).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 4 }
                        Text(markdown(line.dropFirst(2)))
                    }
                } else {
                    Text(markdown(line))
                }
            }
        }
        .font(.body)
        .lineSpacing(4)
        .textSelection(.enabled)
    }

    private func markdown(_ line: Substring) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: String(line), options: options)) ?? AttributedString(line)
    }
}
