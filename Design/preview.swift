// Renders the compiled symbols to PNG sheets. Run through: python3 Design/build.py --preview
import AppKit

let args = CommandLine.arguments
let bundle = Bundle(path: args[1])!
let out = args[2]
let names = Array(args[3...])

/// The closest real SF Symbol, shown next to ours for size and weight.
let peers = [
    "mark": "bird.fill", "newTab": "plus", "menu": "chevron.up", "search": "magnifyingglass", "voice": "mic", "close": "xmark",
    "undo": "arrow.uturn.backward", "trash": "trash", "display": "slider.horizontal.2.square", "back": "chevron.backward", "forward": "chevron.forward", "reload": "arrow.clockwise",
    "share": "square.and.arrow.up", "find": "doc.text.magnifyingglass", "copy": "square.on.square", "edit": "pencil.line",
    "paste": "doc.on.clipboard", "openElsewhere": "arrow.up.forward.app", "favorite": "star", "favoriteFilled": "star.fill",
    "reader": "text.alignleft", "summarize": "text.append", "browseForMe": "sparkle.magnifyingglass", "privateTab": "theatermasks",
    "shield": "shield", "shieldOff": "shield.slash", "archive": "archivebox", "settings": "gearshape",
    "history": "clock.arrow.circlepath", "tabs": "square.stack", "warning": "exclamationmark.triangle",
    "translate": "globe", "textSize": "textformat.size", "desktop": "laptopcomputer",
    "zoomOut": "minus", "readLater": "eyeglasses", "darkPage": "moon", "extensions": "puzzlepiece.extension",
]

