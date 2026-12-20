import AppKit
import SwiftUI

/// `Beira --snapshot <pasta>`: renderiza a barra e o Command Panel em PNG (claro e escuro) com dados de exemplo.
/// Use com BEIRA_DATA_DIR apontando para uma pasta temporária para não tocar na biblioteca real.
@MainActor
enum Snapshot {
    static func run(to dir: String) {
        _ = NSApplication.shared
        let store = Store.shared
        if store.active.links.isEmpty {
            store.save(title: "GitHub", url: "https://github.com", pinned: true)
            store.save(title: "Apple", url: "https://apple.com", pinned: true)
            store.save(title: "YouTube", url: "https://youtube.com", pinned: true)
            store.save(title: "Notion", url: "https://notion.so", pinned: true)
            store.save(title: "ChatGPT", url: "https://chatgpt.com", pinned: true)
            store.save(title: "Figma", url: "https://figma.com", pinned: true)
            let work = store.addFolder(name: "Trabalho")
            store.save(title: "Swift Documentation", url: "https://swift.org/documentation", folder: work.id)
            store.save(title: "Human Interface Guidelines", url: "https://developer.apple.com/design/human-interface-guidelines", folder: work.id)
            let sub = store.addFolder(name: "Leituras", parent: work.id)
            store.save(title: "WebKit Blog", url: "https://webkit.org/blog", folder: sub.id)
            let trip = store.addFolder(name: "Viagem Paraty")
            store.save(title: "Previsão do tempo", url: "https://weather.com", folder: trip.id)
            store.save(title: "Hacker News", url: "https://news.ycombinator.com")
            let active = store.library.activeSpaceID!
            store.setSpace(active, color: "#9D7BFF", symbol: "house")
            store.renameSpace(active, to: "Pessoal")
            store.addSpace(name: "Trabalho")
            store.addSpace(name: "Estudos")
            store.selectSpace(active)
            store.setSpace(active, symbol: "😴")
            store.park(title: "Notícias do dia", url: "https://g1.globo.com", scrollY: 1200)
            store.park(title: "Reddit", url: "https://reddit.com", scrollY: nil)
        }
        AppState.shared.liveTabs = [
            LiveTab(browser: .safari, window: 1, index: 1, title: "Supabase Dashboard", url: "https://supabase.com", active: false),
            LiveTab(browser: .safari, window: 1, index: 3, title: "GitHub", url: "https://github.com", active: true),
            LiveTab(browser: .safari, window: 1, index: 4, title: "Swift Documentation", url: "https://swift.org/documentation", active: false),
            LiveTab(browser: .safari, window: 1, index: 2, title: "MDN Web Docs", url: "https://developer.mozilla.org", active: false),
        ]
        Prefs.liveTabs = true
        BrowserBridge.lastBrowser = .safari; BrowserBridge.snapshotMode = true
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            NSApp.appearance = NSAppearance(named: appearance)
            render(SidebarView().environmentObject(AppState.shared).environmentObject(store),
                   size: NSSize(width: 248, height: 600), to: "\(dir)/sidebar-\(name).png", appearance: appearance)
            render(MemoriaCompacta(url: "https://github.com").environmentObject(AppState.shared),
                   size: NSSize(width: 276, height: 470), to: "\(dir)/memoria-\(name).png", appearance: appearance)
            let model = CommandModel(); model.query = "sw"
            render(CommandView(model: model).environmentObject(store),
                   size: NSSize(width: 640, height: 420), to: "\(dir)/command-\(name).png", appearance: appearance)
        }
        // Variações sem vidro: cor do sistema e cor personalizada.
        let antes = (Prefs.fundo, Prefs.corFundo)
        for (name, appearance, cor) in [("solido-light", NSAppearance.Name.aqua, ""), ("solido-dark", .darkAqua, ""),
                                         ("personalizado", .darkAqua, "#1F3A4D")] {
            Prefs.fundo = .solido; Prefs.corFundo = cor
            NSApp.appearance = NSAppearance(named: appearance)
            render(SidebarView().environmentObject(AppState.shared).environmentObject(store),
                   size: NSSize(width: 248, height: 600), to: "\(dir)/sidebar-\(name).png", appearance: appearance)
        }
        Prefs.fundo = antes.0; Prefs.corFundo = antes.1
        print("snapshots em \(dir)")
    }

    private static func render<V: View>(_ view: V, size: NSSize, to path: String, appearance: NSAppearance.Name) {
        let panel = makeGlassPanel(size: size) { view }
        panel.appearance = NSAppearance(named: appearance)
        panel.contentView?.appearance = NSAppearance(named: appearance)
        // Fundo opaco para o PNG (o vidro real depende do que está atrás da janela).
        let host = panel.contentView!
        // Simula o vidro sobre um papel de parede (o desfoque real só existe na tela).
        host.layer?.backgroundColor = (appearance == .darkAqua ? NSColor(red: 0.20, green: 0.24, blue: 0.27, alpha: 1)
                                                               : NSColor(red: 0.80, green: 0.85, blue: 0.89, alpha: 1)).cgColor
        panel.setFrameOrigin(NSPoint(x: -10_000, y: -10_000))
        panel.orderFrontRegardless()
        RunLoop.current.run(until: Date().addingTimeInterval(1.5)) // deixa favicons e layout carregarem
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        panel.orderOut(nil)
    }
}
