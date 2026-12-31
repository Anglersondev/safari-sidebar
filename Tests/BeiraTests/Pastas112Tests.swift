import Foundation
import Testing
@testable import Beira

@MainActor
struct Pastas112Tests {
    @Test func listaNaoAbrePainel() {
        let barra = FavoritosAoLado.shared
        #expect(!barra.abreSubpainel(aberta: false))
        #expect(!barra.abreSubpainel(aberta: true))
        #expect(barra.filho.abreSubpainel(aberta: false))
        #expect(!barra.filho.abreSubpainel(aberta: true))
        #expect(FavoritosComo.modosDoEspaco.filter(\.abreAoLado) == [.lado])
        #expect(FavoritosComo.modosDoEspaco.filter(\.permiteRolagem) == [.icones, .lista])
    }

    @Test func escolhasIndependentes() {
        let antes = (Prefs.favoritosComo, Prefs.espacoComo, Prefs.espacoCompacto, Prefs.favoritosCompactos)
        defer { (Prefs.favoritosComo, Prefs.espacoComo, Prefs.espacoCompacto, Prefs.favoritosCompactos) = antes }
        Prefs.favoritosComo = .lista; Prefs.espacoComo = .lado
        Prefs.espacoCompacto = false; Prefs.favoritosCompactos = true
        #expect(Prefs.favoritosComo == .lista && Prefs.espacoComo == .lado)
        Prefs.espacoComo = .icones
        #expect(Prefs.favoritosCompactos && !Prefs.espacoCompacto)
        #expect(Prefs.favoritosComo == .lista)
    }

    @Test func duasListasCurtasReservamAbas() {
        for h in [460.0, 620, 850, 1400] {
            for campo in [true, false] {
                let limite = AlturaDasSecoes.limite(altura: h, duas: true, endereco: campo)
                #expect(limite >= 44 && limite <= 330)
                #expect(h - limite * 2 - (campo ? 50 : 0) >= 320)
                #expect(limite <= AlturaDasSecoes.limite(altura: h, duas: false, endereco: campo))
            }
        }
    }

    @Test func mesmaRaizParaListaIconesEPainel() throws {
        let pasta = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let s = Store(directory: pasta)
        let pai = s.addFolder(name: "Project")
        let filha = s.addFolder(name: "Research", parent: pai.id)
        s.save(title: "Inside", url: "https://in.example", folder: filha.id)
        let solto = try #require(s.save(title: "Home", url: "https://home.example"))
        s.favoritar(title: "Pin", url: "https://pin.example")
        let apagado = try #require(s.save(title: "Removed", url: "https://deleted.example"))
        s.trash(apagado.id)
        #expect(s.itensDoEspaco.map(\.id) == [ItemDePasta.pasta(.minha(pai.id)).id, ItemDePasta.link(solto).id])
        #expect(s.itens(.minha(filha.id)).first?.link?.title == "Inside")
        let outro = s.addSpace(name: "Other")
        s.selectSpace(outro.id)
        #expect(s.itensDoEspaco.isEmpty)
    }

    @Test func ocultarFechadasPreservaHistorico() {
        let estado = AppState()
        let antes = (Prefs.historicoNovaAba, Prefs.mostrarFechadas)
        defer { (Prefs.historicoNovaAba, Prefs.mostrarFechadas) = antes }
        #expect(!estado.exibeFechadas(true))
        estado.fechadas.lembrar("Example", "https://example.org")
        Prefs.historicoNovaAba = true; Prefs.mostrarFechadas = false
        #expect(!estado.exibeFechadas(Prefs.mostrarFechadas))
        #expect(Prefs.historicoNovaAba && estado.fechadas.count == 1)
        Prefs.historicoNovaAba = false; Prefs.mostrarFechadas = true
        #expect(estado.exibeFechadas(Prefs.mostrarFechadas))
        #expect(estado.fechadas.first?.titulo == "Example")
    }

    @Test func corDoConteudoIndependeDaVisualizacao() {
        let antes = Prefs.corDoConteudo, modo = Prefs.espacoComo
        defer { Prefs.corDoConteudo = antes }
        for opcao in CorDoConteudo.allCases {
            Prefs.corDoConteudo = opcao
            #expect(Prefs.corDoConteudo == opcao && Prefs.espacoComo == modo)
        }
    }

    @Test func duasCoresNaMesmaPasta() throws {
        let s = Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let ref = PastaRef.minha(s.addFolder(name: "Parent").id)
        s.enfeitar(ref) { $0.cor = "#57C785"; $0.fundo = "#5E8BFF" }
        s.enfeitar(ref) { $0.aberta = false; $0.simbolo = "book" }
        let v = try #require(s.pasta(ref))
        #expect(v.cor == "#57C785" && v.fundoDosSites(.pasta, corPadrao: "") == "#5E8BFF")
        let copia = try JSONDecoder().decode(Library.self, from: JSONEncoder().encode(s.library))
        #expect(copia.spaces.first?.folders.first?.backgroundHex == "#5E8BFF")
        s.enfeitar(ref) { $0.fundo = "" }
        #expect(s.pasta(ref)?.fundoDosSites(.fundo, corPadrao: "") == nil)
        s.enfeitar(ref) { $0.fundo = nil }
        #expect(s.pasta(ref)?.fundoDosSites(.fundo, corPadrao: "") == "#57C785")
        #expect(s.pasta(ref)?.estilo(.icones) == .icones)
    }

    @Test func bibliotecaAntigaECorNoSafari() throws {
        let antiga = try JSONDecoder().decode(Enfeite.self, from: Data(##"{"cor":"#5E8BFF"}"##.utf8))
        #expect(antiga.fundo == nil)
        let base = Library()
        var alterada = base, origem = Copia(biblioteca: base)
        alterada.pastasDoSafari = ["test": Enfeite(fundo: "#57C785")]
        let mudou = origem.carimbar(alterada)
        #expect(mudou)
        let recebida = Copia(biblioteca: base).juntar([origem.paraFora])
        #expect(recebida.biblioteca.pastasDoSafari?["test"]?.fundo == "#57C785")
    }

    @Test func redefinirLimpaAsNovasOpcoes() throws {
        let nome = "pastas-testes-" + UUID().uuidString
        let d = try #require(UserDefaults(suiteName: nome))
        defer { d.removePersistentDomain(forName: nome) }
        let chaves = ["mostrarFechadas", "espacoComo", "espacoCompacto", "favoritosCompactos", "corDoConteudo"]
        for chave in chaves { d.set("x", forKey: chave) }
        Padrao.limpar(d)
        #expect(chaves.allSatisfy { d.object(forKey: $0) == nil })
    }
}