func rgb(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func symbol(_ name: String, _ size: CGFloat, _ weight: NSFont.Weight, _ colors: [NSColor]) -> NSImage? {
    let base = name.hasPrefix("sf:") ? NSImage(systemSymbolName: String(name.dropFirst(3)), accessibilityDescription: nil)
        : bundle.image(forResource: "tern.\(name)")
    var config = NSImage.SymbolConfiguration(pointSize: size, weight: weight, scale: .medium)
    config = config.applying(.init(paletteColors: colors))
    return base?.withSymbolConfiguration(config)
}

func sheet(_ file: String, _ w: CGFloat, _ h: CGFloat, scale: CGFloat = 2, _ draw: () -> Void) {
    let c = CGContext(data: nil, width: Int(w * scale), height: Int(h * scale), bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: scale, y: scale)
    c.translateBy(x: 0, y: h)
    c.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
    draw()
    let data = NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
    try! data.write(to: URL(fileURLWithPath: "\(out)/\(file)"))
}

func fill(_ r: CGRect, _ c: NSColor) { c.setFill(); r.fill() }

func put(_ name: String, _ size: CGFloat, _ weight: NSFont.Weight, _ colors: [NSColor], _ x: CGFloat, _ y: CGFloat) {
    guard let i = symbol(name, size, weight, colors) else { return text("?", x, y, 12, .red) }
    i.draw(in: CGRect(x: x - i.size.width / 2, y: y - i.size.height / 2, width: i.size.width, height: i.size.height),
           from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
}

func text(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: NSColor, _ weight: NSFont.Weight = .regular, center: Bool = true) {
    let a = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
    let b = a.size()
    a.draw(at: CGPoint(x: center ? x - b.width / 2 : x, y: y - b.height / 2))
}

let ink = rgb(0x1B2129), paper = rgb(0xFFFFFF), night = rgb(0x14181D), snow = rgb(0xEEF2F6)
let slate = rgb(0x4A6583), sky = rgb(0x8FB0D0), gray = rgb(0x8A929B)

// Working sheets: every symbol large, at three weights.
for (file, weight) in [("large-ultralight", NSFont.Weight.ultraLight), ("large-regular", .regular), ("large-black", .black)] {
    let cols = 6, cell: CGFloat = 130
    let rows = (names.count + cols - 1) / cols
    sheet("\(file).png", cell * CGFloat(cols), cell * CGFloat(rows), scale: 2) {
        fill(CGRect(x: 0, y: 0, width: 2000, height: 3000), paper)
        for (i, n) in names.enumerated() {
            put(n, 80, weight, [ink], (CGFloat(i % cols) + 0.5) * cell, (CGFloat(i / cols) + 0.5) * cell)
        }
    }
}

// Toolbar size at real pixels (22 pt at 3x), ours above SF's.
sheet("small.png", 15 * 40, 8 * 40, scale: 3) {
    fill(CGRect(x: 0, y: 0, width: 600, height: 160), paper)
    fill(CGRect(x: 0, y: 160, width: 600, height: 160), night)
    for (i, n) in names.enumerated() {
        let x = (CGFloat(i % 15) + 0.5) * 40, y = CGFloat(i / 15) * 80
        for (dy, c) in [(CGFloat(0), ink), (160, snow)] {
            put(n, 22, .regular, [c], x, y + 20 + dy)
            put("sf:" + peers[n]!, 22, .regular, [c], x, y + 60 + dy)
        }
    }
}

// The contact sheet.
let cw: CGFloat = 236, ch: CGFloat = 172, cols = 5
let rows = (names.count + cols - 1) / cols
let half = CGFloat(rows) * ch + 120
sheet("contact-sheet.png", cw * CGFloat(cols) + 60, half * 2 + 110, scale: 2) {
    fill(CGRect(x: 0, y: 0, width: 4000, height: half + 100), paper)
    fill(CGRect(x: 0, y: half + 100, width: 4000, height: half + 10), night)
    text("Tern icons", 46, 46, 28, ink, .semibold, center: false)
    text("Each cell: large, then 44 pt and 22 pt. The gray icon is the closest SF Symbol at 22 pt, for size and weight.", 46, 78, 13, gray, center: false)
    for (k, fg) in [ink, snow].enumerated() {
        let top = k == 0 ? CGFloat(110) : half + 118
        for (i, n) in names.enumerated() {
            let x = 30 + CGFloat(i % cols) * cw, y = top + CGFloat(i / cols) * ch
            put(n, 80, .regular, [fg], x + 66, y + 68)
            put(n, 44, .regular, [fg], x + 152, y + 68)
            put(n, 22, .regular, [fg], x + 204, y + 46)
            put("sf:" + peers[n]!, 22, .regular, [gray], x + 204, y + 88)
            text(n, x + 66, y + 138, 12, gray)
        }
        // Weights, next to text, and layered color.
        let y = top + CGFloat(rows) * ch + 8
        let accent = k == 0 ? slate : sky
        var x: CGFloat = 60
        for w in [NSFont.Weight.ultraLight, .light, .regular, .semibold, .bold, .black] {
            put("share", 24, w, [fg], x, y); put("search", 24, w, [fg], x + 36, y); put("menu", 24, w, [fg], x + 70, y)
            x += 118
        }
        for n in ["mark", "tabs", "share", "copy", "summarize", "browseForMe", "shieldOff", "archive", "warning"] {
            put(n, 30, .regular, [accent, accent.withAlphaComponent(0.45), accent.withAlphaComponent(0.25)], x + 4, y)
            x += 52
        }
        x = 46
        for (n, label, w) in [("archive", "Archive", NSFont.Weight.regular), ("copy", "Copy Link", .regular), ("privateTab", "Private Tab", .semibold),
                              ("reader", "Reader", .bold), ("favorite", "Add to Favorites", .regular), ("shieldOff", "Blocking off", .medium), ("edit", "Edit Address", .regular)] {
            put(n, 17, w, [fg], x + 12, y + 46)
            text(label, x + 30, y + 46, 17, fg, w, center: false)
            x += 60 + NSAttributedString(string: label, attributes: [.font: NSFont.systemFont(ofSize: 17, weight: w)]).size().width
        }
    }
}

// The app icon: every appearance, then the sizes iOS uses, at exact pixels and enlarged to check legibility.
func icon(_ look: String, _ size: Int) -> NSImage { NSImage(contentsOfFile: "\(out)/icon-\(look)-\(size).png")! }
func place(_ i: NSImage, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat, crisp: Bool = false) {
    NSGraphicsContext.current!.imageInterpolation = crisp ? .none : .high
    i.draw(in: CGRect(x: x, y: y, width: s, height: s), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
}
sheet("app-icon-preview.png", 1480, 1130, scale: 1) {
    fill(CGRect(x: 0, y: 0, width: 1480, height: 1130), rgb(0xE9EDF1))
    fill(CGRect(x: 740, y: 0, width: 740, height: 560), rgb(0x0B0E12))
    place(icon("Default", 1024), 130, 30, 480)
    place(icon("Dark", 1024), 870, 30, 480)
    text("Light", 370, 534, 16, rgb(0x5D6670)); text("Dark", 1110, 534, 16, rgb(0x9AA4AE))
    NSGradient(starting: rgb(0xB9C6CF), ending: rgb(0x6F8290))!.draw(in: CGRect(x: 0, y: 560, width: 1480, height: 290), angle: 60)
    for (i, (look, label)) in [("TintedLight", "Tinted, light"), ("TintedDark", "Tinted, dark"), ("ClearLight", "Clear, light"), ("ClearDark", "Clear, dark")].enumerated() {
        let x = 110 + CGFloat(i) * 340
        place(icon(look, 1024), x, 580, 220)
        text(label, x + 110, 824, 16, rgb(0x18212A))
    }
    fill(CGRect(x: 740, y: 850, width: 740, height: 280), rgb(0x0B0E12))
    for (k, look) in ["Default", "Dark"].enumerated() {
        var x: CGFloat = CGFloat(k) * 740 + 40
        for s in [120, 60, 29] {
            place(icon(look, s), x, 960 - CGFloat(s) / 2, CGFloat(s), crisp: true)
            text("\(s) px", x + CGFloat(s) / 2, 1080, 14, k == 0 ? rgb(0x5D6670) : rgb(0x9AA4AE))
            x += CGFloat(s) + 36
        }
        place(icon(look, 60), x + 10, 885, 150, crisp: true)
        place(icon(look, 29), x + 180, 885, 150, crisp: true)
        text("60 and 29 px, enlarged", x + 170, 1080, 14, k == 0 ? rgb(0x5D6670) : rgb(0x9AA4AE))
    }
}
