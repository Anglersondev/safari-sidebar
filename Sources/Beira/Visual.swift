import AppKit
import Combine
import SwiftUI

/// O que um tema muda: fundo, cor, força da cor, destaque, pastas e cor do texto.
struct Visual: Codable, Equatable {
    var fundo = Fundo.vidro.rawValue, cor = "", intensidade = 0.35, destaque = "", pastas = "", texto = ""
    /// Segunda cor do degradê. Opcional: o que já estava guardado não tem.
    var cor2: String?
    /// Campos opcionais preservam a leitura dos temas e backups antigos.
    struct Borda: Codable, Equatable {
        var cor: String
        var espessura: Double
        var largura: Double

        static func larguraSegura(_ valor: Double) -> Double { valor.isFinite ? min(92, max(44, valor)) : 52 }
        static func espessuraSegura(_ valor: Double) -> Double { valor.isFinite ? min(6, max(0, valor)) : 0 }
        static func ler(_ d: UserDefaults) -> Borda? {
            let cor = d.string(forKey: "corBorda") ?? ""
            let e = espessuraSegura(d.double(forKey: "espessuraBorda"))
            let l = larguraSegura(d.object(forKey: "larguraFaixa") as? Double ?? 52)
            return cor.isEmpty && e == 0 && l == 52 ? nil : Borda(cor: cor, espessura: e, largura: l)
        }
    }
    var borda: Borda?

    init(_ t: Tema) { borda = t.borda; fundo = t.fundo.rawValue; cor = t.cor; intensidade = t.intensidade; destaque = t.destaque; pastas = t.pastas; texto = t.texto; cor2 = t.cor2.isEmpty ? nil : t.cor2 }

    /// O que está valendo agora.
    init(_ d: UserDefaults = .standard) {
        borda = Borda.ler(d)
        fundo = d.string(forKey: "fundo") ?? fundo; cor = d.string(forKey: "corFundo") ?? cor
        intensidade = d.object(forKey: "intensidade") as? Double ?? intensidade
        destaque = d.string(forKey: "destaque") ?? destaque; pastas = d.string(forKey: "corPastas") ?? pastas; texto = d.string(forKey: "corTexto") ?? texto
        cor2 = d.string(forKey: "corFundo2").flatMap { $0.isEmpty ? nil : $0 }
    }

    func usar(_ d: UserDefaults = .standard) {
        d.set(borda?.cor ?? "", forKey: "corBorda")
        d.set(Borda.espessuraSegura(borda?.espessura ?? 0), forKey: "espessuraBorda")
        d.set(Borda.larguraSegura(borda?.largura ?? 52), forKey: "larguraFaixa")
        d.set(fundo, forKey: "fundo"); d.set(cor, forKey: "corFundo"); d.set(intensidade, forKey: "intensidade")
        d.set(destaque, forKey: "destaque"); d.set(pastas, forKey: "corPastas"); d.set(texto, forKey: "corTexto"); d.set(cor2 ?? "", forKey: "corFundo2")
    }

    /// O tema pronto de onde ele veio, se a pessoa não mudou nada depois.
    var tema: Tema? {
        Tema.todos.first { $0.igual(self) } ?? Tema.prontos.first {
            $0.fundo.rawValue == fundo && $0.cor.caseInsensitiveCompare(cor) == .orderedSame && $0.destaque.caseInsensitiveCompare(destaque) == .orderedSame
                && $0.pastas.caseInsensitiveCompare(pastas) == .orderedSame && $0.cor2.caseInsensitiveCompare(cor2 ?? "") == .orderedSame
        }
    }
}

/// De quem é o visual que está na tela. Um espaço com tema próprio vale mais; depois, o de dia ou o da noite; senão, o de todos.
/// Cada dono guarda o seu: o que a pessoa muda nos Ajustes fica com quem está na tela.
@MainActor
final class Visuais: ObservableObject {
    static let shared = Visuais()

    enum Dono: Equatable {
        case geral, dia, noite, espaco(UUID)
        var texto: String { switch self { case .geral: "geral"; case .dia: "dia"; case .noite: "noite"; case .espaco(let id): id.uuidString } }
        init(_ s: String?) { self = s == "dia" ? .dia : s == "noite" ? .noite : s.flatMap(UUID.init(uuidString:)).map(Dono.espaco) ?? .geral }
    }

    private let d: UserDefaults, store: Store
    /// Avisa a tela depois de uma troca. Nos testes, nada.
    private let pintar: @MainActor () -> Void
    private var olhos: [Any] = []
    /// O último visual do espaço que passou por aqui: outro valor na biblioteca veio de fora (iCloud, cópia de segurança).
    private var visto: Visual?

    init(_ d: UserDefaults = .standard, store: Store? = nil, pintar: @escaping @MainActor () -> Void = { Aparencia.aplicarTodos(); AppState.shared.objectWillChange.send() }) {
        self.d = d; self.store = store ?? .shared; self.pintar = pintar
    }

    private(set) var dono: Dono {
        get { Dono(d.string(forKey: "visualDono")) }
        set { d.set(newValue.texto, forKey: "visualDono") }
    }

    var diaENoite: Bool { d.bool(forKey: "diaENoite") }

    static var escuroNoMac: Bool { NSApp?.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }

    static func quem(espaco: UUID, temVisual: Bool, diaENoite: Bool, escuro: Bool) -> Dono {
        temVisual ? .espaco(espaco) : diaENoite ? (escuro ? .noite : .dia) : .geral
    }

