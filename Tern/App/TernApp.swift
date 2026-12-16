import SwiftData
import SwiftUI
import TipKit

@main
struct TernApp: App {
    #if DEBUG
    // UI tests must start empty and leave the simulator's saved tabs alone.
    private let container = Storage.container(inMemory: ProcessInfo.processInfo.arguments.contains("-TernEphemeral"))
    #else
    private let container = Storage.container()
    #endif

    init() {
        // The first page waits for these, so start before there's a window.
        Task { await ContentBlocker.shared.prepare() }
        try? Tips.configure()
    }

    var body: some Scene {
        WindowGroup {
            WindowRoot()
        }
        .modelContainer(container)
        .environment(AppSettings.shared)
        .commands { BrowserCommands() }
    }
}

/// Waits for the system to say which window this is, then gives it its own tabs.
private struct WindowRoot: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @State private var store: TabStore?

    var body: some View {
        if let store {
            RootView(store: store).environment(store)
        } else {
            WindowReader { id in
                Task {
                    await ExtensionStore.shared.prepare()
                    let open = UIApplication.shared.openSessions.map(\.persistentIdentifier)
                    store = TabStore(context: context, settings: settings, windowID: id, openWindowIDs: Set(open))
                }
            }
        }
    }
}

private struct WindowReader: UIViewRepresentable {
    let onWindow: (String) -> Void

    final class Reader: UIView {
        var onWindow: ((String) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let id = window?.windowScene?.session.persistentIdentifier, let onWindow else { return }
            self.onWindow = nil
            // SwiftUI state can't change while the view is being put on screen.
            Task { onWindow(id) }
        }
    }

    func makeUIView(context: Context) -> Reader {
        let view = Reader()
        view.onWindow = onWindow
        return view
    }

    func updateUIView(_ view: Reader, context: Context) {}
}
