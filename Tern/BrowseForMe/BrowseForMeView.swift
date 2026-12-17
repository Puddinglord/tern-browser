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

    private var isWaiting: Bool { model.isBusy && model.answer.isEmpty }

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
            .frame(width: layout.pageFrame.width)
            // Keeps the row of sources out from under the clock beside a folded page.
            .clipped()
            .position(x: layout.pageFrame.midX, y: layout.size.height / 2)
            // Another answer starts at its top.
            .id(ObjectIdentifier(model))
            // Not beside it, as anything as wide as the window would push the page out from under the safe areas.
            .overlay { edges }
            bar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.6), trigger: model.sources.filter { $0.state == .read }.count) { $1 > $0 }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: isWaiting) { $0 && !$1 }
        .onAppear { isFocused = true }
        .onChange(of: ObjectIdentifier(model)) { isFocused = true }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { state.closeBrowse() }
    }

    /// Strips of the same sky over the text, so it fades out before it reaches the clock or the buttons.
    /// Fading the scrolling text itself would make the GPU draw the whole window twice for every frame.
    private var edges: some View {
        VStack(spacing: 0) {
            edge(.top, height: layout.insets.top + 12, solid: 0.5)
            Spacer(minLength: 0)
            if layout.rail == nil { edge(.bottom, height: layout.barHeight + 28, solid: 0.4) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The sky is still moving while it waits, and there's nothing to scroll yet.
        .opacity(isWaiting ? 0 : 1)
        .animation(.easeInOut(duration: 0.8), value: isWaiting)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func edge(_ edge: VerticalEdge, height: CGFloat, solid: CGFloat) -> some View {
        Sky()
            .frame(width: layout.size.width, height: layout.size.height)
            .frame(height: height, alignment: edge == .top ? .top : .bottom)
            .clipped()
            .mask {
                LinearGradient(stops: [.init(color: .black, location: solid), .init(color: .clear, location: 1)],
                               startPoint: edge == .top ? .top : .bottom, endPoint: edge == .top ? .bottom : .top)
            }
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
        let answer = model.answer
        return VStack(alignment: .leading, spacing: 30) {
            if !answer.overview.isEmpty {
                SummaryText(text: answer.overview, isWriting: model.phase == .writing && answer.ways.isEmpty).font(.title3)
            }
            if !answer.ways.isEmpty {
                section(Text(answer.heading.isEmpty ? String(localized: "Ways to go") : answer.heading)) { points(answer.ways) }
            }
            if !answer.picks.isEmpty {
                section(Text("Where to start")) {
                    ForEach(answer.picks) { pick in
                        if pick.id > 0 { Divider().padding(.leading, 18) }
                        PickRow(pick: pick, source: model.sources[pick.source]) { onOpen(model.sources[pick.source].url) }
                            .transition(arriving)
                    }
                }
            }
            if !answer.tips.isEmpty { section(Text("Good to know")) { points(answer.tips) } }
            // Leaving earlier would cut off the answer that's there to come back to.
            if model.phase == .done, !answer.next.isEmpty { deeper(answer.next) }
            if model.phase == .writing {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity).transition(.opacity)
                    .accessibilityLabel("Writing")
            }
            if model.phase == .done {
                Text("Written on this device by Apple Intelligence from the pages above. It can make mistakes, so check anything important.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var arriving: AnyTransition { reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 14)) }

    private func section(_ title: Text, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            title.font(.title2.bold()).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.background.opacity(0.62), in: .rect(cornerRadius: 24, style: .continuous))
        }
        .transition(arriving)
    }

    private func points(_ points: [BrowseAnswer.Point]) -> some View {
        ForEach(points) { point in
            if point.id > 0 { Divider().padding(.leading, 18) }
            PointRow(point: point, source: model.sources[point.source]) { onOpen(model.sources[point.source].url) }
                .transition(arriving)
        }
    }

    private func deeper(_ searches: [String]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Go deeper").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            ForEach(searches, id: \.self) { search in
                Button { state.browseDeeper(for: search, searchURL: settings.searchURL(for: search)) } label: {
                    HStack(spacing: 12) {
                        Icon.browseForMe.image.foregroundStyle(.tint)
                        Text(search).font(.body.weight(.medium)).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 18).padding(.vertical, 13)
                    .background(.background.opacity(0.62), in: .rect(cornerRadius: 22, style: .continuous))
                    .contentShape(.rect)
                }
                .buttonStyle(PressFeedback())
                .accessibilityHint("Browses for this next")
            }
        }
        .transition(arriving)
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
        if state.canGoBackToBrowse {
            Icon.back.image.font(.body).frame(width: 38, height: 38).readableGlass(in: .circle)
                .barButton("Previous answer", action: { state.goBackToBrowse() }).transition(.blurReplace)
        }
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

/// Something to think about. Where it came from is there to check, but isn't the point.
private struct PointRow: View {
    let point: BrowseAnswer.Point
    let source: BrowseForMe.Source
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if !point.title.isEmpty { Text(point.title).font(.headline) }
            Text(point.detail).foregroundStyle(point.title.isEmpty ? .primary : Color.primary.opacity(0.85))
            Button(action: onOpen) {
                SourceLine(source: source).padding(.vertical, 6).contentShape(.rect)
            }
            .buttonStyle(PressFeedback())
            .padding(.bottom, -6)
            .accessibilityLabel("Source, \(source.host)")
            .accessibilityHint("Opens the page")
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }
}

/// One thing to open, with why. The whole row opens its page.
private struct PickRow: View {
    let pick: BrowseAnswer.Point
    let source: BrowseForMe.Source
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    if !pick.title.isEmpty { Text(pick.title).font(.headline) }
                    Text(pick.detail).foregroundStyle(Color.primary.opacity(0.85))
                    SourceLine(source: source).padding(.top, 2)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Icon.forward.image.font(.footnote).foregroundStyle(.secondary).padding(.top, 4)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .contentShape(.rect)
        }
        .buttonStyle(PressFeedback())
        .accessibilityHint("Opens the page")
    }
}

private struct SourceLine: View {
    let source: BrowseForMe.Source

    var body: some View {
        HStack(spacing: 6) {
            SiteIcon(url: source.url, size: 16)
            Text(source.host).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}
