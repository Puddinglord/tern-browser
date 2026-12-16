import SwiftUI

/// The saved picture of a tab, loaded when it appears.
struct TabSnapshot: View {
    let tab: Tab
    var showsPlaceholder = true
    @State private var image: UIImage?

    var body: some View {
        SnapshotImage(image: image ?? Snapshots.shared.cached(tab.id), placeholderURL: showsPlaceholder ? tab.url : nil)
            .task(id: "\(tab.id)\(tab.snapshotVersion)") { image = await Snapshots.shared.load(tab.id) }
            .onDisappear { image = nil }
    }
}

struct SnapshotImage: View {
    let image: UIImage?
    var placeholderURL: URL?

    var body: some View {
        Color(.systemBackground)
            .overlay(alignment: .top) {
                if let image {
                    // Pictures taken on iPhone Duo's other screen have another shape, so fill from the top.
                    Image(uiImage: image).resizable().scaledToFill()
                } else if let placeholderURL {
                    GeometryReader { proxy in
                        if proxy.size.width < 44 {
                            // A favicon or initial is hard to read at toolbar size.
                            VStack(alignment: .leading, spacing: 3) {
                                Capsule().fill(.tint).frame(width: 11, height: 3)
                                Capsule().frame(width: 17, height: 2)
                                Capsule().frame(width: 13, height: 2)
                            }
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            SiteIcon(url: placeholderURL, size: min(56, proxy.size.width * 0.4))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}
