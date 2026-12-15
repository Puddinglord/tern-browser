import SwiftUI

struct BrowseForMeView: View {
    let query: String
    let onOpen: (URL) -> Void

    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var model = BrowseForMe()
    @State private var attempt = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Browse for Me", icon: .browseForMe).font(.subheadline.weight(.semibold)).foregroundStyle(.tint)
                    Text(query).font(.title.bold()).accessibilityAddTraits(.isHeader)
                }
                .padding(.horizontal, 24)
                if !model.sources.isEmpty { sources }
                Group {
                    switch model.phase {
                    case .searching: progress("Searching")
                    case .reading: progress("Reading \(model.sources.count) pages")
                    case .writing where model.answer.isEmpty: progress("Writing")
                    case .writing, .done: SummaryText(text: model.answer)
                    case .failed(let message):
                        VStack(alignment: .leading, spacing: 14) {
                            Text(message).foregroundStyle(.secondary)
                            Button("Try Again") { attempt += 1 }.buttonStyle(.glass)
                        }
                    }
                    if model.phase == .done {
                        Text("Written by Apple Intelligence from the pages above. Check anything important.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 24)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 28)
        }
        .presentationDragIndicator(.visible)
        .task(id: attempt) { await model.run(query: query, searchURL: settings.searchURL(for: query)) }
    }

    private var sources: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(Array(model.sources.enumerated()), id: \.element.id) { index, source in
                    Button {
                        dismiss()
                        onOpen(source.url)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                SiteIcon(url: source.url, size: 18)
                                Text("\(index + 1). \(source.url.displayHost)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Text(source.title).font(.footnote.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(12)
                        .frame(width: 180, height: 92, alignment: .topLeading)
                        .background(.fill.tertiary, in: .rect(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 24)
        }
        .scrollIndicators(.hidden)
    }

    private func progress(_ title: LocalizedStringKey) -> some View {
        HStack(spacing: 10) {
            ProgressView()
            Text(title).foregroundStyle(.secondary)
        }
    }
}
