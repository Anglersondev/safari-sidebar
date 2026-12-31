import SwiftUI
import SQLite3

/// Estes dados só existem em memória e não entram na biblioteca, no iCloud nem nas exportações.
struct Visita: Equatable, Sendable {
    let titulo: String
    let url: String
    let texto: String
    var chave: String { url.urlKey }

    init?(_ titulo: String, _ url: String, pesquisa: String? = nil) {
        guard let u = URL(string: url), ["http", "https"].contains(u.scheme?.lowercased() ?? ""),
              let host = u.host, !host.isEmpty, u.user == nil, u.password == nil else { return nil }
        self.titulo = titulo.isEmpty ? host : titulo
        self.url = url
        self.texto = pesquisa ?? (host.hasPrefix("www.") ? String(host.dropFirst(4)) : host)
    }

    func contem(_ consulta: String) -> Bool {
        consulta.isEmpty || titulo.localizedStandardContains(consulta) || url.localizedStandardContains(consulta)
    }
}

@MainActor
final class HistoricoDaBusca: ObservableObject {
    static let shared = HistoricoDaBusca()
    @Published private(set) var recentes: [Visita] = []
    @Published private(set) var falhou = false
    @Published private(set) var arquivo = UserDefaults.standard.data(forKey: "arquivoHistoricoSafari") {
        didSet { UserDefaults.standard.set(arquivo, forKey: "arquivoHistoricoSafari") }
    }

    func guardar(_ visita: Visita?) {
        guard Prefs.historicoNovaAba, let visita else { return }
        recentes.removeAll { $0.chave == visita.chave }
        recentes.insert(visita, at: 0)
        if recentes.count > 50 { recentes.removeLast() }
    }

    func limpar() { recentes = [] }

    func conectar() {
        let p = NSOpenPanel()
        p.directoryURL = FavoritosDoSafari.pasta
        p.message = T("Histórico do Safari") + " · History.db"
        p.prompt = T("Usar")
        p.canChooseDirectories = false
        p.allowsMultipleSelection = false
        guard p.runModal() == .OK, let url = p.url else { return }
        guard url.lastPathComponent == "History.db",
              let dados = try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                                               includingResourceValuesForKeys: nil, relativeTo: nil) else { falhou = true; return }
        arquivo = dados
        Task { _ = await visitas() }
    }

    func desconectar() { arquivo = nil; falhou = false }

    func visitas() async -> [Visita] {
        guard Prefs.historicoNovaAba, let dados = arquivo else { return [] }
        let resultado = await Task.detached(priority: .utility) { () -> [Visita]? in
            var antiga = false
            guard let u = try? URL(resolvingBookmarkData: dados, options: [.withSecurityScope, .withoutUI],
                                   relativeTo: nil, bookmarkDataIsStale: &antiga) else { return nil }
            let acesso = u.startAccessingSecurityScopedResource()
            defer { if acesso { u.stopAccessingSecurityScopedResource() } }
            return Self.ler(u)
        }.value
        guard !Task.isCancelled, Prefs.historicoNovaAba, arquivo == dados else { return [] }
        falhou = resultado == nil
        return resultado ?? []
    }

    /// Consulta limitada, sem criar um arquivo ausente nem copiar o banco para outro lugar.
    nonisolated static func ler(_ url: URL) -> [Visita]? {
        var db: OpaquePointer?, stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt); sqlite3_close(db) }
        let sql = """
            SELECT i.url, v.title FROM history_visits v JOIN history_items i ON i.id = v.history_item
            ORDER BY v.visit_time DESC LIMIT 500
            """
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
              sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        var visitas: [Visita] = [], vistas = Set<String>()
        while true {
            switch sqlite3_step(stmt) {
            case SQLITE_ROW:
                guard let valor = sqlite3_column_text(stmt, 0) else { continue }
                let nome = sqlite3_column_text(stmt, 1).map { String(cString: $0) } ?? ""
                if let visita = Visita(nome, String(cString: valor)), vistas.insert(visita.chave).inserted { visitas.append(visita) }
            case SQLITE_DONE: return visitas
            default: return nil
            }
        }
    }
}

struct AjustesDoHistorico: View {
    @AppStorage("mostrarFechadas") private var mostrarFechadas = true
    @AppStorage("historicoNovaAba") private var ligado = true
    @AppStorage("novaAba") private var modo = NovaAba.safari
    @ObservedObject private var historico = HistoricoDaBusca.shared
    var body: some View {
        Linha("clock", T("Mostrar histórico na Nova aba"), T("Desligado, só o Google sugere. O navegador continua no modo normal."), direita: {
            HStack {
                if !historico.recentes.isEmpty { Button(T("Limpar a lista")) { historico.limpar() } }
                Pilula(nome: T("Mostrar histórico na Nova aba"), ligado: $ligado)
            }
        })
        Separador()
        Linha("clock.arrow.circlepath", T("Mostrar abas fechadas"), T("Reabrir aba fechada") + " · " + T("Nova aba"), direita: {
            Pilula(nome: T("Mostrar abas fechadas"), ligado: $mostrarFechadas)
        })
        if ligado && modo == .busca {
            Separador()
            Linha("safari", T("Histórico do Safari"), historico.falhou ? T("Arquivo não reconhecido") + " · History.db" : "History.db", direita: {
                Button(historico.arquivo == nil ? T("Conectar") : T("Desconectar")) {
                    if historico.arquivo == nil { historico.conectar() } else { historico.desconectar() }
                }
            })
        }
    }
}
