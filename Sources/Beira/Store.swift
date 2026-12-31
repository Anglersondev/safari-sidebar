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
    @Published private(set) var erroAoSalvar: String?
    private var saveWork: DispatchWorkItem?

    init(directory: URL? = nil) {
        let override = ProcessInfo.processInfo.environment["BEIRA_DATA_DIR"].map { URL(fileURLWithPath: $0) }
        let dir = directory ?? override ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Safari Sidebar", isDirectory: true)
        self.directory = dir
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("library.json")
        if let lib = Self.ler(url) {
            library = lib
        } else if FileManager.default.fileExists(atPath: url.path) {
            // Arquivo estragado: fica guardado ao lado, e a barra volta do backup mais novo que abrir.
            let ruim = dir.appendingPathComponent("library-estragada.json")
            try? FileManager.default.removeItem(at: ruim)
            let recuperada = Self.backups(em: dir.appendingPathComponent("Backups")).lazy.compactMap(Self.ler).first
            library = recuperada ?? Library()
            // Se o app sair antes da primeira gravação, a próxima abertura ainda precisa achar os dados.
            if (try? FileManager.default.copyItem(at: url, to: ruim)) != nil, let recuperada {
                try? Self.encoder.encode(recuperada).write(to: url, options: .atomic)
            }
        } else {
            library = Library()
        }
        if library.activeSpaceID == nil { library.activeSpaceID = library.spaces.first?.id }
        if library.spaces.contains(where: { $0.ordem == nil }) { numerarEspacos() }
        purgeOldTrash()
    }

    // MARK: Persistência

    nonisolated static let encoder: JSONEncoder = {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; e.dateEncodingStrategy = .iso8601; return e
    }()
    nonisolated static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()

    /// nil quando não dá para ler, ou sem nenhum espaço (a barra precisa de pelo menos um).
    nonisolated private static func ler(_ u: URL) -> Library? {
        guard let d = try? Data(contentsOf: u), let l = try? decoder.decode(Library.self, from: d), !l.spaces.isEmpty else { return nil }
        return l
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    @discardableResult
    func saveNow() -> Bool {
        saveWork?.cancel()
        do {
            try Self.encoder.encode(library).write(to: fileURL, options: .atomic)
            if erroAoSalvar != nil { erroAoSalvar = nil }
        } catch {
            erroAoSalvar = error.localizedDescription
            return false
        }
        if self === Store.shared { dailyBackup(); Nuvem.shared.mudou() }
        return true
    }

    private var diaDoBackup = 0
    func dailyBackup() {
        let dia = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        guard dia != diaDoBackup else { return }
        purgeOldTrash()
        if Self.backup(library, em: backupDir) != nil { diaDoBackup = dia }
    }

    /// Um backup por dia. Ficam os 10 mais recentes e, dos mais antigos, um por semana (8) e um por mês (12).
    @discardableResult
    nonisolated static func backup(_ b: Library, em pasta: URL) -> URL? {
        try? FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        let day = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullDate])
        let target = pasta.appendingPathComponent("library-\(day).json")
        if !FileManager.default.fileExists(atPath: target.path) {
            do { try encoder.encode(b).write(to: target, options: .atomic) }
            catch { return nil }
        }
        // Não remova backups antigos sem conseguir abrir a cópia de hoje.
        guard ler(target) != nil else { return nil }
        let todos = backups(em: pasta), sai = Set(sobrando(todos.map(\.lastPathComponent)))
        for old in todos where sai.contains(old.lastPathComponent) { try? FileManager.default.removeItem(at: old) }
        return target
    }

    /// Os nomes que podem sair, dados do mais novo para o mais antigo. Cópias feitas antes de apagar têm hora no nome
    /// e conta própria (as 15 últimas); elas nunca empurram para fora as de cada dia.
    nonisolated static func sobrando(_ nomes: [String]) -> [String] {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let calendario = Calendar(identifier: .iso8601)
        var sai: [String] = [], doDia = 0, comHora = 0, semanas = Set<String>(), meses = Set<String>()
        for n in nomes {
            let miolo = n.dropFirst(8).dropLast(5)
            if miolo.count > 10 { comHora += 1; if comHora > 15 { sai.append(n) }; continue }
            guard let d = f.date(from: String(miolo)) else { continue }   // nome que não é nosso fica
            doDia += 1
            if doDia <= 10 { continue }
            let c = calendario.dateComponents([.weekOfYear, .yearForWeekOfYear], from: d)
            let semana = "\(c.yearForWeekOfYear ?? 0)-\(c.weekOfYear ?? 0)", mes = String(miolo.prefix(7))
            let porSemana = !semanas.contains(semana) && semanas.count < 8, porMes = !meses.contains(mes) && meses.count < 12
            if porSemana { semanas.insert(semana) }
            if porMes { meses.insert(mes) }
            if !porSemana && !porMes { sai.append(n) }
        }
        return sai
    }

    /// Uma cópia na hora, antes de algo ser apagado (aqui ou por outro Mac). Com o iCloud ligado, vai para lá também.
    func copiaAntesDeApagar() {
        copiaAntesDeApagar(nuvem: self === Store.shared && Prefs.nuvem ? Nuvem.shared.pastaDeBackups : nil)
    }

    func copiaAntesDeApagar(nuvem: URL?) {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd-HHmmss"
        let nome = "library-\(f.string(from: Date())).json"
        func gravar(_ b: Library, em pasta: URL) {
            try? FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
            // Duas exclusões no mesmo segundo: vale a primeira cópia, que tem tudo.
            let alvo = pasta.appendingPathComponent(nome)
            guard !FileManager.default.fileExists(atPath: alvo.path) else { return }
            try? Self.encoder.encode(b).write(to: alvo, options: .atomic)
        }
        gravar(library, em: backupDir)
        if let nuvem { gravar(Copia(biblioteca: library).paraFora.biblioteca, em: nuvem) }
    }

    /// Do mais novo para o mais antigo.
    nonisolated static func backups(em pasta: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: pasta, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("library-") && $0.pathExtension == "json" }
            .sorted { $0.deletingPathExtension().lastPathComponent > $1.deletingPathExtension().lastPathComponent }
    }

    /// Os backups deste Mac e os do iCloud, um por dia.
    func backups() -> [URL] {
        return (Self.backups(em: backupDir) + (Prefs.nuvem ? Self.backups(em: Nuvem.shared.pastaDeBackups) : []))
            .sorted { $0.deletingPathExtension().lastPathComponent > $1.deletingPathExtension().lastPathComponent }
    }

    private var antesDeRestaurar: URL { directory.appendingPathComponent("antes-de-restaurar.json") }
    var podeDesfazer: Bool { FileManager.default.fileExists(atPath: antesDeRestaurar.path) }

    /// Troca a biblioteca pela do backup. A de agora fica guardada, para desfazer.
    func restaurar(_ u: URL) throws {
        let b = try Self.decoder.decode(Library.self, from: Data(contentsOf: u))
        guard !b.spaces.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        try Self.encoder.encode(library).write(to: antesDeRestaurar, options: .atomic)
        trocar(por: b, remota: u.deletingLastPathComponent().standardizedFileURL.path != backupDir.standardizedFileURL.path)
    }

    func desfazerRestauracao() throws {
        trocar(por: try Self.decoder.decode(Library.self, from: Data(contentsOf: antesDeRestaurar)))
        try? FileManager.default.removeItem(at: antesDeRestaurar)
    }

    private func trocar(por nova: Library, remota: Bool = false) {
        var b = nova
        // As cópias do iCloud não levam as abas suspensas deste Mac: continuam as de agora.
        if remota {
            for i in b.spaces.indices {
                b.spaces[i].parked = library.spaces.first { $0.id == b.spaces[i].id }?.parked
            }
            let ids = Set(b.spaces.map(\.id))
            let soltas = library.spaces.filter { !ids.contains($0.id) }.flatMap { $0.parked ?? [] }
            if !soltas.isEmpty { b.spaces[0].parked = (b.spaces[0].parked ?? []) + soltas }
        }
        if !b.spaces.contains(where: { $0.id == library.activeSpaceID }) { b.activeSpaceID = b.spaces.first?.id } else { b.activeSpaceID = library.activeSpaceID }
        library = b
        if library.spaces.contains(where: { $0.ordem == nil }) { numerarEspacos() }
    }

    private func purgeOldTrash() {
        let limit = Date().addingTimeInterval(-30 * 86_400)
        for s in library.spaces.indices where library.spaces[s].links.contains(where: { ($0.deletedAt ?? .distantFuture) < limit }) {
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
        var s = Space(name: name,
                      symbol: Theme.emojis[n % Theme.emojis.count])
        s.ordem = (library.spaces.compactMap(\.ordem).max() ?? 0) + 1
        library.spaces.append(s)
        return s
    }

    private func numerarEspacos() { for i in library.spaces.indices { library.spaces[i].ordem = i + 1 } }

    /// Ocupa o lugar do outro espaço, nos dois sentidos.
    func moverEspaco(_ id: UUID, noLugarDe alvo: UUID) {
        guard id != alvo, let de = library.spaces.firstIndex(where: { $0.id == id }), let para = library.spaces.firstIndex(where: { $0.id == alvo }) else { return }
        library.spaces.insert(library.spaces.remove(at: de), at: para)
        numerarEspacos()
    }

    func setSpace(_ id: UUID, color: String? = nil, symbol: String? = nil) {
        guard let i = library.spaces.firstIndex(where: { $0.id == id }) else { return }
        if let color { library.spaces[i].colorHex = color }
        if let symbol { library.spaces[i].symbol = symbol }
    }

    func setSuspender(space id: UUID, _ segundos: Int?) {
        guard let i = library.spaces.firstIndex(where: { $0.id == id }) else { return }
        library.spaces[i].suspender = segundos
    }

    func setSuspender(folder id: UUID, _ segundos: Int?) {
        for i in library.spaces.indices {
            if let f = library.spaces[i].folders.firstIndex(where: { $0.id == id }) { library.spaces[i].folders[f].suspender = segundos; return }
        }
    }

    func setVisual(_ id: UUID, _ v: Visual?) {
        guard let i = library.spaces.firstIndex(where: { $0.id == id }), library.spaces[i].visual != v else { return }
        library.spaces[i].visual = v
    }

    func renameSpace(_ id: UUID, to name: String) {
        guard let i = library.spaces.firstIndex(where: { $0.id == id }), !name.isEmpty else { return }
        library.spaces[i].name = name
    }

    func deleteSpace(_ id: UUID) {
        guard library.spaces.count > 1, let s = library.spaces.first(where: { $0.id == id }) else { return }
        if !s.links.isEmpty || !s.folders.isEmpty || s.parked?.isEmpty == false { copiaAntesDeApagar() }
        library.spaces.removeAll { $0.id == id }
        // Mesmo destino das suspensas de um espaço apagado em outro Mac.
        if let abas = s.parked, !abas.isEmpty {
            library.spaces[0].parked = (library.spaces[0].parked ?? []) + abas
        }
        // Os favoritos são de todos os espaços: não vão embora com este.
        library.spaces[0].links += s.links.filter { $0.pinned && !$0.isTrashed }.map { var l = $0; l.folderID = nil; return l }
        if library.activeSpaceID == id { library.activeSpaceID = library.spaces.first?.id }
    }

    // MARK: Links

    @discardableResult
    func save(title: String, url: String, folder: UUID? = nil, pinned: Bool = false) -> Link? {
        guard let normalized = Self.normalize(url) else { return nil }
        let i = activeIndex, k = normalized.urlKey
        if let existing = library.spaces[i].links.firstIndex(where: { !$0.isTrashed && $0.url.urlKey == k }) {
            return library.spaces[i].links[existing]
        }
        let order = (library.spaces[i].links.map(\.order).max() ?? 0) + 1
        let link = Link(title: title.isEmpty ? normalized : title, url: normalized, folderID: folder, pinned: pinned, order: order)
        library.spaces[i].links.append(link)
        return link
    }

    /// Cópia independente no espaço aberto: o favorito fica onde está. O mesmo endereço não se repete no mesmo lugar.
    @discardableResult
    func copiar(title: String, url: String, folder: UUID? = nil) -> Link? {
        guard let normalized = Self.normalize(url) else { return nil }
        let i = activeIndex, k = normalized.urlKey
        if let l = library.spaces[i].links.first(where: { !$0.isTrashed && !$0.pinned && $0.folderID == folder && $0.url.urlKey == k }) { return l }
        let order = (library.spaces[i].links.map(\.order).max() ?? 0) + 1
        let link = Link(title: title.isEmpty ? normalized : title, url: normalized, folderID: folder, pinned: false, order: order)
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

    func link(_ id: UUID) -> Link? {
        for s in library.spaces { if let l = s.links.first(where: { $0.id == id }) { return l } }
        return nil
    }

    /// Guarda o site neste espaço, solto ou numa pasta. Vale também para tirar dos favoritos.
    func guardar(_ id: UUID, pasta: UUID? = nil) {
        moveLink(id, toSpace: active.id)
        update(id) { $0.folderID = pasta; $0.pinned = false }
    }

    /// Ocupa o lugar de outro site salvo, na pasta dele. Serve para reordenar, nos dois sentidos.
    func guardar(_ id: UUID, noLugarDe alvo: UUID) {
        guard id != alvo, let a = link(alvo), !a.pinned, link(id) != nil else { return }
        var ids = links(in: a.folderID).map(\.id)
        guard let lugar = ids.firstIndex(of: alvo) else { return }
        guardar(id, pasta: a.folderID)
        ids.removeAll { $0 == id }
        ids.insert(id, at: min(lugar, ids.count))
        for (n, i) in ids.enumerated() { update(i) { $0.order = n + 1 } }
    }

    /// Deixa de ser salvo ou favorito. Sem aba aberta, fica entre as suspensas, para nada sumir sem querer.
    func soltar(_ id: UUID, aberta: Bool) {
        guard let l = link(id) else { return }
        for s in library.spaces.indices { library.spaces[s].links.removeAll { $0.id == id } }
        if !aberta { park(title: l.title, url: l.url, scrollY: l.scrollY, midia: l.midia) }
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

    func park(title: String, url: String, scrollY: Int?, midia: Int? = nil, espaco: UUID? = nil) {
        let k = url.urlKey, e = library.spaces.firstIndex { $0.id == espaco } ?? activeIndex, links = library.spaces[e].links
        let salvos = links.filter { !$0.isTrashed && $0.url.urlKey == k }
        let noEspaco = Prefs.espacoVisivel && salvos.contains { !$0.pinned }
        let nosFavoritos = Prefs.mostrarFavoritos && salvos.contains { $0.pinned }
        if noEspaco ? Prefs.abrirSiteEspaco != .nova : nosFavoritos {
            // Já é uma aba salva: só guarda a rolagem.
            for l in links.indices where links[l].url.urlKey == k { library.spaces[e].links[l].scrollY = scrollY; library.spaces[e].links[l].midia = midia }
            return
        }
        var list = (library.spaces[e].parked ?? []).filter { $0.url.urlKey != k }
        list.insert(Link(title: title, url: url, scrollY: scrollY, midia: midia), at: 0)
        library.spaces[e].parked = Array(list.prefix(60))
    }

    func unpark(_ id: UUID) {
        library.spaces[activeIndex].parked = parked.filter { $0.id != id }
    }

    func trash(_ id: UUID) { update(id) { $0.deletedAt = Date(); $0.pinned = false } }
    func restore(_ id: UUID) { update(id) { $0.deletedAt = nil } }
    func emptyTrash() {
        guard active.links.contains(where: \.isTrashed) else { return }
        copiaAntesDeApagar()
        library.spaces[activeIndex].links.removeAll(where: \.isTrashed)
    }
    func markOpened(_ id: UUID) { update(id) { $0.lastOpenedAt = Date(); $0.midia = nil } }   // o ponto do vídeo vale uma vez só

    /// Os favoritos são os mesmos em todos os espaços, como no Arc.
    var pinned: [Link] { library.spaces.flatMap(\.links).filter { $0.pinned && !$0.isTrashed }.sorted { $0.order < $1.order } }
    var trashed: [Link] { active.links.filter(\.isTrashed).sorted { ($0.deletedAt ?? .distantPast) > ($1.deletedAt ?? .distantPast) } }

    func links(in folder: UUID?) -> [Link] {
        active.links.filter { $0.folderID == folder && !$0.pinned && !$0.isTrashed }.sorted { $0.order < $1.order }
    }

    func move(_ id: UUID, by delta: Int) {
        guard let link = link(id) else { return }
        var ids = (link.pinned ? pinned : links(in: link.folderID)).map(\.id)
        guard let pos = ids.firstIndex(of: id), ids.indices.contains(pos + delta) else { return }
        ids.swapAt(pos, pos + delta)
        for (n, i) in ids.enumerated() { update(i) { $0.order = n + 1 } }
    }

    var espacoFechado: Bool { active.fechado ?? false }
    func alternarEspaco() { library.spaces[activeIndex].fechado = !espacoFechado }

    // MARK: Favoritos

    var favoritosFechados: Bool { active.favoritosFechados ?? false }
    func alternarFavoritos() { library.spaces[activeIndex].favoritosFechados = !favoritosFechados }

    /// Põe um site nos favoritos; se ele já estava salvo no espaço, só muda de lugar.
    @discardableResult
    func favoritar(title: String, url: String) -> Link? {
        if let k = Self.normalize(url)?.urlKey, let ja = pinned.first(where: { $0.url.urlKey == k }) { return ja }
        guard let l = save(title: title, url: url) else { return nil }
        favoritar(l.id)
        return pinned.first { $0.id == l.id }
    }

    /// Ocupa o lugar do favorito indicado, ou vai para o fim. Também serve para reordenar, nos dois sentidos.
    func favoritar(_ id: UUID, noLugarDe alvo: UUID? = nil) {
        guard id != alvo, let l = link(id), !l.isTrashed else { return }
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
        for i in library.spaces.indices {
            if let f = library.spaces[i].folders.firstIndex(where: { $0.id == id }), !name.isEmpty { library.spaces[i].folders[f].name = name; return }
        }
    }

    /// Ocupa o lugar de outra pasta, ao lado dela, ou vai para o fim do espaço. Uma pasta não entra dentro de si mesma.
    func moverPasta(_ id: UUID, noLugarDe alvo: UUID?) {
        let i = activeIndex, todas = library.spaces[i].folders
        guard id != alvo, todas.contains(where: { $0.id == id }) else { return }
        let pai = todas.first { $0.id == alvo }?.parentID
        var acima = pai
        while let p = acima { if p == id { return }; acima = todas.first { $0.id == p }?.parentID }
        var ids = folders(parent: pai).map(\.id)
        let lugar = alvo.flatMap(ids.firstIndex(of:)) ?? ids.count
        ids.removeAll { $0 == id }
        ids.insert(id, at: min(lugar, ids.count))
        for (n, f) in ids.enumerated() {
            guard let k = library.spaces[i].folders.firstIndex(where: { $0.id == f }) else { continue }
            library.spaces[i].folders[k].parentID = pai; library.spaces[i].folders[k].order = n + 1
        }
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
        if library.spaces[i].links.contains(where: { $0.folderID.map(doomed.contains) == true }) { copiaAntesDeApagar() }
        let now = Date()
        for l in library.spaces[i].links.indices where library.spaces[i].links[l].folderID.map(doomed.contains) == true {
            // Um favorito que veio desta pasta continua nos favoritos.
            if !library.spaces[i].links[l].pinned { library.spaces[i].links[l].deletedAt = library.spaces[i].links[l].deletedAt ?? now }
            library.spaces[i].links[l].folderID = nil
        }
        library.spaces[i].folders.removeAll { doomed.contains($0.id) }
    }

    /// Só as que ainda não estão neste espaço; se todas já estão, não cria uma pasta vazia.
    func saveAll(_ tabs: [LiveTab], folderName: String) -> Int {
        var ja = Set(active.links.filter { !$0.isTrashed }.map(\.url.urlKey))
        let tabs = tabs.filter { Self.normalize($0.url) != nil && ja.insert($0.url.urlKey).inserted }
        guard !tabs.isEmpty else { return 0 }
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
        guard !s.contains(where: \.isWhitespace) else { return nil }
        if s == "localhost" || s.hasPrefix("localhost:") || s.hasPrefix("localhost/") { return "http://" + s }
        // "nome@site.com" e "3.14" são coisas a pesquisar, não endereços.
        guard s.contains("."), let u = URL(string: "https://" + s), let h = u.host, u.user == nil else { return nil }
        let partes = h.split(separator: ".")
        guard (partes.count > 1 && partes.last?.first?.isLetter == true) || (partes.count == 4 && partes.allSatisfy { UInt8($0) != nil }) else { return nil }
        return u.absoluteString
    }

    // MARK: Importar / exportar

    func exportJSON(to url: URL) throws {
        try Self.encoder.encode(library).write(to: url, options: .atomic)
    }

    /// Importa um backup `.ssb` (formato 2) ou um JSON exportado pelo próprio app. Retorna links importados.
    func importFile(_ url: URL) throws -> Int {
        let data = try Data(contentsOf: url)
        if let lib = try? Self.decoder.decode(Library.self, from: data) {
            library.spaces.append(contentsOf: lib.spaces.map(\.renovado))
            numerarEspacos()
            return lib.spaces.reduce(0) { $0 + $1.links.count }
        }
        let spaces = try SSBImporter.parse(data)
        library.spaces.append(contentsOf: spaces)
        numerarEspacos()
        if let first = spaces.first { library.activeSpaceID = first.id }
        return spaces.reduce(0) { $0 + $1.links.count }
    }
}

/// Lê o formato de exportação JSON.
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
            var space = Space(name: s.space_name ?? T("Importado"), colorHex: s.color_hex ?? Space.corPadrao)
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
