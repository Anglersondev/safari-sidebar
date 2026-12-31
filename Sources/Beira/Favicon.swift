import SwiftUI

/// Ícones buscados direto do próprio site (sem serviços de terceiros, sem cookies), guardados em memória e disco.
@MainActor
final class FaviconCache {
    static let shared = FaviconCache()
    private let memory: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 128
        cache.totalCostLimit = 2 * 1024 * 1024
        return cache
    }()
    func liberar() {
        memory.removeAllObjects()
        falhou = falhou.filter { Date().timeIntervalSince($0.value) < 300 }
    }
    private var falhou: [String: Date] = [:]
    private var inflight: [String: Task<NSImage?, Never>] = [:]
    /// Nome novo da pasta: os ícones guardados antes de ler a página do site podiam ser os errados.
    private let dir: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Safari Sidebar")
        for velha in ["Favicons", "Icones"] { try? FileManager.default.removeItem(at: base.appendingPathComponent(velha)) }
        let d = base.appendingPathComponent("Sites")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    /// Duas buscas por vez: abrir uma pasta com dezenas de sites não pode ocupar o Mac.
    private var buscando = 0
    private var fila: [CheckedContinuation<Void, Never>] = []
    private func entrar() async {
        if buscando < 2 { buscando += 1 } else { await withCheckedContinuation { fila.append($0) } }
    }
    private func sair() {
        if fila.isEmpty { buscando -= 1 } else { fila.removeFirst().resume() }
    }

    func cached(_ host: String) -> NSImage? { memory.object(forKey: host as NSString) }

    func image(for host: String, scheme: String) async -> NSImage? {
        if let img = cached(host) { return img }
        // Sem internet agora não é para sempre: tenta de novo depois de uns minutos.
        if let f = falhou[host], Date().timeIntervalSince(f) < 300 { return nil }
        if let t = inflight[host] { return await t.value }
        let file = dir.appendingPathComponent(host + ".png")
        let task = Task.detached(priority: .utility) { () -> NSImage? in
            if let data = try? Data(contentsOf: file), let img = NSImage(data: data) { return img }
            await FaviconCache.shared.entrar()
            await BuscaDeIcone.emSeparado(host: host, scheme: scheme, para: file)
            await FaviconCache.shared.sair()
            return (try? Data(contentsOf: file)).flatMap(NSImage.init(data:))
        }
        inflight[host] = task
        let img = await task.value
        inflight[host] = nil
        if let img {
            memory.setObject(img, forKey: host as NSString, cost: 64 * 64 * 4)
            falhou[host] = nil
        } else {
            if falhou.count >= 256, let antiga = falhou.min(by: { $0.value < $1.value }) { falhou[antiga.key] = nil }
            falhou[host] = Date()
        }
        return img
    }
}

