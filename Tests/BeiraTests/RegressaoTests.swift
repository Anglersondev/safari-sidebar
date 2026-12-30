import Foundation
import Testing
@testable import Beira

@MainActor
struct RegressaoTests {
    init() { setenv("BEIRA_DATA_DIR", NSTemporaryDirectory() + "beira-testes", 1) }

    private func temporario() -> Store {
        Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }

    @Test func apagarEspacoMantemSuspensasNesteMac() throws {
        let s = temporario()
        defer { try? FileManager.default.removeItem(at: s.directory) }
        s.park(title: "Antes", url: "https://a.example", scrollY: 15)
        let outro = s.addSpace(name: "B")
        s.selectSpace(outro.id)
        s.park(title: "Depois", url: "https://b.example", scrollY: 42, midia: 70)
        s.deleteSpace(outro.id)
        s.saveNow()
        let volta = Store(directory: s.directory)
        #expect(volta.parked.map(\.title) == ["Antes", "Depois"])
        #expect(volta.parked.last?.midia == 70)
        let arquivo = try #require(Store.backups(em: s.directory.appendingPathComponent("Backups")).first)
        let copia = try Store.decoder.decode(Library.self, from: Data(contentsOf: arquivo))
        #expect(copia.spaces.last?.parked?.first?.scrollY == 42)
    }

    @Test func parametrosEFragmentosDiferentesNaoSaoCopias() {
        for parte in ["?destino=/docs", "#/docs"] {
            let abas = ["", "/"].enumerated().map { i, fim in
                LiveTab(browser: .safari, window: 1, index: i + 1, title: "", url: "https://site.example/" + parte + fim, active: i == 0)
            }
            #expect(Repetidas.copias(abas).isEmpty)
        }
    }

    @Test func moverPastasEmDoisMacsNaoEscondeAsDuas() throws {
        let a = temporario(), b = temporario()
        defer { for s in [a, b] { try? FileManager.default.removeItem(at: s.directory) } }
        let x = a.addFolder(name: "X"), y = a.addFolder(name: "Y")
        let filhoX = a.addFolder(name: "X1", parent: x.id), filhoY = a.addFolder(name: "Y1", parent: y.id)
        b.library = a.library
        var ca = Copia(biblioteca: a.library), cb = ca
        a.moverPasta(x.id, noLugarDe: filhoY.id)
        b.moverPasta(y.id, noLugarDe: filhoX.id)
        ca.carimbar(a.library)
        cb.carimbar(b.library)
        let mescla = ca.juntar([cb])
        #expect(mescla.biblioteca == cb.juntar([ca]).biblioteca)
        let pastas = try #require(mescla.biblioteca.spaces.first?.folders)
        #expect(pastas.count == 4)
        #expect(pastas.filter { $0.parentID == nil }.count == 1)
        #expect(mescla.juntar([ca, cb]).biblioteca == mescla.biblioteca)
    }

    @Test func recuperacaoResisteAOutraAberturaImediata() throws {
        let s = temporario()
        defer { try? FileManager.default.removeItem(at: s.directory) }
        s.save(title: "A", url: "https://a.example")
        s.dailyBackup()
        try Data("incompleto".utf8).write(to: s.directory.appendingPathComponent("library.json"))
        #expect(Store(directory: s.directory).active.links.count == 1)
        #expect(Store(directory: s.directory).active.links.count == 1)
    }

    @Test func backupRemotoAntesDeApagar() throws {
        let s = temporario(), nuvem = s.directory.appendingPathComponent("Nuvem")
        defer { try? FileManager.default.removeItem(at: s.directory) }
        let id = try #require(s.save(title: "A", url: "https://a.example")?.id)
        s.update(id) { $0.lastOpenedAt = Date(); $0.scrollY = 900; $0.midia = 32 }
        s.park(title: "B", url: "https://b.example", scrollY: 25)
        s.copiaAntesDeApagar(nuvem: nuvem)
        let arq = try #require(Store.backups(em: nuvem).first)
        let copia = try Store.decoder.decode(Library.self, from: Data(contentsOf: arq))
        let link = try #require(copia.spaces.first?.links.first)
        #expect(link.lastOpenedAt == nil && link.scrollY == nil && link.midia == nil)
        #expect(copia.spaces.first?.parked == nil)
    }

    @Test func suspensaoManualEscolheUmaUnicaAba() {
        let estado = AppState()
        let link = Link(title: "A", url: "https://a.example")
        func aba(_ janela: Int, _ i: Int, _ ativa: Bool) -> LiveTab {
            LiveTab(browser: .safari, window: janela, index: i, title: "A", url: link.url, active: ativa)
        }
        let alvo = aba(1, 2, true)
        estado.liveTabs = [aba(1, 1, false), alvo, aba(2, 1, true)]
        #expect(estado.abaParaSuspender(link) == alvo)
    }

    @Test func suspensaoSemVerificacaoOuComRascunho() {
        let ml = MemoriaLeve()
        let t = LiveTab(browser: .safari, window: 1, index: 1, title: "A", url: "https://a.example", active: false)
        var perguntas = 0
        func permite(_ resultado: BrowserBridge.JSResult, manual: Bool, aceitar: Bool = false) -> Bool {
            ml.verificar(resultado, aba: t, modo: .susp, manual: manual) { _ in perguntas += 1; return aceitar } != nil
        }
        for caso in [BrowserBridge.JSResult.notAllowed, .ok("há algo escrito e não enviado|0|0|0|0")] {
            perguntas = 0
            #expect(!permite(caso, manual: false))
            #expect(perguntas == 0)
            #expect(!permite(caso, manual: true))
            #expect(permite(caso, manual: true, aceitar: true))
            #expect(perguntas == 2)
        }
        #expect(!permite(.moved, manual: true, aceitar: true))
        #expect(!permite(.ok(""), manual: false))
        #expect(permite(.ok("|10|0|0|0"), manual: false))
    }

    @Test func abaDosAjustesSaiDaBusca() {
        let modelo = AjustesModelo()
        modelo.busca = "cor"
        modelo.abrir(.memoria)
        #expect(modelo.busca.isEmpty && modelo.aba == .memoria)
        modelo.busca = "largura"
        modelo.abrir(.memoria)
        #expect(modelo.busca.isEmpty)
    }

    @Test func enderecosSemProtocoloNaoViramSugestoes() {
        for texto in ["site.example/conta?codigo=123", "localhost:3000/app", "192.168.0.1/status"] {
            #expect(!Sugestoes.pode(texto))
        }
        #expect(Sugestoes.pode("como usar node.js"))
    }

    @Test func importarSuspensasRenovaIdentificadores() throws {
        let s = temporario()
        defer { try? FileManager.default.removeItem(at: s.directory) }
        s.park(title: "Leitura", url: "https://a.example", scrollY: 5)
        let arquivo = s.directory.appendingPathComponent("exportacao.json")
        try s.exportJSON(to: arquivo)
        _ = try s.importFile(arquivo)
        let copia = try #require(s.library.spaces.last)
        s.deleteSpace(copia.id)
        #expect(Set(s.parked.map(\.id)).count == 2)
    }
}
