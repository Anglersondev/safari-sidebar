import Foundation

/// O que cada Mac guarda no iCloud: a biblioteca dele e quando cada coisa mudou ou foi apagada. Cada Mac escreve
/// só no próprio arquivo, então dois nunca brigam pelo mesmo; juntando, vale a mudança mais nova de cada item.
/// O resultado é o mesmo em qualquer ordem, e por isso todos os Macs terminam iguais.
struct Copia: Codable, Equatable {
    var formato = 1
    var biblioteca: Library
    /// Em milissegundos, pela identificação do item.
    var marcas: [String: Int] = [:]
    var apagados: [String: Int] = [:]
}

/// Um item sozinho, com o lugar dele. O que é só deste Mac (pasta aberta, última visita) fica de fora da comparação.
private enum Ficha: Equatable {
    case espaco(Space), pasta(Folder, UUID), site(Link, UUID), enfeite(Enfeite)

    /// Desempate igual em todos os Macs, para duas mudanças no mesmo milissegundo.
    /// Campos que versões antigas do app não conhecem. No empate, fica quem os tem, para não sumirem.
    var novos: Int {
        switch self {
        case .espaco(let s): (s.suspender == nil ? 0 : 1) + (s.visual?.cor2 == nil ? 0 : 1)
        case .pasta(let f, _): (f.suspender == nil ? 0 : 1) + (f.backgroundHex == nil ? 0 : 1)
        case .enfeite(let e): (e.suspender == nil ? 0 : 1) + (e.fundo == nil ? 0 : 1)
        case .site: 0
        }
    }

    var texto: String {
        func j<T: Encodable>(_ v: T) -> String { (try? Store.encoder.encode(v)).map { String(decoding: $0, as: UTF8.self) } ?? "" }
        return switch self {
        case .espaco(let s): j(s)
        case .pasta(let f, let e): j(f) + e.uuidString
        case .site(let l, let e): j(l) + e.uuidString
        case .enfeite(let e): j(e)
        }
    }
}

private func fichas(_ b: Library) -> [String: Ficha] {
    var r: [String: Ficha] = [:]
    for s in b.spaces {
        var so = s; so.folders = []; so.links = []; so.parked = nil; so.favoritosFechados = nil; so.fechado = nil
        r[s.id.uuidString] = .espaco(so)
        for f in s.folders { var f = f; f.collapsed = false; r[f.id.uuidString] = .pasta(f, s.id) }
        for l in s.links { var l = l; l.lastOpenedAt = nil; l.scrollY = nil; l.midia = nil; r[l.id.uuidString] = .site(l, s.id) }
    }
    for (k, e) in b.pastasDoSafari ?? [:] where e.cor != nil || e.fundo != nil || e.simbolo != nil || e.oculto != nil || e.solta != nil || e.suspender != nil {
        var e = e; e.aberta = nil; r["safari/" + k] = .enfeite(e)
    }
    return r
}

extension Copia {
    /// Anota o que mudou na biblioteca desde a última vez. Devolve se havia algo novo.
    @discardableResult
    mutating func carimbar(_ nova: Library, em agora: Date = Date()) -> Bool {
        let velhas = fichas(biblioteca), novas = fichas(nova), hora = Int(agora.timeIntervalSince1970 * 1000)
        var mudou = false
        // Sempre depois do que já se sabia do item, mesmo com o relógio de um dos Macs atrasado.
        func depois(_ k: String) -> Int { max(hora, (marcas[k] ?? 0) + 1, (apagados[k] ?? 0) + 1) }
        for (k, f) in novas where velhas[k] != f { marcas[k] = depois(k); mudou = true }
        for k in velhas.keys where novas[k] == nil { apagados[k] = depois(k); marcas[k] = nil; mudou = true }
        biblioteca = nova
        return mudou
    }

