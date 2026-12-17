import SwiftUI

struct ImportTabsView: View {
    @Environment(TabStore.self) private var store
    @Environment(BrowserState.self) private var state
    @State private var text = ""
    @State private var links: [URL] = []
    @State private var excluded: Set<URL> = []
    @State private var reviewing = false
    @FocusState private var editing: Bool

    private var candidates: [URL] { TabTransfer.newLinks(links, among: store.tabs) }
    private var selected: [URL] { candidates.filter { !excluded.contains($0) } }

    var body: some View {
        List {
            if reviewing {
                review
            } else {
                Section {
                    TextEditor(text: $text)
                        .focused($editing)
                        .frame(minHeight: 140)
                        .font(.callout)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityLabel("Links to import")
                    PasteButton(payloadType: String.self) { strings in
                        text = strings.joined(separator: "\n")
                        editing = false
                    }
                } header: {
                    Text("Paste a list of links")
                } footer: {
                    Text("Copy open tabs from your old browser's export or paste text containing http or https links.")
                }
            }
        }
        .navigationTitle("Import Tabs")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            Button {
                if reviewing {
                    let count = store.importTabs(selected)
                    guard count > 0 else { return }
                    state.sheet = nil
                    state.closePanel()
                    state.deck.dismiss()
                    store.message = count == 1 ? "Imported 1 tab" : "Imported \(count) tabs"
                } else {
                    editing = false
                    links = TabTransfer.links(in: text)
                    excluded = []
                    reviewing = true
                }
            } label: {
                Text(reviewing ? (selected.count == 1 ? "Import 1 Tab" : "Import \(selected.count) Tabs") : "Review Links")
                    .frame(maxWidth: 480, minHeight: 36)
            }
            .buttonStyle(.glassProminent)
            .disabled(reviewing ? selected.isEmpty : text.isEmpty)
            .padding()
        }
    }

    private var review: some View {
        let urls = candidates
        return Section {
            Button("Edit Links") { reviewing = false }
            if urls.isEmpty {
                Text(links.isEmpty ? "No web links found." : "All these links are already open.").foregroundStyle(.secondary)
            }
            ForEach(urls, id: \.self) { url in
                Toggle(isOn: Binding(get: { !excluded.contains(url) }, set: { include in
                    if include { excluded.remove(url) } else { excluded.insert(url) }
                })) {
                    VStack(alignment: .leading) {
                        Text(url.displayHost).font(.body.weight(.medium))
                        Text(verbatim: url.absoluteString).font(.footnote).foregroundStyle(.secondary).lineLimit(3)
                    }
                }
            }
        } header: {
            Text("Choose tabs")
        } footer: {
            Text("Duplicates and already open links are skipped. Imported tabs are regular tabs and can sync through iCloud.")
        }
    }
}
