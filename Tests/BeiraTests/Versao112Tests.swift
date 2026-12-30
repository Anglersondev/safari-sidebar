import Foundation
import SQLite3
import Testing
@testable import Beira

@MainActor
struct Versao112Tests {
    init() { setenv("BEIRA_DATA_DIR", NSTemporaryDirectory() + "beira-testes", 1) }

    private func temporario() -> Store {
        Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }

    @Test func historiaSemRede() throws {
        let antes = (Prefs.sugestoes, Prefs.historicoNovaAba, Prefs.buscador)
        defer { (Prefs.sugestoes, Prefs.historicoNovaAba, Prefs.buscador) = antes }
        Prefs.sugestoes = false; Prefs.historicoNovaAba = true; Prefs.buscador = .bing
        let m = CommandModel(); m.novaAba = true
        let v = try #require(Visita("Clima do tempo", "https://www.clima.example/tempo"))
        m.visitas = [v, v]
        #expect(m.items.count == 1)
        m.query = "clim"
        #expect(m.fantasma == "a.example" && m.buscador == .bing)
        #expect(m.completar() && m.query == "clima.example")
        m.alternarHistorico()
        #expect(!Prefs.historicoNovaAba && m.visitas.isEmpty && m.buscador == .google)
        m.tabs = [LiveTab(browser: .safari, window: 1, index: 2, title: "Clima", url: "https://clima.example", active: false)]
        m.visitas = [v]
        m.query = "clima do te"
        m.receber(.init(q: m.query, lista: ["clima do tempo", "clima do tempo hoje"]))
        #expect(m.fantasma == "mpo" && m.items.count == 3)
        for item in m.items {
            switch item {
            case .web, .sugestao: break
            default: Issue.record("Resultado local com histórico desligado")
            }
        }
        m.query = "outra"
        #expect(m.sugestoes.isEmpty)
        m.query = ""
        #expect(m.items.isEmpty)
        m.novaAba = false
        #expect(m.buscador == .bing && !m.items.isEmpty)
    }

    @Test func apenasSessao() {
        let antes = Prefs.historicoNovaAba
        defer { Prefs.historicoNovaAba = antes }
        let h = HistoricoDaBusca()
        Prefs.historicoNovaAba = true
        for i in 0...55 { h.guardar(Visita("Página \(i)", "https://test.example/\(i)")) }
        h.guardar(Visita("De novo", "https://test.example/55"))
        #expect(h.recentes.count == 50 && h.recentes.first?.titulo == "De novo")
        Prefs.historicoNovaAba = false
        h.guardar(Visita("Oculto", "https://test.example/99"))
        #expect(h.recentes.first?.titulo == "De novo")
        h.limpar()
        #expect(h.recentes.isEmpty)
        #expect(Visita("", "file:///local") == nil && Visita("", "https://a:b@test.example") == nil)
    }

    @Test func historicoDoSafariSomenteLeitura() throws {
        let s = temporario()
        defer { try? FileManager.default.removeItem(at: s.directory) }
        let arquivo = s.directory.appendingPathComponent("History.db")
        #expect(HistoricoDaBusca.ler(arquivo) == nil && !FileManager.default.fileExists(atPath: arquivo.path))
        var db: OpaquePointer?
        try #require(sqlite3_open(arquivo.path, &db) == SQLITE_OK)
        let sql = """
        CREATE TABLE history_items (id INTEGER PRIMARY KEY, url TEXT);
        CREATE TABLE history_visits (history_item INTEGER, title TEXT, visit_time REAL);
        INSERT INTO history_items VALUES (1,'https://example.org/a'),(2,'file:///tmp/x'),(3,'https://test.example/');
        INSERT INTO history_visits VALUES (1,'Anterior',1),(1,'Atual',4),(2,'Arquivo',3),(3,NULL,2);
        """
        try #require(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
        sqlite3_close(db)
        let dados = try Data(contentsOf: arquivo)
        let l = try #require(HistoricoDaBusca.ler(arquivo))
        #expect(l.map(\.titulo) == ["Atual", "test.example"])
        #expect(try Data(contentsOf: arquivo) == dados)
    }

    @Test func localizacaoDoGoogle() throws {
        let url = Buscador.google.sugestoes("clima do te", idioma: "pt-BR", regiao: "BR")
        let q = try #require(URLComponents(string: url)?.queryItems)
        #expect(q.contains(URLQueryItem(name: "hl", value: "pt-BR")))
        #expect(q.contains(URLQueryItem(name: "gl", value: "BR")))
        #expect(q.last?.value == "clima do te")
    }

