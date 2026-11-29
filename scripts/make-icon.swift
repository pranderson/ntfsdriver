// Renders the NTFS Driver app icon with AppKit and writes an .iconset.
// Usage: swift scripts/make-icon.swift <output-dir>
//   -> <output-dir>/AppIcon.iconset/*.png and <output-dir>/icon-1024.png
import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let iconset = output.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func symbol(_ name: String, pointSize: CGFloat, weight: NSFont.Weight, colors: [NSColor]) -> NSImage? {
    let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
        .applying(NSImage.SymbolConfiguration(paletteColors: colors))
    return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config)
}

func render(size: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let scale = size / 1024

    // macOS icon grid: 824pt tile centered on a 1024pt canvas.
    let tile = NSRect(x: 100 * scale, y: 100 * scale, width: 824 * scale, height: 824 * scale)
    let path = NSBezierPath(roundedRect: tile, xRadius: 185 * scale, yRadius: 185 * scale)

    // Soft drop shadow.
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
    shadow.shadowBlurRadius = 28 * scale
    shadow.shadowOffset = NSSize(width: 0, height: -12 * scale)
    shadow.set()
    NSColor.white.setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()

    // Brand gradient.
    let gradient = NSGradient(colors: [
        NSColor(red: 0.42, green: 0.30, blue: 0.98, alpha: 1),
        NSColor(red: 0.27, green: 0.45, blue: 0.99, alpha: 1),
        NSColor(red: 0.14, green: 0.70, blue: 0.98, alpha: 1),
    ])!
    gradient.draw(in: path, angle: -50)

    // Gloss highlight on the upper half.
    NSGraphicsContext.saveGraphicsState()
    path.addClip()
    let gloss = NSGradient(colors: [NSColor.white.withAlphaComponent(0.22), NSColor.white.withAlphaComponent(0)])!
    gloss.draw(in: NSRect(x: tile.minX, y: tile.midY, width: tile.width, height: tile.height / 2), angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // Drive glyph.
    if let drive = symbol("externaldrive.fill", pointSize: 430 * scale, weight: .semibold, colors: [.white]) {
        let s = drive.size
        drive.draw(in: NSRect(x: (size - s.width) / 2, y: (size - s.height) / 2 + 30 * scale, width: s.width, height: s.height))
    }

    // Green "write" badge.
    let badgeDiameter = 300 * scale
    let badgeRect = NSRect(x: tile.maxX - badgeDiameter + 10 * scale, y: tile.minY - 10 * scale, width: badgeDiameter, height: badgeDiameter)
    NSGraphicsContext.saveGraphicsState()
    let badgeShadow = NSShadow()
    badgeShadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
    badgeShadow.shadowBlurRadius = 16 * scale
    badgeShadow.shadowOffset = NSSize(width: 0, height: -6 * scale)
    badgeShadow.set()
    NSColor.white.setFill()
    NSBezierPath(ovalIn: badgeRect).fill()
    NSGraphicsContext.restoreGraphicsState()
    let inner = badgeRect.insetBy(dx: 18 * scale, dy: 18 * scale)
    NSGradient(colors: [
        NSColor(red: 0.22, green: 0.86, blue: 0.52, alpha: 1),
        NSColor(red: 0.10, green: 0.66, blue: 0.62, alpha: 1),
    ])!.draw(in: NSBezierPath(ovalIn: inner), angle: -60)
    if let pencil = symbol("pencil", pointSize: 150 * scale, weight: .bold, colors: [.white]) {
        let s = pencil.size
        pencil.draw(in: NSRect(x: inner.midX - s.width / 2, y: inner.midY - s.height / 2, width: s.width, height: s.height))
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func write(_ rep: NSBitmapImageRep, to url: URL) {
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

let sizes: [(String, CGFloat)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]
for (name, size) in sizes {
    write(render(size: size), to: iconset.appendingPathComponent("\(name).png"))
}
write(render(size: 1024), to: output.appendingPathComponent("icon-1024.png"))
print("Icon written to \(iconset.path)")
