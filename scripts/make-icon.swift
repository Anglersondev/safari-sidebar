// Gera Resources/AppIcon.icns: um "painel lateral" sobre fundo azul, desenhado com AppKit.
import AppKit
let out = CommandLine.arguments[1]
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
func draw(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let inset = s * 0.09, r = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let bg = NSBezierPath(roundedRect: r, xRadius: s * 0.2, yRadius: s * 0.2)
    NSGradient(starting: NSColor(red: 0.25, green: 0.6, blue: 1, alpha: 1), ending: NSColor(red: 0.05, green: 0.3, blue: 0.85, alpha: 1))!.draw(in: bg, angle: -90)
    let side = NSRect(x: r.minX + s * 0.1, y: r.minY + s * 0.1, width: s * 0.24, height: r.height - s * 0.2)
    NSColor.white.withAlphaComponent(0.95).setFill()
    NSBezierPath(roundedRect: side, xRadius: s * 0.05, yRadius: s * 0.05).fill()
    NSColor.white.withAlphaComponent(0.35).setFill()
    for i in 0..<3 {
        let y = r.maxY - s * 0.22 - CGFloat(i) * s * 0.15
        NSBezierPath(roundedRect: NSRect(x: side.maxX + s * 0.07, y: y, width: s * 0.34, height: s * 0.07), xRadius: s * 0.035, yRadius: s * 0.035).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256),
                   ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! draw(px).write(to: iconset.appendingPathComponent("icon_\(name).png"))
}
let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", out + "/AppIcon.icns"]
try! p.run(); p.waitUntilExit()
