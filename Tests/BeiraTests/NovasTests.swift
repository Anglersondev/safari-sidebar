import AppKit
import Carbon.HIToolbox
import SwiftUI
import Testing
@testable import Beira

@MainActor
struct NovasTests {
    init() { setenv("BEIRA_DATA_DIR", NSTemporaryDirectory() + "beira-testes", 1) }
    func tempStore() -> Store { Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)) }
    func aba(_ i: Int, _ u: String, _ ativa: Bool = false) -> LiveTab { LiveTab(browser: .safari, window: 1, index: i, title: u, url: u, active: ativa) }

    @Test func suspenderPorEspacoEPasta() {
        let pasta = UUID(), sub = UUID()
        var s = Space(name: "Work")
        s.folders = [Folder(id: pasta, name: "A"), Folder(id: sub, name: "B", parentID: pasta)]
        s.links = [Link(title: "solto", url: "https://solto.com"), Link(title: "pasta", url: "https://pasta.com", folderID: pasta),
                   Link(title: "sub", url: "https://sub.com", folderID: sub)]
        func t(_ u: String, _ l: [Space], _ e: UUID? = nil) -> Int? { MemoriaLeve.tempoDoLugar(u, em: l, espaco: e ?? s.id) }
        #expect(t("https://solto.com", [s]) == nil)
        // O do espaço não passa para as pastas.
        s.suspender = 300
        #expect(t("https://solto.com/", [s]) == 300 && t("https://pasta.com", [s]) == nil && t("https://sub.com", [s]) == nil)
        // O da pasta vale só para os links dela, não para a subpasta nem para os soltos.
        s.folders[0].suspender = 60
        #expect(t("https://pasta.com", [s]) == 60 && t("https://sub.com", [s]) == nil && t("https://solto.com", [s]) == 300)
        #expect(t("https://outro.com", [s]) == nil)
        // Em dois espaços, vale o da aba; sem estar nele, "Nunca" ganha.
        var p = Space(name: "Home"); p.links = [Link(title: "solto", url: "https://solto.com")]; p.suspender = 0
        #expect(t("https://solto.com", [s, p]) == 300 && t("https://solto.com", [s, p], p.id) == 0 && t("https://solto.com", [s, p], UUID()) == 0)
    }

    @Test func meusTemasGuardamEApagam() {
        let d = UserDefaults(suiteName: "beira-temas-\(UUID().uuidString)")!
        var v = Visual(Tema.prontos[1]); v.texto = "#FF0000"; v.usar(d)
        #expect(!Tema.prontos.contains { $0.igual(v) })
        Tema.guardarAtual(d); Tema.guardarAtual(d)
        let meus = Tema.meus(d.data(forKey: Tema.chaveDosMeus))
        #expect(meus.map(\.meu) == [1, 2] && meus[0].igual(v) && Visual(meus[0]) == v)
        Tema.apagar(1, d)
        #expect(Tema.meus(d.data(forKey: Tema.chaveDosMeus)).map(\.meu) == [2])
    }

    @Test func estilosEDegrade() {
        let d = UserDefaults(suiteName: "beira-estilos-\(UUID().uuidString)")!
        #expect(Estilo.usado(d) == .classico)
        for e in Estilo.allCases { e.usar(d); #expect(Estilo.usado(d) == e) }
        d.set(true, forKey: "titulosMaiusculos"); d.set("cartao", forKey: "selecao")
        #expect(Estilo.usado(d) == nil)
        let aurora = Tema.prontos.first { $0.nome == "Aurora" }!
        Visual(aurora).usar(d)
        #expect(Visual(d) == Visual(aurora) && Visual(d).cor2 == aurora.cor2)
        Visual(Tema.prontos[1]).usar(d)
        #expect(Visual(d).cor2 == nil)
    }

    @Test func copiasAntigasFicamPorSemanaEPorMes() {
        let dia = { (d: Int) in Calendar.current.date(byAdding: .day, value: -d, to: Date(timeIntervalSince1970: 1_800_000_000))! }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let nomes = (0..<400).map { "library-\(f.string(from: dia($0))).json" }
        let ficam = nomes.filter { !Store.sobrando(nomes).contains($0) }
        #expect(Array(ficam.prefix(10)) == Array(nomes.prefix(10)) && (24...30).contains(ficam.count))
        let horas = (0..<20).map { String(format: "library-2027-01-01-1200%02d.json", 59 - $0) }
        #expect(Store.sobrando(horas) == Array(horas.suffix(5)))
    }

    @Test func apagarGuardaUmaCopiaAntes() {
        let s = tempStore(), copias = s.directory.appendingPathComponent("Backups")
        let p = s.addFolder(name: "A")
        s.save(title: "X", url: "https://x.com", folder: p.id)
        s.deleteFolder(p.id)
        let feitas = Store.backups(em: copias).filter { $0.deletingPathExtension().lastPathComponent.count > 18 }
        #expect(feitas.count == 1)
        let antes = try? Store.decoder.decode(Library.self, from: Data(contentsOf: feitas[0]))
        #expect(antes?.spaces[0].folders.count == 1 && antes?.guardados == 2)
    }

    @Test func suspenderNosFavoritos() {
        let link = { (id: String, u: String) in ItemDoSafari(id: id, titulo: u, url: u) }
        let safari = [link("1", "https://solto.com"),
                      ItemDoSafari(id: "work", titulo: "Work", filhos: [link("2", "https://work.com"),
                          ItemDoSafari(id: "sites", titulo: "Sites", filhos: [link("3", "https://sites.com")])])]
        var e = ["favoritos": Enfeite(suspender: 300), "work": Enfeite(suspender: 1800)]
        var meu = Space(name: "A"); meu.links = [Link(title: "p", url: "https://meu.com", pinned: true)]
        let tempo = { (u: String) in MemoriaLeve.tempoDoLugar(u, em: [meu], espaco: meu.id, enfeites: e, safari: safari) }
        #expect(tempo("https://solto.com") == 300 && tempo("https://meu.com") == 300 && tempo("https://work.com") == 1800)
        #expect(tempo("https://sites.com") == nil && tempo("https://fora.com") == nil)   // a subpasta tem o próprio tempo
        e["sites"] = Enfeite(solta: true)   // sem a pasta, os links contam como os de Work
        #expect(tempo("https://sites.com") == 1800)
        e["work"] = Enfeite(oculto: true, suspender: 1800)
        #expect(tempo("https://work.com") == nil)
    }

    @Test func tempoDaPastaDoSafariViajaNaSincronia() {
        var meu = Library(); meu.pastasDoSafari = ["work": Enfeite(suspender: 0)]
        var eu = Copia(biblioteca: Library()); eu.carimbar(meu)
        var outra = Library(); outra.spaces = []
        #expect(Copia(biblioteca: outra).juntar([eu.paraFora]).biblioteca.pastasDoSafari?["work"]?.suspender == 0)
    }

    @Test func ritmoCaiParado() {
        #expect(Ritmo.memoria(navegadorNaFrente: true, poupando: false) == 5 && Ritmo.memoria(navegadorNaFrente: false, poupando: false) == 30)
        #expect(Ritmo.memoria(navegadorNaFrente: false, poupando: true) == 60)
        #expect(Ritmo.abas(grudada: true, calma: 0, poupando: false) == 1.2 && Ritmo.abas(grudada: true, calma: 60, poupando: false) == 3)
        #expect(Ritmo.abas(grudada: true, calma: 0, poupando: true) == 2.4 && Ritmo.abas(grudada: false, calma: 0, poupando: false) == 3)
        #expect(Ritmo.posicao(calma: 0, poupando: true) == 0.05 && Ritmo.posicao(calma: 10, poupando: false) == 0.5 && Ritmo.posicao(calma: 10, poupando: true) == 1)
    }

    @Test func movendoDevagarABeiradaNaoPisca() {
        var m = Margens(), r = NSRect(x: 100, y: 100, width: 1000, height: 700)
        for _ in 0..<30 { let n = r.offsetBy(dx: 1, dy: 1); m = m.seguindo(de: r, para: n); r = n }
        #expect(m == Margens())
        #expect(m.seguindo(de: r, para: r.offsetBy(dx: 30, dy: 0)) != Margens())
    }

    @Test func fechadasSoAsDaMesmaJanela() {
        var h = Historico()
        h.acompanhar(["https://a", "https://b", "https://c"], janela: 1, ativa: 0)
        #expect(h.fechadas.isEmpty)
        h.acompanhar(["https://a", "https://c"], janela: 1, ativa: 0)
        #expect(h.fechadas == ["https://b"])
        // Outra página na mesma aba, ou outra janela na frente, não é fechar.
        h.acompanhar(["https://a", "https://d"], janela: 1, ativa: 0)
        #expect(h.fechadas.isEmpty)
        h.acompanhar(["https://z"], janela: 2, ativa: 0)
        #expect(h.fechadas.isEmpty)

        var l: [Fechada] = []
        for i in 0..<30 { l.lembrar("t\(i)", "https://s\(i).com") }
        l.lembrar("de novo", "https://s20.com/"); l.lembrar("", "about:blank")
        #expect(l.count == 25 && l[0].titulo == "de novo" && l.filter { $0.url.urlKey == "https://s20.com" }.count == 1)
    }

    @Test func copiasDeixamAUsada() {
        let l = [aba(1, "https://a.com/x"), aba(2, "https://b.com"), aba(3, "https://www.a.com/x/", true), aba(4, "https://a.com/X"), aba(5, "favorites://"), aba(6, "favorites://"), aba(7, "https://b.com")]
        #expect(Repetidas.copias(l).map(\.index) == [1, 7])
        #expect(Repetidas.copias([aba(1, "https://a.com"), aba(2, "https://b.com")]).isEmpty)
    }

    @Test func atalhosTrocamEVoltam() {
        defer { Atalho.allCases.forEach { $0.gravar(nil) } }
        #expect(Atalho.barra.combo.label == "⌥⌘B" && Atalho.copiar.combo.label == "⌥⇧⌘C" && Atalho.memoria.combo.label == "⌃⌥R")
        let c = Combo(tecla: kVK_ANSI_J, mods: [.command, .shift], letra: "j")!
        Atalho.barra.gravar(c)
        #expect(Atalho.barra.combo == c && c.label == "⇧⌘J" && HotKeys.toggleSidebar == c)
        #expect(HotKeys.shared.trocar(.busca, por: c) == .repetido(.barra) && Atalho.busca.combo == Atalho.busca.padrao)
        Atalho.barra.gravar(nil); #expect(Atalho.barra.combo == Atalho.barra.padrao)
        // Letra sozinha, só com ⇧ ou só com ⌥ deixaria de ser digitada.
        #expect(Combo(tecla: kVK_ANSI_J, mods: [], letra: "j") == nil && Combo(tecla: kVK_ANSI_J, mods: .shift, letra: "j") == nil && Combo(tecla: kVK_ANSI_J, mods: .option, letra: "j") == nil)
        #expect(Combo(tecla: kVK_F5, mods: [], letra: nil)?.label == "F5" && Combo(texto: "1|2||")?.tecla == "|")
        #expect(Set(Atalho.allCases.map { "\($0.padrao.key) \($0.padrao.mods)" }).count == Atalho.allCases.count)
    }

    @Test func versaoMaisNova() {
        #expect(Novidade.maisNova("v1.1", que: "1.0") && Novidade.maisNova("1.10", que: "1.9") && Novidade.maisNova("1.0.1", que: "1.0") && Novidade.maisNova("2", que: "1.9.9"))
        #expect(!Novidade.maisNova("v1.0", que: "1.0") && !Novidade.maisNova("1.0.0", que: "1.0") && !Novidade.maisNova("0.9", que: "1.0"))
        #expect(Novidade.ler(Data(#"{"tag_name":"v1.2","draft":false,"prerelease":false}"#.utf8)) == "1.2")
        #expect(Novidade.ler(Data(#"{"tag_name":"v1.2","prerelease":true}"#.utf8)) == nil && Novidade.ler(Data("{}".utf8)) == nil)
    }

    @Test func temaPorEspacoEDiaENoite() throws {
        let nome = "visuais-" + UUID().uuidString, d = UserDefaults(suiteName: nome)!
        defer { d.removePersistentDomain(forName: nome) }
        func tema(_ n: String) -> Visual { Visual(Tema.prontos.first { $0.nome == n }!) }
        let s = tempStore(), v = Visuais(d, store: s) {}
        let casa = s.active.id, work = s.addSpace(name: "Work").id
        tema("Rosa").usar(d); v.conferir(escuro: false)

        s.selectSpace(work); v.conferir(escuro: false)
        #expect(Visual(d) == tema("Rosa"))            // sem tema próprio, igual aos outros
        v.escolher(tema("Floresta"), espaco: work); v.conferir(escuro: false)
        #expect(Visual(d) == tema("Floresta") && v.dono == .espaco(work))
        d.set("#123456", forKey: "corFundo")          // mudou nos Ajustes com este espaço aberto: fica com ele
        s.selectSpace(casa); v.conferir(escuro: false)
        #expect(Visual(d) == tema("Rosa"))
        s.selectSpace(work); v.conferir(escuro: false)
        #expect(Visual(d).cor == "#123456" && Visual(d).tema == nil)

        // De dia e de noite só mandam em quem não tem tema próprio.
        d.set(true, forKey: "diaENoite"); v.conferir(escuro: true)
        #expect(Visual(d).cor == "#123456")
        s.selectSpace(casa); v.conferir(escuro: true); #expect(Visual(d) == tema("Grafite"))
        v.conferir(escuro: false); #expect(Visual(d) == tema("Névoa"))
        v.escolher(Tema.prontos.first { $0.nome == "Areia" }!, para: .dia); #expect(Visual(d) == tema("Areia"))
        d.set(false, forKey: "diaENoite"); v.conferir(escuro: false); #expect(Visual(d) == tema("Rosa"))

        // Tirou o tema do espaço que está aberto: volta ao de todos e não reaparece.
        s.selectSpace(work); v.conferir(escuro: false)
        v.escolher(nil, espaco: work); v.conferir(escuro: false)
        #expect(Visual(d) == tema("Rosa") && s.active.visual == nil)

        // O tema viaja na biblioteca; uma de antes abre sem ele.
        s.setVisual(casa, tema("Café"))
        let volta = try Store.decoder.decode(Library.self, from: Store.encoder.encode(s.library))
        #expect(volta.spaces[0].visual == tema("Café") && volta.spaces[1].visual == nil)
    }

    @Test func favoritosDoChrome() throws {
        let j = #"""
        {"roots":{"bookmark_bar":{"type":"folder","name":"Barra","children":[
          {"type":"url","name":"Uol","url":"https://uol.com.br/"},{"type":"url","name":"Script","url":"javascript:alert(1)"},
          {"type":"folder","name":"Trabalho","children":[{"type":"url","name":"","url":"https://github.com"},{"type":"folder","name":"Dentro","children":[{"type":"url","name":"Figma","url":"https://figma.com"}]}]},
          {"type":"folder","name":"Vazia","children":[]}]},
         "other":{"type":"folder","name":"Outros favoritos","children":[{"type":"url","name":"Outro","url":"https://outro.com"}]},
         "synced":{"type":"folder","name":"Celular","children":[]}},"version":1}
        """#
        let l = try #require(OutroNavegador.chrome.ler(Data(j.utf8)))
        #expect(l.count == 1 && l[0].links.map(\.title) == ["Uol", "https://github.com", "Figma", "Outro"])
        let s = tempStore()
        s.save(title: "Já tenho", url: "https://figma.com")
        #expect(s.trazer(l) == 3)
        let e = try #require(s.library.spaces.last)
        #expect(e.name == "Chrome" && e.folders.map(\.name) == ["Trabalho", "Outros favoritos"] && e.links.first { $0.title == "Outro" }?.folderID == e.folders[1].id)
        #expect(s.trazer(OutroNavegador.chrome.ler(Data(j.utf8))!) == 0 && s.library.spaces.count == 2)   // de novo: nada se repete
        #expect(OutroNavegador.chrome.ler(Data("x".utf8)) == nil)
    }

    @Test func favoritosDoArc() throws {
        func tab(_ id: String, _ t: String, _ u: String) -> String { #"{"id":"\#(id)","childrenIds":[],"title":null,"data":{"tab":{"savedURL":"\#(u)","savedTitle":"\#(t)"}}}"# }
        let j = #"""
        {"sidebar":{"containers":[{"global":{}},{
          "spaces":["S1",{"id":"S1","title":"Casa","containerIDs":["unpinned","U1","pinned","P1"],"customInfo":{"iconType":{"emoji_v2":"🏠"}}},"S2",{"id":"S2","title":"Vazio","containerIDs":["pinned","P2"]}],
          "topAppsContainerIDs":[{"default":true},"T1"],
          "items":["P1",{"id":"P1","childrenIds":["F","A"],"data":{"itemContainer":{}}},"U1",{"id":"U1","childrenIds":["X"],"data":{"itemContainer":{}}},
            "T1",{"id":"T1","childrenIds":["G"],"data":{"itemContainer":{}}},"F",{"id":"F","title":"Pasta","childrenIds":["B","V"],"data":{"list":{}}},
            "V",{"id":"V","childrenIds":["C"],"data":{"splitView":{}}},
            "A",\#(tab("A", "Ana", "https://a.com")),"B",\#(tab("B", "Bia", "https://b.com")),"C",\#(tab("C", "Cida", "https://c.com")),"G",\#(tab("G", "Gmail", "https://mail.google.com")),"X",\#(tab("X", "Solta", "https://x.com"))]}]}}
        """#
        let l = try #require(OutroNavegador.arc.ler(Data(j.utf8)))
        #expect(l.map(\.name) == ["Casa", "Vazio"] && l[0].symbol == "🏠")
        #expect(Set(l[0].links.map(\.title)) == ["Ana", "Bia", "Cida", "Gmail"] && l[0].links.filter(\.pinned).map(\.title) == ["Gmail"])
        let s = tempStore()
        #expect(s.trazer(l) == 4 && s.library.spaces.count == 2 && s.pinned.map(\.title) == ["Gmail"])
        let p = try #require(s.library.spaces[1].folders.first)
        #expect(s.library.spaces[1].links.filter { $0.folderID == p.id }.map(\.title) == ["Bia", "Cida"])
    }

    @Test func achaOsArquivos() throws {
        let r = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        #expect(OutroNavegador.allCases.allSatisfy { $0.arquivos(r).isEmpty })
        for p in ["Google/Chrome/Default/Bookmarks", "Google/Chrome/Profile 2/Bookmarks", "Google/Chrome/System Profile/Bookmarks", "Arc/StorableSidebar.json"] {
            let u = r.appendingPathComponent(p)
            try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try Data().write(to: u)
        }
        #expect(OutroNavegador.chrome.arquivos(r).count == 2 && OutroNavegador.arc.arquivos(r).count == 1)
    }
}

extension NovasTests {
    /// A faixa branca dos Ajustes vinha da barra de rolagem comum do Mac.
    @Test func rolagemDosAjustesEFina() async throws {
        let v = NSHostingView(rootView: ScrollView { Color.red.frame(width: 100, height: 2000).background(RolagemFina()) }.frame(width: 200, height: 200))
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 200), styleMask: [], backing: .buffered, defer: true)
        w.isReleasedWhenClosed = false; w.contentView = v; v.layoutSubtreeIfNeeded()
        func achar(_ v: NSView) -> NSScrollView? { v as? NSScrollView ?? v.subviews.lazy.compactMap(achar).first }
        let s = try #require(achar(v))
        s.scrollerStyle = .legacy
        v.rootView = v.rootView; v.layoutSubtreeIfNeeded()
        w.contentView = NSView(); w.contentView = v
        try await Task.sleep(for: .milliseconds(200))
        #expect(s.scrollerStyle == .overlay)
    }
}

extension NovasTests {
    /// De fábrica a barra some enquanto a janela anda; quem desligou continua com ela desligada.
    @Test func someAoMoverDeFabrica() {
        let d = UserDefaults.standard
        d.removeObject(forKey: "sumirAoMover"); defer { d.removeObject(forKey: "sumirAoMover") }
        #expect(Prefs.sumirAoMover)
        d.set(false, forKey: "sumirAoMover")
        #expect(!Prefs.sumirAoMover)
    }
}
