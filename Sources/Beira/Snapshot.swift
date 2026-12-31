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
        // A tela de conclusão também precisa funcionar quando a automação foi pulada.
        let guia = AssistenteModelo.shared
        guia.passo = .pronto
        render(AssistenteView(), size: Assistente.tamanho, to: "\(dir)/guia-pendente.png", appearance: .darkAqua)
        Permissoes.shared.automacao = .permitida
        render(AssistenteView(), size: Assistente.tamanho, to: "\(dir)/guia-pronto.png", appearance: .darkAqua)
        Permissoes.shared.automacao = .naoPerguntada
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
            render(AjustesView().environmentObject(AppState.shared), size: SettingsWindow.tamanho(aba),
                   to: "\(dir)/ajustes-\(aba.rawValue).png", appearance: .darkAqua)
        }
        let m = AssistenteModelo.shared
        for (nome, passo) in [("instalar", AssistenteModelo.Passo.instalar), ("navegador", .navegador), ("acesso", .acesso), ("acesso-esperando", .acesso),
                              ("javascript", .javascript), ("barra", .barra)] {
            m.passo = passo; m.pedindo = nome == "acesso-esperando"
            render(AssistenteView(), size: Assistente.tamanho, to: "\(dir)/guia-\(nome).png", appearance: .darkAqua)
        }
        print("snapshots em \(dir)")
    }

    /// `--snapshot <pasta> --vitrine`: as telas do README e do site, com dados de exemplo, no dobro do tamanho. Ver docs/prints.sh.
    static func vitrine(to dir: String) {
        _ = NSApplication.shared
        let store = Store.shared, s = AppState.shared
        BrowserBridge.lastBrowser = .safari; BrowserBridge.snapshotMode = true; escala = 2
        Prefs.placement = .attached; Prefs.mostrarEndereco = false
        // A rodada anterior deixa os ajustes dela gravados na cópia de teste.
        Estilo.classico.usar(); Tema.prontos[0].usar(); Prefs.favoritosComo = .icones; Prefs.mostrarFavoritos = true; Prefs.mostrarEspaco = true; Prefs.favoritosDoSafari = false
        for (t, u) in [("YouTube", "https://www.youtube.com"), ("GitHub", "https://github.com"), ("Figma", "https://www.figma.com"), ("Wikipedia", "https://www.wikipedia.org"),
                       ("Spotify", "https://open.spotify.com"), ("Notion", "https://www.notion.so")] { store.favoritar(title: t, url: u) }
        let f = store.addFolder(name: "Design"), g = store.addFolder(name: "Reading list"), h = store.addFolder(name: "Travel")
        store.enfeitar(.minha(f.id)) { $0.cor = "#5E8BFF"; $0.aberta = true }
        store.enfeitar(.minha(g.id)) { $0.cor = "#57C785"; $0.aberta = false }
        store.enfeitar(.minha(h.id)) { $0.simbolo = "✈️"; $0.cor = "#E8894A"; $0.aberta = false }
        store.save(title: "Dribbble", url: "https://dribbble.com", folder: f.id); store.save(title: "Apple Design Resources", url: "https://developer.apple.com/design/resources/", folder: f.id)
        store.save(title: "Hacker News", url: "https://news.ycombinator.com", folder: g.id); store.save(title: "Booking", url: "https://www.booking.com", folder: h.id)
        let casa = store.active.id
        store.renameSpace(casa, to: "Personal"); store.setSpace(casa, color: "#9D7BFF", symbol: "🏡")
        store.setSpace(store.library.spaces[0].id, color: "#9D7BFF")
        for (n, i, c) in [("Work", "💼", "#5E8BFF"), ("Study", "📚", "#3DC98A")] { let e = store.addSpace(name: n); store.setSpace(e.id, color: c, symbol: i) }
        store.selectSpace(casa)
        func abas(_ l: [(String, String)]) { s.liveTabs = l.enumerated().map { LiveTab(browser: .safari, window: 1, index: $0 + 1, title: $1.0, url: $1.1, active: $0 == 0) } }
        let web = [("WebKit", "https://webkit.org"), ("MDN Web Docs", "https://developer.mozilla.org"), ("Stack Overflow", "https://stackoverflow.com")]
        func barra(_ n: String, _ a: NSAppearance.Name, _ alto: CGFloat) {
            NSApp.appearance = NSAppearance(named: a)
            render(SidebarView().modifier(CorDoTexto()).environmentObject(s).environmentObject(store), size: NSSize(width: 248, height: alto), to: "\(dir)/\(n).png", appearance: a)
        }
        abas(web)
        // Os ícones dos sites chegam pela internet: espera todos antes da primeira foto.
        barra("aquece", .aqua, 690); RunLoop.current.run(until: Date().addingTimeInterval(8))
        barra("light", .aqua, 660); barra("dark", .darkAqua, 660)

        // "Suspender após" próprio do espaço e de cada pasta.
        store.setSuspender(space: casa, 1800); store.setSuspender(folder: f.id, 300); store.setSuspender(folder: g.id, 3600); store.setSuspender(folder: h.id, 0)
        store.save(title: "Gmail", url: "https://mail.google.com"); store.save(title: "Google Calendar", url: "https://calendar.google.com")
        RunLoop.current.run(until: Date().addingTimeInterval(4))
        barra("suspend-light", .aqua, 660); barra("suspend-dark", .darkAqua, 660)
        store.setSuspender(space: casa, nil); for p in [f, g, h] { store.setSuspender(folder: p.id, nil) }
        for l in store.active.links where l.url.contains("google.com") { store.trash(l.id) }
        store.emptyTrash()

        // Os favoritos do Safari, desenhados como um espaço, com e sem o espaço embaixo.
        func site(_ t: String, _ u: String) -> ItemDoSafari { ItemDoSafari(id: UUID().uuidString, titulo: t, url: u) }
        FavoritosDoSafari.shared.exemplo([ItemDoSafari(id: "work", titulo: "Work", filhos: [
            ItemDoSafari(id: "uteis", titulo: "Useful sites", filhos: [site("Google Drive", "https://drive.google.com"), site("DeepL", "https://www.deepl.com")]),
            ItemDoSafari(id: "clients", titulo: "Clients", filhos: [site("Linear", "https://linear.app")]),
            ItemDoSafari(id: "bank", titulo: "Banking", filhos: [site("Wise", "https://wise.com")])])])
        Prefs.favoritosDoSafari = true
        store.enfeitar(.safari("work")) { $0.cor = "#5E8BFF"; $0.simbolo = "💼"; $0.aberta = true }
        store.enfeitar(.safari("uteis")) { $0.cor = "#57C785"; $0.aberta = true; $0.suspender = 900 }
        store.enfeitar(.safari("clients")) { $0.cor = "#E8894A"; $0.simbolo = "🤝"; $0.aberta = false }
        store.enfeitar(.safari("bank")) { $0.cor = "#9D7BFF"; $0.simbolo = "🏦"; $0.aberta = false }
        let soltos = store.pinned
        for l in soltos { store.guardar(l.id) }
        Prefs.favoritosComo = .lista; Prefs.corDoConteudo = .icones
        barra("accordion", .aqua, 660)
        Prefs.corDoConteudo = .pasta; barra("color-header", .aqua, 660)
        Prefs.corDoConteudo = .fundo; barra("color-background", .aqua, 660)
        Prefs.corDoConteudo = .icones
        Prefs.espacoComo = .icones; Prefs.favoritosComo = .icones
        barra("icon-grid", .darkAqua, 660)
        Prefs.espacoComo = .lista; Prefs.favoritosComo = .lado
        Prefs.espacoCompacto = false
        barra("all-folders", .aqua, 660)
        Prefs.espacoCompacto = true; Prefs.corDoConteudo = .pasta
        Prefs.favoritosComo = .espaco
        barra("aquece", .aqua, 660); RunLoop.current.run(until: Date().addingTimeInterval(5))
        barra("favorites-light", .aqua, 660); barra("favorites-dark", .darkAqua, 660)
        Prefs.mostrarEspaco = false; barra("favorites-only", .aqua, 660); Prefs.mostrarEspaco = true
        for l in soltos { store.favoritar(l.id) }
        FavoritosDoSafari.shared.exemplo([]); Prefs.favoritosDoSafari = false; Prefs.favoritosComo = .icones
        store.library.pastasDoSafari = nil

        // Arrumar as abas: repetidas, várias escolhidas e o relógio das fechadas.
        Prefs.mostrarFavoritos = false
        s.fechadas = [Fechada(titulo: "Hacker News", url: "https://news.ycombinator.com")]
        abas([web[0], web[1], web[2], ("GitHub", "https://github.com"), ("Stack Overflow", web[2].1), ("Wikipedia", "https://www.wikipedia.org")])
        barra("duplicates", .aqua, 610)
        s.escolhidas = [-2, -3, -5]; barra("select", .darkAqua, 610); s.escolhidas = []
        s.fechadas = []; Prefs.mostrarFavoritos = true; abas(web)

        Prefs.sugestoes = false; Prefs.historicoNovaAba = true
        let m = CommandModel(); m.novaAba = true; m.query = "weather"
        m.visitas = [Visita("National Weather Service", "https://www.weather.gov")!]
        m.sugestoes = ["weather today", "weather tomorrow", "weather this weekend", "weather radar", "weather new york"]
        NSApp.appearance = NSAppearance(named: .aqua)
        render(CommandView(model: m).environmentObject(store), size: NSSize(width: 640, height: m.altura), to: "\(dir)/search.png", appearance: .aqua)
        Prefs.historicoNovaAba = false
        NSApp.appearance = NSAppearance(named: .darkAqua)
        render(CommandView(model: m).environmentObject(store), size: NSSize(width: 640, height: m.altura), to: "\(dir)/google.png", appearance: .darkAqua)
        Prefs.historicoNovaAba = true; Prefs.sugestoes = true; Prefs.novaAba = .safari
        NSApp.appearance = NSAppearance(named: .aqua)
        for aba in [AbaAjustes.pastas, .aparencia, .geral, .memoria, .atalhos, .sobre] {
            AjustesModelo.shared.aba = aba
            render(AjustesView().environmentObject(s).environmentObject(store), size: SettingsWindow.tamanho(aba), to: "\(dir)/settings-\(aba.rawValue).png", appearance: .aqua)
        }
        // Um tema em cada espaço.
        for (e, n, t, a) in [(store.library.spaces[0], "personal", "Rosa", NSAppearance.Name.aqua), (store.library.spaces[1], "work", "Azul-noite", .darkAqua), (store.library.spaces[2], "study", "Floresta", .darkAqua)] {
            store.selectSpace(e.id); Tema.prontos.first { $0.nome == t }!.usar()
            if n != "personal" {
                for (t, u) in n == "work" ? [("Linear", "https://linear.app"), ("Slack", "https://slack.com"), ("Trello", "https://trello.com")] : [("Khan Academy", "https://www.khanacademy.org"), ("Coursera", "https://www.coursera.org"), ("Duolingo", "https://www.duolingo.com")] { store.save(title: t, url: u) }
                barra("aquece", a, 660); RunLoop.current.run(until: Date().addingTimeInterval(4))
            }
            barra("space-\(n)", a, 660)
        }
        store.selectSpace(casa); Prefs.favoritosComo = .lista
        for (n, t) in Tema.prontos.enumerated() { t.usar(); barra("theme-\(n)", [1, 2, 3, 4, 5, 11, 12, 13, 14, 18, 21].contains(n) ? .darkAqua : .aqua, 660) }
        // Os estilos prontos, cada um num tema.
        for (e, t) in zip(Estilo.allCases, ["Névoa", "Papel", "Neve", "Neve"]) {
            Tema.prontos.first { $0.nome == t }!.usar(); e.usar(); barra("style-\(e.rawValue)", .aqua, 660)
        }
        Estilo.classico.usar()
        print("vitrine em \(dir)")
    }

    /// Matriz rápida com nomes longos, sem acesso ao histórico nem consultas ao buscador.
    static func conferir(to dir: String) {
        _ = NSApplication.shared
        BrowserBridge.snapshotMode = true; BrowserBridge.lastBrowser = .safari
        let store = Store.shared, state = AppState.shared
        Prefs.sugestoes = false; Prefs.historicoNovaAba = true
        Prefs.mostrarFavoritos = true; Prefs.favoritosComo = .lista
        let inicial = store.active.id
        store.setSpace(inicial, symbol: "💼")
        store.renameSpace(inicial, to: "Design & Development · 2026")
        for i in 1...14 { store.favoritar(title: "Reference document \(i)", url: "https://s\(i).example") }
        store.park(title: "Documentation", url: "https://docs.example", scrollY: 5)
        state.liveTabs = [LiveTab(browser: .safari, window: 1, index: 1, title: "Safari Sidebar · macOS", url: "https://test.example", active: true)]
        UserDefaults.standard.set(1.3, forKey: "tamanhoTexto")
        for n in [1, 12] {
            if n > 1 {
                for i in 2...n { _ = store.addSpace(name: "Project \(i)") }
                store.selectSpace(inicial)
            }
            for w in [220, 248, 380] {
                let a: NSAppearance.Name = w == 248 ? .aqua : .darkAqua
                NSApp.appearance = NSAppearance(named: a)
                render(SidebarView().environmentObject(state).environmentObject(store).noIdioma(),
                       size: NSSize(width: w, height: w == 220 ? 460 : 640), to: "\(dir)/sidebar-\(n)-\(w).png", appearance: a)
            }
        }
        escala = 2
        let m = CommandModel(); m.novaAba = true; m.query = "clima do te"
        m.visitas = [Visita("Clima do tempo no Brasil", "https://clima.example")!]
        m.sugestoes = ["clima do tempo", "clima do tempo hoje", "clima do tempo amanhã"]
        NSApp.appearance = NSAppearance(named: .aqua)
        render(CommandView(model: m).environmentObject(store).noIdioma(), size: NSSize(width: 640, height: m.altura),
               to: "\(dir)/nova-aba.png", appearance: .aqua)
        Prefs.historicoNovaAba = false
        NSApp.appearance = NSAppearance(named: .darkAqua)
        render(CommandView(model: m).environmentObject(store).noIdioma(), size: NSSize(width: 640, height: m.altura),
               to: "\(dir)/google.png", appearance: .darkAqua)
        Prefs.historicoNovaAba = true; Prefs.sugestoes = true; Prefs.novaAba = .safari
        NSApp.appearance = NSAppearance(named: .aqua)
        render(AjustesView().environmentObject(state).noIdioma(), size: SettingsWindow.tamanho, to: "\(dir)/geral.png", appearance: .aqua)
        Prefs.placement = .attached; Prefs.modoBarra = .mouse
        AjustesModelo.shared.aba = .barra
        render(AjustesView().environmentObject(state).noIdioma(), size: SettingsWindow.tamanho, to: "\(dir)/barra.png", appearance: .aqua)
        Prefs.espacoNaFaixa = .oculto
        render(AjustesView().environmentObject(state).noIdioma(), size: SettingsWindow.tamanho, to: "\(dir)/barra-oculta.png", appearance: .aqua)
        Prefs.espacoNaFaixa = .icone
        NSApp.appearance = NSAppearance(named: .darkAqua)
        render(AjustesView().environmentObject(state).noIdioma(), size: SettingsWindow.tamanho, to: "\(dir)/barra-escura.png", appearance: .darkAqua)
        // Exercita a prévia nos ajustes de tema com os dois extremos de largura.
        for (nome, largura, aparencia) in [("borda", 44.0, NSAppearance.Name.darkAqua), ("largura", 92.0, .aqua)] {
            Prefs.larguraFaixa = largura
            UserDefaults.standard.set(3.0, forKey: "espessuraBorda")
            AjustesModelo.shared.abrir(.aparencia)
            NSApp.appearance = NSAppearance(named: aparencia)
            render(AjustesView().environmentObject(state).environmentObject(store).noIdioma(),
                   size: SettingsWindow.tamanho(.aparencia), to: "\(dir)/\(nome).png", appearance: aparencia)
        }
        NSApp.appearance = NSAppearance(named: .aqua)
        Prefs.larguraFaixa = 52; state.larguraMini = 52
        render(Barrinha().environmentObject(state).environmentObject(store).noIdioma(), size: NSSize(width: 52, height: 420),
               to: "\(dir)/compacta.png", appearance: .aqua)

        // As duas listas devem rolar mesmo com subpastas abertas e pouco espaço.
        UserDefaults.standard.set(1.0, forKey: "tamanhoTexto")
        for l in store.pinned { store.trash(l.id) }
        let sites = (1...8).map { ItemDoSafari(id: "site\($0)", titulo: "Resource \($0)", url: "https://r\($0).example") }
        FavoritosDoSafari.shared.exemplo([ItemDoSafari(id: "design", titulo: "Design", filhos: sites)])
        Prefs.favoritosDoSafari = true
        store.enfeitar(.safari("design")) { $0.aberta = true; $0.cor = "#4889F6" }
        let f = store.addFolder(name: "Projects"), g = store.addFolder(name: "Research", parent: f.id)
        for pasta in [f, g] { store.enfeitar(.minha(pasta.id)) { $0.aberta = true; $0.cor = "#449979" } }
        for i in 1...12 { store.save(title: i == 1 ? "Research notes and references for the next design review" : "Notes \(i)", url: "https://n\(i).example", folder: g.id) }
        // Duas abas do mesmo endereço numa subpasta e uma terceira solta.
        let abas = state.liveTabs
        store.renameSpace(inicial, to: "Work")
        UserDefaults.standard.set(0.0, forKey: "espessuraBorda")
        state.liveTabs += (2...3).map {
            LiveTab(browser: .safari, window: 1, index: $0, title: "Notes", url: "https://n1.example", active: $0 == 3)
        }
        state.liveTabs[0] = LiveTab(browser: .safari, window: 1, index: 1, title: "Safari Sidebar", url: "https://test.example", active: false)
        for (nome, modo, abrir) in [("espaco", EspacoNaFaixa.icone, AbrirFavorito.aberta), ("pastas", .pastas, .aberta),
                                     ("oculto", .oculto, .aberta), ("atalhos", .pastas, .nova)] {
            Prefs.espacoNaFaixa = modo; Prefs.abrirSiteEspaco = abrir
            render(Barrinha().environmentObject(state).environmentObject(store).noIdioma(), size: NSSize(width: 52, height: 420),
                   to: "\(dir)/faixa-\(nome).png", appearance: .aqua)
        }
        Prefs.espacoNaFaixa = .icone; Prefs.abrirSiteEspaco = .aberta
        state.liveTabs = abas
        state.fechadas = [Fechada(titulo: "Example", url: "https://closed.example")]
        func secao(_ nome: String, _ altura: CGFloat = 620, _ aparencia: NSAppearance.Name = .aqua) {
            NSApp.appearance = NSAppearance(named: aparencia)
            render(SidebarView().environmentObject(state).environmentObject(store).noIdioma(),
                   size: NSSize(width: 248, height: altura), to: "\(dir)/\(nome).png", appearance: aparencia)
        }
        Prefs.espacoComo = .lista; Prefs.corDoConteudo = .icones; Prefs.mostrarFechadas = true
        secao("acordeao")
        Prefs.mostrarFechadas = false
        secao("sem-reabrir")
        secao("contraste-escuro", 620, .darkAqua)
        Prefs.corDoConteudo = .pasta
        secao("sem-cor")
        Prefs.corDoConteudo = .fundo
        secao("com-fundo")
        secao("fundo-escuro", 620, .darkAqua)
        Prefs.corDoConteudo = .pasta
        store.enfeitar(.minha(g.id)) { $0.fundo = "#5E8BFF" }
        secao("fundo-proprio")
        render(PainelDeIcone(alvo: .pasta(.minha(g.id)), naBarra: false).environmentObject(store).noIdioma(),
               size: NSSize(width: 316, height: 510), to: "\(dir)/cores.png", appearance: .aqua)
        store.enfeitar(.minha(g.id)) { $0.fundo = nil }
        Prefs.corDoConteudo = .icones
        secao("pequena", 460, .darkAqua)
        Prefs.favoritosCompactos = false; Prefs.espacoCompacto = false
        secao("tudo", 1180)
        Prefs.favoritosCompactos = true; Prefs.espacoCompacto = true
        Prefs.espacoComo = .icones; Prefs.favoritosComo = .icones
        secao("grade", 640, .darkAqua)
        Prefs.espacoComo = .lado; Prefs.favoritosComo = .lado
        secao("lado")
        render(PainelAoLado(alvo: .espaco).environmentObject(state).environmentObject(store).noIdioma(),
               size: NSSize(width: 280, height: 515), to: "\(dir)/painel.png", appearance: .aqua)
        Prefs.espacoComo = .lista; Prefs.favoritosComo = .lista
        // Exemplo para a documentação: uma pasta, o mesmo endereço aberto e uma aba sem vínculo.
        let links = [Link(title: "Design review", url: "https://design.example", folderID: f.id),
                     Link(title: "Project notes", url: "https://notes.example", folderID: f.id)]
        store.library = Library(spaces: [Space(name: "Work", symbol: "💼", folders: [f], links: links)])
        store.enfeitar(.minha(f.id)) { $0.aberta = true; $0.cor = "#449979" }
        Prefs.favoritosDoSafari = false
        store.favoritar(title: "Calendar", url: "https://calendar.example")
        store.favoritar(title: "Mail", url: "https://mail.example")
        Prefs.favoritosComo = .icones
        Prefs.espacoCompacto = false
        state.liveTabs = [
            LiveTab(browser: .safari, window: 1, index: 1, title: "Team calendar", url: "https://team.example", active: false),
            LiveTab(browser: .safari, window: 1, index: 2, title: "Design review", url: links[0].url, active: true)
        ]
        secao("site-salvo", 570)
        Prefs.abrirSiteEspaco = .nova
        secao("site-nova-aba", 570)
        Prefs.abrirSiteEspaco = .aberta
        // Mesmo site em segundo plano em todas as variações. Só a marca deve mudar.
        state.liveTabs = [
            LiveTab(browser: .safari, window: 1, index: 1, title: "Team calendar", url: "https://team.example", active: true),
            LiveTab(browser: .safari, window: 1, index: 2, title: "Design review", url: links[0].url, active: false)
        ]
        let padroes = UserDefaults.standard
        for marca in MarcaDeSite.allCases {
            padroes.set(marca.rawValue, forKey: "marcaSiteAberto")
            secao("marca-" + marca.rawValue, 490, .darkAqua)
        }
        padroes.set(MarcaDeSite.traco.rawValue, forKey: "marcaSiteAberto")
        padroes.set("#3DC98A", forKey: "corSiteAberto")
        secao("marca-cor", 490, .darkAqua)
        secao("marca-clara", 490)
        store.save(title: "Weekly report", url: "https://reports.example")
        state.liveTabs.append(LiveTab(browser: .safari, window: 1, index: 3, title: "Weekly report", url: "https://reports.example", active: false))
        Prefs.espacoComo = .icones
        secao("marca-grade", 570)
        padroes.removeObject(forKey: "corSiteAberto")
        padroes.removeObject(forKey: "marcaSiteAberto")
        Prefs.espacoComo = .lista
        AjustesModelo.shared.abrir(.pastas)
        render(AjustesView().environmentObject(state).environmentObject(store).noIdioma(),
               size: SettingsWindow.tamanho(.pastas), to: "\(dir)/pastas.png", appearance: .aqua)
    }

    private static var escala: CGFloat = 1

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
        RunLoop.current.run(until: Date().addingTimeInterval(CommandLine.arguments.contains("--conferir") ? 0.4 : 0.8)) // deixa favicons e layout carregarem
        host.layoutSubtreeIfNeeded()
        let b = host.bounds
        guard let rep = escala == 1 ? host.bitmapImageRepForCachingDisplay(in: b)
            : NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(b.width * escala), pixelsHigh: Int(b.height * escala), bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        rep.size = b.size
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        panel.orderOut(nil)
    }
}
