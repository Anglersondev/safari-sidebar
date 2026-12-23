import AppKit
// Junta telas num fundo com degradê: capa saída título subtítulo cor1 cor2 largura altura larguraDoTexto imagem:x:y:largura[:legenda] ...
let a = CommandLine.arguments
func cor(_ h: String) -> NSColor { let v = Int(h, radix: 16)!; return NSColor(srgbRed: CGFloat(v >> 16) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
let W = Int(a[6])!, H = Int(a[7])!, L = Double(a[8])!
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: H, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep); NSGraphicsContext.current!.imageInterpolation = .high
NSGradient(starting: cor(a[4]), ending: cor(a[5]))!.draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: -55)
let claro = cor(a[4]).usingColorSpace(.sRGB)!.brightnessComponent > 0.7, tinta: NSColor = claro ? NSColor(srgbRed: 0.1, green: 0.11, blue: 0.16, alpha: 1) : .white
func txt(_ s: String, _ t: CGFloat, _ peso: NSFont.Weight, _ r: NSRect, _ al: CGFloat, _ meio: Bool = false) -> CGFloat {
    let p = NSMutableParagraphStyle(); p.alignment = meio ? .center : .left; p.lineHeightMultiple = 1.04
    let at: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: t, weight: peso), .foregroundColor: tinta.withAlphaComponent(al), .paragraphStyle: p]
    let h = (s as NSString).boundingRect(with: NSSize(width: r.width, height: 2000), options: .usesLineFragmentOrigin, attributes: at).height
    (s as NSString).draw(with: NSRect(x: r.minX, y: Double(H) - r.minY - h, width: r.width, height: h), options: .usesLineFragmentOrigin, attributes: at)
    return h
}
for s in a[9...] {
    let p = s.components(separatedBy: ":"); guard let im = NSImage(contentsOfFile: p[0]) else { fatalError(p[0]) }
    let x = Double(p[1])!, y = Double(p[2])!, w = Double(p[3])!, h = w * im.size.height / im.size.width
    let sh = NSShadow(); sh.shadowColor = NSColor.black.withAlphaComponent(claro ? 0.24 : 0.38); sh.shadowBlurRadius = 46; sh.shadowOffset = NSSize(width: 0, height: -18)
    NSGraphicsContext.saveGraphicsState(); sh.set(); im.draw(in: NSRect(x: x, y: Double(H) - y - h, width: w, height: h)); NSGraphicsContext.restoreGraphicsState()
    if p.count > 4 { _ = txt(p[4], 34, .semibold, NSRect(x: x - 40, y: y + h + 34, width: w + 80, height: 60), 0.85, true) }
}
if !a[2].isEmpty {
    // Bloco de texto no meio da altura.
    func alto(_ s: String, _ t: CGFloat, _ peso: NSFont.Weight) -> CGFloat { (s as NSString).boundingRect(with: NSSize(width: L, height: 2000), options: .usesLineFragmentOrigin, attributes: [.font: NSFont.systemFont(ofSize: t, weight: peso)]).height * 1.04 }
    var y = (Double(H) - alto(a[2], 100, .bold) - 34 - alto(a[3], 45, .medium)) / 2
    y += txt(a[2], 100, .bold, NSRect(x: 110, y: y, width: L, height: 0), 1) + 34
    _ = txt(a[3], 45, .medium, NSRect(x: 110, y: y, width: L, height: 0), 0.86)
}
try! rep.representation(using: a[1].hasSuffix("png") ? .png : .jpeg, properties: [.compressionFactor: 0.86])!.write(to: URL(fileURLWithPath: a[1]))