    func comecar() {
        guard olhos.isEmpty else { return }
        olhos = [
            store.$library.map { b -> [String] in
                let s = b.spaces.first { $0.id == b.activeSpaceID } ?? b.spaces.first
                return [s?.id.uuidString ?? "", s?.visual.map { "\($0)" } ?? ""]
            }.removeDuplicates().receive(on: RunLoop.main).sink { [weak self] _ in MainActor.assumeIsolated { self?.conferir() } },
            NSApp.observe(\.effectiveAppearance) { _, _ in DispatchQueue.main.async { MainActor.assumeIsolated { Visuais.shared.conferir() } } },
        ]
        conferir()
    }

    func conferir(escuro naTela: Bool? = nil) {
        let escuro = naTela ?? Self.escuroNoMac
        let e = store.active
        let novo = Self.quem(espaco: e.id, temVisual: e.visual != nil, diaENoite: diaENoite, escuro: escuro)
        if novo == dono {
            if case .espaco = novo, let v = e.visual, visto != nil, v != visto { visto = v; v.usar(d); pintar() } else { visto = e.visual }
            return
        }
        // Mudança solta nos Ajustes não vai junto: ela só fica com "Salvar".
        Rascunho.shared.antesDeTrocar(d)
        guardar()
        let v = ler(novo)   // antes de trocar o dono: o guardado, não o que está na tela
        dono = novo
        v.usar(d)
        visto = e.visual
        Rascunho.shared.depoisDeTrocar(d)
        objectWillChange.send()
        pintar()
    }

    /// O visual da tela passa a ser o guardado do dono dele.
    func guardar() {
        let v = Visual(d)
        switch dono {
        case .espaco(let id): if store.library.spaces.first(where: { $0.id == id })?.visual != nil { visto = v; store.setVisual(id, v) }
        case let o: d.set(try? JSONEncoder().encode(v), forKey: "visual." + o.texto)
        }
    }

    func ler(_ o: Dono) -> Visual {
        if case .espaco(let id) = o { return store.library.spaces.first { $0.id == id }?.visual ?? Visual(d) }
        if o == dono { return Visual(d) }
        if let g = d.data(forKey: "visual." + o.texto), let v = try? JSONDecoder().decode(Visual.self, from: g) { return v }
        let nome = o == .dia ? "Névoa" : o == .noite ? "Grafite" : "Do sistema"
        return Visual(Tema.prontos.first { $0.nome == nome }!)
    }

    /// Tema de um espaço; nil volta a ser igual aos outros.
    func escolher(_ v: Visual?, espaco id: UUID) {
        if dono == .espaco(id), let v { Rascunho.shared.antesDeTrocar(d); v.usar(d); visto = v; store.setVisual(id, v); Rascunho.shared.depoisDeTrocar(d); objectWillChange.send(); return pintar() }
        store.setVisual(id, v)
        conferir()
        objectWillChange.send()
    }

    /// Tema do dia ou da noite.
    func escolher(_ t: Tema, para o: Dono) {
        if o == dono { Rascunho.shared.antesDeTrocar(d); Visual(t).usar(d); Rascunho.shared.depoisDeTrocar(d); pintar() }
        d.set(try? JSONEncoder().encode(Visual(t)), forKey: "visual." + o.texto)
        objectWillChange.send()
    }

    func ligarDiaENoite(_ sim: Bool) {
        d.set(sim, forKey: "diaENoite")
        conferir()
        objectWillChange.send()
    }
}

/// No botão direito de um espaço.
struct MenuDoTema: View {
    let space: Space
    var body: some View {
        Menu(T("Tema deste espaço")) {
            Picker(T("Tema deste espaço"), selection: Binding(
                get: { space.visual.map { $0.tema?.nome ?? "*" } ?? "" },
                set: { n in if n != "*" { Visuais.shared.escolher(Tema.todos.first { $0.nome == n }.map(Visual.init), espaco: space.id) } })) {
                Text(T("Igual aos outros espaços")).tag("")
                ForEach(Tema.todos) { Text($0.titulo).tag($0.nome) }
                if let v = space.visual, v.tema == nil { Text(T("Do seu jeito")).tag("*") }
            }.pickerStyle(.inline).labelsHidden()
        }
    }
}

/// Na Aparência: onde vale o tema que está na tela, e o par de dia e de noite.
struct OndeValeOTema: View {
    @ObservedObject private var visuais = Visuais.shared
    @ObservedObject private var store = Store.shared

    var body: some View {
        let e = store.active, dia = visuais.diaENoite
        Secao(T("Quando usar cada tema")) {
            Linha("square.stack", T("Tema só para este espaço: %1", e.name), T("O que você escolher aqui embaixo vale só nele."), direita: {
                Pilula(nome: T("Tema só para este espaço: %1", e.name), ligado: Binding(get: { e.visual != nil }, set: { visuais.escolher($0 ? Visual() : nil, espaco: e.id) }))
            })
            Separador()
            Linha("circle.lefthalf.filled", T("Claro de dia, escuro à noite"), T("Troca junto com o Mac."), direita: {
                Pilula(nome: T("Claro de dia, escuro à noite"), ligado: Binding(get: { dia }, set: { visuais.ligarDiaENoite($0) }))
            })
            if dia {
                Separador()
                Linha("sun.max", T("Tema do dia"), direita: { escolha(T("Tema do dia"), .dia) })
                Separador()
                Linha("moon", T("Tema da noite"), direita: { escolha(T("Tema da noite"), .noite) })
            }
        }
    }

    private func escolha(_ nome: String, _ o: Visuais.Dono) -> some View {
        let atual = visuais.ler(o).tema
        return Picker(nome, selection: Binding(get: { atual?.nome ?? "*" }, set: { n in if let t = Tema.todos.first(where: { $0.nome == n }) { visuais.escolher(t, para: o) } })) {
            ForEach(Tema.todos) { Text($0.titulo).tag($0.nome) }
            if atual == nil { Text(T("Do seu jeito")).tag("*") }
        }.labelsHidden().fixedSize()
    }
}
