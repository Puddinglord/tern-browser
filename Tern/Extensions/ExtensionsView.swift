import SwiftUI
import UniformTypeIdentifiers
import WebKit

struct ExtensionsView: View {
    private let extensions = ExtensionStore.shared
    @State private var isChoosing = false
    @State private var removing: ExtensionStore.Installed?

    private static let types: [UTType] = [.zip] + ["xpi", "crx"].compactMap { UTType(filenameExtension: $0) }

    var body: some View {
        List {
            Section {
                ForEach(extensions.installed) { item in
                    row(item)
                        .swipeActions { Button("Remove", role: .destructive) { removing = item } }
                        .contextMenu { Button("Remove", role: .destructive) { removing = item } }
                }
                Button("Add from a File") { isChoosing = true }.disabled(extensions.isAdding)
            } footer: {
                Text("Add an extension file you downloaded (.zip, .xpi or .crx), or open a link to one in Tern. Extensions from the App Store only work in Safari, and some made for computers won't run on iPhone.")
            }
        }
        .navigationTitle("Extensions")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: Self.types) { result in
            if case .success(let file) = result { Task { await extensions.add(from: file) } }
        }
        .confirmationDialog("Remove this extension and its data?", isPresented: Binding { removing != nil } set: { if !$0 { removing = nil } },
                            titleVisibility: .visible, presenting: removing) { item in
            Button("Remove", role: .destructive) { Task { await extensions.remove(item) } }
        }
    }

    private func row(_ item: ExtensionStore.Installed) -> some View {
        let details = extensions.context(for: item)?.webExtension
        return Toggle(isOn: Binding { item.isOn } set: { isOn in Task { await extensions.setOn(item, isOn) } }) {
            HStack(spacing: 12) {
                ExtensionIcon(image: details?.icon(for: CGSize(width: 32, height: 32)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(details?.displayName ?? item.name)
                    if let text = details?.displayDescription {
                        Text(text).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
            }
        }
    }
}

struct ExtensionIcon: View {
    let image: UIImage?

    var body: some View {
        if let image {
            Image(uiImage: image).resizable().scaledToFit().frame(width: 28, height: 28).accessibilityHidden(true)
        } else {
            Icon.extensions.image.font(.title3).foregroundStyle(.icon).frame(width: 28, height: 28).accessibilityHidden(true)
        }
    }
}

/// An extension's button in the page menu.
struct ExtensionRow: View {
    let item: ExtensionStore.Installed
    let tab: Tab
    let perform: () -> Void

    var body: some View {
        if let action = ExtensionStore.shared.action(for: item, in: tab) {
            Button(action: perform) {
                HStack(spacing: 12) {
                    ExtensionIcon(image: action.icon(for: CGSize(width: 28, height: 28)))
                    Text(action.label.isEmpty ? item.name : action.label).lineLimit(1)
                    Spacer(minLength: 8)
                    if !action.badgeText.isEmpty {
                        Text(action.badgeText).font(.footnote.weight(.semibold).monospacedDigit())
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(.tint.opacity(0.2), in: .capsule)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(!action.isEnabled)
        }
    }
}