    /// Junta o que veio de outros Macs, sem perder o que é só deste.
    func juntar(_ outras: [Copia]) -> Copia {
        var melhor: [String: (ficha: Ficha, marca: Int)] = [:], fora = apagados
        for c in [self] + outras {
            fora.merge(c.apagados) { max($0, $1) }
            for (k, f) in fichas(c.biblioteca) {
                let m = c.marcas[k] ?? 0
                if let a = melhor[k], a.marca > m || (a.marca == m && (a.ficha.novos > f.novos || (a.ficha.novos == f.novos && (a.ficha == f || a.ficha.texto >= f.texto)))) { continue }
                melhor[k] = (f, m)
            }
        }
        func vivo(_ k: String) -> Bool { melhor[k].map { $0.marca > (fora[k] ?? -1) } ?? false }

        // Espaço apagado num Mac enquanto outro salvava algo nele: ele volta, para nada se perder.
        var ocupados = Set<UUID>()
        for (k, v) in melhor where vivo(k) {
            switch v.ficha { case .pasta(_, let e), .site(_, let e): ocupados.insert(e); default: break }
        }
        let meus = Dictionary(biblioteca.spaces.map { ($0.id, $0) }) { a, _ in a }
        let minhasPastas = Dictionary(biblioteca.spaces.flatMap(\.folders).map { ($0.id, $0) }) { a, _ in a }
        let meusSites = Dictionary(biblioteca.spaces.flatMap(\.links).map { ($0.id, $0) }) { a, _ in a }

        var espacos: [Space] = []
        for (k, v) in melhor {
            guard case .espaco(var s) = v.ficha, vivo(k) || ocupados.contains(s.id) else { continue }
            s.parked = meus[s.id]?.parked; s.favoritosFechados = meus[s.id]?.favoritosFechados; s.fechado = meus[s.id]?.fechado
            espacos.append(s)
        }
        espacos.sort { ($0.ordem ?? 0, $0.id.uuidString) < ($1.ordem ?? 0, $1.id.uuidString) }
        guard !espacos.isEmpty else { return self }
        let lugar = Dictionary(uniqueKeysWithValues: espacos.enumerated().map { ($1.id, $0) })

        var enfeites: [String: Enfeite] = (biblioteca.pastasDoSafari ?? [:]).mapValues { Enfeite(aberta: $0.aberta) }.filter { $0.value.aberta != nil }
        for (k, v) in melhor where vivo(k) {
            switch v.ficha {
            case .espaco: break
            case .pasta(var f, let e):
                f.collapsed = minhasPastas[f.id]?.collapsed ?? false
                espacos[lugar[e] ?? 0].folders.append(f)
            case .site(var l, let e):
                l.lastOpenedAt = meusSites[l.id]?.lastOpenedAt; l.scrollY = meusSites[l.id]?.scrollY; l.midia = meusSites[l.id]?.midia
                espacos[lugar[e] ?? 0].links.append(l)
            case .enfeite(var e):
                let id = String(k.dropFirst(7))
                e.aberta = enfeites[id]?.aberta; enfeites[id] = e
            }
        }
        for i in espacos.indices {
            espacos[i].folders.sort { ($0.order, $0.id.uuidString) < ($1.order, $1.id.uuidString) }
            espacos[i].links.sort { ($0.order, $0.createdAt, $0.id.uuidString) < ($1.order, $1.createdAt, $1.id.uuidString) }
            // A pasta sumiu com algo dentro: o que ficou aparece solto no espaço.
            espacos[i].corrigirHierarquia()
            let ids = Set(espacos[i].folders.map(\.id))
            for l in espacos[i].links.indices where espacos[i].links[l].folderID.map(ids.contains) == false { espacos[i].links[l].folderID = nil }
        }
        // Abas suspensas são deste Mac: se o espaço delas sumiu, vão para o primeiro.
        let soltas = biblioteca.spaces.filter { lugar[$0.id] == nil }.flatMap { $0.parked ?? [] }
        if !soltas.isEmpty { espacos[0].parked = (espacos[0].parked ?? []) + soltas }

        var r = self
        r.biblioteca = Library(version: biblioteca.version, spaces: espacos, activeSpaceID: biblioteca.activeSpaceID,
                               pastasDoSafari: enfeites.isEmpty ? nil : enfeites)
        if lugar[r.biblioteca.activeSpaceID ?? UUID()] == nil { r.biblioteca.activeSpaceID = espacos[0].id }
        r.apagados = fora
        r.marcas = melhor.filter { $0.value.marca > 0 && (vivo($0.key) || lugar[UUID(uuidString: $0.key) ?? UUID()] != nil) }.mapValues(\.marca)
        return r
    }

    /// O que sai deste Mac: só o que a pessoa salvou. As abas suspensas e as visitas ficam aqui.
    var paraFora: Copia {
        var c = self
        for s in c.biblioteca.spaces.indices {
            c.biblioteca.spaces[s].parked = nil
            for l in c.biblioteca.spaces[s].links.indices { c.biblioteca.spaces[s].links[l].lastOpenedAt = nil; c.biblioteca.spaces[s].links[l].scrollY = nil; c.biblioteca.spaces[s].links[l].midia = nil }
        }
        return c
    }

    /// Igual no que vai para os outros Macs (o que é só daqui não conta).
    func mesmo(que o: Copia) -> Bool { marcas == o.marcas && apagados == o.apagados && fichas(biblioteca) == fichas(o.biblioteca) }
}

extension Library {
    /// Como o app nasce: um espaço, sem nada guardado.
    /// Quantos sites e pastas estão guardados, fora a lixeira.
    var guardados: Int { spaces.reduce(0) { $0 + $1.folders.count + $1.links.count { !$0.isTrashed } } }

    var virgem: Bool { spaces.count == 1 && spaces[0].links.isEmpty && spaces[0].folders.isEmpty && (spaces[0].parked ?? []).isEmpty }
}

extension Space {
    /// Dois movimentos válidos em Macs diferentes podem criar um ciclo ao serem unidos.
    /// A ordem das pastas já é a mesma nos dois Macs. Rompe só um elo por ciclo.
    mutating func corrigirHierarquia() {
        let indice = Dictionary(folders.indices.map { (folders[$0].id, $0) }, uniquingKeysWith: { a, _ in a })
        var vistas = Set<Int>()
        for inicio in folders.indices where !vistas.contains(inicio) {
            var caminho = Set<Int>(), atual = inicio
            while vistas.insert(atual).inserted {
                caminho.insert(atual)
                guard let pai = folders[atual].parentID else { break }
                guard let proxima = indice[pai], !caminho.contains(proxima) else {
                    folders[atual].parentID = nil
                    break
                }
                atual = proxima
            }
        }
    }
}
