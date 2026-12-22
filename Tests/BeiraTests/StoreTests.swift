import AppKit
import Metal
import QuartzCore
import Testing
import WebKit
@testable import Beira

@MainActor
struct StoreTests {
    /// Nunca grava na biblioteca nem na Memória Leve de verdade: os singletons usam esta pasta.
    init() { setenv("BEIRA_DATA_DIR", NSTemporaryDirectory() + "beira-testes", 1) }

    func tempStore() -> Store {
        Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }

    @Test func normalizeURLs() {
        #expect(Store.normalize("apple.com") == "https://apple.com")
        #expect(Store.normalize("https://x.dev/a?b=1") == "https://x.dev/a?b=1")
        #expect(Store.normalize("não é url") == nil)
        #expect(Store.normalize("") == nil)
    }

    @Test func enderecoOuPesquisa() {
        #expect(Store.normalize("localhost:3000/a") == "http://localhost:3000/a")
        #expect(Store.normalize("192.168.0.1") == "https://192.168.0.1")
        #expect(Store.normalize("medium.com/@ana") == "https://medium.com/@ana")
        for q in ["ana@site.com", "3.14", "node.js como usar", "fim."] { #expect(Store.normalize(q) == nil, "\(q)") }
    }

    @Test func chaveDoEndereco() {
        #expect("https://WWW.Site.com/".urlKey == "https://site.com".urlKey)
        #expect("https://youtu.be/aBc".urlKey != "https://youtu.be/AbC".urlKey)
        #expect("https://Site.com?q=Aa".urlKey == "https://site.com?q=Aa")
    }

    /// Um arquivo estragado não pode apagar tudo o que a pessoa guardou.
    @Test func bibliotecaEstragadaVoltaDoBackup() throws {
        let s = tempStore()
        s.save(title: "Apple", url: "https://apple.com")
        Store.backup(s.library, em: s.directory.appendingPathComponent("Backups"))
        for ruim in ["{ quebrado", "{\"version\":1,\"spaces\":[]}"] {
            try Data(ruim.utf8).write(to: s.directory.appendingPathComponent("library.json"))
            let r = Store(directory: s.directory)
            #expect(r.active.links.map(\.title) == ["Apple"])
            #expect(try String(contentsOf: s.directory.appendingPathComponent("library-estragada.json"), encoding: .utf8) == ruim)
        }
    }

    @Test func apagarPastaNaoLevaFavorito() {
        let s = tempStore(), f = s.addFolder(name: "P")
        let fica = s.save(title: "A", url: "https://a.com", folder: f.id)!, vai = s.save(title: "B", url: "https://b.com", folder: f.id)!
        s.favoritar(fica.id); s.deleteFolder(f.id)
        #expect(s.pinned.map(\.id) == [fica.id] && s.trashed.map(\.id) == [vai.id])
    }

    @Test func salvarTodasSemPastaVazia() {
        let s = tempStore()
        func aba(_ i: Int, _ u: String) -> LiveTab { LiveTab(browser: .safari, window: 1, index: i, title: u, url: u, active: false) }
        s.save(title: "A", url: "https://a.com")
        #expect(s.saveAll([aba(1, "https://a.com/")], folderName: "P") == 0 && s.active.folders.isEmpty)
        #expect(s.saveAll([aba(1, "https://a.com/"), aba(2, "https://b.com"), aba(3, "https://b.com/")], folderName: "P") == 1)
        #expect(s.links(in: s.active.folders.first?.id).map(\.url) == ["https://b.com"])
    }

    @Test func saveDeduplicatesAndPersists() throws {
        let s = tempStore()
        s.save(title: "Apple", url: "https://apple.com")
        s.save(title: "Apple 2", url: "https://apple.com")
        #expect(s.active.links.count == 1)
        s.saveNow()
        let reloaded = Store(directory: s.directory)
        #expect(reloaded.active.links.first?.title == "Apple")
    }

    @Test func favoritosEntramReordenamEPersistem() {
        let s = tempStore()
        s.save(title: "Reddit", url: "https://reddit.com")
        let b = s.favoritar(title: "B", url: "https://b.com")!
        let a = s.favoritar(title: "A", url: "https://a.com")!
        // Já salvo no espaço: vira favorito em vez de duplicar ou ser ignorado.
        let r = s.favoritar(title: "Reddit", url: "https://reddit.com")!
        #expect(s.active.links.count == 3)
        #expect(s.pinned.map(\.title) == ["B", "A", "Reddit"])
        s.favoritar(r.id, noLugarDe: b.id)
        s.favoritar(a.id, noLugarDe: b.id)
        #expect(s.pinned.map(\.title) == ["Reddit", "A", "B"])
        // Descendo: o primeiro solto no segundo troca com ele, e solto no último vai para o fim.
        let inicio = s.pinned.map(\.id)
        s.favoritar(inicio[0], noLugarDe: inicio[1])
        #expect(s.pinned.map(\.id) == [inicio[1], inicio[0], inicio[2]])
        s.favoritar(inicio[1], noLugarDe: inicio[2])
        #expect(s.pinned.map(\.id) == [inicio[0], inicio[2], inicio[1]])
        s.favoritar(inicio[1], noLugarDe: inicio[2])
        #expect(s.pinned.map(\.id) == inicio)
        s.favoritar(a.id, noLugarDe: a.id); s.favoritar(a.id)
        #expect(s.pinned.map(\.title) == ["Reddit", "A", "B"])
        #expect(!s.favoritosFechados)
        s.alternarFavoritos(); s.saveNow()
        let de = Store(directory: s.directory)
        #expect(de.favoritosFechados && de.pinned.map(\.title) == ["Reddit", "A", "B"])
    }

    /// Ocultar os favoritos não apaga nada nem some com a aba aberta de um favorito.
    @Test func favoritosOcultos() {
        let e = AppState.shared, s = e.store
        let antes = (s.library, e.liveTabs)
        defer { Prefs.mostrarFavoritos = true; s.library = antes.0; e.liveTabs = antes.1 }
        s.library = Library()
        s.favoritar(title: "A", url: "https://a.com")
        s.save(title: "B", url: "https://b.com")
        e.liveTabs = ["https://a.com/", "https://b.com", "https://c.com"].enumerated().map {
            LiveTab(browser: .safari, window: 1, index: $0 + 1, title: $1, url: $1, active: false)
        }
        #expect(e.unsavedTabs.map(\.url) == ["https://c.com"])
        Prefs.mostrarFavoritos = false
        #expect(e.unsavedTabs.map(\.url) == ["https://a.com/", "https://c.com"])
        #expect(s.pinned.map(\.title) == ["A"])
        // Solto na barrinha com os favoritos ocultos: vai para o espaço.
        #expect(e.guardar([.site("https://d.com")]))
        #expect(s.links(in: nil).map(\.url).contains("https://d.com") && s.pinned.count == 1)
    }

    /// Ajuste mudado pelo menu e depois pela janela de Ajustes: vale sempre o último.
    @Test func ajustesNaoFicamVelhos() {
        let d = UserDefaults.standard, antes = (Prefs.fundo, Prefs.width, Prefs.cobrirAbas)
        defer { Prefs.fundo = antes.0; Prefs.width = antes.1; Prefs.cobrirAbas = antes.2 }
        Prefs.fundo = .solido; Prefs.width = 300; Prefs.cobrirAbas = true
        #expect(d.string(forKey: "fundo") == "solido" && d.double(forKey: "width") == 300)
        d.set("vidro", forKey: "fundo"); d.set(260, forKey: "width"); d.set(false, forKey: "cobrirAbas")
        #expect(Prefs.fundo == .vidro && Prefs.width == 260 && !Prefs.cobrirAbas)
        d.set("inexistente", forKey: "fundo"); d.removeObject(forKey: "width")
        #expect(Prefs.fundo == .vidro && Prefs.width == 248)
    }

    /// Biblioteca gravada por uma versão anterior, sem os campos novos.
    @Test func bibliotecaAntigaAbre() throws {
        let j = #"{"version":1,"spaces":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"X","colorHex":"5E8BFF","symbol":"star","folders":[],"links":[]}]}"#
        let l = try Store.decoder.decode(Library.self, from: Data(j.utf8))
        #expect(l.spaces[0].favoritosFechados == nil)
    }

    /// O que chega ao soltar: aba da barra ou página do Safari (URL), texto, ou um item da própria barra.
    @Test func soltarNaPasta() async throws {
        func ler(_ p: NSItemProvider) async throws -> Solto {
            try await withCheckedThrowingContinuation { c in _ = p.loadTransferable(type: Solto.self) { c.resume(with: $0) } }
        }
        let id = UUID()
        #expect(try await ler(NSItemProvider(object: NSURL(string: "https://apple.com/mac")!)) == .site("https://apple.com/mac"))
        // Um item da barra viaja como endereço (o do site, ou um só dela) e chega como o próprio item.
        for (item, url) in [(Solto.salvo(id), "https://c.com"), (.doSafari("x"), "https://d.com/a?b=1#c"), (.pasta(.minha(id)), nil), (.pasta(.safari("y")), nil), (.espaco(id), nil)] {
            let u = await AppState.shared.arrasto(item, url: url)
            if let url { #expect(u.absoluteString == url) }
            #expect(try await ler(NSItemProvider(object: u as NSURL)) == item)
        }
        #expect(try await ler(NSItemProvider(object: "https://b.com" as NSString)) == .site("https://b.com"))
    }

    @Test func foldersTrashAndSearch() {
        let s = tempStore()
        let parent = s.addFolder(name: "Trabalho")
        let child = s.addFolder(name: "Docs", parent: parent.id)
        s.save(title: "Swift Docs", url: "https://swift.org/documentation", folder: child.id)
        s.save(title: "GitHub", url: "https://github.com", folder: parent.id)
        #expect(s.search("swift").first?.title == "Swift Docs")
        #expect(s.search("gthb").first?.title == "GitHub") // fuzzy
        s.deleteFolder(parent.id)
        #expect(s.active.folders.isEmpty)
        #expect(s.trashed.count == 2)
        s.restore(s.trashed[0].id)
        #expect(s.trashed.count == 1)
    }

    @Test func pinnedOrderingAndMove() {
        let s = tempStore()
        let a = s.save(title: "A", url: "https://a.com", pinned: true)!
        let b = s.save(title: "B", url: "https://b.com", pinned: true)!
        #expect(s.pinned.map(\.title) == ["A", "B"])
        s.move(b.id, by: -1)
        #expect(s.pinned.map(\.title) == ["B", "A"])
        _ = a
    }

    @Test func importsSSBFormat() throws {
        let json = """
        {"format_version":2,"app_version":"1.8.0","exported_at":"2026-12-20T00:00:00Z","spaces":[{"space_id":"x","space_name":"Work","color_hex":"#FF0000","icon_name":"","icon_type":"","created_at":"","folder_count":2,"item_count":2,
         "folders":[{"id":"f1","name":"Dev","order":0,"precise_order":0,"created_at":"","source_object_uri":""},{"id":"f2","name":"Sub","order":1,"parent_id":"f1","precise_order":0,"created_at":"","source_object_uri":""}],
         "items":[{"title":"Swift","url":"https://swift.org","link_type":"web","link_status":"saved","order":0,"folderId":"f2"},{"title":"Pin","url":"https://pin.com","link_type":"web","link_status":"spacePinned","order":1}]}]}
        """
        let spaces = try SSBImporter.parse(Data(json.utf8))
        #expect(spaces.count == 1 && spaces[0].name == "Work")
        let sub = spaces[0].folders.first { $0.name == "Sub" }!
        #expect(sub.parentID == spaces[0].folders.first { $0.name == "Dev" }!.id)
        #expect(spaces[0].links.first { $0.title == "Swift" }?.folderID == sub.id)
        #expect(spaces[0].links.first { $0.title == "Pin" }?.pinned == true)
    }

    @Test func parsesAppleScriptTabs() {
        let raw = "1\u{1F}1\u{1F}true\u{1F}Apple\u{1F}https://apple.com\u{1E}1\u{1F}2\u{1F}false\u{1F}\u{1F}https://x.com\u{1E}"
        let tabs = BrowserBridge.parse(raw, browser: .safari)
        #expect(tabs.count == 2)
        #expect(tabs[0].active && tabs[0].title == "Apple")
        #expect(tabs[1].title == "https://x.com")
    }
}

@MainActor
struct MemoriaTests {
    /// Nunca grava na biblioteca nem na Memória Leve de verdade: os singletons usam esta pasta.
    init() { setenv("BEIRA_DATA_DIR", NSTemporaryDirectory() + "beira-testes", 1) }

    @Test func regrasDoScript() {
        let ml = MemoriaLeve.shared
        ml.config = MemoriaConfig()
        #expect(ml.deMidia("music.youtube.com") && !ml.excecao("music.youtube.com"))
        #expect(!ml.excecao("notyoutube.com"))
        #expect(ml.nivel("https://chatgpt.com/c/1") == 2)        // intensivo
        #expect(ml.nivel("https://g1.globo.com") == 1)
        #expect(ml.tempo("https://g1.globo.com") == 0)             // padrão do script: não suspende
        ml.ajustar("https://g1.globo.com/a") { $0.tempo = 60 }     // este site
        #expect(ml.tempo("https://g1.globo.com/b") == 60)
        ml.escolher("https://g1.globo.com/a", aba: true)
        ml.ajustar("https://g1.globo.com/a") { $0.tempo = 300; $0.modo = .rec } // só esta aba
        #expect(ml.tempo("https://g1.globo.com/a") == 300)
        #expect(ml.modo("https://g1.globo.com/a") == .rec)
        #expect(ml.tempo("https://g1.globo.com/b") == 60)
        ml.config = MemoriaConfig()
    }

    /// Vídeo, música e chamadas saem das exceções e ganham a regra própria; o que a pessoa pôs lá continua lá.
    @Test func midiaSaiDasExcecoes() throws {
        let antiga = #"{"revisao":2,"padrao":0,"nivelPadrao":1,"excecoes":["youtube.com","youtu.be","meet.google.com","discord.com","banco.com"]}"#
        let c = try JSONDecoder().decode(MemoriaConfig.self, from: Data(antiga.utf8))
        #expect(c.excecoes == ["discord.com", "banco.com"])
        #expect(c.midia == ["youtube.com", "youtu.be", "meet.google.com"])    // tinha tirado o Spotify: continua fora
        #expect(c.revisao == 4 && c.tempoMidia == 0 && c.nivelPadrao == 1 && c.padrao == 0)
        // Já na versão nova, nada volta a mudar de lista.
        var d = c; d.excecoes.append("youtube.com"); d.tempoMidia = 900
        #expect(try JSONDecoder().decode(MemoriaConfig.self, from: JSONEncoder().encode(d)) == d)
        // De fábrica nada é suspenso; os 15 min da versão anterior saem, um tempo escolhido fica.
        func tempo(_ j: String) throws -> Int { try JSONDecoder().decode(MemoriaConfig.self, from: Data(j.utf8)).tempoMidia }
        #expect(try tempo(#"{"revisao":3,"tempoMidia":900}"#) == 0)
        #expect(try tempo(#"{"revisao":3,"tempoMidia":600}"#) == 600)
        #expect(try tempo(#"{"revisao":4,"tempoMidia":900}"#) == 900)
    }

    @Test func regraDosSitesDeMidia() {
        let ml = MemoriaLeve.shared
        ml.config = MemoriaConfig()
        defer { ml.config = MemoriaConfig() }
        let u = "https://music.youtube.com/watch?v=1"
        #expect(ml.tempo(u) == 0)                                            // suspender é opção
        ml.config.tempoMidia = 900
        #expect(ml.tempo(u) == 900 && ml.tempo("https://g1.globo.com") == 0)
        ml.ajustar(u) { $0.tempo = 0 }                                       // este site: nunca
        #expect(ml.tempo(u) == 0 && ml.tempo("https://www.youtube.com/") == 900)
        ml.excecoes.append("youtube.com")                                    // a exceção manda mais
        #expect(!ml.deMidia("music.youtube.com"))
    }

    /// As listas dos favoritos seguem a barra até a pessoa escolher, e o texto acompanha o fundo.
    @Test func listasDosFavoritos() {
        let chaves = ["corFundo", "fundo", "intensidade", "corLista", "opacidadeLista", "tamanhoTextoLista"]
        func limpar() { chaves.forEach(UserDefaults.standard.removeObject) }
        limpar(); defer { limpar() }
        #expect(Prefs.opacidadeLista == 0.9 && Lista.esquema(escuro: false) == .light && Lista.esquema(escuro: true) == .dark)
        Prefs.fundo = .solido; Prefs.corFundo = "#14213D"
        #expect(Lista.cor(escuro: false).hex.uppercased() == "#14213D" && Lista.esquema(escuro: false) == .dark)
        Prefs.corLista = "#EFE7DA"
        #expect(Lista.esquema(escuro: true) == .light)                       // a cor da lista manda mais que a da barra
        Prefs.opacidadeLista = 0.1
        #expect(Lista.esquema(escuro: true) == .dark)                        // quase transparente: segue o sistema
        let normal = Lista.altura; Prefs.tamanhoTextoLista = 1.4
        #expect(Lista.altura > normal && Lista.largura > 280)
        #expect(["corLista", "opacidadeLista", "corTextoLista", "fonteLista", "tamanhoTextoLista"].allSatisfy(Rascunho.chaves.contains))
    }

    @Test func linksDoSobre() {
        #expect(Sobre.site.absoluteString == "https://anglerson.com.br" && Sobre.doacao.absoluteString == "https://pixgg.com/Anglerson")
        #expect(AbaAjustes.allCases.last == .sobre)
    }

    @Test func travaDoSom() {
        #expect(MemoriaLeve.segura(elementos: 1, som: false, microfone: true))     // microfone: pode ser chamada
        #expect(MemoriaLeve.segura(elementos: 0, som: true, microfone: false))     // toca e a página não mostra o quê
        #expect(!MemoriaLeve.segura(elementos: 1, som: true, microfone: false))    // o som é de outra aba
        #expect(!MemoriaLeve.segura(elementos: 0, som: false, microfone: false))
        #expect(Som.pertence("com.apple.WebKit.GPU", .safari) && !Som.pertence("com.spotify.client", .safari))
        let p = MemoriaLeve.Pagina("|900|125|600|1")
        #expect(p.motivo.isEmpty && p.rolagem == 900 && p.posicao == 125 && p.elementos == 1)
        #expect(MemoriaLeve.Pagina("|0|595|600|1").posicao == nil)                 // no fim: recomeça
    }

    /// A página de verdade, com um som todo em silêncio: tocando não deixa suspender; parada deixa, e volta ao ponto.
    @Test func paginaTocandoEParada() async throws {
        var wav = Data("RIFF".utf8)
        func n(_ v: UInt32, _ k: Int) { withUnsafeBytes(of: v.littleEndian) { wav.append(contentsOf: $0.prefix(k)) } }
        let dados = 8000 * 60
        n(UInt32(36 + dados), 4); wav.append(Data("WAVEfmt ".utf8)); n(16, 4); n(1, 2); n(1, 2); n(8000, 4); n(8000, 4); n(1, 2); n(8, 2)
        wav.append(Data("data".utf8)); n(UInt32(dados), 4); wav.append(Data(repeating: 128, count: dados))
        let c = WKWebViewConfiguration(); c.mediaTypesRequiringUserActionForPlayback = []; c.websiteDataStore = .nonPersistent()
        let v = WKWebView(frame: NSRect(x: 0, y: 0, width: 300, height: 200), configuration: c)
        // Fora de uma janela o motor não carrega som. Esta não recebe teclado nem mouse e quase não se vê.
        let w = NSPanel(contentRect: v.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.ignoresMouseEvents = true; w.alphaValue = 0.02; w.level = .init(rawValue: -1000); w.isReleasedWhenClosed = false
        w.contentView = v; w.orderFrontRegardless()
        defer { w.orderOut(nil) }
        if let pasta = ProcessInfo.processInfo.environment["JS_DIR"] {
            try MemoriaLeve.jsImpedimento(midia: true, edicao: true).write(toFile: pasta + "/imp.js", atomically: true, encoding: .utf8)
            try MemoriaLeve.jsPosicao(40, url: "https://www.youtube.com/watch?v=aqz-KE-bpKQ").write(toFile: pasta + "/pos.js", atomically: true, encoding: .utf8)
        }
        let html = "<audio id=a preload=auto src='data:audio/wav;base64,\(wav.base64EncodedString())'></audio>"
        func abrir(_ endereco: String) async throws {
            v.loadHTMLString(html, baseURL: URL(string: endereco))
            for _ in 0..<60 {
                try await Task.sleep(for: .milliseconds(100))
                if try await v.evaluateJavaScript("!!window.a&&a.readyState>=1&&location.href==='\(endereco)'") as? Bool == true { return }
            }
            throw CocoaError(.fileReadUnknown)
        }
        func ver() async throws -> MemoriaLeve.Pagina {
            MemoriaLeve.Pagina(try await v.evaluateJavaScript(MemoriaLeve.jsImpedimento(midia: true, edicao: true)) as? String ?? "erro")
        }
        try await abrir("https://www.youtube.com/watch?v=x")
        _ = try await v.evaluateJavaScript("a.currentTime=20;a.play();0")
        try await Task.sleep(for: .milliseconds(600))
        #expect(try await ver().motivo == "há som, vídeo ou chamada")
        #expect(try await v.evaluateJavaScript("a.paused") as? Bool == false)      // perguntar não mexe no som
        for nivel in 0...2 {                                                       // nenhum nível toca em quem toca som
            #expect(try await v.evaluateJavaScript(MemoriaLeve.jsLiberar(nivel: nivel)) as? String == "adiada|há som, vídeo ou chamada")
        }
        #expect(try await v.evaluateJavaScript("a.paused") as? Bool == false)
        _ = try await v.evaluateJavaScript("a.pause();0")
        let p = try await ver()
        #expect(p.motivo.isEmpty && p.elementos == 1 && (20...24).contains(p.posicao ?? 0))
        try await abrir("https://www.youtube.com/watch?v=y")
        #expect(try await v.evaluateJavaScript(MemoriaLeve.jsPosicao(20, url: "https://www.youtube.com/watch?v=y")) as? String == "s")
        #expect(try await v.evaluateJavaScript("Math.round(a.currentTime)") as? Int == 20)
        try await abrir("https://meet.google.com/abc-defg-hij")
        #expect(try await ver().motivo == "há som, vídeo ou chamada")                   // reunião, mesmo muda
        try await abrir("https://meet.google.com/landing")
        #expect(try await ver().motivo.isEmpty)
    }

    @Test func parkGuardaAbaNaoSalva() {
        let s = Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        s.park(title: "Notícia", url: "https://g1.globo.com/x", scrollY: 900, midia: 73)
        #expect(s.parked.first?.scrollY == 900 && s.parked.first?.midia == 73)
        s.save(title: "Salva", url: "https://salva.com")
        s.park(title: "Salva", url: "https://salva.com/", scrollY: 50)
        #expect(s.parked.count == 1)                               // salva não vira "suspensa"
        #expect(s.active.links.first?.scrollY == 50)
    }

    @Test func configAntigaMantemRegras() throws {
        let antiga = #"{"padrao":600,"excecoes":["a.com"],"intensivos":[],"sites":{"g1.globo.com":{"tempo":60,"pausa":false}},"abas":{},"alvoAba":[]}"#
        let c = try JSONDecoder().decode(MemoriaConfig.self, from: Data(antiga.utf8))
        #expect(c.padrao == 600 && c.sites["g1.globo.com"]?.tempo == 60)
        #expect(c.protegerMidia && c.protegerEdicao && c.limpeza)
    }

    @Test @MainActor func barraTampaAbasDoSafari() {
        let tela = NSRect(x: 0, y: 0, width: 2560, height: 1410)
        let borda = SidebarController.bordaIdeal(tela: tela, largura: 248, cobertura: 54, folga: 6)
        #expect(borda == 194)
        let janela = NSRect(x: borda, y: 0, width: 2560 - borda, height: 1410)
        let f = SidebarController.encaixe(janela: janela, tela: tela, largura: 248, lado: .left, cobertura: 54, folga: 6)
        // Borda direita da barra exatamente sobre a borda das abas. A parte de fora sobe até o topo da janela
        // e o canto da barra de ferramentas fica livre: sem vão em cima.
        #expect(f.minX == 0 && f.maxX == borda + 54 && f.maxY == janela.maxY)
        #expect(SidebarController.recorte(barra: f, janela: janela, ferramentas: 52) == CGSize(width: 54, height: 52))
        // Abas do Safari tão largas quanto a barra: ela cabe inteira dentro da janela, abaixo da barra de ferramentas.
        let dentro = SidebarController.encaixe(janela: janela, tela: tela, largura: 248, lado: .left, cobertura: 248, folga: 6)
        #expect(dentro.minX == janela.minX && dentro.maxY == 1410 - SidebarController.barraFerramentas)
        #expect(SidebarController.recorte(barra: dentro, janela: janela, ferramentas: 52) == .zero)
        // Sem cobertura: continua do lado de fora da janela.
        let longe = NSRect(x: 300, y: 0, width: 2000, height: 1410)
        let fora = SidebarController.encaixe(janela: longe, tela: tela, largura: 248, lado: .left, cobertura: 0, folga: 6)
        #expect(fora.maxX <= longe.minX)
    }

    /// Medidas reais do Safari 27.3 com a lista de sugestões do endereço aberta.
    @Test @MainActor func listaDeSugestoesNaoEJanela() {
        let safari: SidebarController.Janela = (NSRect(x: 0, y: 0, width: 2560, height: 1409), 138)
        let lista: SidebarController.Janela = (NSRect(x: 704, y: 949, width: 1210, height: 408), 140)
        #expect(SidebarController.janelaDeNavegacao([lista, safari], conhecidas: [138])?.number == 138)
        #expect(SidebarController.janelaDeNavegacao([lista, safari], conhecidas: [])?.number == 138)
        // Uma janela pequena de navegação por cima de outra maior continua valendo.
        let pequena: SidebarController.Janela = (NSRect(x: 300, y: 300, width: 900, height: 700), 150)
        #expect(SidebarController.janelaDeNavegacao([pequena, safari], conhecidas: [138, 150])?.number == 150)
        // Lado a lado, sem saber os números: vale a da frente.
        let outra: SidebarController.Janela = (NSRect(x: -1080, y: -272, width: 1080, height: 1890), 151)
        #expect(SidebarController.janelaDeNavegacao([outra, safari], conhecidas: [])?.number == 151)
    }

    @Test func abasDosOutrosNavegadores() {
        let raw = "1\u{1F}1\u{1F}true\u{1F}Google\u{1F}https://www.google.com\u{1E}1\u{1F}2\u{1F}false\u{1F}\u{1F}missing value\u{1E}"
        let abas = BrowserBridge.parse(raw, browser: .chrome)
        #expect(abas.count == 1 && abas[0].active && abas[0].title == "Google")
    }

    @Test @MainActor func someEVoltaComOMouse() {
        let janela = NSRect(x: 0, y: 0, width: 2560, height: 1410)
        let f = SidebarController.flutuante(janela: janela, largura: 248, lado: .left, barra: 52)
        // Flutua dentro da janela, abaixo da barra de ferramentas.
        #expect(f.minX == 6 && f.maxY <= 1410 - 52)
        let zona = SidebarController.zonaDoMouse(janela: janela, faixa: 54, lado: .left, barra: 52)
        #expect(zona.contains(NSPoint(x: 0, y: 700)) && zona.contains(NSPoint(x: 50, y: 700)))
        #expect(!zona.contains(NSPoint(x: 120, y: 700)) && !zona.contains(NSPoint(x: 20, y: 1400)))
    }

    @Test @MainActor func barrinhaNoLugarDaFaixa() {
        let janela = NSRect(x: 0, y: 0, width: 2560, height: 1409)
        let f = SidebarController.barrinha(janela: janela, faixa: 53, barra: 52)
        #expect(f.minX == 0 && f.width == 53 - SidebarController.bordaLivre)
        #expect(f.maxY == 1409 - 52 && f.minY > 0)
        // A cor vai de borda a borda: só fica à vista o traço do Safari, no último ponto da faixa.
        let fundo = FundoDaFaixa.area(janela: janela, faixa: 53, barra: 52)
        #expect(fundo == NSRect(x: 0, y: 0, width: 52, height: 1409 - 52) && fundo.contains(f))
    }

    /// Desenha o fundo da faixa de verdade: cheio até as bordas, redondo só no canto da janela.
    @Test @MainActor func fundoDaFaixaSemFresta() throws {
        guard let gpu = MTLCreateSystemDefaultDevice(), let fila = gpu.makeCommandQueue() else { return }
        let t = Tinta(frame: NSRect(x: 0, y: 0, width: 52, height: 300))
        t.cor = NSColor(hex: "#1F3A4D")!; FundoDaFaixa.arredondar(t.layer, Vidro.cantoDaJanela); t.updateLayer()
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 52, height: 300, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]; d.storageMode = .shared
        let tela = try #require(gpu.makeTexture(descriptor: d)), r = CARenderer(mtlTexture: tela, options: [kCARendererMetalCommandQueue: fila])
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let raiz = CALayer(); raiz.frame = t.bounds; raiz.addSublayer(try #require(t.layer)); r.layer = raiz; r.bounds = t.bounds
        CATransaction.commit(); CATransaction.flush()
        r.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil); r.addUpdate(r.bounds); r.render(); r.endFrame()
        let fim = try #require(fila.makeCommandBuffer()); fim.commit(); fim.waitUntilCompleted()
        var p = [UInt8](repeating: 0, count: 52 * 300 * 4)
        tela.getBytes(&p, bytesPerRow: 52 * 4, from: MTLRegionMake2D(0, 0, 52, 300), mipmapLevel: 0)
        let cantos = [p[3], p[51 * 4 + 3], p[299 * 52 * 4 + 3], p[(299 * 52 + 51) * 4 + 3]]
        // Só um dos quatro cantos fica vazio, e as beiradas são cheias.
        #expect(cantos.filter { $0 == 255 }.count == 3 && cantos.filter { $0 == 0 }.count == 1, "\(cantos)")
        #expect((40..<260).allSatisfy { p[$0 * 52 * 4 + 3] == 255 && p[($0 * 52 + 51) * 4 + 3] == 255 })
    }

    /// Aparência ao vivo: só o que foi salvo fica; o resto volta, mesmo se o app fechar no meio.
    @Test @MainActor func aparenciaSoFicaSalva() throws {
        let nome = "app.beira.teste.rascunho", d = try #require(UserDefaults(suiteName: nome))
        d.removePersistentDomain(forName: nome); defer { d.removePersistentDomain(forName: nome) }
        d.set("#111111", forKey: "corFundo"); d.set(0.5, forKey: "intensidade")
        let r = Rascunho(d); r.comecar(); r.conferir()
        #expect(!r.mudou && d.object(forKey: "aparenciaAntes") == nil)
        // Descartar: volta o valor antigo e some o que não existia.
        d.set("#222222", forKey: "corFundo"); d.set(true, forKey: "nomesNaFaixa"); r.conferir(); #expect(r.mudou)
        r.descartar()
        #expect(!r.mudou && d.string(forKey: "corFundo") == "#111111" && d.object(forKey: "nomesNaFaixa") == nil && d.double(forKey: "intensidade") == 0.5)
        // Voltar à mão ao que era também conta como nada mudado.
        d.set("#222222", forKey: "corFundo"); r.conferir(); d.set("#111111", forKey: "corFundo"); r.conferir()
        #expect(!r.mudou && d.object(forKey: "aparenciaAntes") == nil)
        // Salvar: fica, e descartar depois não desfaz.
        d.set("#333333", forKey: "corFundo"); r.conferir(); r.salvar(); r.descartar()
        #expect(d.string(forKey: "corFundo") == "#333333" && d.object(forKey: "aparenciaAntes") == nil)
        // Fechou no meio: a próxima abertura volta ao salvo.
        d.set("#444444", forKey: "corFundo"); d.set("mono", forKey: "fonte"); r.conferir()
        Rascunho(d).recuperar()
        #expect(d.string(forKey: "corFundo") == "#333333" && d.object(forKey: "fonte") == nil && d.object(forKey: "aparenciaAntes") == nil)
    }

    @Test @MainActor func coresDaFaixa() {
        let antes = (Prefs.corFaixa, Prefs.corFundo, Prefs.fundo, Prefs.intensidade)
        defer { (Prefs.corFaixa, Prefs.corFundo, Prefs.fundo, Prefs.intensidade) = antes }
        func hex(_ escuro: Bool = false) -> String { Faixa.cor(escuro: escuro).hex }
        Prefs.corFaixa = ""; Prefs.corFundo = ""; #expect(hex() == "#DEDEDE" && hex(true) == "#262626")
        // Acompanha a barra aberta, na mesma força.
        Prefs.corFundo = "#1F3A4D"; Prefs.fundo = .solido; #expect(hex() == "#1F3A4D")
        Prefs.fundo = .vidro; Prefs.intensidade = 0; #expect(hex() == "#DEDEDE")
        Prefs.intensidade = 0.95; #expect(Faixa.esquema(Faixa.cor(escuro: false)) == .dark)
        // Com cor própria, ou presa à do Safari, não acompanha.
        Prefs.corFaixa = "#FBE4EC"; #expect(hex(true) == "#FBE4EC" && Faixa.esquema(Faixa.cor(escuro: true)) == .light)
        Prefs.corFaixa = Faixa.safari; #expect(hex() == "#DEDEDE")
    }

    @Test @MainActor func bordasEnquantoAJanelaMuda() {
        let antes = NSRect(x: 300, y: 200, width: 1000, height: 700)
        // Encolhendo pela esquerda, a barrinha sobraria para fora desse lado: esconde mais ali, com limite.
        let encolhe = Margens().seguindo(de: antes, para: NSRect(x: 305, y: 200, width: 995, height: 700))
        #expect(encolhe.esquerda == 10 && encolhe.direita == 0)
        #expect(Margens().seguindo(de: antes, para: antes.offsetBy(dx: 80, dy: 0)).esquerda == Margens.limite)
        // Crescendo, sobraria do outro lado, por cima da página.
        let cresce = encolhe.seguindo(de: antes, para: NSRect(x: 295, y: 200, width: 1005, height: 700))
        #expect(cresce.direita == 10 && cresce.esquerda == 0)
        // Parou: volta à folga aos poucos.
        var m = encolhe; for _ in 0..<20 { m = m.seguindo(de: antes, para: antes) }
        #expect(m == Margens(esquerda: Margens.folga, direita: Margens.folga, cima: Margens.folga, baixo: Margens.folga))

        // Onde se puxa a janela: bordas e barra de ferramentas, nunca o meio da página.
        func mexe(_ x: CGFloat, _ y: CGFloat) -> Bool { SidebarController.mexeNaJanela(NSPoint(x: x, y: y), janela: antes, barra: 52) }
        #expect(mexe(298, 500) && mexe(1302, 500) && mexe(800, 198) && mexe(800, 880))
        #expect(!mexe(800, 500) && !mexe(280, 500))

        // Rente à borda não abre a barra, a não ser que a janela esteja encostada na tela.
        let f = NSRect(x: 300, y: 212, width: 51, height: 636), tela = NSRect(x: 0, y: 0, width: 2560, height: 1440)
        #expect(!SidebarController.abreCom(NSPoint(x: 303, y: 500), barrinha: f, janela: antes, tela: tela))
        #expect(SidebarController.abreCom(NSPoint(x: 320, y: 500), barrinha: f, janela: antes, tela: tela))
        #expect(SidebarController.abreCom(NSPoint(x: 1, y: 500), barrinha: f.offsetBy(dx: -300, dy: 0), janela: antes.offsetBy(dx: -300, dy: 0), tela: tela))
    }

    @Test func sitesFaceisDeAdicionar() {
        #expect(MemoriaLeve.dominios("https://www.Netflix.com/browse?x=1") == ["netflix.com"])
        #expect(MemoriaLeve.dominios("web.whatsapp.com, figma.com\nfigma.com notion.so/x") == ["web.whatsapp.com", "figma.com", "notion.so"])
        #expect(MemoriaLeve.dominios("netflix").isEmpty && MemoriaLeve.dominios("  ").isEmpty)
    }

    @Test func padraoSemSuspenderComoNoScript() throws {
        let antiga = #"{"padrao":1800,"excecoes":[],"intensivos":[],"sites":{},"abas":{},"alvoAba":[]}"#
        let c = try JSONDecoder().decode(MemoriaConfig.self, from: Data(antiga.utf8))
        #expect(c.padrao == 0 && c.nivelPadrao == 1 && c.revisao == 4)
        let escolhida = #"{"padrao":600,"revisao":2,"nivelPadrao":1}"#
        let d = try JSONDecoder().decode(MemoriaConfig.self, from: Data(escolhida.utf8))
        #expect(d.padrao == 600 && d.nivelPadrao == 1)
    }

    @Test @MainActor func someNoVideoEmTelaCheia() {
        let tela = NSRect(x: 0, y: 0, width: 2560, height: 1440)
        let video = Acesso.Medida(janela: CGRect(x: 0, y: 0, width: 2560, height: 1440), faixa: 0, barra: 0)
        let comAbas = Acesso.Medida(janela: CGRect(x: 0, y: 0, width: 2560, height: 1440), faixa: 53, barra: 0)
        #expect(SidebarController.telaCheiaDeVideo(janela: tela, tela: tela, medida: video))
        #expect(!SidebarController.telaCheiaDeVideo(janela: tela, tela: tela, medida: comAbas))
        #expect(SidebarController.telaCheiaDeVideo(janela: tela, tela: tela, medida: nil))
        let normal = NSRect(x: 0, y: 0, width: 2560, height: 1409)
        #expect(!SidebarController.telaCheiaDeVideo(janela: normal, tela: tela, medida: nil))
    }

    /// O painel recolhido tem que encolher até a faixa do Safari, sem sobrar fundo preto ao lado.
    @Test @MainActor func configuracaoGuiadaAvanca() {
        let a = Assistente.shared, m = AssistenteModelo.shared
        defer { m.passo = .instalar; a.aoLiberarNavegador = nil }
        var ligou = 0
        a.aoLiberarNavegador = { ligou += 1 }
        m.passo = .navegador
        a.avancar()
        #expect(m.passo == .acesso && ligou == 1)     // a barra liga logo depois do primeiro passo
        m.pedindo = true; m.liberou = true
        a.avancar()
        #expect(m.passo == .javascript && !m.pedindo && !m.liberou && ligou == 1)
        a.avancar(); a.avancar()
        #expect(m.passo == .pronto)
    }

    @Test @MainActor func painelRecolhidoEncolhe() {
        _ = NSApplication.shared
        let state = AppState.shared
        state.larguraCheia = 248; state.larguraMini = 50; state.mini = true
        defer { state.mini = false }
        let p = makeGlassPanel(size: NSSize(width: 248, height: 600)) {
            RaizDaBarra().environmentObject(state).environmentObject(Store.shared)
        }
        p.setFrame(NSRect(x: -9000, y: -9000, width: 50, height: 600), display: true)
        p.contentView?.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        #expect(p.frame.width == 50)
        #expect(p.contentView?.frame.width == 50)
    }

    @Test func pesoDasAbas() {
        func aba(_ i: Int) -> LiveTab { LiveTab(browser: .safari, window: 1, index: i, title: "", url: "https://s\(i).com", active: false) }
        // Duas abas no mesmo processo (10), uma sem processo (já descarregada) e uma que não dá para medir (30).
        let p = Peso.dividir([(aba(1), 10), (aba(2), 20), (aba(3), 10), (aba(4), 0), (aba(5), 30)]) { [10: 300, 20: 200][$0] }
        #expect(p.map(\.aba.index) == [2, 1, 3])
        #expect(p.map(\.bytes) == [200, 150, 150])
        #expect((Peso.memoria(ProcessInfo.processInfo.processIdentifier) ?? 0) > 1 << 20)
        #expect(Peso.memoria(-5) == nil)
    }

    @Test func pedidosDiretosAoSafari() {
        #expect(Eventos.codigo("bTab") == 0x62546162)
        // tab 3 of window 2
        let t = Eventos.aba(3, 2)
        #expect(t.descriptorType == Eventos.codigo("obj "))
        let r = t.coerce(toDescriptorType: Eventos.codigo("reco"))
        #expect(r?.forKeyword(Eventos.codigo("want"))?.typeCodeValue == Eventos.codigo("bTab"))
        #expect(r?.forKeyword(Eventos.codigo("seld"))?.int32Value == 3)
        #expect(Eventos.texto(.init(string: "olá")) == "olá")
        #expect(Eventos.texto(.init(typeCode: Eventos.codigo("msng"))) == "")
        // Um app que não está aberto não é aberto pelo pedido: só não responde.
        #expect(Eventos.abasDoSafari("app.beira.nao-existe") == nil)
    }

    @Test func sugestoesDoBuscador() {
        let google = Data(#"["clima",["Clima","clima tempo","clima tempo"," ","clima são paulo"],[],{"x":[[1]]}]"#.utf8)
        #expect(Sugestoes.decifrar(google, sem: "clima") == ["clima tempo", "clima são paulo"])
        #expect(Sugestoes.decifrar(Data("<html>".utf8), sem: "a").isEmpty && Sugestoes.decifrar(Data(#"["a"]"#.utf8), sem: "a").isEmpty)
        #expect(Sugestoes.resto("Clima Sao", "clima são paulo") == " paulo")
        #expect(Sugestoes.resto("clima", "clima") == nil && Sugestoes.resto("tempo", "clima tempo") == nil)
        #expect(!Sugestoes.pode("https://x.com/?token=1") && !Sugestoes.pode("") && Sugestoes.pode("clima"))
        for b in Buscador.allCases { #expect(b.sugestoes("c++ é").hasSuffix("=c%2B%2B%20%C3%A9"), "\(b)") }
    }

    /// O campo grava de novo o mesmo texto no Enter: a linha escolhida com as setas tem de continuar escolhida.
    @Test func enterAbreALinhaEscolhida() {
        let m = CommandModel(); m.novaAba = true
        let antes = Prefs.sugestoes; Prefs.sugestoes = false; defer { Prefs.sugestoes = antes }
        m.query = "clima do te"
        m.receber(.init(q: "clima do te", lista: ["clima do tempo", "clima do tempo hoje"]))
        m.receber(.init(q: "clima", lista: ["atrasada"]))
        #expect(m.sugestoes == ["clima do tempo", "clima do tempo hoje"] && m.fantasma == "mpo")
        m.selection = 2; m.query = "clima do te"
        guard m.items.indices.contains(2), case .sugestao(let s) = m.items[m.selection] else { Issue.record("perdeu a escolha"); return }
        #expect(s == "clima do tempo hoje")
        #expect(m.completar() && m.query == "clima do tempo hoje" && m.selection == 0)
    }

    @Test func buscadorDaNovaAba() {
        #expect(Buscador.google.inicio() == "https://www.google.com/")
        #expect(Buscador.google.pesquisa("c++ é bom & rápido?") == "https://www.google.com/search?q=c%2B%2B%20%C3%A9%20bom%20%26%20r%C3%A1pido?")
        #expect(Buscador.yahoo.pesquisa("zen") == "https://search.yahoo.com/search?p=zen")
        #expect(Buscador.outro.inicio(site: "uol.com.br") == "https://uol.com.br")
        // Sem site, ou com algo que não é site, vale o Google; e é ele quem pesquisa.
        #expect(Buscador.outro.inicio(site: "") == "https://www.google.com/")
        #expect(Buscador.outro.inicio(site: "https://") == "https://www.google.com/")
        #expect(Buscador.outro.inicio(site: "duas palavras") == "https://www.google.com/")
        #expect(Buscador.outro.pesquisa("zen") == "https://www.google.com/search?q=zen")
    }

    @Test func favoritosDoSafariComPastas() throws {
        func site(_ t: String, _ u: String) -> [String: Any] { ["WebBookmarkType": "WebBookmarkTypeLeaf", "WebBookmarkUUID": UUID().uuidString, "URLString": u, "URIDictionary": ["title": t]] }
        func lista(_ t: String, _ f: [[String: Any]]) -> [String: Any] { ["WebBookmarkType": "WebBookmarkTypeList", "WebBookmarkUUID": UUID().uuidString, "Title": t, "Children": f] }
        let raiz: [String: Any] = ["WebBookmarkType": "WebBookmarkTypeList", "Title": "", "Children": [
            ["WebBookmarkType": "WebBookmarkTypeProxy", "Title": "History", "WebBookmarkUUID": "h"],
            lista("BookmarksBar", [site("Google", "https://www.google.com/"), lista("Trabalho", [site("GitHub", "https://github.com"), lista("Vazia", [])]), site("Atalho", "javascript:alert(1)")]),
            lista("BookmarksMenu", [site("Menu", "https://menu.example")]),
            lista("com.apple.ReadingList", [site("Ler depois", "https://ler.example")]),
            lista("Estudo", [site("", "https://khanacademy.org/a")]),
        ]]
        let d = try PropertyListSerialization.data(fromPropertyList: raiz, format: .binary, options: 0)
        let i = try #require(FavoritosDoSafari.decifrar(d))
        #expect(i.map(\.titulo) == ["Google", "Trabalho", "Menu", "Estudo"])
        #expect(i[1].filhos?.map(\.titulo) == ["GitHub", "Vazia"])
        #expect(i[3].filhos?.first?.titulo == "khanacademy.org")
        #expect(FavoritosDoSafari.decifrar(Data("lixo".utf8)) == nil)

        // Quem já está nos favoritos daqui não aparece duas vezes; cor e ícone ficam na biblioteca, não no Safari.
        let store = Store.shared, antes = store.library
        defer { store.library = antes; FavoritosDoSafari.shared.exemplo([]); Prefs.favoritosDoSafari = false }
        store.library.spaces[store.activeIndex].links = []
        store.favoritar(title: "Meu Google", url: "https://google.com")
        FavoritosDoSafari.shared.exemplo(i)
        #expect(store.favoritos.count == 1)
        Prefs.favoritosDoSafari = true
        #expect(store.favoritos.count == 4)
        let ref = PastaRef.safari(i[1].id)
        store.enfeitar(ref) { $0.cor = "#5E8BFF"; $0.aberta = true }
        #expect(store.pasta(ref)?.cor == "#5E8BFF" && store.pasta(ref)?.aberta == true)
        #expect(store.itens(ref).count == 2)
    }

    @Test func bibliotecaAntigaSemCorNasPastas() throws {
        let f = try JSONDecoder().decode(Folder.self, from: Data(#"{"id":"6F9619FF-8B86-D011-B42D-00CF4FC964FF","name":"teste","order":1,"collapsed":true}"#.utf8))
        #expect(f.colorHex == nil && f.symbol == nil)
    }

    @Test func iconeDeclaradoNaPagina() {
        let base = URL(string: "https://chatgpt.com/")!
        let html = """
        <link rel="icon" href="/a/favicon.svg" type="image/svg+xml"/><link rel="icon" href="/a/48.png" sizes="48x48"/>
        <link rel='apple-touch-icon' href='/a/180.png' sizes='180x180'><link rel="mask-icon" href="/m.svg"><link rel=stylesheet href=/x.css>
        """
        let u = BuscaDeIcone.icones(html, base: base).map(\.lastPathComponent)
        #expect(u == ["favicon.svg", "48.png", "180.png"])
        #expect(BuscaDeIcone.icones("<link rel=\"shortcut icon\" href=\"//cdn.x.com/i.png?a=1&amp;b=2\">", base: base).first?.absoluteString == "https://cdn.x.com/i.png?a=1&b=2")
        #expect(BuscaDeIcone.icones("nada", base: base).isEmpty)
    }

    @Test func setasPeloHistoricoDoApp() {
        var h = Historico(); var t = Date(timeIntervalSince1970: 0)
        func ler(_ u: String...) { t += 5; h.acompanhar(u, em: t) }
        ler("a1", "b1"); ler("a1", "b2"); ler("a1", "b3")
        #expect(h.mover(aba: 1, -1) == "b2")
        ler("a1", "b3"); ler("a1", "b2")                      // o Safari ainda carregando, depois pronto
        #expect(h.mover(aba: 1, -1) == "b1"); ler("a1", "b1")
        #expect(h.mover(aba: 1, -1) == nil)
        #expect(h.mover(aba: 1, 1) == "b2"); ler("a1", "b2")
        ler("b2", "a1")                                       // abas trocadas de lugar
        #expect(h.mover(aba: 0, 1) == "b3"); ler("b3", "a1")
        ler("n", "b3", "a1"); #expect(h.mover(aba: 0, -1) == nil)   // aba nova não herda nada
        ler("x", "y"); #expect(h.mover(aba: 1, -1) == nil)    // outra janela na frente
        ler("n", "b3", "a1")                                  // e de volta
        #expect(h.mover(aba: 1, -1) == "b2"); ler("n", "b2", "a1")
        ler("n", "c", "a1"); #expect(h.mover(aba: 1, 1) == nil)     // página nova apaga o avançar
        t += 0.5; h.acompanhar(["n", "d", "a1"], em: t)       // redirecionamento rápido: c não conta
        #expect(h.mover(aba: 1, -1) == "b2")
    }
}
