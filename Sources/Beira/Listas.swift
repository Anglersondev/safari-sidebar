import AppKit
import SwiftUI

/// As listas dos favoritos: a que fica na própria barra e as que abrem ao lado. Têm letra, cores e opacidade próprias;
/// o que não for escolhido segue a barra aberta.
enum Lista {
    /// Cor do fundo das listas ao lado, já sem transparência.
    static func cor(escuro: Bool) -> NSColor {
        if let propria = NSColor(hex: Prefs.corLista) { return propria }
        let base = NSColor(hex: escuro ? "#2A2A2C" : "#F6F6F7")!
        guard let c = NSColor(hex: Prefs.corFundo) else { return base }
        return Prefs.fundo == .solido ? c : base.blended(withFraction: min(max(Prefs.intensidade, 0), 1), of: c) ?? c
    }

    static var opacidade: Double { min(max(Prefs.opacidadeLista, 0), 1) }

    /// Texto claro ou escuro. Quase transparente, quem manda é o que está atrás: segue o sistema.
    static func esquema(escuro: Bool) -> ColorScheme {
        opacidade < 0.4 ? (escuro ? .dark : .light) : Faixa.esquema(cor(escuro: escuro))
    }

    static func corDoTexto(_ cs: ColorScheme) -> Color {
        let propria = [Prefs.corTextoLista, Prefs.corTexto].first { !$0.isEmpty }
        // Preto ou branco de verdade: a cor "do sistema" sai acinzentada em cima de vidro.
        return propria.map { Color(hex: $0) } ?? (cs == .dark ? .white : .black)
    }

    static var altura: CGFloat { (Theme.rowHeight * max(1, CGFloat(Prefs.tamanhoTextoLista))).rounded() - 4 }
    static var largura: CGFloat { (280 * max(1, CGFloat(Prefs.tamanhoTextoLista))).rounded() }

    /// Pinta a janelinha inteira, inclusive a seta, por baixo do conteúdo.
    @MainActor static func pintar(_ p: NSPopover, escuro: Bool) {
        p.appearance = NSAppearance(named: esquema(escuro: escuro) == .dark ? .darkAqua : .aqua)
        guard let moldura = p.contentViewController?.view.window?.contentView?.superview ?? p.contentViewController?.view.superview else { return }
        let v = NSView(frame: moldura.bounds)
        v.wantsLayer = true; v.autoresizingMask = [.width, .height]
        v.layer?.backgroundColor = cor(escuro: escuro).withAlphaComponent(opacidade).cgColor
        moldura.addSubview(v, positioned: .below, relativeTo: moldura.subviews.first)
    }
}

extension Font {
    /// A letra das listas dos favoritos: 100% é o tamanho da barra.
    static func lista(_ tamanho: CGFloat, _ peso: Weight = .medium) -> Font {
        letra(Prefs.fonteLista.isEmpty ? Prefs.fonte : Prefs.fonteLista, tamanho * CGFloat(Prefs.tamanhoTexto * Prefs.tamanhoTextoLista), peso)
    }
}

/// Linhas dentro de uma lista de favoritos. (Sem `@Entry`: essa macro só vem com o Xcode completo.)
private struct ChaveDaLista: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var daLista: Bool { get { self[ChaveDaLista.self] } set { self[ChaveDaLista.self] = newValue } }
}

/// Cor do texto de uma lista. Na barra, só muda se a pessoa escolheu uma cor para as listas.
struct TextoDaLista: ViewModifier {
    var aoLado = false
    @AppStorage("corTextoLista") private var cor = ""
    @Environment(\.colorScheme) private var cs
    func body(content: Content) -> some View {
        let e = aoLado ? Lista.esquema(escuro: cs == .dark) : cs
        content.environment(\.daLista, true).environment(\.colorScheme, e)
            .foregroundStyle(aoLado || !cor.isEmpty ? AnyShapeStyle(Lista.corDoTexto(e)) : AnyShapeStyle(.foreground))
    }
}

/// Uma lista ao lado, para a prévia dos Ajustes, sobre um pedaço de página: assim a opacidade aparece.
struct PreviaDaLista: View {
    @ObservedObject private var store = Store.shared
    @Environment(\.colorScheme) private var cs

    /// A primeira pasta com sites, como a pessoa vê ao passar o mouse; sem pastas, os favoritos.
    private var alvo: AlvoAoLado {
        for i in store.favoritos { if case .pasta(let r) = i, !store.itens(r).isEmpty { return .pasta(r) } }
        return .favoritos
    }

    var body: some View {
        // Tudo por cima de uma cor: uma lista maior que o cartão é cortada embaixo e à direita, sem empurrá-lo.
        Color(nsColor: .textBackgroundColor).overlay(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(0..<9, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3).fill(i % 4 == 0 ? Color.orange : .primary.opacity(0.45)).frame(width: i % 3 == 0 ? 170 : 270, height: 10)
                }
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
        }
        .overlay { Color(nsColor: Lista.cor(escuro: cs == .dark)).opacity(Lista.opacidade) }
        .overlay(alignment: .topLeading) {
            PainelAoLado(alvo: alvo).fixedSize().modifier(TextoDaLista(aoLado: true)).buttonStyle(.automatic)
        }
    }
}
