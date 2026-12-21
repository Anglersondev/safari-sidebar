import AppKit
import SwiftUI

/// Um site ou uma pasta dos favoritos do Safari. Pasta tem `filhos`; site tem `url`.
struct ItemDoSafari: Codable, Equatable {
    var id: String
    var titulo: String
    var url: String?
    var filhos: [ItemDoSafari]?

    /// Como a biblioteca daqui se lembra dele. A de um site é a mesma do `link`.
    var chave: String { filhos == nil ? UUID(uuidString: id)?.uuidString ?? id : id }

    /// O mesmo tipo das abas salvas, para usar as mesmas linhas da barra.
    var link: Link? {
        url.map { Link(id: UUID(uuidString: id) ?? UUID(), title: titulo, url: $0, pinned: true, createdAt: .distantPast) }
    }
}

/// Os favoritos do próprio Safari, com as pastas dele, só para ler. O macOS protege esse arquivo: a pessoa
/// libera uma vez na janela de abrir. A liberação pode acabar quando o Mac reinicia, então fica guardada uma
/// cópia da última leitura, e a barra só pede de novo quando algo mudou no Safari.
@MainActor
final class FavoritosDoSafari: ObservableObject {
    static let shared = FavoritosDoSafari()
    static let pasta = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Safari", isDirectory: true)
    static let nome = "Bookmarks.plist"

    struct Copia: Codable { var em: Date; var itens: [ItemDoSafari] }

    @Published private(set) var itens: [ItemDoSafari] = [] { didSet { indexar() } }
    /// Mudou no Safari e o Mac não deixou ler.
    @Published private(set) var semAcesso = false
    private var porID: [String: ItemDoSafari] = [:]
    private var lidoEm: Date?
    private var lendo = false
    private var tentouEm = Date.distantPast
    private let copia = Store.shared.directory.appendingPathComponent("favoritos-safari.json")
    /// Trocado nos testes.
    var arquivo = FavoritosDoSafari.pasta.appendingPathComponent(FavoritosDoSafari.nome)

    private init() {
        guard Prefs.favoritosDoSafari, let d = try? Data(contentsOf: copia), let c = try? JSONDecoder().decode(Copia.self, from: d) else { return }
        itens = c.itens; lidoEm = c.em; indexar()
    }

    /// Só para as telas de exemplo (--snapshot).
    func exemplo(_ l: [ItemDoSafari]) { itens = l }

    func item(_ id: String) -> ItemDoSafari? { porID[id] }

    private func indexar() {
        var m: [String: ItemDoSafari] = [:]
        func entrar(_ l: [ItemDoSafari]) { for i in l { m[i.chave] = i; entrar(i.filhos ?? []) } }
        entrar(itens)
        porID = m
    }

    /// Chamado a cada leitura das abas: só olha a data do arquivo, que o Mac deixa ver sem permissão.
    func conferir() {
        guard Prefs.favoritosDoSafari, !lendo, Date().timeIntervalSince(tentouEm) > (semAcesso ? 10 : 2) else { return }
        tentouEm = Date()
        guard let m = Self.data(arquivo), m != lidoEm else { return }
        Task { await ler() }
    }

    private static func data(_ u: URL) -> Date? { (try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date }

    @discardableResult
    func ler() async -> Bool {
        lendo = true; defer { lendo = false }
        let u = arquivo, em = Self.data(u)
        let novos = await Task.detached(priority: .utility) { () -> [ItemDoSafari]? in
            autoreleasepool { (try? Data(contentsOf: u)).flatMap(Self.decifrar) }
        }.value
        guard let novos else { semAcesso = true; return false }
        if semAcesso { semAcesso = false }
        if novos != itens { withAnimation(Theme.spring) { itens = novos } }
        lidoEm = em
        if let d = try? JSONEncoder().encode(Copia(em: em ?? Date(), itens: novos)) {
            try? d.write(to: copia, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: copia.path)
        }
        return true
    }

    /// Primeiro o que está em Favoritos, na ordem do Safari; depois as outras pastas. Sem a Lista de Leitura.
    nonisolated static func decifrar(_ d: Data) -> [ItemDoSafari]? {
        guard let raiz = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Any],
              let grupos = raiz["Children"] as? [[String: Any]] else { return nil }
        var barra: [ItemDoSafari] = [], resto: [ItemDoSafari] = []
        for g in grupos {
            switch g["Title"] as? String {
            case "BookmarksBar": barra = filhos(g)
            case "BookmarksMenu": resto = filhos(g) + resto
            case "com.apple.ReadingList": continue
            default: if let i = item(g) { resto.append(i) }
            }
        }
        return barra + resto
    }

    private nonisolated static func filhos(_ g: [String: Any]) -> [ItemDoSafari] { (g["Children"] as? [[String: Any]] ?? []).compactMap(item) }

    private nonisolated static func item(_ g: [String: Any]) -> ItemDoSafari? {
        let id = (g["WebBookmarkUUID"] as? String).flatMap { g["URLString"] == nil || UUID(uuidString: $0) != nil ? $0 : nil } ?? UUID().uuidString
        switch g["WebBookmarkType"] as? String {
        case "WebBookmarkTypeLeaf":
            guard let u = g["URLString"] as? String, !u.isEmpty, !u.hasPrefix("javascript:") else { return nil }
            let t = (g["URIDictionary"] as? [String: Any])?["title"] as? String ?? ""
            return ItemDoSafari(id: id, titulo: t.isEmpty ? URL(string: u)?.host ?? u : t, url: u)
        case "WebBookmarkTypeList":
            return ItemDoSafari(id: id, titulo: g["Title"] as? String ?? "", filhos: filhos(g))
        default: return nil   // atalhos internos, como o do histórico
        }
    }

    // MARK: Ligar e desligar

    /// Abre a janela do Mac já na pasta do Safari. Escolher ali é o que libera a leitura.
    func conectar() {
        let p = NSOpenPanel()
        p.directoryURL = Self.pasta
        p.canChooseFiles = true; p.canChooseDirectories = true; p.allowsMultipleSelection = false
        p.allowedContentTypes = [.propertyList]
        p.prompt = T("Usar")
        p.message = T("É aqui que o Safari guarda os favoritos. Clique em “%1” e o {app} lê só a lista de favoritos.", T("Usar"))
        FavoritosAoLado.shared.fechar()
        NSApp.activate(ignoringOtherApps: true)
        guard p.runModal() == .OK, let u = p.url else { return }
        arquivo = u.hasDirectoryPath ? u.appendingPathComponent(Self.nome) : u
        Task {
            if await ler() { Prefs.favoritosDoSafari = true; Prefs.mostrarFavoritos = true; AppState.shared.objectWillChange.send() }
            else { semAcesso = Prefs.favoritosDoSafari; AppState.shared.show(T("Não consegui ler os favoritos do Safari")) }
            arquivo = Self.pasta.appendingPathComponent(Self.nome)
        }
    }

    func desconectar() {
        Prefs.favoritosDoSafari = false
        withAnimation(Theme.spring) { itens = [] }
        lidoEm = nil; semAcesso = false
        try? FileManager.default.removeItem(at: copia)
        AppState.shared.objectWillChange.send()
    }

    /// Permissão que não acaba: nos Ajustes do Mac, a pasta do Safari liberada para o app.
    func liberarSempre() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Self.pasta.path, forType: .string)
        Acesso.abrirAjustes("Privacy_AllFiles")
    }
}
