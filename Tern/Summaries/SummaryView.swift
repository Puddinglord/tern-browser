import SwiftUI

/// The folded page with its summary below, over the whole window.
struct SummaryView: View {
    let layout: WindowLayout
    let image: UIImage
    let tab: Tab

    @Environment(BrowserState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var text = ""
    @State private var status: String? = "Reading the page"
    @State private var errorMessage: String?
    @State private var isPartial = false
    @State private var attempt = 0
    @State private var opened = Date.now
    @State private var position = ScrollPosition(edge: .top)
    @AccessibilityFocusState private var isFocused: Bool

    private var fold: PageFold { state.fold }
    /// Words wait until the folded page is out of their way, and leave before it opens.
    private var appearing: Animation { reduceMotion ? Motion.fade : fold.isOpen ? .easeOut(duration: 0.24).delay(0.23) : .easeOut(duration: 0.1) }
    private var isBusy: Bool { status != nil && errorMessage == nil }
    private var isWaiting: Bool { isBusy && text.isEmpty }

    var body: some View {
        ZStack(alignment: .bottom) {
            Sky(isBusy: isWaiting)
            ScrollView {
                VStack(spacing: 0) {
                    header.opacity(fold.isOpen ? 1 : 0).animation(appearing, value: fold.isOpen).padding(.bottom, 16)
                    card
                    summary.padding(.top, 24).opacity(fold.isOpen ? 1 : 0).animation(appearing, value: fold.isOpen)
                }
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.top, layout.insets.top + 8)
                .padding(.bottom, max(layout.barHeight, 24) + 24)
            }
            .scrollClipDisabled()
            .mask { fadeAtEdges }
            .scrollDisabled(!fold.isOpen)
            .scrollPosition($position)
            .frame(width: layout.pageFrame.width)
            .position(x: layout.pageFrame.midX, y: layout.size.height / 2)
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .opacity(reduceMotion ? min(fold.fold, 1) : 1)
        .task(id: "\(fold.isOpen)\(attempt)") { if fold.isOpen { await run() } }
        .onChange(of: fold.isOpen, initial: true) { _, isOpen in
            guard isOpen else { return }
            fold.unfoldCard()
            isFocused = true
            opened = .now
        }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: fold.fold > 0.3) { !$0 && $1 }
        .sensoryFeedback(.impact(weight: .medium), trigger: fold.isOpen)
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.5), trigger: isBusy) { $0 && !$1 && errorMessage == nil }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
    }

    /// Text fades away before it reaches the clock or the bar.
    private var fadeAtEdges: some View {
        VStack(spacing: 0) {
            LinearGradient(stops: [.init(color: .clear, location: 0.55), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: layout.insets.top)
            Color.black
            // The bar has no background of its own, so text fades out above it.
            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .clear, location: 0.45)], startPoint: .top, endPoint: .bottom)
                .frame(height: layout.rail == nil ? layout.barHeight + 20 : 0)
        }
        .padding(.horizontal, -layout.size.width)
        .ignoresSafeArea()
    }

    private var header: some View {
        HStack(spacing: 10) {
            SiteIcon(url: tab.url, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(tab.displayTitle).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text("Summary").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: 300)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityFocused($isFocused)
    }

    private var card: some View {
        let page = layout.pageFrame
        let width = min(page.width * (isWaiting || reduceMotion ? 0.54 : 0.44), 260)
        // Sways by the clock. An animation that repeats forever would keep closed panels from ever leaving the screen.
        return TimelineView(.animation(minimumInterval: 1 / 30, paused: !isWaiting || !fold.isOpen || reduceMotion)) { context in
            FoldedPage(image: image, page: page, fold: reduceMotion ? 2 : fold.fold,
                       lean: isWaiting && !reduceMotion ? -2.2 * sin(max(context.date.timeIntervalSince(opened), 0) * 2) : 0)
        }
            .frame(width: width, height: width * page.height / 2 / page.width)
            .animation(reduceMotion ? Motion.fade : Motion.settle, value: isWaiting)
            .contentShape(.rect)
            .onTapGesture(perform: close)
            .accessibilityElement()
            .accessibilityLabel("Back to the page")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, close)
    }

    @ViewBuilder
    private var summary: some View {
        if let errorMessage {
            VStack(spacing: 16) {
                Text(errorMessage).multilineTextAlignment(.center)
                Button("Try Again") { attempt += 1 }.buttonStyle(.glass)
            }
            .transition(.blurReplace)
        } else if isWaiting {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text(status ?? "").foregroundStyle(.secondary).contentTransition(.opacity)
            }
            .transition(.opacity)
        } else {
            VStack(alignment: .leading, spacing: 18) {
                SummaryText(text: text, isWriting: isBusy)
                if !isBusy {
                    VStack(alignment: .leading, spacing: 6) {
                        if isPartial { Text("This page is very long, so the summary covers the first part.") }
                        Text("It can make mistakes, so check anything important.")
                    }
                    .font(.footnote).foregroundStyle(.secondary)
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func close() {
        withAnimation(reduceMotion ? nil : Motion.release) { position.scrollTo(edge: .top) }
        state.fold.close()
    }

    private func run() async {
        (text, status, errorMessage, isPartial) = ("", "Reading the page", nil, false)
        guard let webView = tab.page?.webView, let article = await Article.extract(from: webView) else {
            return fail("Tern couldn't read this page.")
        }
        do {
            let isPartial = try await Summarizer.summarize(article.summaryText, title: article.title, isPrivate: tab.isPrivate) { update in
                switch update {
                case .reading(let part, let total): status = "Reading part \(part) of \(total)"
                case .text(let content):
                    if text.isEmpty { withAnimation(.smooth(duration: 0.5)) { text = content } } else { text = content }
                }
            }
            withAnimation(.smooth) {
                state.summary = text
                self.isPartial = isPartial
                status = nil
            }
        } catch is CancellationError {
        } catch is Summarizer.TooShort {
            fail("There isn't enough text on this page to summarize.")
        } catch {
            fail(LanguageEngine.message(for: error))
        }
    }

    private func fail(_ message: String) { withAnimation(.smooth) { errorMessage = message } }
}

/// Stands in for the toolbar while a summary is open.
struct SummaryBar: View {
    let layout: WindowLayout

    @Environment(BrowserState.self) private var state
    @Environment(TabStore.self) private var store

    var body: some View {
        Group {
            if layout.rail == nil {
                BarRow(layout: layout) {
                    if state.summary != nil {
                        Label("Summarized by Apple Intelligence", icon: .mark)
                            .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                            .transition(.opacity)
                    }
                    Spacer(minLength: 12)
                    HStack(spacing: 14) { buttons }
                }
            } else {
                VStack(spacing: 14) { buttons }.padding(.vertical, 8)
            }
        }
        // Otherwise the row reads as one element.
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var buttons: some View {
        if state.summary != nil {
            Icon.copy.image.barCircle().barButton("Copy summary", action: copy).transition(.blurReplace)
        }
        Icon.close.image.barCircle().barButton("Close summary", action: { state.fold.close() })
    }

    private func copy() {
        UIPasteboard.general.string = state.summary
        store.message = String(localized: "Summary copied")
    }
}

/// Model output with "- " lines shown as a list. While it's being written, words come into focus as they arrive.
struct SummaryText: View {
    let text: String
    var isWriting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(text.split(separator: "\n").enumerated()), id: \.offset) { _, line in
                if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("• ") {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Circle().fill(.tint).frame(width: 7, height: 7).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 }
                        WrittenLine(text: markdown(line.dropFirst(2)), isWriting: isWriting)
                    }
                    .transition(.opacity)
                } else {
                    WrittenLine(text: markdown(line), isWriting: isWriting).transition(.opacity)
                }
            }
        }
        .font(.body)
        .lineSpacing(4)
    }

    private func markdown(_ line: Substring) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: String(line), options: options)) ?? AttributedString(line)
    }
}

