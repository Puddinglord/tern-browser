import SwiftUI
import WebKit

/// Web extensions added from files. WebKit runs them; this keeps the files, what each may do, and tells them about tabs.
/// They never see private tabs.
@Observable
final class ExtensionStore: NSObject {
    static let shared = ExtensionStore()

    struct Installed: Codable, Identifiable {
        var id = UUID()
        var name: String
        var isOn = true
        /// Things allowed later, on top of what was agreed to when adding it.
        var permissions: [String] = []
        var sites: [String] = []
    }

    private(set) var installed: [Installed] = []
    /// Changes when an extension updates its button, so menus showing it can follow.
    private(set) var actionChanges = 0
    private(set) var isAdding = false

    private var contexts: [UUID: WKWebExtensionContext] = [:]
    @ObservationIgnored private let controller: WKWebExtensionController
    @ObservationIgnored private var windows: [ExtensionWindow] = []
    @ObservationIgnored private weak var popup: UIViewController?
    @ObservationIgnored private lazy var preparation = Task { await loadAll() }

    private static let folder = URL.applicationSupportDirectory.appending(path: "Extensions", directoryHint: .isDirectory)
    private static let index = folder.appending(path: "index.json")

    private override init() {
        controller = WKWebExtensionController(configuration: .default())
        super.init()
        controller.delegate = self
        if let data = try? Data(contentsOf: Self.index) {
            installed = (try? JSONDecoder().decode([Installed].self, from: data)) ?? []
        }
    }

    /// Wait for this before opening pages, so extensions are there from the first one.
    func prepare() async { await preparation.value }

    private func loadAll() async {
        for item in installed where item.isOn { try? await load(item) }
    }

    // MARK: Pages

    /// The right setup for a page: an extension's own for its pages, otherwise one that lets extensions in.
    func configuration(for url: URL?, isPrivate: Bool) -> WKWebViewConfiguration {
        if let url, let own = controller.extensionContext(for: url)?.webViewConfiguration { return own }
        let configuration = WKWebViewConfiguration()
        if !isPrivate { configuration.webExtensionController = controller }
        return configuration
    }

    func name(for url: URL) -> String? { controller.extensionContext(for: url)?.webExtension.displayName }

    // MARK: Adding and removing

    func context(for item: Installed) -> WKWebExtensionContext? { contexts[item.id] }

    /// Asks, then adds the extension in a .zip, .xpi or .crx file.
    func add(from file: URL) async {
        guard !isAdding else { return }
        isAdding = true
        defer { isAdding = false }
        let isScoped = file.startAccessingSecurityScopedResource()
        defer { if isScoped { file.stopAccessingSecurityScopedResource() } }

        var item = Installed(name: file.deletingPathExtension().lastPathComponent)
        let folder = Self.folder(for: item)
        do {
            try await ExtensionPackage.unpack(file, to: folder)
            let webExtension = try await WKWebExtension(resourceBaseURL: folder)
            item.name = webExtension.displayName ?? item.name
            guard await Prompt.confirm("Add “\(item.name)”?", message: ExtensionPermissions.summary(of: webExtension), action: "Add") else {
                try? FileManager.default.removeItem(at: folder)
                return
            }
            try load(webExtension, as: item)
            installed.append(item)
            saveIndex()
        } catch {
            try? FileManager.default.removeItem(at: folder)
            await Prompt.tell("This extension can't be added", message: error.localizedDescription)
        }
    }

    /// Fetches an extension from a link, then asks before adding it.
    func add(fromLink url: URL) async {
        do {
            let (file, _) = try await URLSession(configuration: .ephemeral).download(from: url)
            await add(from: file)
            try? FileManager.default.removeItem(at: file)
        } catch {
            await Prompt.tell("The extension didn't download", message: error.localizedDescription)
        }
    }

    static func isExtension(_ response: URLResponse) -> Bool {
        ["application/x-xpinstall", "application/x-chrome-extension"].contains(response.mimeType)
            || ["xpi", "crx"].contains(response.url?.pathExtension.lowercased())
    }

