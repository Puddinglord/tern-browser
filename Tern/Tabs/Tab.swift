import UIKit

@Observable
final class Tab: Identifiable {
    let id: UUID
    let isPrivate: Bool
    var url: URL?
    var title: String
    var lastActive: Date
    var snapshotVersion = 0
    var flock: Flock?
    /// What the page shows along its top edge. Kept here so it outlasts the web view.
    var topColor: UIColor?

    /// The live web view. Only the most recent tabs have one.
    var page: PageController?
    /// How web extensions see this tab.
    @ObservationIgnored private(set) lazy var extensionTab = ExtensionTab(tab: self)
    /// Back/forward history of a web view that was torn down.
    @ObservationIgnored var interactionState: Any?

    init(id: UUID = UUID(), url: URL?, title: String = "", lastActive: Date = .now, isPrivate: Bool = false) {
        self.id = id
        self.url = url
        self.title = title
        self.lastActive = lastActive
        self.isPrivate = isPrivate
    }

    var displayTitle: String {
        title.isEmpty ? (url?.displayHost ?? "New Tab") : title
    }
}
