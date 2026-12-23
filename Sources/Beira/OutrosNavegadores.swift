import AppKit
import SwiftUI

/// Traz os favoritos do Chrome e do Arc. Só lê os arquivos deles, e só quando a pessoa clica; nada muda lá.
/// O que vem fica em espaços próprios: se não gostar, apagar o espaço desfaz tudo.
enum OutroNavegador: String, CaseIterable, Identifiable {
    case chrome = "Chrome", arc = "Arc"
    var id: String { rawValue }

    /// Os arquivos de favoritos: no Chrome, um por perfil.
    func arquivos(_ suporte: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]) -> [URL] {
        let fm = FileManager.default
        switch self {
        case .chrome:
            let raiz = suporte.appendingPathComponent("Google/Chrome")
            return ((try? fm.contentsOfDirectory(atPath: raiz.path)) ?? []).filter { $0 == "Default" || $0.hasPrefix("Profile ") }.sorted()
                .map { raiz.appendingPathComponent($0 + "/Bookmarks") }.filter { fm.fileExists(atPath: $0.path) }
        case .arc:
            return [suporte.appendingPathComponent("Arc/StorableSidebar.json")].filter { fm.fileExists(atPath: $0.path) }
        }
    }

    func ler(_ d: Data) -> [Space]? { self == .chrome ? Self.doChrome(d) : Self.doArc(d) }

    private static func serve(_ u: String?) -> String? { u.flatMap { $0.hasPrefix("http://") || $0.hasPrefix("https://") ? $0 : nil } }

    // MARK: Chrome

    /// `roots` com a barra de favoritos, os outros e os do celular; cada nó é uma pasta ou um site.
    static func doChrome(_ d: Data) -> [Space]? {
        guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let raizes = j["roots"] as? [String: Any] else { return nil }
        var e = Space(name: "Chrome", colorHex: "#3DC98A", symbol: "globe"), ordem = 0
        func entrar(_ nos: [[String: Any]], _ pai: UUID?) {
            for n in nos {
                ordem += 1
                let nome = n["name"] as? String ?? ""
                if let filhos = n["children"] as? [[String: Any]] {
                    let f = Folder(name: nome.isEmpty ? T("Nova pasta") : nome, parentID: pai, order: ordem, collapsed: true)
                    e.folders.append(f); entrar(filhos, f.id)
                } else if let u = serve(n["url"] as? String) { e.links.append(Link(title: nome.isEmpty ? u : nome, url: u, folderID: pai, order: ordem)) }
            }
        }
        // O que está na barra fica solto, como lá. Os outros grupos viram pastas, com o nome que o Chrome dá.
        entrar((raizes["bookmark_bar"] as? [String: Any])?["children"] as? [[String: Any]] ?? [], nil)
        for k in ["other", "synced"] {
            if let g = raizes[k] as? [String: Any], let f = g["children"] as? [[String: Any]], !f.isEmpty { entrar([g], nil) }
        }
        return [e]
    }

    // MARK: Arc

    /// `sidebar.containers`: um deles traz os espaços e os itens, em listas que alternam o número e o conteúdo.
    static func doArc(_ d: Data) -> [Space]? {
        guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let caixas = (j["sidebar"] as? [String: Any])?["containers"] as? [[String: Any]],
              let c = caixas.first(where: { $0["spaces"] != nil && $0["items"] != nil }) else { return nil }
        var itens: [String: [String: Any]] = [:]
        for case let i as [String: Any] in c["items"] as? [Any] ?? [] { if let id = i["id"] as? String { itens[id] = i } }

        func encher(_ e: inout Space, _ raiz: String, favoritos: Bool) {
            var visto: Set<String> = [], ordem = 0
            func entrar(_ id: String, _ pai: UUID?) {
                for f in itens[id]?["childrenIds"] as? [String] ?? [] where visto.insert(f).inserted {
                    guard let i = itens[f] else { continue }
                    ordem += 1
                    let dados = i["data"] as? [String: Any] ?? [:], nome = i["title"] as? String ?? ""
                    if let t = dados["tab"] as? [String: Any] {
                        guard let u = serve(t["savedURL"] as? String) else { continue }
                        let titulo = nome.isEmpty ? t["savedTitle"] as? String ?? "" : nome
                        e.links.append(Link(title: titulo.isEmpty ? u : titulo, url: u, folderID: pai, pinned: favoritos, order: ordem))
                    } else if dados["list"] != nil, !favoritos {
                        let p = Folder(name: nome.isEmpty ? T("Nova pasta") : nome, parentID: pai, order: ordem, collapsed: true)
                        e.folders.append(p); entrar(f, p.id)
                    } else { entrar(f, pai) }   // telas divididas e afins: vale o que tem dentro
                }
            }
            entrar(raiz, nil)
        }

        var espacos: [Space] = []
        for case let s as [String: Any] in c["spaces"] as? [Any] ?? [] {
            let nome = s["title"] as? String ?? ""
            var e = Space(name: nome.isEmpty ? "Arc" : nome, colorHex: Theme.palette[espacos.count % Theme.palette.count].hex, symbol: "square.stack")
            if let i = ((s["customInfo"] as? [String: Any])?["iconType"] as? [String: Any])?["emoji_v2"] as? String, SpaceIcon.isEmoji(i) { e.symbol = i }
            // "pinned" vem logo antes do número da lista dos fixados. As abas soltas do dia ficam de fora.
            let ids = (s["containerIDs"] as? [Any] ?? []).compactMap { $0 as? String }
            if let p = ids.firstIndex(of: "pinned"), ids.indices.contains(p + 1) { encher(&e, ids[p + 1], favoritos: false) }
            espacos.append(e)
        }
        let topo = (c["topAppsContainerIDs"] as? [Any] ?? []).compactMap { $0 as? String }.filter { itens[$0] != nil }
        if !topo.isEmpty {
            if espacos.isEmpty { espacos = [Space(name: "Arc")] }
            for t in topo { encher(&espacos[0], t, favoritos: true) }
        }
        return espacos
    }
}

