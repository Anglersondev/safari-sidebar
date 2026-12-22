import AppKit

/// Pedidos feitos direto ao Safari, sem montar um AppleScript para cada um. A permissão é a mesma (Automação),
/// mas compilar script a cada leitura custava memória aqui dentro e dezenas de perguntas ao Safari;
/// assim são quatro perguntas por leitura, com qualquer número de abas.
enum Eventos {
    typealias D = NSAppleEventDescriptor

    static func codigo(_ s: String) -> OSType { s.utf8.reduce(0) { $0 << 8 | OSType($1) } }

    private static func objeto(_ classe: String, _ forma: String, _ dado: D, em: D) -> D {
        let r = D.record()
        r.setDescriptor(D(typeCode: codigo(classe)), forKeyword: codigo("want"))
        r.setDescriptor(D(enumCode: codigo(forma)), forKeyword: codigo("form"))
        r.setDescriptor(dado, forKeyword: codigo("seld"))
        r.setDescriptor(em, forKeyword: codigo("from"))
        return r.coerce(toDescriptorType: codigo("obj ")) ?? r
    }

    /// "Todos" os itens da classe.
    static func todos(_ classe: String, em: D = .null()) -> D {
        var t = codigo("all ")
        return objeto(classe, "indx", D(descriptorType: codigo("abso"), bytes: &t, length: 4)!, em: em)
    }
    static func item(_ classe: String, _ n: Int, em: D = .null()) -> D { objeto(classe, "indx", D(int32: Int32(n)), em: em) }
    static func propriedade(_ p: String, de: D) -> D { objeto("prop", "prop", D(typeCode: codigo(p)), em: de) }

    struct Erro: Error { let numero: Int; let mensagem: String }

