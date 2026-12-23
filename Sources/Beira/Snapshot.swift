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
            store.save(title: "Discord", url: "https://discord.com", pinned: true)
            store.save(title: "Google", url: "https://www.google.com", pinned: true)
            store.save(title: "Reddit", url: "https://www.reddit.com")
            store.save(title: "Element | build", url: "https://element.io")
            store.save(title: "GitHub", url: "https://github.com")
            let active = store.library.activeSpaceID!
            store.setSpace(active, color: "#9D7BFF", symbol: "😴")
            store.renameSpace(active, to: T("Pessoal"))
            let trabalho = store.addSpace(name: "Trabalho")
            store.setSpace(trabalho.id, symbol: "🏢")
            store.selectSpace(active)
        }
        AppState.shared.liveTabs = [
            LiveTab(browser: .safari, window: 1, index: 1, title: "Discord", url: "https://discord.com", active: true),
            LiveTab(browser: .safari, window: 1, index: 2, title: "Google", url: "https://www.google.com/search?q=zen", active: false),
            LiveTab(browser: .safari, window: 1, index: 3, title: "YouTube", url: "https://www.youtube.com", active: false),
        ]
        BrowserBridge.lastBrowser = .safari; BrowserBridge.snapshotMode = true
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            NSApp.appearance = NSAppearance(named: appearance)
            render(SidebarView().environmentObject(AppState.shared).environmentObject(store),
                   size: NSSize(width: 248, height: 600), to: "\(dir)/sidebar-\(name).png", appearance: appearance)
            render(MemoriaCompacta(url: "https://github.com").environmentObject(AppState.shared),
                   size: NSSize(width: 276, height: 470), to: "\(dir)/memoria-\(name).png", appearance: appearance)
            render(Barrinha().environmentObject(AppState.shared).environmentObject(store),
                   size: NSSize(width: 53, height: 420), to: "\(dir)/barrinha-\(name).png", appearance: appearance)
            let model = CommandModel(); model.query = "sw"
            render(CommandView(model: model).environmentObject(store),
                   size: NSSize(width: 640, height: 420), to: "\(dir)/command-\(name).png", appearance: appearance)
        }
        // Pasta de favoritos: fechada, cheia e vazia.
        let biblioteca = store.library
        func pasta(_ nome: String, _ aparencia: NSAppearance.Name = .darkAqua) {
            render(SidebarView().environmentObject(AppState.shared).environmentObject(store),
                   size: NSSize(width: 248, height: 600), to: "\(dir)/favoritos-\(nome).png", appearance: aparencia)
        }
        func painel(_ alvo: AlvoAoLado, _ nome: String, _ aparencia: NSAppearance.Name, _ altura: CGFloat = 250) {
            render(PainelAoLado(alvo: alvo).environmentObject(AppState.shared).environmentObject(store),
                   size: NSSize(width: 280, height: altura), to: "\(dir)/favoritos-\(nome).png", appearance: aparencia)
        }
        // Ajustes só nesta execução, sem gravar: várias cópias podem estar gerando telas ao mesmo tempo.
        func com(_ ajustes: [String: Any], _ telas: () -> Void) {
            let d = UserDefaults.standard, args = d.volatileDomain(forName: UserDefaults.argumentDomain)
            d.setVolatileDomain(args.merging(ajustes) { $1 }, forName: UserDefaults.argumentDomain)
            telas()
            d.setVolatileDomain(args, forName: UserDefaults.argumentDomain)
        }
        com(["favoritosComo": "lista"]) {
            store.favoritar(title: "YouTube", url: "https://www.youtube.com"); store.favoritar(title: "Figma: the collaborative interface design tool", url: "https://www.figma.com")
            pasta("lista"); pasta("lista-light", .aqua)
            com(["favoritosComo": "lado"]) { pasta("lado") }
            for (nome, aparencia) in [("painel", NSAppearance.Name.darkAqua), ("painel-light", .aqua)] {
                painel(.favoritos, nome, aparencia)
            }
            for n in 1...8 { store.favoritar(title: "Site \(n)", url: "https://s\(n).example") }
            pasta("lista-cheia")
        }
        store.library = biblioteca
        // Favoritos do Safari, com pastas: uma colorida, uma aberta e uma com ícone.
        let site = { (t: String, u: String) in ItemDoSafari(id: UUID().uuidString, titulo: t, url: u) }
        FavoritosDoSafari.shared.exemplo([
            site("YouTube", "https://www.youtube.com"),
            ItemDoSafari(id: "trabalho", titulo: "Trabalho", filhos: [site("GitHub", "https://github.com"), site("Figma", "https://www.figma.com"), site("Gmail", "https://mail.google.com")]),
            ItemDoSafari(id: "estudo", titulo: "Estudo", filhos: [site("Wikipedia", "https://www.wikipedia.org"), site("Khan Academy", "https://www.khanacademy.org")]),
            ItemDoSafari(id: "viagem", titulo: "Viagem", filhos: [site("Booking", "https://www.booking.com")]),
        ])
        store.enfeitar(.safari("trabalho")) { $0.cor = "#5E8BFF"; $0.aberta = true }
        store.enfeitar(.safari("viagem")) { $0.simbolo = "✈️" }
        for (como, nome) in [("icones", "safari"), ("lista", "safari-lista"), ("lado", "safari-lado")] {
            com(["favoritosComo": como, "favoritosDoSafari": true]) { pasta(nome); pasta(nome + "-light", .aqua) }
        }
        com(["favoritosDoSafari": true]) {
            painel(.favoritos, "painel-safari", .darkAqua, 330); painel(.pasta(.safari("trabalho")), "painel-pasta", .darkAqua, 170); painel(.pasta(.safari("trabalho")), "painel-pasta-light", .aqua, 170)
            for (n, a) in [("dark", NSAppearance.Name.darkAqua), ("light", .aqua)] {
                render(Barrinha().environmentObject(AppState.shared).environmentObject(store),
                       size: NSSize(width: 53, height: 420), to: "\(dir)/favoritos-barrinha-safari-\(n).png", appearance: a)
            }
        }
        FavoritosDoSafari.shared.exemplo([])
        store.library = biblioteca
        for u in ["youtube.com", "github.com", "apple.com", "wikipedia.org", "figma.com", "openai.com"] { store.favoritar(title: u, url: "https://www." + u) }
        pasta("varios")
        store.alternarFavoritos(); pasta("fechada")
        render(Barrinha().environmentObject(AppState.shared).environmentObject(store),
               size: NSSize(width: 53, height: 420), to: "\(dir)/favoritos-barrinha.png", appearance: .darkAqua)
        store.alternarFavoritos()
        for n in 1...8 { store.favoritar(title: "S\(n)", url: "https://s\(n).example") }
        pasta("cheia")
        for l in store.pinned { store.trash(l.id) }
        pasta("vazia")
        store.library = biblioteca
        // Abas repetidas, escolhidas e fechadas, nomes compridos e versão nova.
        let abas = AppState.shared.liveTabs
        AppState.shared.liveTabs = [
            LiveTab(browser: .safari, window: 1, index: 1, title: "Um nome de página bem comprido, que não cabe na barra", url: "https://a.example/1", active: true),
            LiveTab(browser: .safari, window: 1, index: 2, title: "Repetida", url: "https://a.example/2", active: false),
            LiveTab(browser: .safari, window: 1, index: 3, title: "Repetida", url: "https://a.example/2", active: false),
        ]
        AppState.shared.fechadas = [Fechada(titulo: "Fechada", url: "https://f.example")]
        pasta("repetidas"); pasta("repetidas-light", .aqua)
        AppState.shared.escolhidas = [-1, -2]
        pasta("escolhidas"); pasta("escolhidas-light", .aqua)
        AppState.shared.escolhidas = []; AppState.shared.fechadas = []; AppState.shared.liveTabs = abas
        com(["mostrarFavoritos": false]) {
            pasta("ocultos")
            render(Barrinha().environmentObject(AppState.shared).environmentObject(store),
                   size: NSSize(width: 53, height: 420), to: "\(dir)/favoritos-ocultos-barrinha.png", appearance: .darkAqua)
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
        NSApp.appearance = NSAppearance(named: .darkAqua)
        for aba in AbaAjustes.allCases {
            AjustesModelo.shared.aba = aba
            render(AjustesView().environmentObject(AppState.shared), size: SettingsWindow.tamanho,
                   to: "\(dir)/ajustes-\(aba.rawValue).png", appearance: .darkAqua)
        }
        let m = AssistenteModelo.shared
        for (nome, passo) in [("instalar", AssistenteModelo.Passo.instalar), ("navegador", .navegador), ("acesso", .acesso), ("acesso-esperando", .acesso),
                              ("javascript", .javascript), ("barra", .barra), ("pronto", .pronto)] {
            m.passo = passo; m.pedindo = nome == "acesso-esperando"
            render(AssistenteView(), size: Assistente.tamanho, to: "\(dir)/guia-\(nome).png", appearance: .darkAqua)
        }
        print("snapshots em \(dir)")
    }

    private static func render<V: View>(_ view: V, size: NSSize, to path: String, appearance: NSAppearance.Name) {
        let panel = makeGlassPanel(size: size) { view }
        panel.appearance = NSAppearance(named: appearance)
        panel.contentView?.appearance = NSAppearance(named: appearance)
        // Fundo opaco para o PNG (o vidro real depende do que está atrás da janela).
        let host = panel.contentView!
        // Simula o vidro sobre um papel de parede (o desfoque real só existe na tela).
        host.layer?.backgroundColor = (appearance == .darkAqua ? NSColor(red: 0.29, green: 0.25, blue: 0.22, alpha: 1)
                                                               : NSColor(red: 0.86, green: 0.83, blue: 0.79, alpha: 1)).cgColor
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