private struct WrittenLine: View {
    let text: AttributedString
    let isWriting: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Set for good once the line appears while it's being written, so it never jumps back to plain text.
    @State private var hasStarted = false

    var body: some View {
        Group {
            if !reduceMotion, isWriting || hasStarted {
                let shown = hasStarted ? Double(text.characters.count) + FocusRenderer.spread : 0
                Text(text).animation(.easeOut(duration: 0.4)) { $0.textRenderer(FocusRenderer(shown: shown)) }
            } else {
                Text(text).textSelection(.enabled)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { hasStarted = isWriting }
    }
}

/// Draws text that sharpens from left to right.
nonisolated private struct FocusRenderer: TextRenderer {
    /// How many letters are coming into focus at once.
    static let spread = 24.0

    var shown: Double
    var animatableData: Double {
        get { shown }
        set { shown = newValue }
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        var index = 0.0
        for line in layout {
            // Whole lines are much quicker to draw than letters, and most of the text is done or still to come.
            let end = index + Double(line.reduce(0) { $0 + $1.count })
            if shown >= end + Self.spread || shown <= index {
                if shown > index { context.draw(line) }
                index = end
                continue
            }
            for run in line {
                for glyph in run {
                    let focus = min(max((shown - index) / Self.spread, 0), 1)
                    index += 1
                    if focus >= 1 {
                        context.draw(glyph)
                    } else if focus > 0 {
                        var soft = context
                        soft.opacity = focus
                        soft.addFilter(.blur(radius: (1 - focus) * 6))
                        soft.draw(glyph)
                    }
                }
            }
        }
    }

    /// Leaves room for the blur.
    var displayPadding: EdgeInsets { EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8) }
}
