import SwiftUI

/// Favicons buscados direto do próprio site (sem serviços de terceiros), com cache em memória e disco.
@MainActor
final class FaviconCache {
    static let shared = FaviconCache()
    private let memory = NSCache<NSString, NSImage>()
    private var failed: Set<String> = []
    private var inflight: [String: Task<NSImage?, Never>] = [:]
    private let dir: URL = {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Safari Sidebar/Favicons")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    func cached(_ host: String) -> NSImage? { memory.object(forKey: host as NSString) }

    func image(for host: String, scheme: String) async -> NSImage? {
        if let img = cached(host) { return img }
        if failed.contains(host) { return nil }
        if let t = inflight[host] { return await t.value }
        let file = dir.appendingPathComponent(host + ".img")
        let task = Task<NSImage?, Never> {
            if let data = try? Data(contentsOf: file), let img = NSImage(data: data) { return img }
            for path in ["/apple-touch-icon.png", "/favicon.ico"] {
                guard let url = URL(string: "\(scheme)://\(host)\(path)") else { continue }
                var req = URLRequest(url: url, timeoutInterval: 6)
                req.setValue("image/*", forHTTPHeaderField: "Accept")
                if let (data, resp) = try? await URLSession.shared.data(for: req),
                   (resp as? HTTPURLResponse)?.statusCode == 200, data.count > 64, let img = NSImage(data: data), img.isValid {
                    try? data.write(to: file)
                    return img
                }
            }
            return nil
        }
        inflight[host] = task
        let img = await task.value
        inflight[host] = nil
        if let img { memory.setObject(img, forKey: host as NSString) } else { failed.insert(host) }
        return img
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
