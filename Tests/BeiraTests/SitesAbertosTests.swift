import Foundation
import Testing
@testable import Beira

@MainActor
struct SitesAbertosTests {
    private let site = Link(title: "Notes", url: "https://example.org/Notes")

    private func aba(_ n: Int, ativa: Bool = false) -> LiveTab {
        LiveTab(browser: .safari, window: 1, index: n, title: site.title,
                url: "https://www.EXAMPLE.org/Notes/", active: ativa)
    }

    @Test func marcaEnquantoExistirUmaCopia() {
        let frente = aba(2, ativa: true)
        for abas in [[aba(1), frente], [frente, aba(1)]] {
            let abertas = SitesAbertos(abas)
            #expect(abertas[site] == frente)
        }
        #expect(SitesAbertos([aba(1)])[site] == aba(1))
        #expect(SitesAbertos([])[site] == nil)
    }

    @Test func enderecoInteiroENaoApenasDominio() {
        let abertas = SitesAbertos([aba(1)])
        var outro = site
        outro.url = "https://example.org/notes"
        #expect(abertas[outro] == nil)
        outro.url = site.url + "?page=2"
        #expect(abertas[outro] == nil)
        outro = site
        outro.deletedAt = Date()
        #expect(abertas[outro] == nil)
    }

    @Test func aparecerNaoMudaOsComandosDoAtalho() {
        for marca in MarcaDeSite.allCases {
            let abertas = SitesAbertos([aba(1)], marca: marca, hex: "#3DC98A")
            #expect(abertas[site] != nil)
            #expect(abertas.abaVinculada(abertas[site], favorito: false, modo: .nova) == nil)
            #expect(abertas.abaVinculada(abertas[site], favorito: false, modo: .aberta) == aba(1))
            #expect(abertas.abaVinculada(abertas[site], favorito: true, modo: .nova) == aba(1))
        }
    }

    @Test func buscaEPadrao() {
        #expect(SitesAbertos([]).marca == .traco)
        #expect(SitesAbertos([]).hex.isEmpty)
        #expect(Padrao.chaves.contains("marcaSiteAberto"))
        #expect(Padrao.chaves.contains("corSiteAberto"))
        for q in ["pontinho", "traço", "marker", T("Sem marca"), T("Sites abertos no espaço")] {
            let resultados = ResultadosDaBusca.achar(q)
            #expect(resultados.contains { $0.aba == .pastas && $0.titulo == T("Sites abertos no espaço") })
        }
    }
}
