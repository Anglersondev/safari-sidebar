import Foundation
import Combine

/// Biblioteca inteira num único JSON, gravado de forma atômica, com backups rotativos.
@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published var library: Library { didSet { scheduleSave() } }

    let directory: URL
    private var fileURL: URL { directory.appendingPathComponent("library.json") }
    private var backupDir: URL { directory.appendingPathComponent("Backups") }
    private var saveWork: DispatchWorkItem?

    init(directory: URL? = nil) {
        let override = ProcessInfo.processInfo.environment["BEIRA_DATA_DIR"].map { URL(fileURLWithPath: $0) }
        let dir = directory ?? override ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Safari Sidebar", isDirectory: true)
        self.directory = dir
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("library.json")
        if let data = try? Data(contentsOf: url), let lib = try? Self.decoder.decode(Library.self, from: data) {
            library = lib
        } else {
            library = Library()
        }
        if library.activeSpaceID == nil { library.activeSpaceID = library.spaces.first?.id }
        purgeOldTrash()
    }

    // MARK: Persistência

    static let encoder: JSONEncoder = {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; e.dateEncodingStrategy = .iso8601; return e
    }()
    static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func saveNow() {
        guard let data = try? Self.encoder.encode(library) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    /// Um backup por dia, mantém os 10 mais recentes.
    func dailyBackup() {
        try? FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)
        let day = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullDate])
        let target = backupDir.appendingPathComponent("library-\(day).json")
        if !FileManager.default.fileExists(atPath: target.path), let data = try? Self.encoder.encode(library) {
            try? data.write(to: target, options: .atomic)
        }
        let files = (try? FileManager.default.contentsOfDirectory(at: backupDir, includingPropertiesForKeys: nil)) ?? []
        for old in files.sorted(by: { $0.lastPathComponent > $1.lastPathComponent }).dropFirst(10) {
            try? FileManager.default.removeItem(at: old)
        }
    }

    private func purgeOldTrash() {
        let limit = Date().addingTimeInterval(-30 * 86_400)
        for s in library.spaces.indices {
            library.spaces[s].links.removeAll { ($0.deletedAt ?? .distantFuture) < limit }
        }
    }

    // MARK: Espaço ativo

    var activeIndex: Int {
        library.spaces.firstIndex { $0.id == library.activeSpaceID } ?? 0
    }
    var active: Space { library.spaces[activeIndex] }

    func selectSpace(_ id: UUID) { library.activeSpaceID = id }

    @discardableResult
    func addSpace(name: String) -> Space {
        let n = library.spaces.count
        let s = Space(name: name, colorHex: Theme.palette[n % Theme.palette.count].hex,
                      symbol: Theme.emojis[n % Theme.emojis.count])
        library.spaces.append(s)
        return s
    }

    func setSpace(_ id: UUID, color: String? = nil, symbol: String? = nil) {
        guard let i = library.spaces.firstIndex(where: { $0.id == id }) else { return }
        if let color { library.spaces[i].colorHex = color }
        if let symbol { library.spaces[i].symbol = symbol }
    }

    func renameSpace(_ id: UUID, to name: String) {
        guard let i = library.spaces.firstIndex(where: { $0.id == id }), !name.isEmpty else { return }
        library.spaces[i].name = name
    }

    func deleteSpace(_ id: UUID) {
        guard library.spaces.count > 1 else { return }
        library.spaces.removeAll { $0.id == id }
        if library.activeSpaceID == id { library.activeSpaceID = library.spaces.first?.id }
    }

    // MARK: Links

    @discardableResult
    func save(title: String, url: String, folder: UUID? = nil, pinned: Bool = false) -> Link? {
        guard let normalized = Self.normalize(url) else { return nil }
        let i = activeIndex
        if let existing = library.spaces[i].links.firstIndex(where: { $0.url == normalized && !$0.isTrashed }) {
            return library.spaces[i].links[existing]
        }
        let order = (library.spaces[i].links.map(\.order).max() ?? 0) + 1
        let link = Link(title: title.isEmpty ? normalized : title, url: normalized, folderID: folder, pinned: pinned, order: order)
        library.spaces[i].links.append(link)
        return link
    }

    func update(_ id: UUID, _ change: (inout Link) -> Void) {
        for s in library.spaces.indices {
            if let l = library.spaces[s].links.firstIndex(where: { $0.id == id }) {
                change(&library.spaces[s].links[l]); return
            }
        }
    }

    /// Move um link para outro espaço (fica sem pasta no destino).
    func moveLink(_ id: UUID, toSpace target: UUID) {
        guard let to = library.spaces.firstIndex(where: { $0.id == target }) else { return }
        for s in library.spaces.indices where s != to {
            if let l = library.spaces[s].links.firstIndex(where: { $0.id == id }) {
                var link = library.spaces[s].links.remove(at: l)
                link.folderID = nil
                library.spaces[to].links.append(link)
                return
            }
        }
    }

    // MARK: Abas suspensas (não salvas)

    var parked: [Link] { active.parked ?? [] }

    func park(title: String, url: String, scrollY: Int?) {
        let k = url.urlKey
        if active.links.contains(where: { $0.url.urlKey == k && !$0.isTrashed }) {
            // Já é uma aba salva: só guarda a rolagem.
            for l in active.links.indices where active.links[l].url.urlKey == k { library.spaces[activeIndex].links[l].scrollY = scrollY }
            return
        }
        var list = parked.filter { $0.url.urlKey != k }
        list.insert(Link(title: title, url: url, scrollY: scrollY), at: 0)
        library.spaces[activeIndex].parked = Array(list.prefix(60))
    }

    func unpark(_ id: UUID) {
        library.spaces[activeIndex].parked = parked.filter { $0.id != id }
    }

    func trash(_ id: UUID) { update(id) { $0.deletedAt = Date(); $0.pinned = false } }
    func restore(_ id: UUID) { update(id) { $0.deletedAt = nil } }
    func emptyTrash() { library.spaces[activeIndex].links.removeAll(where: \.isTrashed) }
    func markOpened(_ id: UUID) { update(id) { $0.lastOpenedAt = Date() } }

    var pinned: [Link] { active.links.filter { $0.pinned && !$0.isTrashed }.sorted { $0.order < $1.order } }
    var trashed: [Link] { active.links.filter(\.isTrashed).sorted { ($0.deletedAt ?? .distantPast) > ($1.deletedAt ?? .distantPast) } }

    func links(in folder: UUID?) -> [Link] {
        active.links.filter { $0.folderID == folder && !$0.pinned && !$0.isTrashed }.sorted { $0.order < $1.order }
    }

    func move(_ id: UUID, by delta: Int) {
        guard let link = active.links.first(where: { $0.id == id }) else { return }
        let siblings = link.pinned ? pinned : links(in: link.folderID)
        guard let pos = siblings.firstIndex(where: { $0.id == id }) else { return }
        let target = pos + delta
        guard siblings.indices.contains(target) else { return }
        let other = siblings[target]
        update(id) { $0.order = other.order }
        update(other.id) { $0.order = link.order }
    }

    // MARK: Favoritos

    var favoritosFechados: Bool { active.favoritosFechados ?? false }
    func alternarFavoritos() { library.spaces[activeIndex].favoritosFechados = !favoritosFechados }

    /// Põe um site nos favoritos; se ele já estava salvo no espaço, só muda de lugar.
    @discardableResult
    func favoritar(title: String, url: String) -> Link? {
        guard let l = save(title: title, url: url) else { return nil }
        favoritar(l.id)
        return pinned.first { $0.id == l.id }
    }

    /// Ocupa o lugar do favorito indicado, ou vai para o fim. Também serve para reordenar, nos dois sentidos.
    func favoritar(_ id: UUID, noLugarDe alvo: UUID? = nil) {
        guard id != alvo, active.links.contains(where: { $0.id == id && !$0.isTrashed }) else { return }
        var ids = pinned.map(\.id)
        if alvo == nil, ids.contains(id) { return }
        // Posição medida antes de tirar o site: quem desce passa para depois do alvo, quem sobe fica antes.
        let lugar = alvo.flatMap(ids.firstIndex(of:)) ?? ids.count
        ids.removeAll { $0 == id }
        ids.insert(id, at: min(lugar, ids.count))
        // Só os favoritos se comparam entre si: basta numerar na ordem nova.
        for (n, i) in ids.enumerated() { update(i) { $0.pinned = true; $0.order = n + 1 } }
    }

    // MARK: Pastas

    func folders(parent: UUID?) -> [Folder] {
        active.folders.filter { $0.parentID == parent }.sorted { $0.order < $1.order }
    }

    @discardableResult
    func addFolder(name: String, parent: UUID? = nil) -> Folder {
        let i = activeIndex
        let f = Folder(name: name, parentID: parent, order: (library.spaces[i].folders.map(\.order).max() ?? 0) + 1)
        library.spaces[i].folders.append(f)
        return f
    }

    func renameFolder(_ id: UUID, to name: String) {
        let i = activeIndex
        guard let f = library.spaces[i].folders.firstIndex(where: { $0.id == id }), !name.isEmpty else { return }
        library.spaces[i].folders[f].name = name
    }

    func toggleFolder(_ id: UUID) {
        let i = activeIndex
        guard let f = library.spaces[i].folders.firstIndex(where: { $0.id == id }) else { return }
        library.spaces[i].folders[f].collapsed.toggle()
    }

    /// Apaga a pasta e as subpastas; os links vão para a lixeira (recuperáveis por 30 dias).
    func deleteFolder(_ id: UUID) {
        let i = activeIndex
        var doomed: Set<UUID> = [id]
        var grew = true
        while grew {
            let before = doomed.count
            for f in library.spaces[i].folders where f.parentID.map(doomed.contains) == true { doomed.insert(f.id) }
            grew = doomed.count > before
        }
        let now = Date()
        for l in library.spaces[i].links.indices where library.spaces[i].links[l].folderID.map(doomed.contains) == true {
            library.spaces[i].links[l].deletedAt = now
            library.spaces[i].links[l].folderID = nil
        }
        library.spaces[i].folders.removeAll { doomed.contains($0.id) }
    }

    func saveAll(_ tabs: [LiveTab], folderName: String) -> Int {
        let folder = addFolder(name: folderName)
        var count = 0
        for t in tabs where save(title: t.title, url: t.url, folder: folder.id) != nil { count += 1 }
        return count
    }

    // MARK: Busca

    func search(_ query: String) -> [Link] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let all = library.spaces.flatMap(\.links).filter { !$0.isTrashed }
        guard !q.isEmpty else {
            return all.sorted { ($0.lastOpenedAt ?? $0.createdAt) > ($1.lastOpenedAt ?? $1.createdAt) }.prefix(20).map { $0 }
        }
        return all.compactMap { l -> (Link, Int)? in
            let s = Self.score(q, l.title.lowercased(), l.url.lowercased())
            return s > 0 ? (l, s) : nil
        }.sorted { $0.1 > $1.1 }.prefix(30).map(\.0)
    }

    static func score(_ q: String, _ title: String, _ url: String) -> Int {
        if title.hasPrefix(q) { return 100 }
        if title.contains(q) { return 80 }
        if url.contains(q) { return 60 }
        // subsequência (fuzzy simples)
        var it = title.makeIterator(); var hits = 0
        for ch in q { while let c = it.next() { if c == ch { hits += 1; break } } }
        return hits == q.count ? 20 : 0
    }

    nonisolated static func normalize(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if let u = URL(string: s), let scheme = u.scheme, ["http", "https", "file"].contains(scheme.lowercased()) { return s }
        if s.contains("."), !s.contains(" "), let u = URL(string: "https://" + s), u.host != nil { return u.absoluteString }
        return nil
    }

    // MARK: Importar / exportar

    func exportJSON(to url: URL) throws {
        try Self.encoder.encode(library).write(to: url, options: .atomic)
    }

    /// Importa um backup `.ssb` (formato 2) ou um JSON exportado pelo próprio app. Retorna links importados.
    func importFile(_ url: URL) throws -> Int {
        let data = try Data(contentsOf: url)
        if let lib = try? Self.decoder.decode(Library.self, from: data) {
            library.spaces.append(contentsOf: lib.spaces.map { var s = $0; s.id = UUID(); return s })
            return lib.spaces.reduce(0) { $0 + $1.links.count }
        }
        let spaces = try SSBImporter.parse(data)
        library.spaces.append(contentsOf: spaces)
        if let first = spaces.first { library.activeSpaceID = first.id }
        return spaces.reduce(0) { $0 + $1.links.count }
    }
}