@MainActor
extension Store {
    /// Junta à biblioteca só o que ainda não está nela. Devolve quantos sites entraram.
    func trazer(_ espacos: [Space]) -> Int {
        var ja = Set(library.spaces.flatMap(\.links).filter { !$0.isTrashed }.map(\.url.urlKey)), n = 0
        var favoritos = pinned.map(\.order).max() ?? 0
        for var e in espacos {
            e.links = e.links.filter { ja.insert($0.url.urlKey).inserted }
            guard !e.links.isEmpty else { continue }
            for i in e.links.indices where e.links[i].pinned { favoritos += 1; e.links[i].order = favoritos }
            // Sem pastas que ficaram vazias porque tudo nelas já estava aqui.
            var usadas = Set(e.links.compactMap(\.folderID)), cresceu = true
            while cresceu { let a = usadas.count; for f in e.folders where usadas.contains(f.id) { if let p = f.parentID { usadas.insert(p) } }; cresceu = usadas.count > a }
            e.folders.removeAll { !usadas.contains($0.id) }
            e.ordem = (library.spaces.compactMap(\.ordem).max() ?? 0) + 1
            n += e.links.count
            library.spaces.append(e)
        }
        return n
    }
}

@MainActor
extension AppState {
    func trazer(de n: OutroNavegador) {
        Task {
            let lidos = await Task.detached(priority: .userInitiated) { n.arquivos().compactMap { (try? Data(contentsOf: $0)).flatMap(n.ler) } }.value
            guard !lidos.isEmpty else { return show(T("Não consegui ler os favoritos do %1", n.rawValue)) }
            let total = lidos.flatMap { $0 }.reduce(0) { $0 + $1.links.count }
            var novos = 0
            withAnimation(Theme.spring) { for l in lidos { novos += store.trazer(l) } }
            ajustarAtalhos()
            show(total == 0 ? T("Nenhum favorito encontrado no %1", n.rawValue) : novos == 0 ? T("Tudo o que há no %1 já está aqui", n.rawValue) : T("Links importados: %1", novos))
        }
    }
}

struct AjustesDosOutros: View {
    @EnvironmentObject var state: AppState
    @Local private var tem: Set<String> = []
    var body: some View {
        Secao(T("Vindo de outro navegador"), rodape: T("Os sites e as pastas entram em espaços novos. Nada muda no outro navegador.")) {
            ForEach(OutroNavegador.allCases) { n in
                if n != .chrome { Separador() }
                Linha("square.and.arrow.down.on.square", T("Trazer os favoritos do %1", n.rawValue), tem.contains(n.id) ? nil : T("Não encontrado neste Mac"), direita: {
                    Button(T("Importar…")) { state.trazer(de: n) }.disabled(!tem.contains(n.id))
                })
            }
        }
        .onAppear { tem = Set(OutroNavegador.allCases.filter { !$0.arquivos().isEmpty }.map(\.id)) }
    }
}
