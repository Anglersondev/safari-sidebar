import AppKit
import Combine
import SwiftUI

/// Mudanças na aparência: valem na hora, para ver ao vivo, e só ficam com "Salvar".
/// O que valia antes fica guardado no Mac enquanto houver mudança solta: se o app fechar no meio, volta na próxima abertura.
@MainActor
final class Rascunho: ObservableObject {
    static let shared = Rascunho()
    nonisolated static let chaves = ["fundo", "corFundo", "intensidade", "destaque", "corPastas", "fonte", "tamanhoTexto", "linhas", "cantos", "corTexto", "corFundo2", "fundoIcones", "linhasNasPastas", "selecao", "titulosMaiusculos", "favoritosPorLinha", "corNasPastas", "corNaAba",
                                     "corFaixa", "corTextoFaixa", "fonteFaixa", "tamanhoTextoFaixa", "tamanhoIcones", "nomesNaFaixa", "larguraFaixa", "espessuraBorda", "corBorda",
                                     "corLista", "opacidadeLista", "corTextoLista", "fonteLista", "tamanhoTextoLista"]
    private static let guardado = "aparenciaAntes"

    @Published private(set) var mudou = false
    private var antes: NSDictionary?
    /// Cor original dos espaços mexidos aqui.
    private var espacos: [String: String] = [:]
    private var olho: AnyCancellable?
    private let d: UserDefaults
    init(_ d: UserDefaults = .standard) { self.d = d }

    private var agora: NSDictionary { d.dictionaryWithValues(forKeys: Self.chaves).filter { !($0.value is NSNull) } as NSDictionary }

    func comecar() {
        guard antes == nil else { return }
        antes = agora
        olho = NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification, object: d)
            .receive(on: RunLoop.main).sink { [weak self] _ in MainActor.assumeIsolated { self?.conferir() } }
    }

    func pintarEspaco(_ id: UUID, _ hex: String) {
        let s = Store.shared
        if espacos[id.uuidString] == nil { espacos[id.uuidString] = s.library.spaces.first { $0.id == id }?.colorHex }
        s.setSpace(id, color: hex)
        if espacos[id.uuidString]?.caseInsensitiveCompare(hex) == .orderedSame { espacos[id.uuidString] = nil }
        conferir()
        if mudou { guardar() }
    }

    func conferir() {
        guard let antes else { return }
        let m = !espacos.isEmpty || !antes.isEqual(agora)
        guard m != mudou else { return }
        mudou = m
        if m { guardar() } else { d.removeObject(forKey: Self.guardado) }
    }

    private func guardar() { d.set(["ajustes": antes ?? [:], "espacos": espacos], forKey: Self.guardado) }

    func salvar() {
        antes = agora; espacos = [:]; mudou = false
        d.removeObject(forKey: Self.guardado)
        if d === UserDefaults.standard { Visuais.shared.guardar() }   // fica com o dono do que está na tela
    }

    /// Outro tema vai entrar (outro espaço, ou anoiteceu): o que não foi salvo volta, e a comparação recomeça depois.
    func antesDeTrocar(_ outro: UserDefaults) { if outro === d, mudou { descartar() } }
    func depoisDeTrocar(_ outro: UserDefaults) { if outro === d, antes != nil { antes = agora } }

    func descartar() {
        guard let antes else { return }
        repor(antes, espacos)
        salvar()
    }

    /// Fechou os Ajustes.
    func terminar() { olho = nil; antes = nil; espacos = [:]; mudou = false; d.removeObject(forKey: Self.guardado) }

    /// Na abertura: o app fechou com mudanças que ninguém salvou.
    func recuperar() {
        guard let g = d.dictionary(forKey: Self.guardado) else { return }
        repor(g["ajustes"] as? NSDictionary ?? [:], g["espacos"] as? [String: String] ?? [:])
        d.removeObject(forKey: Self.guardado)
    }

    private func repor(_ ajustes: NSDictionary, _ cores: [String: String]) {
        for k in Self.chaves { if let v = ajustes[k] { d.set(v, forKey: k) } else { d.removeObject(forKey: k) } }
        for (id, hex) in cores { if let id = UUID(uuidString: id) { Store.shared.setSpace(id, color: hex) } }
        Aparencia.aplicarTodos()
        AppState.shared.objectWillChange.send()
    }
}