    @Test func salvarDeNovo() throws {
        let s = temporario(), fm = FileManager.default
        defer { try? fm.removeItem(at: s.directory) }
        let arq = s.directory.appendingPathComponent("library.json")
        try fm.createDirectory(at: arq, withIntermediateDirectories: false)
        s.save(title: "Seguro", url: "https://test.example")
        #expect(!s.saveNow() && s.erroAoSalvar != nil)
        try fm.removeItem(at: arq)
        #expect(s.saveNow() && s.erroAoSalvar == nil)
        #expect(Store(directory: s.directory).active.links.first?.title == "Seguro")
    }

    @Test func restaurarNuvemEDesfazer() throws {
        let s = temporario(), outro = temporario()
        defer { for t in [s, outro] { try? FileManager.default.removeItem(at: t.directory) } }
        s.park(title: "Local", url: "https://local.example", scrollY: 18)
        outro.save(title: "Remoto", url: "https://remoto.example")
        let pasta = outro.directory.appendingPathComponent("Backups")
        let u = try #require(Store.backup(Copia(biblioteca: outro.library).paraFora.biblioteca, em: pasta))
        try s.restaurar(u)
        #expect(s.active.links.first?.title == "Remoto" && s.active.parked?.first?.scrollY == 18)
        try s.desfazerRestauracao()
        #expect(s.active.links.isEmpty && s.active.parked?.first?.title == "Local" && !s.podeDesfazer)
    }

    @Test func copiaImpossivelNaoConfirmaSucesso() async throws {
        let antes = Prefs.nuvem; Prefs.nuvem = true; defer { Prefs.nuvem = antes }
        let s = temporario(), fm = FileManager.default
        defer { try? fm.removeItem(at: s.directory) }
        s.save(title: "Local", url: "https://local.example")
        let n = Nuvem(store: s, raiz: s.directory)
        let pasta = n.pastaDeBackups
        try fm.createDirectory(at: pasta.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("bloqueio".utf8).write(to: pasta)
        await n.sincronizar()
        #expect(n.estado == .falhou)
        try fm.removeItem(at: pasta)
        await n.sincronizar()
        #expect(n.estado == .salvo)
        let u = try #require(Store.backups(em: pasta).first)
        try fm.removeItem(at: u)
        await n.sincronizar()
        #expect(fm.fileExists(atPath: u.path))
    }

    @Test func fecharSeletivo() {
        func aba(_ i: Int, _ w: Int, _ id: Int) -> LiveTab {
            LiveTab(browser: .safari, window: 1, index: i, title: "X", url: "https://test.example", active: false, janelaID: w, abaID: id)
        }
        let a = aba(1, 81, 10), b = aba(2, 81, 11)
        #expect(MemoriaLeve.ChaveAba(a) != MemoriaLeve.ChaveAba(b))
        #expect(!a.mesmaPosicao(aba(1, 82, 10)) && !a.mesmaPosicao(aba(1, 81, 11)))
        #expect(!BrowserBridge.confirmou(a, antes: [a,b], depois: [a,b]))
        #expect(!BrowserBridge.confirmou(a, antes: [a,b], depois: [a]))
        #expect(BrowserBridge.confirmou(a, antes: [a,b], depois: [aba(1, 81, 11)]))
    }

    @Test func ajustesLocalizaveis() {
        #expect(ResultadosDaBusca.achar(T("Histórico do Safari")).first?.aba == .geral)
        #expect(ResultadosDaBusca.achar(T("Procurar versão nova")).first?.aba == .sobre)
        let modelo = AjustesModelo()
        modelo.busca = "iCloud"
        modelo.abrir(.geral, alvo: "iCloud")
        #expect(modelo.alvo == "iCloud" && modelo.busca.isEmpty)
        modelo.abrir(.sobre)
        #expect(modelo.alvo == nil)
        let antes = Prefs.historicoNovaAba
        defer { Prefs.historicoNovaAba = antes }
        Prefs.historicoNovaAba = false
        modelo.abrirResultado(.geral, titulo: T("Histórico do Safari"))
        #expect(modelo.alvo == T("Mostrar histórico na Nova aba"))
    }
}
