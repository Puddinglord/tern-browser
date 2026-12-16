import SwiftUI

/// The article on its own, in system text styles so it follows Dynamic Type and Bold Text.
struct ReaderView: View {
    let article: Article
    let isPrivate: Bool
    let onOpenLink: (URL) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(article.site).font(.subheadline.weight(.medium)).foregroundStyle(.tint)
                    Text(article.title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    if let byline = article.byline { Text(byline).font(.subheadline).foregroundStyle(.secondary) }
                }
                .padding(.bottom, 6)
                ForEach(Array(article.blocks.enumerated()), id: \.offset) { _, block in view(for: block) }
            }
            .textSelection(.enabled)
            .frame(maxWidth: 620, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 90)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            Button { dismiss() } label: {
                Label("Close Reader", icon: .close).padding(.horizontal, 8).frame(minHeight: 36)
            }
            .buttonStyle(.glass(.regular.tint(Color(.systemBackground).opacity(0.5))))
            .padding(.bottom, 8)
        }
        .background(Color(.systemBackground))
        .environment(\.openURL, OpenURLAction { url in
            dismiss()
            onOpenLink(url)
            return .handled
        })
    }

    /// Images in private tabs must not be cached on disk. Before iOS 27 that isn't possible, so they're left out.
    private var showsImages: Bool {
        if #available(iOS 27.0, *) { true } else { !isPrivate }
    }

    @ViewBuilder
    private func view(for block: Article.Block) -> some View {
        switch block.kind {
        case .heading:
            Text(block.attributedText).font(.title2.bold()).padding(.top, 10).accessibilityAddTraits(.isHeader)
        case .subheading:
            Text(block.attributedText).font(.title3.weight(.semibold)).padding(.top, 6).accessibilityAddTraits(.isHeader)
        case .paragraph:
            Text(block.attributedText).font(.body).lineSpacing(5)
        case .item:
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(block.number.map { "\($0)." } ?? "•").foregroundStyle(.secondary).monospacedDigit()
                Text(block.attributedText).lineSpacing(5)
            }
        case .quote:
            Text(block.attributedText)
                .font(.body.italic())
                .lineSpacing(5)
                .foregroundStyle(.secondary)
                .padding(.leading, 16)
                .overlay(alignment: .leading) { Capsule().fill(.tint).frame(width: 3) }
        case .code:
            ScrollView(.horizontal) {
                Text(block.attributedText).font(.callout.monospaced()).padding(14)
            }
            .background(.fill.tertiary, in: .rect(cornerRadius: 14))
        case .image where !showsImages:
            EmptyView()
        case .image:
            AsyncImage(url: block.source) { image in
                image.resizable().scaledToFit().clipShape(.rect(cornerRadius: 14))
            } placeholder: {
                RoundedRectangle(cornerRadius: 14).fill(.fill.tertiary).frame(height: 180)
            }
            .accessibilityHidden(true)
            .usesPrivateSession(isPrivate)
        }
    }
}

private let privateImageSession = URLSession(configuration: .ephemeral)

private extension View {
    @ViewBuilder
    func usesPrivateSession(_ isPrivate: Bool) -> some View {
        if #available(iOS 27.0, *), isPrivate {
            asyncImageURLSession(privateImageSession)
        } else {
            self
        }
    }
}
