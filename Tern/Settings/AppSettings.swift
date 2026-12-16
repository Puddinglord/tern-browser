import SwiftUI

/// Preferences, kept in UserDefaults on this device.
@Observable
final class AppSettings {
    static let shared = AppSettings()

    @ObservationIgnored private let defaults: UserDefaults

    var searchEngine: SearchEngine { didSet { defaults.set(searchEngine.rawValue, forKey: "searchEngine") } }
    var customSearchTemplate: String { didSet { defaults.set(customSearchTemplate, forKey: "customSearchTemplate") } }
    var showsSearchSuggestions: Bool { didSet { defaults.set(showsSearchSuggestions, forKey: "showsSearchSuggestions") } }
    var opensKeyboard: Bool { didSet { defaults.set(opensKeyboard, forKey: "opensKeyboard") } }
    var archiveDelay: ArchiveDelay { didSet { defaults.set(archiveDelay.rawValue, forKey: "archiveDelay") } }
    var blocksContent: Bool { didSet { defaults.set(blocksContent, forKey: "blocksContent") } }
    var unblockedHosts: Set<String> { didSet { defaults.set(unblockedHosts.sorted(), forKey: "unblockedHosts") } }
    var darkensPages: Bool { didSet { defaults.set(darkensPages, forKey: "darkensPages") } }
    /// Sites that stay as designed when other light pages are darkened.
    var undarkenedHosts: Set<String> { didSet { defaults.set(undarkenedHosts.sorted(), forKey: "undarkenedHosts") } }
    var zoomByHost: [String: Double] { didSet { defaults.set(zoomByHost, forKey: "zoomByHost") } }
    var accent: AccentChoice { didSet { defaults.set(accent.rawValue, forKey: "accent") } }
    var browseForMe: Bool { didSet { defaults.set(browseForMe, forKey: "browseForMe") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func bool(_ key: String, default value: Bool) -> Bool { defaults.object(forKey: key) as? Bool ?? value }
        searchEngine = defaults.string(forKey: "searchEngine").flatMap(SearchEngine.init) ?? .duckDuckGo
        customSearchTemplate = defaults.string(forKey: "customSearchTemplate") ?? ""
        showsSearchSuggestions = bool("showsSearchSuggestions", default: true)
        opensKeyboard = bool("opensKeyboard", default: true)
        archiveDelay = defaults.string(forKey: "archiveDelay").flatMap(ArchiveDelay.init) ?? .oneDay
        blocksContent = bool("blocksContent", default: true)
        unblockedHosts = Set(defaults.stringArray(forKey: "unblockedHosts") ?? [])
        darkensPages = bool("darkensPages", default: true)
        undarkenedHosts = Set(defaults.stringArray(forKey: "undarkenedHosts") ?? [])
        zoomByHost = defaults.dictionary(forKey: "zoomByHost") as? [String: Double] ?? [:]
        accent = defaults.string(forKey: "accent").flatMap(AccentChoice.init) ?? .ocean
        browseForMe = bool("browseForMe", default: false)
    }

    func searchURL(for query: String) -> URL {
        searchEngine.searchURL(for: query, customTemplate: customSearchTemplate)
    }

    func darkens(_ host: String?) -> Bool {
        darkensPages && !undarkenedHosts.contains(host ?? "")
    }

    func blocksContent(on host: String?) -> Bool {
        blocksContent && !unblockedHosts.contains(host ?? "")
    }
}

enum ArchiveDelay: String, CaseIterable, Identifiable {
    case twelveHours, oneDay, oneWeek, never

    var id: Self { self }

    var name: String {
        switch self {
        case .twelveHours: "After 12 hours"
        case .oneDay: "After 1 day"
        case .oneWeek: "After 1 week"
        case .never: "Never"
        }
    }

    var interval: TimeInterval? {
        switch self {
        case .twelveHours: 12 * 3600
        case .oneDay: 24 * 3600
        case .oneWeek: 7 * 24 * 3600
        case .never: nil
        }
    }

    func shouldArchive(lastActive: Date, now: Date = .now) -> Bool {
        interval.map { now.timeIntervalSince(lastActive) >= $0 } ?? false
    }
}

enum AccentChoice: String, CaseIterable, Identifiable {
    case ocean, slate, teal, green, amber, coral, plum

    var id: Self { self }
    var name: String { rawValue.capitalized }

    var color: Color {
        switch self {
        case .ocean: Self.dynamic(light: 0x175DCD, dark: 0x82C5FF)
        case .slate: Self.dynamic(light: 0x4A6583, dark: 0x8FB0D0)
        case .teal: Self.dynamic(light: 0x1F7A7A, dark: 0x66C2C0)
        case .green: Self.dynamic(light: 0x3E7B4C, dark: 0x86C793)
        case .amber: Self.dynamic(light: 0x9A6510, dark: 0xE5B35C)
        case .coral: Self.dynamic(light: 0xB54A3C, dark: 0xF09585)
        case .plum: Self.dynamic(light: 0x7A4A86, dark: 0xC79BD2)
        }
    }

    /// A dot for menus, which paint over symbols in their own color unless the picture brings its own.
    func swatch(for scheme: ColorScheme) -> Image {
        let color = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light))
        let dot = UIImage(systemName: "circle.fill")?.withTintColor(color, renderingMode: .alwaysOriginal)
        return Image(uiImage: dot ?? UIImage())
    }

    private nonisolated static func dynamic(light: Int, dark: Int) -> Color {
        func color(_ hex: Int) -> UIColor {
            UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        let (light, dark) = (color(light), color(dark))
        // SwiftUI also asks for colors away from the main thread.
        return Color(uiColor: UIColor { @Sendable in $0.userInterfaceStyle == .dark ? dark : light })
    }
}