    /// Manda o pedido e espera a resposta (como o AppleScript faria).
    static func enviar(_ app: String, _ classe: String, _ id: String, _ direto: D?, _ outros: [String: D] = [:], limite: TimeInterval = 10) throws -> D {
        let e = D(eventClass: codigo(classe), eventID: codigo(id), targetDescriptor: D(bundleIdentifier: app),
                  returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        if let direto { e.setParam(direto, forKeyword: codigo("----")) }
        for (k, v) in outros { e.setParam(v, forKeyword: codigo(k)) }
        let r: D
        do { r = try e.sendEvent(options: .defaultOptions, timeout: limite) } catch { throw Erro(numero: (error as NSError).code, mensagem: "") }
        if let n = r.paramDescriptor(forKeyword: codigo("errn"))?.int32Value, n != 0 {
            throw Erro(numero: Int(n), mensagem: r.paramDescriptor(forKeyword: codigo("errs"))?.stringValue ?? "")
        }
        return r.paramDescriptor(forKeyword: codigo("----")) ?? .null()
    }
    /// nil quando o app recusou, fechou ou demorou.
    static func ler(_ app: String, _ o: D) -> D? { try? enviar(app, "core", "getd", o) }
    static func mudar(_ app: String, _ o: D, para v: D) { _ = try? enviar(app, "core", "setd", o, ["data": v]) }

    static func lista(_ d: D) -> [D] { d.numberOfItems > 0 ? (1...d.numberOfItems).compactMap { d.atIndex($0) } : [] }
    /// Texto, ou vazio para "missing value".
    static func texto(_ d: D?) -> String {
        guard let d, d.descriptorType != codigo("type") else { return "" }
        return d.stringValue ?? ""
    }

    // MARK: Safari

    struct Leitura { var janelas: [Int] = []; var inteira = true; var abas: [(janela: Int, indice: Int, titulo: String, url: String, ativa: Bool, processo: Int32)] = [] }

    /// Todas as abas de todas as janelas do Safari, na ordem das janelas (1 é a da frente).
    /// `processos`: pergunta também qual processo do Mac cuida de cada aba, para saber quanta memória ela usa.
    static func abasDoSafari(_ app: String, processos: Bool = false) -> Leitura? {
        func pids(_ t: D) -> [D] { processos ? ler(app, propriedade("wpid", de: t)).map(lista) ?? [] : [] }
        guard let ids = janelasDoSafari(app) else { return nil }
        var l = Leitura(janelas: ids)
        guard !l.janelas.isEmpty else { return l }
        let abas = todos("bTab", em: todos("cwin"))
        if let u = ler(app, propriedade("pURL", de: abas)).map(lista), let n = ler(app, propriedade("pnam", de: abas)).map(lista),
           let c = ler(app, propriedade("pidx", de: propriedade("cTab", de: todos("cwin")))).map(lista),
           u.count == l.janelas.count, n.count == u.count, c.count == u.count {
            let p = pids(abas)
            for j in u.indices { junta(&l, j + 1, lista(u[j]), lista(n[j]), Int(c[j].int32Value), p.count == u.count ? lista(p[j]) : []) }
            return l
        }
        // Com uma janela sem abas no meio (a de ajustes do Safari), a pergunta única falha: uma janela por vez.
        for j in 1...l.janelas.count {
            let w = item("cwin", j), t = todos("bTab", em: w)
            guard let u = ler(app, propriedade("pURL", de: t)).map(lista), !u.isEmpty,
                  let n = ler(app, propriedade("pnam", de: t)).map(lista) else { continue }
            junta(&l, j, u, n, Int(ler(app, propriedade("pidx", de: propriedade("cTab", de: w)))?.int32Value ?? 0), pids(t))
        }
        return l
    }

    private static func junta(_ l: inout Leitura, _ j: Int, _ u: [D], _ n: [D], _ atual: Int, _ p: [D]) {
        guard u.count == n.count else { l.inteira = false; return }   // uma aba abriu ou fechou entre as duas perguntas: fica para a próxima
        for i in u.indices {
            let url = texto(u[i]), nome = texto(n[i])
            if !url.isEmpty { l.abas.append((j, i + 1, nome.isEmpty ? url : nome, url, i + 1 == atual, p.count == u.count ? p[i].int32Value : 0)) }
        }
    }

    /// Números das janelas do Safari, da frente para trás.
    static func janelasDoSafari(_ app: String) -> [Int]? { ler(app, propriedade("ID  ", de: todos("cwin"))).map { lista($0).map { Int($0.int32Value) } } }

    static func aba(_ i: Int, _ j: Int) -> D { item("bTab", i, em: item("cwin", j)) }
    static func abaAtual(_ j: Int) -> D { propriedade("cTab", de: item("cwin", j)) }
    static func url(_ app: String, _ aba: D) -> String { texto(ler(app, propriedade("pURL", de: aba))) }

    /// Em que lugar da janela está a aba com este endereço: o de antes, se ainda for ela.
    static func achar(_ app: String, aba i: Int, janela j: Int, url u: String) -> Int? {
        if url(app, aba(i, j)) == u { return i }
        return ler(app, propriedade("pURL", de: todos("bTab", em: item("cwin", j)))).map(lista)?.firstIndex { texto($0) == u }.map { $0 + 1 }
    }

    static func mostrar(_ app: String, aba i: Int, janela j: Int) {
        mudar(app, abaAtual(j), para: aba(i, j))
        mudar(app, propriedade("pidx", de: item("cwin", j)), para: D(int32: 1))
        _ = try? enviar(app, "misc", "actv", nil)
    }

    /// Fecha a aba só se ela ainda estiver neste lugar com este endereço.
    @discardableResult
    static func fechar(_ app: String, aba i: Int, janela j: Int, url u: String) -> Bool {
        let t = aba(i, j)
        guard url(app, t) == u else { return false }
        return (try? enviar(app, "core", "clos", t)) != nil
    }

    static func moldura(_ app: String, janela j: Int, _ r: [Int]) {
        let l = D.list()
        for (n, v) in r.enumerated() { l.insert(D(int32: Int32(v)), at: n + 1) }
        mudar(app, propriedade("pbnd", de: item("cwin", j)), para: l)
    }

    static func javaScript(_ app: String, _ js: String, em t: D) throws -> String {
        texto(try enviar(app, "sfri", "dojs", D(string: js), ["dcnm": t], limite: 60))
    }
}