/// Lê o formato de exportação JSON documentado em docs/rea-blueprint.md §5.
enum SSBImporter {
    struct File: Decodable { let spaces: [S] }
    struct S: Decodable {
        let space_name: String?; let color_hex: String?
        let folders: [F]?; let items: [I]?
    }
    struct F: Decodable { let id: String; let name: String; let order: Int?; let parent_id: String? }
    struct I: Decodable {
        let title: String?; let url: String?; let link_status: String?; let order: Int?
        let folderId: String?
    }

    static func parse(_ data: Data) throws -> [Space] {
        let file = try JSONDecoder().decode(File.self, from: data)
        return file.spaces.map { s in
            var ids: [String: UUID] = [:]
            for f in s.folders ?? [] { ids[f.id] = UUID() }
            var space = Space(name: s.space_name ?? T("Importado"), colorHex: s.color_hex ?? "#0A84FF")
            space.folders = (s.folders ?? []).map { f in
                Folder(id: ids[f.id]!, name: f.name, parentID: f.parent_id.flatMap { ids[$0] }, order: f.order ?? 0)
            }
            space.links = (s.items ?? []).compactMap { i in
                guard let url = i.url, !url.isEmpty else { return nil }
                return Link(title: i.title ?? url, url: url, folderID: i.folderId.flatMap { ids[$0] },
                            pinned: i.link_status == "spacePinned", order: i.order ?? 0)
            }
            return space
        }
    }
}