    func setOn(_ item: Installed, _ isOn: Bool) async {
        guard let index = installed.firstIndex(where: { $0.id == item.id }) else { return }
        installed[index].isOn = isOn
        saveIndex()
        if isOn {
            do { try await load(installed[index]) } catch {
                await Prompt.tell("This extension can't be turned on", message: error.localizedDescription)
            }
        } else {
            unload(item)
        }
    }

    func remove(_ item: Installed) async {
        if let context = contexts[item.id],
           let record = await controller.dataRecord(ofTypes: WKWebExtensionController.allExtensionDataTypes, for: context) {
            await controller.removeData(ofTypes: WKWebExtensionController.allExtensionDataTypes, from: [record])
        }
        unload(item)
        installed.removeAll { $0.id == item.id }
        saveIndex()
        try? FileManager.default.removeItem(at: Self.folder(for: item))
    }

    private func load(_ item: Installed) async throws {
        guard contexts[item.id] == nil else { return }
        try load(await WKWebExtension(resourceBaseURL: Self.folder(for: item)), as: item)
    }

    private func load(_ webExtension: WKWebExtension, as item: Installed) throws {
        let context = WKWebExtensionContext(for: webExtension)
        // The same identity every launch, so it finds its saved data again.
        context.uniqueIdentifier = item.id.uuidString
        if let base = URL(string: "webkit-extension://\(item.id.uuidString.lowercased())/") { context.baseURL = base }
        for permission in webExtension.requestedPermissions { context.setPermissionStatus(.grantedExplicitly, for: permission) }
        for pattern in webExtension.allRequestedMatchPatterns { context.setPermissionStatus(.grantedExplicitly, for: pattern) }
        for permission in item.permissions { context.setPermissionStatus(.grantedExplicitly, for: WKWebExtension.Permission(permission)) }
        for site in item.sites {
            if let pattern = try? WKWebExtension.MatchPattern(string: site) { context.setPermissionStatus(.grantedExplicitly, for: pattern) }
        }
        #if DEBUG
        context.isInspectable = true
        #endif
        try controller.load(context)
        contexts[item.id] = context
    }

    private func unload(_ item: Installed) {
        guard let context = contexts.removeValue(forKey: item.id) else { return }
        try? controller.unload(context)
    }

    private func saveIndex() {
        try? JSONEncoder().encode(installed).write(to: Self.index, options: .atomic)
    }

    private static func folder(for item: Installed) -> URL { folder.appending(path: item.id.uuidString, directoryHint: .isDirectory) }

    // MARK: Buttons

    func action(for item: Installed, in tab: Tab) -> WKWebExtension.Action? {
        _ = actionChanges
        return contexts[item.id]?.action(for: tab.isPrivate ? nil : tab.extensionTab)
    }

    func performAction(of item: Installed, in tab: Tab) {
        contexts[item.id]?.performAction(for: tab.extensionTab)
    }

    // MARK: Telling extensions about tabs

    /// Compares a window's tabs with what extensions last heard, and tells them what changed.
    func sync(_ store: TabStore) {
        windows.removeAll { $0.store == nil }
        let tabs = store.tabs.filter { !$0.isPrivate }.map(\.extensionTab)
        let active = store.selected.flatMap { $0.isPrivate ? nil : $0.extensionTab }
        guard let window = windows.first(where: { $0.store === store }) else {
            let window = ExtensionWindow(store: store, tabs: tabs, active: active)
            tabs.forEach { $0.window = window }
            windows.append(window)
            controller.didOpenWindow(window)
            controller.didFocusWindow(window)
            return
        }
        let before = Set(window.tabs.map(ObjectIdentifier.init))
        let after = Set(tabs.map(ObjectIdentifier.init))
        let closed = window.tabs.filter { !after.contains(ObjectIdentifier($0)) }
        let opened = tabs.filter { !before.contains(ObjectIdentifier($0)) }
        let previous = window.active
        window.tabs = tabs
        window.active = active
        for tab in opened {
            tab.window = window
            controller.didOpenTab(tab)
        }
        if let active, active !== previous {
            controller.didActivateTab(active, previousActiveTab: previous)
            controller.didFocusWindow(window)
        }
        for tab in closed { controller.didCloseTab(tab) }
    }

    func tabChanged(_ tab: Tab, _ properties: WKWebExtension.TabChangedProperties) {
        guard !tab.isPrivate, !contexts.isEmpty, tab.extensionTab.window != nil else { return }
        controller.didChangeTabProperties(properties, for: tab.extensionTab)
    }
}