/// Acha o ícone como um navegador: primeiro o que a página do site declara, depois os endereços de costume.
enum BuscaDeIcone {
    private static let sessao: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 7; c.urlCache = nil; c.httpShouldSetCookies = false; c.httpCookieAcceptPolicy = .never
        // Alguns sites só entregam a página completa para quem se apresenta como navegador.
        c.httpAdditionalHeaders = ["User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.0 Safari/605.1.15"]
        return URLSession(configuration: c)
    }()

    static let comando = "--icone"

    /// A parte de rede do macOS ocupa uns 15 MB e não devolve. Por isso quem busca é o próprio app aberto
    /// de novo só para isto, sem janela: grava o ícone e termina, e a memória dele vai junto.
    static func emSeparado(host: String, scheme: String, para f: URL) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            let p = Process()
            p.executableURL = Bundle.main.executableURL
            p.arguments = [comando, scheme, host, f.path]
            p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
            p.qualityOfService = .utility
            p.terminationHandler = { _ in c.resume() }
            do { try p.run() } catch { p.terminationHandler = nil; c.resume() }
        }
    }

    /// O outro lado de `emSeparado`.
    static func sozinho(_ a: [String]) {
        guard a.count == 3 else { return }
        alarm(30)   // site que nunca responde: o Mac encerra
        let fim = DispatchSemaphore(value: 0)
        Task.detached {
            if let png = await buscar(host: a[1], scheme: a[0]) { try? png.write(to: URL(fileURLWithPath: a[2]), options: .atomic) }
            fim.signal()
        }
        fim.wait()
    }

    static func buscar(host: String, scheme: String) async -> Data? {
        guard let raiz = URL(string: "\(scheme)://\(host)/") else { return nil }
        for u in await declarados(raiz) + ["apple-touch-icon.png", "favicon.ico"].map({ raiz.appendingPathComponent($0) }) {
            if let png = await baixar(u) { return png }
        }
        // Subdomínio sem ícone próprio: vale o do site principal.
        let partes = host.split(separator: ".")
        if partes.count > 2, partes.last?.first?.isLetter == true {
            let pai = partes.dropFirst().joined(separator: ".")
            if pai.split(separator: ".").first!.count > 3, let u = URL(string: "\(scheme)://\(pai)/") {
                for i in await declarados(u) + [u.appendingPathComponent("favicon.ico")] { if let png = await baixar(i) { return png } }
            }
        }
        return nil
    }

    private static func declarados(_ raiz: URL) async -> [URL] {
        guard let (d, r) = try? await sessao.data(from: raiz), let h = r as? HTTPURLResponse, h.statusCode == 200, let final = h.url,
              // Mandou para outro endereço (uma tela de entrada, por exemplo): o ícone de lá é de outro site.
              // Só o final diferente (notion.so e notion.com) ainda é o mesmo site.
              semWWW(final.host).split(separator: ".").first == semWWW(raiz.host).split(separator: ".").first else { return [] }
        return icones(String(decoding: d.prefix(600_000), as: UTF8.self), base: final)
    }
    private static func semWWW(_ h: String?) -> String { (h ?? "").replacingOccurrences(of: "www.", with: "") }

    /// Os `<link rel="icon">` da página, do melhor para o pior: nítido na barra, sem baixar mais do que precisa.
    static func icones(_ html: String, base: URL) -> [URL] {
        var achados: [(nota: Int, url: URL)] = []
        for m in html.matches(of: #/<link\b[^>]*>/#.ignoresCase()) {
            let t = String(m.output)
            guard let rel = atributo("rel", t)?.lowercased(), let href = atributo("href", t), !href.isEmpty,
                  let u = URL(string: href.replacingOccurrences(of: "&amp;", with: "&"), relativeTo: base)?.absoluteURL else { continue }
            let papeis = rel.split(separator: " ")
            let toque = rel.contains("apple-touch-icon")
            guard papeis.contains("icon") || toque else { continue }
            let lado = atributo("sizes", t).flatMap { Int($0.lowercased().split(separator: "x").first ?? "") }
                ?? (toque ? 180 : u.pathExtension == "svg" || href.contains("image/svg") ? 128 : 16)
            // De 32 a 256 pontos serve bem; menor fica borrado e maior só pesa. O ícone de aba vem antes do de atalho.
            achados.append((nota: (lado < 32 ? 200 + 32 - lado : lado > 256 ? 100 : abs(lado - 96) / 8) + (toque ? 40 : 0), url: u))
        }
        var vistos = Set<URL>()
        return achados.enumerated().sorted { ($0.element.nota, $0.offset) < ($1.element.nota, $1.offset) }
            .map(\.element.url).filter { vistos.insert($0).inserted }.prefix(4).map { $0 }
    }

    private static func atributo(_ n: String, _ tag: String) -> String? {
        guard let r = try? Regex("(?i)[\\s\"']\(n)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s>]+))"), let m = tag.firstMatch(of: r) else { return nil }
        return (1...3).lazy.compactMap { m.output[$0].substring.map(String.init) }.first
    }

    /// Guarda sempre em 64 × 64: os originais chegam a ter centenas de KB.
    private static func baixar(_ u: URL) async -> Data? {
        if u.scheme == "data" { return (try? Data(contentsOf: u)).flatMap(reduzir) }
        guard let (d, r) = try? await sessao.data(from: u), (r as? HTTPURLResponse)?.statusCode == 200, d.count > 64, d.count < 3_000_000,
              r.mimeType?.hasPrefix("text/html") != true else { return nil }
        return reduzir(d)
    }

    static func reduzir(_ d: Data) -> Data? {
        autoreleasepool {
            guard let img = NSImage(data: d), img.isValid, img.size.width > 0, img.size.height > 0,
                  let b = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                           isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
                  let c = NSGraphicsContext(bitmapImageRep: b) else { return nil }
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = c
            c.imageInterpolation = .high
            let e = 64 / max(img.size.width, img.size.height), t = NSSize(width: img.size.width * e, height: img.size.height * e)
            img.draw(in: NSRect(x: (64 - t.width) / 2, y: (64 - t.height) / 2, width: t.width, height: t.height), from: .zero, operation: .copy, fraction: 1)
            var cheios = 0, coloridos = 0, luz = 0.0
            for x in 0..<16 { for y in 0..<16 {
                guard let p = b.colorAt(x: x * 4 + 2, y: y * 4 + 2), p.alphaComponent > 0.4 else { continue }
                cheios += 1; luz += p.brightnessComponent
                if p.saturationComponent > 0.3 && p.brightnessComponent > 0.25 { coloridos += 1 }
            } }
            guard cheios > 0 else { return nil }   // totalmente transparente não é ícone
            // Desenho solto, só preto ou só branco (GitHub, ChatGPT): sem um fundo sumiria no escuro ou no claro.
            let n = Double(cheios)
            guard cheios < 225, coloridos * 25 < cheios, luz / n < 0.3 || luz / n > 0.92 else { return b.representation(using: .png, properties: [:]) }
            c.cgContext.clear(CGRect(x: 0, y: 0, width: 64, height: 64))
            (luz / n < 0.3 ? NSColor.white : NSColor(white: 0.16, alpha: 1)).setFill()
            NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 64, height: 64), xRadius: 15, yRadius: 15).fill()
            let m = NSSize(width: t.width * 0.78, height: t.height * 0.78)
            img.draw(in: NSRect(x: (64 - m.width) / 2, y: (64 - m.height) / 2, width: m.width, height: m.height), from: .zero, operation: .sourceOver, fraction: 1)
            return b.representation(using: .png, properties: [:])
        }
    }
}

struct Favicon: View {
    let url: String
    let size: CGFloat
    @Local private var image: NSImage?

    private var parts: (host: String, scheme: String)? {
        guard let u = URL(string: url), let h = u.host else { return nil }
        return (h, u.scheme ?? "https")
    }

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
            } else {
                let letter = parts?.host.replacingOccurrences(of: "www.", with: "").prefix(1).uppercased() ?? "•"
                // Soma fixa das letras do site: a cor é a mesma a cada abertura (hashValue muda).
                let tom = (parts?.host ?? "").unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 360 }
                RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                    .fill(Color(hue: Double(tom) / 360, saturation: 0.45, brightness: 0.8))
                    .overlay(Text(letter).font(.system(size: size * 0.6, weight: .bold)).foregroundStyle(.white))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        .task(id: url) {
            guard let p = parts else { return }
            image = FaviconCache.shared.cached(p.host)
            if image == nil { image = await FaviconCache.shared.image(for: p.host, scheme: p.scheme) }
        }
    }
}
