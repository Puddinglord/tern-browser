import SwiftUI

/// The front window's browser, for the menu bar and keyboard shortcuts.
struct BrowserActions {
    let store: TabStore
    let state: BrowserState

    var page: PageController? { store.selected?.page }

    func newTab() { state.search = .init() }

    func editAddress() {
        guard let url = store.selected?.url else { return newTab() }
        state.search = .init(text: url.absoluteString, replacesCurrentPage: true)
    }

    func cycle(_ offset: Int) {
        // Wraps around, as tab shortcuts do elsewhere.
        if let tab = store.neighbor(offset) ?? (offset > 0 ? store.tabs.first : store.tabs.last) {
            store.select(tab, settles: false)
        }
    }
}

extension FocusedValues {
    @Entry var browser: BrowserActions?
}

struct BrowserCommands: Commands {
    @FocusedValue(\.browser) private var browser

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("New Tab") { browser?.newTab() }.keyboardShortcut("t")
            Button("Open Address") { browser?.editAddress() }.keyboardShortcut("l")
            Button("Close Tab") { if let browser, let tab = browser.store.selected { browser.store.close(tab) } }
                .keyboardShortcut("w")
                .disabled(browser?.store.selected == nil)
            Button("Reopen Closed Tab") { browser?.state.deck.undoClose() }
                .keyboardShortcut("t", modifiers: [.command, .shift])
                .disabled(browser?.store.recentlyClosed.isEmpty != false)
        }
        CommandGroup(replacing: .appSettings) {
            Button("Settings") { browser?.state.sheet = .settings }.keyboardShortcut(",")
        }
        CommandMenu("Page") {
            Group {
                Button("Back") { browser?.page?.webView.goBack() }.keyboardShortcut("[")
                Button("Forward") { browser?.page?.webView.goForward() }.keyboardShortcut("]")
                Button("Reload") { browser?.page?.reload() }.keyboardShortcut("r")
                Divider()
                Button("Find on Page") { browser?.page?.find() }.keyboardShortcut("f")
                Button("Reader") { if let browser { Task { await browser.state.openReader(browser.store) } } }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                Button("Add to Reading List") {
                    if let store = browser?.store, let tab = store.selected { store.saveForLater(tab) }
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])
                Button("Share") { if let url = browser?.store.selected?.url { browser?.state.share(url) } }
            }
            .disabled(browser?.page == nil)
        }
        CommandMenu("Tabs") {
            Group {
                Button("Show Tabs") { if let state = browser?.state { state.deck.toggle(state.layout) } }
                    .keyboardShortcut("\\", modifiers: [.command, .shift])
                Button("Next Tab") { browser?.cycle(1) }.keyboardShortcut(.tab, modifiers: .control)
                Button("Previous Tab") { browser?.cycle(-1) }.keyboardShortcut(.tab, modifiers: [.control, .shift])
            }
            .disabled(browser?.store.selected == nil)
            Button("Library") { browser?.state.sheet = .library }.disabled(browser == nil)
        }
    }
}
