import SwiftUI

/// The answer to a search over the same sky as page summaries: its sources in a row, then what they say.
struct BrowseForMeView: View {
    let layout: WindowLayout
    let model: BrowseForMe
    let onOpen: (URL) -> Void

    @Environment(BrowserState.self) private var state
    @Environment(AppSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var isFocused: Bool

    private var isWaiting: Bool { model.isBusy && model.answer == BrowseAnswer() }

    var body: some View {
        ZStack(alignment: barAlignment) {
            Sky(isBusy: isWaiting)
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header.padding(.horizontal, 24)
                    sources
                    Group {
                        if case .failed(let problem) = model.phase { failure(problem) } else if isWaiting { progress } else { answer }
                    }
                    .padding(.horizontal, 24)
                }
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.top, layout.insets.top + 20)
                .padding(.bottom, max(layout.barHeight, 24) + 24)
            }
            .scrollIndicators(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    // The buttons float over the sky, so text fades out before it reaches them.
                    LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .clear, location: 0.6)], startPoint: .top, endPoint: .bottom)
                        .frame(height: layout.rail == nil ? layout.barHeight + 28 : 0)
                }
            }
            .onScrollPhaseChange { old, _, context in
                // Pulling down past the top puts it away, like a page summary.
                if old == .interacting, context.geometry.contentOffset.y < -80 { state.closeBrowse() }
            }
            .frame(width: layout.pageFrame.width)
            .position(x: layout.pageFrame.midX, y: layout.size.height / 2)
            bar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.6), trigger: model.sources.filter { $0.state == .read }.count) { $1 > $0 }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: isWaiting) { $0 && !$1 }
        .onAppear { isFocused = true }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { state.closeBrowse() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Browse for Me", icon: .browseForMe).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            Text(model.query).font(.largeTitle.bold()).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityFocused($isFocused)
    }

    // MARK: Sources

    private var sources: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 12) {
                if model.sources.isEmpty, model.isBusy {
                    ForEach(0..<3, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.background.opacity(0.35)).frame(width: 168, height: 168)
                    }
                    .transition(.opacity)
                }
                ForEach(Array(model.sources.enumerated()), id: \.element.id) { index, source in
                    Button { onOpen(source.url) } label: { SourceCard(source: source, number: index + 1) }
                        .buttonStyle(PressFeedback())
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.86).combined(with: .opacity)
                            .animation(Motion.settle.delay(Double(index) * 0.06)))
                }
            }
            .padding(.horizontal, 24)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private var progress: some View {
        let read = model.sources.filter { $0.state != .loading }.count
        return HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Group {
                switch model.phase {
                case .searching: Text("Searching")
                case .reading: Text("Read \(read) of \(model.sources.count) pages")
                default: Text("Writing")
                }
            }
            .foregroundStyle(.secondary)
            .contentTransition(.numericText())
        }
        .transition(.opacity)
    }

    // MARK: Answer

    private var answer: some View {
        VStack(alignment: .leading, spacing: 22) {
            if !model.answer.summary.isEmpty {
                SummaryText(text: model.answer.summary, isWriting: model.phase == .writing).font(.title3)
            }
            if !model.answer.finds.isEmpty {
                VStack(spacing: 0) {
                    ForEach(model.answer.finds) { find in
                        if find.id > 0 { Divider().padding(.leading, 56) }
                        FindRow(find: find, source: model.sources[find.source]) { onOpen(model.sources[find.source].url) }
                            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 14)))
                    }
                }
                .background(.background.opacity(0.62), in: .rect(cornerRadius: 24, style: .continuous))
            }
            if model.phase == .done {
                Text("Written on this device by Apple Intelligence. It can make mistakes, so check anything important.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func failure(_ problem: BrowseForMe.Problem) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            switch problem {
            case .noResults: Text("Tern couldn't read the results for this search.")
            case .other(let message): Text(message)
            }
            Button("Try Again") { model.start(searchURL: settings.searchURL(for: model.query)) }.buttonStyle(.glassProminent)
            // Another search engine only gets the search when asked to.
            if problem == .noResults, settings.searchEngine != .duckDuckGo {
                Button("Try with DuckDuckGo") { model.start(searchURL: SearchEngine.duckDuckGo.searchURL(for: model.query)) }
                    .buttonStyle(.glass)
            }
        }
        .transition(.opacity)
    }

    // MARK: Bar

    private var barAlignment: Alignment {
        switch layout.rail {
        case .leading: .bottomLeading
        case .trailing: .bottomTrailing
        case nil: .bottom
        }
    }

    @ViewBuilder
    private var bar: some View {
        Group {
            if layout.rail == nil {
                BarRow(layout: layout) {
                    Label("All Results", icon: .search).labelStyle(.titleAndIcon).font(.subheadline.weight(.medium))
                        .padding(.horizontal, 16).frame(height: 38).readableGlass()
                        .barButton("All Results", action: openResults)
                    Spacer(minLength: 12)
                    HStack(spacing: 14) { buttons }
                }
            } else {
                VStack(spacing: 14) {
                    Icon.search.image.barCircle().barButton("All Results", action: openResults)
                    buttons
                }
                .padding(.vertical, 8)
                .frame(width: layout.railWidth)
                .padding(.bottom, max(layout.insets.bottom, 18))
            }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var buttons: some View {
        if model.phase == .done {
            Icon.copy.image.font(.body).frame(width: 38, height: 38).readableGlass(in: .circle)
                .barButton("Copy answer", action: copy).transition(.blurReplace)
        }
        Icon.close.image.font(.body).frame(width: 38, height: 38).readableGlass(in: .circle)
            .barButton("Close", action: { state.closeBrowse() })
    }

    @Environment(TabStore.self) private var store

    private func openResults() { onOpen(settings.searchURL(for: model.query)) }

    private func copy() {
        UIPasteboard.general.string = model.plainText
        store.message = String(localized: "Answer copied")
    }
}

/// One page it's reading, with the picture the page picked for itself.
private struct SourceCard: View {
    let source: BrowseForMe.Source
    let number: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Rectangle().fill(.tint.opacity(0.12))
                if let picture = source.picture {
                    Image(uiImage: picture).resizable().scaledToFill().transition(.opacity)
                } else {
                    SiteIcon(url: source.url, size: 34)
                }
            }
            .frame(width: 168, height: 92)
            .clipped()
            VStack(alignment: .leading, spacing: 4) {
                Text(source.title).font(.footnote.weight(.semibold)).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
                HStack(spacing: 5) {
                    Text(source.host).lineLimit(1)
                    Spacer(minLength: 0)
                    if source.state == .loading { ProgressView().controlSize(.mini) } else { Text("\(number)").monospacedDigit() }
                }
                .font(.caption2).foregroundStyle(.secondary)
            }
            .padding(12)
        }
        .frame(width: 168)
        .background(.background.opacity(0.75))
        .clipShape(.rect(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.1), radius: 10, y: 4)
        .opacity(source.state == .skipped ? 0.6 : 1)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Source \(number), \(source.title), \(source.host)")
        .accessibilityAddTraits(.isButton)
    }
}

/// One thing worth knowing, and the page that says so. Tapping it opens the page.
private struct FindRow: View {
    let find: BrowseAnswer.Find
    let source: BrowseForMe.Source
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                SiteIcon(url: source.url, size: 28)
                VStack(alignment: .leading, spacing: 3) {
                    if !find.title.isEmpty { Text(find.title).font(.body.weight(.semibold)) }
                    if !find.detail.isEmpty { Text(find.detail).font(.subheadline) }
                    HStack(spacing: 4) {
                        Text(source.host).lineLimit(1)
                        Icon.forward.image.font(.caption2)
                    }
                    .font(.footnote.weight(.medium)).foregroundStyle(.tint).padding(.top, 1)
                }
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(.rect)
        }
        .buttonStyle(PressFeedback())
        .accessibilityHint("Opens the page")
    }
}