/// Embaixo dos Ajustes, sempre à vista na Aparência e em qualquer aba enquanto houver mudança solta.
struct BarraSalvar: View {
    @ObservedObject private var r = Rascunho.shared

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 10) {
                Image(systemName: r.mudou ? "eye" : "checkmark.circle").foregroundStyle(.secondary)
                Text(r.mudou ? T("Você está vendo ao vivo. Salve para ficar assim.") : T("Tudo salvo"))
                    .font(.system(size: 12.5)).foregroundStyle(.secondary).lineLimit(2)
                Spacer(minLength: 12)
                Button(T("Descartar")) { r.descartar() }.disabled(!r.mudou)
                Button { r.salvar() } label: {
                    Text(T("Salvar")).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 18).frame(minWidth: 96).frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.accentColor))
                        .contentShape(Rectangle()).opacity(r.mudou ? 1 : 0.4)
                }
                .buttonStyle(.plain).keyboardShortcut("s", modifiers: .command).disabled(!r.mudou)
            }
            .padding(.horizontal, 24).frame(height: 54)
        }
    }
}

/// As duas barras de verdade, com os sites da pessoa, ao lado das opções. Só para olhar.
struct PreviaAoVivo: View {
    static let largura: CGFloat = 350
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var cs
    @AppStorage("fundo") private var fundo: Fundo = .vidro
    @AppStorage("corFundo") private var corFundo = ""
    @AppStorage("intensidade") private var intensidade = 0.35
    @AppStorage("fonte") private var fonte = ""
    @AppStorage("tamanhoTexto") private var tamanhoTexto = 1.0
    @AppStorage("linhas") private var linhas = AlturaDasLinhas.normal
    @AppStorage("corFaixa") private var corFaixa = ""
    @AppStorage("larguraFaixa") private var larguraFaixa = 52.0
    @AppStorage("corLista") private var corLista = ""
    @AppStorage("opacidadeLista") private var opacidadeLista = 0.9
    @AppStorage("corTextoLista") private var corTextoLista = ""
    @AppStorage("fonteLista") private var fonteLista = ""
    @AppStorage("tamanhoTextoLista") private var tamanhoTextoLista = 1.0

    var body: some View {
        let _ = (corFaixa, fundo)
        let largura = Visual.Borda.larguraSegura(larguraFaixa)
        let letra = "\(fonte) \(tamanhoTexto) \(linhas) \(fonteLista) \(tamanhoTextoLista)"
        VStack(alignment: .leading, spacing: 10) {
            Text(T("Prévia ao vivo")).font(.system(size: 19, weight: .semibold))
            HStack(alignment: .top, spacing: 12) {
                cartao(T("Recolhida"), largura) {
                    ZStack(alignment: .leading) {
                        Color(nsColor: Faixa.cor(escuro: cs == .dark))
                        Barrinha(larguraPrevia: largura).frame(width: largura)
                    }
                }
                cartao(T("Aberta"), max(220, 300 - largura)) {
                    let forca = fundo == .solido ? 1 : intensidade
                    ZStack {
                        Color(nsColor: .windowBackgroundColor)
                        if !corFundo.isEmpty { Color(hex: corFundo).opacity(forca) }
                        // Com um nome em edição na barra de verdade, a prévia não abre um segundo campo.
                        if state.editingID == nil {
                            SidebarView().id(letra).modifier(CorDoTexto()).buttonStyle(.automatic)
                        }
                    }
                    .environment(\.colorScheme, Aparencia.esquemaForcado ?? cs)
                }
            }
            cartao(T("Lista ao lado"), 312) {
                PreviaDaLista().id("\(letra) \(corLista) \(opacidadeLista) \(corTextoLista) \(corFundo) \(intensidade)")
            }.frame(height: 184).padding(.top, 8)
        }
        .padding(.vertical, 24)
        .frame(width: Self.largura)
        .environmentObject(Store.shared)
    }

    private func cartao<V: View>(_ nome: String, _ w: CGFloat, @ViewBuilder _ v: () -> V) -> some View {
        VStack(spacing: 8) {
            v().frame(width: w).frame(maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.14)))
                .allowsHitTesting(false).accessibilityHidden(true)
            Text(nome).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1).fixedSize().frame(width: w)
        }
    }
}
