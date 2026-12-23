import AppKit
import SwiftUI

/// Nome numa linha só. Quando não cabe, o fim some suavemente em vez de terminar em "…".
struct Nome: View {
    private let texto: String
    init(_ texto: String) { self.texto = texto }
    @Environment(\.layoutDirection) private var direcao

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(texto).lineLimit(1)
            // Ocupa só o lugar que há: o texto inteiro fica por cima, cortado e com o fim apagando.
            Text(texto).lineLimit(1).hidden().frame(maxWidth: .infinity)
                .overlay(alignment: .leading) { Text(texto).lineLimit(1).fixedSize() }
                .clipped()
                .mask {
                    HStack(spacing: 0) {
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: direcao == .rightToLeft ? .trailing : .leading,
                                       endPoint: direcao == .rightToLeft ? .leading : .trailing).frame(width: 22)
                    }
                }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(texto)
    }
}

/// Bolinha discreta no ícone de um site salvo que está aberto agora.
struct BolinhaDeAberto: ViewModifier {
    let aberto: Bool
    let cor: Color
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottomTrailing) {
            Circle().fill(cor).frame(width: 6, height: 6)
                .overlay(Circle().strokeBorder(.white.opacity(0.85), lineWidth: 1))
                .offset(x: 2.5, y: 1.5).scaleEffect(aberto ? 1 : 0.2).opacity(aberto ? 1 : 0)
                .animation(.easeOut(duration: 0.18), value: aberto).allowsHitTesting(false)
        }
    }
}

/// Barra de rolagem fina, por cima do conteúdo, também para quem deixa as do Mac sempre à vista:
/// a comum traz uma faixa branca que cortava a janela dos Ajustes.
struct RolagemFina: NSViewRepresentable {
    func makeNSView(context: Context) -> Vista { Vista() }
    func updateNSView(_ v: Vista, context: Context) { v.ajustar() }

    final class Vista: NSView {
        private var olho: NSObjectProtocol?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            ajustar()
            guard olho == nil else { return }
            olho = NotificationCenter.default.addObserver(forName: NSScroller.preferredScrollerStyleDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.ajustar() }
            }
        }
        deinit { if let olho { NotificationCenter.default.removeObserver(olho) } }
        func ajustar() { DispatchQueue.main.async { [weak self] in self?.enclosingScrollView?.scrollerStyle = .overlay } }
    }
}

extension AnyTransition {
    /// Abas entram e saem deslizando um pouco; as de baixo acompanham.
    static var deslizando: AnyTransition { .offset(x: -14).combined(with: .opacity) }
}

/// Uma aba e o número que a acompanha enquanto ela existe.
struct AbaNumerada: Identifiable { let id: Int; let aba: LiveTab }

@MainActor
extension AppState {
    func comNumero(_ l: [LiveTab]) -> [AbaNumerada] {
        // Fora do passo (entre uma leitura e outra), o lugar serve de número.
        guard historico.abas.count == liveTabs.count else { return l.enumerated().map { AbaNumerada(id: -1 - $0, aba: $1) } }
        let n = Dictionary(zip(liveTabs.map(\.id), historico.abas.map(\.id))) { a, _ in a }
        return l.enumerated().map { AbaNumerada(id: n[$1.id] ?? -1 - $0, aba: $1) }
    }

    /// Abas que chegaram ou saíram deslizam. Trocou a janela inteira, ou é a primeira leitura: aparece de uma vez.
    func trocarAbas(_ novas: [LiveTab], antes: [Int]) {
        let ficaram = Set(antes).intersection(historico.abas.map(\.id)).count
        let mudouQuais = antes != historico.abas.map(\.id)
        if mudouQuais, ficaram > 0, ficaram * 2 >= max(antes.count, 1), !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            withAnimation(.easeOut(duration: 0.2)) { liveTabs = novas }
        } else { liveTabs = novas }
    }
}
