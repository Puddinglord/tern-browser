import SwiftUI
import WebKit

/// Site icons, fetched straight from each site and kept in Caches.
@Observable
final class SiteIcons {
    static let shared = SiteIcons()

    private var icons: [String: UIImage] = [:]
    private var tints: [String: UIColor] = [:]
    @ObservationIgnored private var attempted: Set<String> = []
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let session = URLSession(configuration: .ephemeral)

    private init() {
        folder = URL.cachesDirectory.appending(path: "SiteIcons", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func icon(for host: String) -> UIImage? { icons[host] }

    /// The strongest color in a site's icon. Nil when it's black, white or gray.
    func tint(for host: String?) -> UIColor? { host.flatMap { tints[$0] } }

    private func show(_ image: UIImage, for host: String) async {
        let tint = await Self.tint(of: image)
        icons[host] = image
        tints[host] = tint
    }

    @concurrent
    nonisolated private static func tint(of image: UIImage) async -> UIColor? {
        image.cgImage.flatMap { EdgeColor.accent(in: EdgeColor.pixels(in: $0, skipsClear: true)) }.map { UIColor($0) }
    }

    /// The tab stack asks for many of these at once while it opens, so files are read and decoded elsewhere.
    @concurrent
    nonisolated private static func image(at file: URL) async -> UIImage? {
        UIImage(contentsOfFile: file.path())?.preparingForDisplay()
    }

    func loadFromDisk(_ host: String) async {
        guard icons[host] == nil, let image = await Self.image(at: file(for: host)), icons[host] == nil else { return }
        await show(image, for: host)
    }

    /// Icons from private tabs stay in memory, since a file would reveal the visit.
    /// Returns once the page has said where its icon is, and the icon follows. The page has to stay until then.
    func update(from webView: WKWebView, isPrivate: Bool) async {
        guard let url = webView.url, url.isWebPage, !attempted.contains(url.displayHost) else { return }
        let host = url.displayHost
        let script = """
        const links = [...document.querySelectorAll('link[rel~="icon"], link[rel="apple-touch-icon"]')]
          .filter(link => !/svg/.test(link.type) && !/\\.svg/.test(link.href));
        const size = link => link.rel.includes('apple') ? 180 : parseInt(link.sizes?.value) || 16;
        links.sort((a, b) => size(b) - size(a));
        return [links[0]?.href ?? new URL('/favicon.ico', location.href).href, navigator.userAgent];
        """
        guard let answer = try? await webView.callAsyncJavaScript(script, contentWorld: .defaultClient) as? [String], answer.count == 2,
              let iconURL = URL(string: answer[0]), iconURL.isWebPage, attempted.insert(host).inserted else { return }
        Task {
            var request = URLRequest(url: iconURL)
            // Some sites only give their icon to the browser that's showing the page.
            request.setValue(answer[1], forHTTPHeaderField: "User-Agent")
            guard let (data, _) = try? await session.data(for: request),
                  let image = UIImage(data: data), image.size.width > 0 else { return }
            let small = await image.byPreparingThumbnail(ofSize: CGSize(width: 120, height: 120)) ?? image
            await show(small, for: host)
            if !isPrivate { try? small.pngData()?.write(to: file(for: host), options: .atomic) }
        }
    }

    func removeAll() {
        icons = [:]
        tints = [:]
        attempted = []
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func file(for host: String) -> URL {
        folder.appending(path: host.filter { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" } + ".png")
    }
}

struct SiteIcon: View {
    let url: URL?
    var size: CGFloat = 28
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let host = url?.displayHost ?? ""
        Group {
            if let image = SiteIcons.shared.icon(for: host) {
                // Many icons are dark drawings made for white, so give them some.
                Image(uiImage: image).resizable().scaledToFit()
                    .padding(colorScheme == .dark ? size * 0.08 : 0)
                    .background(colorScheme == .dark ? Color(white: 0.94) : .clear)
            } else {
                Text(host.first.map { String($0).uppercased() } ?? "?")
                    .font(.system(size: size * 0.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.fill.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.24))
        .accessibilityHidden(true)
        .task(id: host) { await SiteIcons.shared.loadFromDisk(host) }
    }
}
