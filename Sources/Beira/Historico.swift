import Foundation

/// Por onde cada aba passou e em que espaço ela está, só com o que o app vê. O Safari não dá nome às abas nem
/// deixa outro app voltar uma página sem uma opção de desenvolvedor ligada: seguindo cada aba, as setas funcionam
/// (para as páginas vistas com o app aberto) e cada espaço mostra as suas.
struct Historico {
    struct Trilha: Equatable {
        var id: Int
        var urls: [String]
        var pos = 0
        var desde: Date
        var espaco: UUID?
        var usada = Date.distantPast
        var janela: Int?
    }
    /// O que a pessoa fez no Safari desde a última leitura.
    enum Passo: Equatable {
        case nada
        /// Escolheu uma aba que já existia.
        case foi(UUID?)
        /// Fechou a aba em que estava, e o Safari mostrou outra.
        case fechou
    }

    private(set) var abas: [Trilha] = []
    /// Endereços das abas que a última leitura mostrou terem sido fechadas nesta mesma janela.
    private(set) var fechadas: [String] = []
    /// De abas que saíram da vista (outra janela na frente): voltam quando a aba reaparecer.
    private var guardadas: [Trilha] = []
    private var proxima = 0
    private var ativa: Int?
    private var janela: Int?
    /// De antes de fechar o app: em que espaço estava cada endereço.
    var lembradas: [String: UUID] = [:]

    /// Chamado a cada leitura das abas, na ordem delas. Aba nova entra no espaço que está aberto.
    /// `janela`: o número que o Safari dá à janela lida; sem ele (outros navegadores), várias abas novas de uma vez são outra janela.
    @discardableResult
    mutating func acompanhar(_ urls: [String], janela: Int? = nil, ativa daFrente: Int? = nil, espaco: UUID? = nil, em agora: Date = Date()) -> Passo {
        let antes = Set(abas.map(\.id)), comecando = abas.isEmpty, mesma = janela != nil && janela == self.janela
        if janela != self.janela {
            guardadas = (guardadas + abas).suffix(150); abas = []
            self.janela = janela
        }
        var velhas: [Trilha?] = abas
        var novas = [Trilha?](repeating: nil, count: urls.count)
        // As que não mudaram: primeiro no mesmo lugar, depois em outro (abas arrastadas, fechadas ou abertas).
        for i in urls.indices where i < velhas.count && velhas[i]?.atual == urls[i] { novas[i] = velhas[i]; velhas[i] = nil }
        for i in urls.indices where novas[i] == nil {
            if let j = velhas.firstIndex(where: { $0?.atual == urls[i] }) { novas[i] = velhas[j]; velhas[j] = nil }
        }
        let faltam = novas.indices.filter { novas[$0] == nil }, sobram = velhas.indices.filter { velhas[$0] != nil }
        // Sobrou uma nova e uma velha: a mesma aba foi para outra página. Na mesma janela, vale para várias.
        if mesma || (faltam.count == 1 && sobram.count == 1) {
            for j in sobram {
                guard let i = faltam.filter({ novas[$0] == nil }).min(by: { abs($0 - j) < abs($1 - j) }), var t = velhas[j] else { break }
                t.foi(para: urls[i], em: agora); novas[i] = t; velhas[j] = nil
            }
        }
        let outra = !mesma && (comecando || janela != nil || faltam.count > 1)
        for i in faltam where novas[i] == nil {
            // Outra janela na frente: as abas dela voltam como estavam.
            if outra, let g = guardadas.lastIndex(where: { $0.atual == urls[i] && $0.janela == janela }) ?? guardadas.lastIndex(where: { $0.atual == urls[i] }) {
                novas[i] = guardadas.remove(at: g); novas[i]?.janela = janela
            } else {
                proxima += 1
                novas[i] = Trilha(id: proxima, urls: [urls[i]], desde: agora, espaco: (outra ? lembradas[urls[i]] : nil) ?? espaco, janela: janela)
            }
        }
        fechadas = mesma ? velhas.compactMap { $0?.atual } : []
        guardadas = (guardadas + velhas.compactMap { $0 }).suffix(150)
        abas = novas.compactMap { $0 }

        guard let i = daFrente, abas.indices.contains(i) else { return .nada }
        abas[i].usada = agora
        let velha = ativa, nova = abas[i].id
        ativa = nova
        guard let velha, velha != nova, antes.contains(nova) || outra else { return .nada }
        return abas.contains { $0.id == velha } || outra ? .foi(abas[i].espaco) : .fechou
    }

    /// A página de antes (ou de depois) da aba, já contando que ela vai para lá.
    mutating func mover(aba i: Int, _ passo: Int) -> String? {
        guard abas.indices.contains(i), abas[i].urls.indices.contains(abas[i].pos + passo) else { return nil }
        abas[i].pos += passo
        return abas[i].atual
    }

    mutating func levar(aba i: Int, para e: UUID) { if abas.indices.contains(i) { abas[i].espaco = e } }

    mutating func tirar(_ i: Int) { if abas.indices.contains(i) { abas.remove(at: i) } }

    /// Um espaço foi apagado: as abas dele passam para outro.
    mutating func trocar(_ e: UUID, por novo: UUID) {
        for i in abas.indices where abas[i].espaco == e { abas[i].espaco = novo }
        for i in guardadas.indices where guardadas[i].espaco == e { guardadas[i].espaco = novo }
    }

    /// A última aba usada de um espaço.
    func ultima(de e: UUID) -> Int? { abas.indices.filter { abas[$0].espaco == e }.max { abas[$0].usada < abas[$1].usada } }

    /// Para guardar ao fechar o app.
    var lugares: [String: UUID] {
        var r: [String: UUID] = [:]
        for t in guardadas + abas { if let e = t.espaco { r[t.atual] = e } }
        return r
    }
}

extension Historico.Trilha {
    var atual: String { urls[pos] }

    mutating func foi(para u: String, em agora: Date) {
        defer { desde = agora }
        // Voltou ou avançou pelo próprio Safari, ou é o nosso pedido terminando de carregar.
        if pos > 0, urls[pos - 1] == u { pos -= 1; return }
        if pos + 1 < urls.count, urls[pos + 1] == u { pos += 1; return }
        urls.removeSubrange((pos + 1)...)
        // Ficou menos de um segundo e meio: era só passagem (um redirecionamento), e voltar para lá não sairia do lugar.
        if pos > 0, agora.timeIntervalSince(desde) < 1.5 { urls[pos] = u; return }
        urls.append(u); pos += 1
        if urls.count > 50 { urls.removeFirst(); pos -= 1 }
    }
}
