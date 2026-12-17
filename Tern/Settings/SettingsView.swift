import SwiftData
import SwiftUI
import WebKit

struct SettingsView: View {
    @Environment(TabStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(BrowserState.self) private var state
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme
    @State private var isConfirmingClear = false
    @State private var hasCleared = false
    @State private var hasAccount = false

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            Form {
                Section {
                    Picker("Search Engine", selection: $settings.searchEngine) {
                        ForEach(SearchEngine.allCases) { Text($0.name) }
                    }
                    if settings.searchEngine == .custom {
                        TextField("https://example.com/search?q=%s", text: $settings.customSearchTemplate)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    Toggle("Search Suggestions", isOn: $settings.showsSearchSuggestions)
                    Toggle("Open Keyboard Automatically", isOn: $settings.opensKeyboard)
                } header: {
                    Text("Search")
                } footer: {
                    if settings.searchEngine == .custom, !SearchEngine.isValidTemplate(settings.customSearchTemplate) {
                        Text("Enter an address with %s where your search goes. Until then, Tern uses DuckDuckGo.")
                    } else {
                        Text("Suggestions send what you type to your search engine. They're always off in private tabs.")
                    }
                }

                Section {
                    Picker("Archive Unused Tabs", selection: $settings.archiveDelay) {
                        ForEach(ArchiveDelay.allCases) { Text($0.name) }
                    }
                    NavigationLink("Import Tabs") { ImportTabsView() }
                    let links = TabTransfer.export(store.tabs)
                    ShareLink(item: links) { Label("Export Open Tabs", icon: .share) }
                        .disabled(links.isEmpty)
                } header: {
                    Text("Tabs")
                } footer: {
                    Text("Exports include web links from this window. Private tabs are always excluded.")
                }

                Section {
                    Toggle("Block Ads, Trackers and Cookie Banners", isOn: $settings.blocksContent)
                } header: {
                    Text("Privacy")
                } footer: {
                    Text("To turn blocking off for one site, open the page menu there.")
                }

                if CloudTabs.container != nil {
                    Section {
                        LabeledContent("iCloud") { Text(hasAccount ? "On" : "Not Signed In") }
                            .task { hasAccount = await CloudTabs.hasAccount() }
                    } header: {
                        Text("Sync")
                    } footer: {
                        Text("Your reading list, favorites and open tabs sync between your devices through your own iCloud. Private tabs, history and the archive stay on this device. You can turn syncing off in the Settings app, under your name and iCloud.")
                    }
                }

                Section {
                    NavigationLink("Extensions") { ExtensionsView() }
                }

                Section("Appearance") {
                    Toggle("Darken Light Pages in Dark Mode", isOn: $settings.darkensPages)
                    // A menu picker's own label drops the dot and keeps the old color after a change.
                    Menu {
                        Picker("Accent Color", selection: $settings.accent) {
                            ForEach(AccentChoice.allCases) { choice in
                                Label { Text(choice.name) } icon: { choice.swatch(for: colorScheme) }
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } label: {
                        HStack(spacing: 10) {
                            Text("Accent Color").foregroundStyle(Color.primary)
                            Spacer(minLength: 8)
                            Circle().fill(settings.accent.color).frame(width: 14, height: 14)
                            Text(settings.accent.name)
                            Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.medium)).padding(.leading, -4)
                        }
                        .foregroundStyle(settings.accent.color)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Accent Color")
                    .accessibilityValue(settings.accent.name)
                }

                if BrowseForMe.isAvailable {
                    Section {
                        Toggle("Browse for Me", isOn: $settings.browseForMe)
                    } footer: {
                        Text("Reads the top results for a search and writes one answer with links. Apple Intelligence writes it on this device. Your search engine and the pages it reads get normal web requests.")
                    }
                }

                Section {
                    Button("Default Browser Settings") {
                        if let url = URL(string: UIApplication.openDefaultApplicationsSettingsURLString) { openURL(url) }
                    }
                    Button("Clear Browsing Data", role: .destructive) { isConfirmingClear = true }
                        .confirmationDialog("Clear history, archive, cookies and saved website data?",
                                            isPresented: $isConfirmingClear, titleVisibility: .visible) {
                            Button("Clear Browsing Data", role: .destructive) { Task { await clearData() } }
                        }
                } footer: {
                    if hasCleared { Text("Browsing data cleared. Open tabs and favorites are still here.") }
                }

                Section {
                    NavigationLink("About Tern") { AboutView() }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done", role: .close) { dismiss() } }
            }
        }
    }

    private func clearData() async {
        try? context.delete(model: HistoryItem.self)
        try? context.delete(model: ArchivedTab.self)
        try? context.save()
        SiteIcons.shared.removeAll()
        state.forgetBrowse()
        await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        hasCleared = true
    }
}

private struct AboutView: View {
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    Image("TernLogo").resizable().scaledToFit().frame(height: 72).accessibilityHidden(true)
                    Text("Tern Browser").font(.title3.bold())
                    Text("Version \(version)").font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            } footer: {
                Text("Open source under the Mozilla Public License 2.0. Inspired by Arc Search, and not connected to it or its makers.")
            }
            Section {
                Link("EasyList and EasyPrivacy", destination: URL(string: "https://easylist.to")!)
                Link("EasyList License (CC BY-SA 3.0)", destination: URL(string: "https://creativecommons.org/licenses/by-sa/3.0/")!)
                Link("EasyList Cookie License (CC BY 3.0)", destination: URL(string: "https://creativecommons.org/licenses/by/3.0/")!)
            } header: {
                Text("Blocking Lists")
            } footer: {
                Text("By The EasyList authors (easylist.to), converted to Apple's content blocking format for Tern.")
            }
            Section {
                Link("Source Code", destination: URL(string: "https://github.com/Puddinglord/tern-browser")!)
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }
}
