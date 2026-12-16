import UIKit

/// Finds the color a page shows along its top edge, so the status bar can continue it.
nonisolated enum EdgeColor {
    typealias Pixel = SIMD3<Int>

    static let columns = 32, rows = 6

    /// The color at both sides of the edge, or the one most of it shares.
    /// Without either, `mixed` decides between an average and nothing.
    static func color(of pixels: [Pixel], mixed: Bool) -> Pixel? {
        guard !pixels.isEmpty else { return nil }
        // Headers and page backgrounds reach both sides. A wide button or picture passing by doesn't.
        let left = stride(from: 0, to: pixels.count, by: columns).map { pixels[$0] }
        let right = stride(from: columns - 1, to: pixels.count, by: columns).map { pixels[$0] }
        if let left = shared(by: left), let right = shared(by: right), isClose(left, right) { return left }
        return shared(by: pixels) ?? (mixed ? average(pixels) : nil)
    }

    private static func shared(by pixels: [Pixel]) -> Pixel? {
        var best: [Pixel] = []
        var tried: Set<Pixel> = []
        for pixel in pixels where tried.insert(pixel).inserted {
            let alike = pixels.filter { isClose($0, pixel) }
            if alike.count > best.count { best = alike }
        }
        return best.count * 2 > pixels.count ? average(best) : nil
    }

    /// The average of the colorful pixels, when there are enough of them to matter.
    static func accent(in pixels: [Pixel]) -> Pixel? {
        let colorful = pixels.filter { $0.max() - $0.min() > 70 }
        guard !colorful.isEmpty, colorful.count * 12 > pixels.count else { return nil }
        // Follow the most common one, since averaging red and blue would make a color that isn't there.
        let groups = Dictionary(grouping: colorful) { [$0.x / 64, $0.y / 64, $0.z / 64] }
        return groups.values.max { $0.count < $1.count }.map(average)
    }

    /// Reads a small grid of pixels, row by row. Empty when the page hasn't drawn all of it.
    /// - Parameter skipsClear: Leaves out see-through pixels instead, for icons.
    static func pixels(in image: CGImage, skipsClear: Bool = false) -> [Pixel] {
        let width = columns, height = rows
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let isDrawn = bytes.withUnsafeMutableBytes { buffer in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            // Blending neighbors would invent colors that aren't on the page.
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard isDrawn else { return [] }
        var pixels: [Pixel] = []
        for index in stride(from: 0, to: bytes.count, by: 4) {
            guard bytes[index + 3] == 255 else {
                if skipsClear { continue }
                return []
            }
            pixels.append(Pixel(Int(bytes[index]), Int(bytes[index + 1]), Int(bytes[index + 2])))
        }
        return pixels
    }

    private static func isClose(_ one: Pixel, _ other: Pixel) -> Bool {
        let gap = one &- other
        return abs(gap.x) <= 10 && abs(gap.y) <= 10 && abs(gap.z) <= 10
    }

    private static func average(_ pixels: [Pixel]) -> Pixel {
        let sum = pixels.reduce(Pixel.zero) { $0 &+ $1 }
        return Pixel(sum.x / pixels.count, sum.y / pixels.count, sum.z / pixels.count)
    }
}

extension UIColor {
    nonisolated convenience init(_ pixel: EdgeColor.Pixel) {
        self.init(red: CGFloat(pixel.x) / 255, green: CGFloat(pixel.y) / 255, blue: CGFloat(pixel.z) / 255, alpha: 1)
    }
}
