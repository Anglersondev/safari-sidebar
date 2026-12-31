import Foundation
import Testing
@testable import Beira

@MainActor
struct EspacoNaFaixaTests {
    init() { setenv("BEIRA_DATA_DIR", NSTemporaryDirectory() + "beira-testes", 1) }

    private func aba(_ n: Int, _ url: String, ativa: Bool = false) -> LiveTab {
        LiveTab(browser: .safari, window: 1, index: n, title: "Test", url: url, active: ativa)
    }

    @Test func encontrarFaixaPorNomeOuAcao() {
        let titulo = T("Espaço na barra recolhida")
        for q in ["Work", "maleta", "malinha", "ocultar", "esconder pastinhas", "HIDE BRIEFCASE",
                  "hide folders", "💼", "Meu projeto", "ícones", T("Ocultar")] {
            let resultados = ResultadosDaBusca.achar(q, espacos: ["Meu projeto"])
            #expect(resultados.filter { $0.aba == .barra && $0.titulo == titulo }.count == 1, "\(q)")
        }
        #expect(!ResultadosDaBusca.achar("unrelated query").contains { $0.titulo == titulo })
    }

    @Test func irAoControleDaFaixa() {
        let anterior = (Prefs.placement, Prefs.autoEsconder)
        defer { Prefs.placement = anterior.0; Prefs.autoEsconder = anterior.1 }
        let modelo = AjustesModelo(), titulo = T("Espaço na barra recolhida")
        Prefs.placement = .attached; Prefs.autoEsconder = true
        modelo.abrirResultado(.barra, titulo: titulo)
        #expect(modelo.alvo == titulo)
        Prefs.autoEsconder = false
        modelo.abrirResultado(.barra, titulo: titulo)
        #expect(modelo.alvo == T("Como a barra fica"))
        Prefs.placement = .screenEdge
        modelo.abrirResultado(.barra, titulo: titulo)
        #expect(modelo.alvo == T("Posição"))
    }

    @Test func ocultarERestaurarEspacoComPastaESitesSoltos() {
        let pasta = Folder(name: "Design")
        let links = [Link(title: "Docs", url: "https://docs.example", folderID: pasta.id),
                     Link(title: "Mail", url: "https://mail.example")]
        let work = Space(name: "Work", folders: [pasta], links: links)
        let antes = Prefs.espacoNaFaixa
        defer { Prefs.espacoNaFaixa = antes }
        let abas = [aba(1, links[0].url, ativa: true), aba(2, links[1].url)]
        for (modo, esperado) in [(EspacoNaFaixa.pastas, [work.id, pasta.id]), (.oculto, []), (.icone, [work.id])] {
            Prefs.espacoNaFaixa = modo
            let itens = AtalhoDoEspaco.itens(work, abas: abas, modo: Prefs.espacoNaFaixa, abrir: .aberta)
            #expect(itens.map(\.id) == esperado)
            #expect(itens.filter(\.ativo).count == (modo == .oculto ? 0 : 1))
            #expect(work.links == links)
        }
    }

    @Test func gruposEAtalhos() {
        let pasta = Folder(name: "Projects", order: 2)
        let sub = Folder(name: "2026", parentID: pasta.id)
        let outra = Folder(name: "News", order: 1)
        let site = Link(title: "Notes", url: "https://example.org", folderID: sub.id)
        var espaco = Space(name: "Work", folders: [pasta, sub, outra], links: [site])
        let abas = [aba(1, site.url), aba(2, site.url + "/", ativa: true)]
        func itens(_ modo: EspacoNaFaixa, _ abrir: AbrirFavorito = .aberta) -> [AtalhoDoEspaco] {
            AtalhoDoEspaco.itens(espaco, abas: abas, modo: modo, abrir: abrir)
        }
        #expect(itens(.oculto).isEmpty)
        #expect(itens(.icone).map(\.id) == [espaco.id])
        #expect(itens(.icone).first?.ativo == true)
        #expect(itens(.pastas).map(\.id) == [outra.id, pasta.id])
        #expect(itens(.pastas).filter(\.ativo).map(\.id) == [pasta.id])
        #expect(itens(.pastas, .nova).allSatisfy { !$0.ativo && !$0.aberto })
        espaco.links[0].folderID = nil
        #expect(itens(.pastas).first?.id == espaco.id)
        espaco.links[0].deletedAt = Date()
        #expect(itens(.pastas).count == 2)
        #expect(itens(.icone).first?.aberto == false)
    }

    @Test func abrirNoEspacoIndependeDosFavoritos() {
        let antes = (Prefs.abrirFavorito, Prefs.abrirSiteEspaco)
        defer { Prefs.abrirFavorito = antes.0; Prefs.abrirSiteEspaco = antes.1 }
        var link = Link(title: "Notes", url: "https://example.org")
        for modo in AbrirFavorito.allCases {
            Prefs.abrirSiteEspaco = modo
            Prefs.abrirFavorito = .atual
            link.pinned = false
            #expect(AbrirFavorito.destino(link) == modo)
            #expect(AbrirFavorito.destino(link, comando: true) == .nova)
            link.pinned = true
            #expect(AbrirFavorito.destino(link) == .atual)
        }
    }

    @Test func novaAbaFicaNaListaESuspendeSeparadamente() throws {
        let estado = AppState.shared, store = estado.store
        let antes = (store.library, estado.liveTabs, Prefs.abrirSiteEspaco, Prefs.mostrarEspaco, Prefs.mostrarFavoritos)
        defer {
            store.library = antes.0; estado.liveTabs = antes.1; Prefs.abrirSiteEspaco = antes.2
            Prefs.mostrarEspaco = antes.3; Prefs.mostrarFavoritos = antes.4
        }
        store.library = Library()
        Prefs.mostrarFavoritos = true; Prefs.mostrarEspaco = true
        let pasta = store.addFolder(name: "Work")
        let url = "https://example.org/work"
        let salvo = try #require(store.save(title: "Notes", url: url, folder: pasta.id))
        store.favoritar(title: "Pin", url: "https://pin.example")
        estado.liveTabs = [aba(1, url), aba(2, "https://pin.example"), aba(3, "https://other.example"), aba(4, url, ativa: true)]
        for modo in [AbrirFavorito.aberta, .atual] {
            Prefs.abrirSiteEspaco = modo
            #expect(estado.unsavedTabs.map(\.index) == [3])
            #expect(estado.abaParaSuspender(salvo)?.index == 4)
        }
        Prefs.mostrarEspaco = false
        #expect(estado.unsavedTabs.map(\.index) == [1, 3, 4])
        Prefs.mostrarEspaco = true
        Prefs.abrirSiteEspaco = .nova
        #expect(estado.unsavedTabs.map(\.index) == [1, 3, 4])
        #expect(estado.abaParaSuspender(salvo) == nil)
        store.park(title: "Live", url: url, scrollY: 300)
        #expect(store.parked.first?.scrollY == 300)
        #expect(store.links(in: pasta.id).first?.scrollY == nil)
        store.copiar(title: "Pin", url: "https://pin.example", folder: pasta.id)
        #expect(estado.unsavedTabs.map(\.index) == [1, 2, 3, 4])
        #expect(store.links(in: pasta.id).count == 2)
    }
}
