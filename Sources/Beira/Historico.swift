import Foundation

/// Por onde cada aba passou, só na memória. O Safari não deixa outro app voltar uma página sem uma opção de
/// desenvolvedor ligada; com isto as setas funcionam mesmo assim, para as páginas vistas com o app aberto.
struct Historico {
    struct Trilha: Equatable { var urls: [String]; var pos: Int; var desde: Date }
    private var abas: [Trilha] = []
    /// De abas que saíram da vista (outra janela na frente): voltam quando a aba reaparecer.
    private var guardadas: [Trilha] = []

    /// Chamado a cada leitura das abas, na ordem delas.
    mutating func acompanhar(_ urls: [String], em agora: Date = Date()) {
        var velhas: [Trilha?] = abas
        var novas = [Trilha?](repeating: nil, count: urls.count)
        // As que não mudaram: primeiro no mesmo lugar, depois em outro (abas arrastadas, fechadas ou abertas).
        for i in urls.indices where i < velhas.count && velhas[i]?.atual == urls[i] { novas[i] = velhas[i]; velhas[i] = nil }
        for i in urls.indices where novas[i] == nil {
            if let j = velhas.firstIndex(where: { $0?.atual == urls[i] }) { novas[i] = velhas[j]; velhas[j] = nil }
        }
        // Sobrou uma nova e uma velha: a mesma aba foi para outra página. Várias de uma vez: é outra janela.
        let faltam = novas.indices.filter { novas[$0] == nil }, sobram = velhas.indices.filter { velhas[$0] != nil }
        for i in faltam {
            if faltam.count == 1, sobram.count == 1, var t = velhas[sobram[0]] {
                t.foi(para: urls[i], em: agora); novas[i] = t; velhas[sobram[0]] = nil
            } else if let g = guardadas.lastIndex(where: { $0.atual == urls[i] }) {
                novas[i] = guardadas.remove(at: g)
            } else { novas[i] = Trilha(urls: [urls[i]], pos: 0, desde: agora) }
        }
        guardadas = (guardadas + velhas.compactMap { $0 }.filter { $0.urls.count > 1 }).suffix(30)
        abas = novas.compactMap { $0 }
    }

    /// A página de antes (ou de depois) da aba, já contando que ela vai para lá.
    mutating func mover(aba i: Int, _ passo: Int) -> String? {
        guard abas.indices.contains(i), abas[i].urls.indices.contains(abas[i].pos + passo) else { return nil }
        abas[i].pos += passo
        return abas[i].atual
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