// MARK: - What extensions ask for

extension ExtensionStore: WKWebExtensionControllerDelegate {
    func webExtensionController(_ controller: WKWebExtensionController,
                                openWindowsFor context: WKWebExtensionContext) -> [any WKWebExtensionWindow] {
        windows.filter { $0.store != nil }
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                focusedWindowFor context: WKWebExtensionContext) -> (any WKWebExtensionWindow)? {
        windows.last { $0.store != nil }
    }

    func webExtensionController(_ controller: WKWebExtensionController, openNewTabUsing configuration: WKWebExtension.TabConfiguration,
                                for context: WKWebExtensionContext) async throws -> (any WKWebExtensionTab)? {
        guard let store = (configuration.window as? ExtensionWindow)?.store ?? windows.last(where: { $0.store != nil })?.store,
              let url = configuration.url else { return nil }
        if configuration.shouldBeActive { popup?.dismiss(animated: true) }
        return store.open(url, inBackground: !configuration.shouldBeActive).extensionTab
    }

    func webExtensionController(_ controller: WKWebExtensionController, openOptionsPageFor context: WKWebExtensionContext) async throws {
        guard let url = context.optionsPageURL else { return }
        popup?.dismiss(animated: true)
        windows.last { $0.store != nil }?.store?.open(url)
    }

    func webExtensionController(_ controller: WKWebExtensionController, promptForPermissions permissions: Set<WKWebExtension.Permission>,
                                in tab: (any WKWebExtensionTab)?, for context: WKWebExtensionContext) async -> (Set<WKWebExtension.Permission>, Date?) {
        let wishes = ExtensionPermissions.describe(permissions)
        if !wishes.isEmpty {
            guard await ask(context, for: wishes) else { return ([], nil) }
        }
        remember(context) { $0.permissions += permissions.map(\.rawValue) }
        return (permissions, nil)
    }

    func webExtensionController(_ controller: WKWebExtensionController, promptForPermissionToAccess urls: Set<URL>,
                                in tab: (any WKWebExtensionTab)?, for context: WKWebExtensionContext) async -> (Set<URL>, Date?) {
        let hosts = Set(urls.map(\.displayHost)).sorted().formatted()
        return await ask(context, for: [String(localized: "Read and change pages on \(hosts)")]) ? (urls, nil) : ([], nil)
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                promptForPermissionMatchPatterns patterns: Set<WKWebExtension.MatchPattern>,
                                in tab: (any WKWebExtensionTab)?, for context: WKWebExtensionContext) async -> (Set<WKWebExtension.MatchPattern>, Date?) {
        guard await ask(context, for: [ExtensionPermissions.describe(patterns)].compactMap(\.self)) else { return ([], nil) }
        remember(context) { $0.sites += patterns.map(\.string) }
        return (patterns, nil)
    }

    private func ask(_ context: WKWebExtensionContext, for wishes: [String]) async -> Bool {
        let name = context.webExtension.displayName ?? String(localized: "This extension")
        return await Prompt.confirm("Let “\(name)” do more?", message: wishes.joined(separator: "\n"), action: "Allow")
    }

    private func remember(_ context: WKWebExtensionContext, _ change: (inout Installed) -> Void) {
        guard let index = installed.firstIndex(where: { $0.id.uuidString == context.uniqueIdentifier }) else { return }
        change(&installed[index])
        saveIndex()
    }

    func webExtensionController(_ controller: WKWebExtensionController, didUpdate action: WKWebExtension.Action,
                                forExtensionContext context: WKWebExtensionContext) {
        actionChanges += 1
    }

    func webExtensionController(_ controller: WKWebExtensionController, presentActionPopup action: WKWebExtension.Action,
                                for context: WKWebExtensionContext) async throws {
        guard let popup = action.popupViewController, let presenter = UIApplication.shared.topPresenter else { return }
        popup.modalPresentationStyle = .pageSheet
        popup.sheetPresentationController?.detents = [.medium(), .large()]
        popup.sheetPresentationController?.prefersGrabberVisible = true
        self.popup = popup
        presenter.present(popup, animated: true)
    }
}
