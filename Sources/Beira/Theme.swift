import SwiftUI

/// Linguagem visual: cada espaço tem uma cor que tinge o vidro inteiro da barra,
/// e as superfícies são camadas translúcidas de branco (claro) ou de luz baixa (escuro).
enum Theme {
    static let palette: [(name: String, hex: String)] = [
        ("Azul", "#5E8BFF"), ("Lilás", "#9D7BFF"), ("Rosa", "#FF6FA8"), ("Coral", "#FF8A65"),
        ("Âmbar", "#F6B73C"), ("Verde", "#3DC98A"), ("Água", "#2EC4D6"), ("Grafite", "#8C93A3"),
    ]
    /// As da paleta e mais algumas, para pastas e espaços.
    static let cores = palette.map(\.hex) + ["#FF5A5F", "#FF7A2F", "#FFD23F", "#A4D65E", "#4FD1B5", "#4BB4F9", "#5B5BD6", "#B07D56", "#30343C"]
    static let azulDasPastas = "#3E9BFF"

    static let emojis = ["😴", "🏠", "💼", "📚", "🎮", "✈️", "🌿", "🎵", "⭐️", "❤️", "🛒", "🎓", "🍕", "🔥", "🧠", "🏝️"]

    enum Surface { case tile, tileHover, hover, selected, field }

    static func fill(_ s: Surface, _ cs: ColorScheme) -> Color {
        let dark = cs == .dark
        switch s {
        case .tile: return .white.opacity(dark ? 0.065 : 0.38)
        case .tileHover: return .white.opacity(dark ? 0.11 : 0.55)
        case .hover: return .white.opacity(dark ? 0.06 : 0.28)
        case .selected: return .white.opacity(dark ? 0.13 : 0.78)
        case .field: return .white.opacity(dark ? 0.075 : 0.42)
        }
    }

    /// Conforme a altura escolhida nos Ajustes; com letra maior, a linha cresce junto.
    static var rowHeight: CGFloat { (Prefs.linhas.altura * max(1, CGFloat(Prefs.tamanhoTexto))).rounded() }
    static let radius: CGFloat = 10
    static let spring = Animation.spring(response: 0.34, dampingFraction: 0.86)
}

extension Font {
    /// A letra da barra: a fonte e o tamanho escolhidos nos Ajustes.
    static func barra(_ tamanho: CGFloat, _ peso: Weight = .regular) -> Font {
        letra(Prefs.fonte, tamanho * CGFloat(Prefs.tamanhoTexto), peso)
    }

    static func letra(_ fonte: String, _ t: CGFloat, _ peso: Weight = .regular) -> Font {
        switch fonte {
        case "", "sistema": .system(size: t, weight: peso)
        case "redonda": .system(size: t, weight: peso, design: .rounded)
        case "serifa": .system(size: t, weight: peso, design: .serif)
        case "mono": .system(size: t, weight: peso, design: .monospaced)
        default: .custom(fonte, fixedSize: t).weight(peso)
        }
    }
}

enum AlturaDasLinhas: String, CaseIterable, Identifiable {
    case compacta, normal, ampla
    var id: String { rawValue }
    var altura: CGFloat { switch self { case .compacta: 31; case .normal: 38; case .ampla: 45 } }
    var nome: String { switch self { case .compacta: T("Compacta"); case .normal: T("Normal"); case .ampla: T("Ampla") } }
}

/// Um visual pronto: fundo, destaque e cor das pastas de uma vez.
struct Tema: Identifiable, Equatable {
    let nome: String, fundo: Fundo, cor: String, destaque: String, pastas: String
    var intensidade = 0.8
    var id: String { nome }

    static let prontos = [
        Tema(nome: "Do sistema", fundo: .vidro, cor: "", destaque: "", pastas: "", intensidade: 0.35),
        Tema(nome: "Grafite", fundo: .solido, cor: "#2B2F3A", destaque: "#8FB4FF", pastas: "#8C93A3"),
        Tema(nome: "Azul-noite", fundo: .solido, cor: "#14213D", destaque: "#4BB4F9", pastas: "#3E9BFF"),
        Tema(nome: "Floresta", fundo: .solido, cor: "#1F3329", destaque: "#7FD99A", pastas: "#3DC98A"),
        Tema(nome: "Café", fundo: .solido, cor: "#3B2F28", destaque: "#F0B27A", pastas: "#B07D56"),
        Tema(nome: "Lilás", fundo: .solido, cor: "#2E2347", destaque: "#C4A7FF", pastas: "#9D7BFF"),
        Tema(nome: "Névoa", fundo: .solido, cor: "#DDE3EA", destaque: "#5E8BFF", pastas: "#5E8BFF"),
        Tema(nome: "Areia", fundo: .solido, cor: "#EFE7DA", destaque: "#C98A4B", pastas: "#D9A566"),
        Tema(nome: "Rosa", fundo: .solido, cor: "#FBE4EC", destaque: "#FF6FA8", pastas: "#FF8FBB"),
        Tema(nome: "Água", fundo: .solido, cor: "#DDF3F2", destaque: "#1FA6B8", pastas: "#2EC4D6"),
        Tema(nome: "Coral", fundo: .solido, cor: "#FFE9E0", destaque: "#FF7F5C", pastas: "#FF8A65"),
        Tema(nome: "Âmbar", fundo: .solido, cor: "#2A2418", destaque: "#F6B73C", pastas: "#F6B73C"),
    ]

    var emUso: Bool {
        Prefs.fundo == fundo && Prefs.corFundo.caseInsensitiveCompare(cor) == .orderedSame
            && Prefs.destaque.caseInsensitiveCompare(destaque) == .orderedSame && Prefs.corPastas.caseInsensitiveCompare(pastas) == .orderedSame
    }

    @MainActor func usar() {
        Prefs.fundo = fundo; Prefs.corFundo = cor; Prefs.destaque = destaque; Prefs.corPastas = pastas; Prefs.intensidade = intensidade
        Prefs.corTexto = ""   // uma cor escolhida para outro fundo podia sumir neste
        Aparencia.aplicarTodos()
        AppState.shared.objectWillChange.send()
    }
}

/// Fundo da barra: degradê na cor do espaço, com um brilho suave no topo e borda luminosa.
struct SpaceBackground: View {
    let hex: String
    var borda = true
    @Environment(\.colorScheme) private var cs

    var body: some View {
        let c = Color(hex: hex)
        let dark = cs == .dark
        // Estilo Zen: o próprio vidro do macOS, com só um sopro da cor do espaço no topo.
        LinearGradient(colors: [c.opacity(dark ? 0.07 : 0.08), .clear], startPoint: .top, endPoint: .center)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.white.opacity(!borda ? 0 : dark ? 0.07 : 0.25), lineWidth: 1)
            )
            .animation(.easeInOut(duration: 0.3), value: hex)
    }
}

/// Fundo de uma linha: transparente, hover sutil, pílula branca quando selecionada.
struct SurfaceRow: ViewModifier {
    var selected = false
    var targeted = false
    var height: CGFloat = Theme.rowHeight
    var margem: CGFloat = 9
    @Local private var hover = false
    @AppStorage("destaque") private var destaque = ""
    @ObservedObject private var store = Store.shared
    @Environment(\.colorScheme) private var cs

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, margem).frame(height: height)
            .background {
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .fill(selected ? Theme.fill(.selected, cs) : targeted ? Color.accentColor.opacity(0.3) : Theme.fill(.hover, cs))
                    // A aba atual leva a cor de destaque escolhida; sem escolha, um toque da cor do espaço.
                    .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                        .fill(Color(hex: destaque.isEmpty ? store.active.colorHex : destaque).opacity(selected ? (cs == .dark ? 0.38 : 0.26) : 0)))
                    .opacity(selected || targeted || hover ? 1 : 0)
                    .shadow(color: .black.opacity(selected ? (cs == .dark ? 0.25 : 0.08) : 0), radius: 2, y: 1)
            }
            .contentShape(Rectangle())
            .onHover { hover = $0 }
            .animation(.easeOut(duration: 0.12), value: hover)
    }
}

extension View {
    func surfaceRow(selected: Bool = false, targeted: Bool = false, height: CGFloat = Theme.rowHeight, margem: CGFloat = 9) -> some View {
        modifier(SurfaceRow(selected: selected, targeted: targeted, height: height, margem: margem))
    }
    /// Para linhas com clique, arrasto ou botões próprios: `miolo` antes deles, e `surfaceRow(margem: 0)` por fora de tudo,
    /// que assim percebe o mouse também em cima dos botões.
    func miolo(_ altura: CGFloat = Theme.rowHeight) -> some View { padding(.horizontal, 9).frame(height: altura) }
}

extension String {
    /// Comparação tolerante de URLs (ignora barra final e www).
    var urlKey: String {
        // Só o nome do site ignora maiúsculas: no resto elas contam (youtube.com/watch?v=aB não é ?v=Ab).
        var s = self
        if let p = range(of: "://") {
            let fim = self[p.upperBound...].firstIndex { $0 == "/" || $0 == "?" || $0 == "#" } ?? endIndex
            s = self[..<fim].lowercased().replacingOccurrences(of: "://www.", with: "://") + self[fim...]
        }
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }
}

/// Ícone de espaço: aceita emoji (estilo Zen) ou nome de SF Symbol.
struct SpaceIcon: View {
    let symbol: String
    var size: CGFloat = 13
    var tint: Color = .secondary
    var filled = false

    static func isEmoji(_ s: String) -> Bool {
        // Os nomes dos símbolos do sistema são só ASCII; todo emoji, até "1️⃣", tem algo além disso.
        s.unicodeScalars.contains { !$0.isASCII }
    }

    /// Nem todo símbolo tem a versão preenchida.
    static func cheio(_ s: String) -> String { NSImage(systemSymbolName: s + ".fill", accessibilityDescription: nil) == nil ? s : s + ".fill" }

    var body: some View {
        if Self.isEmoji(symbol) {
            Text(symbol).font(.system(size: size))
        } else {
            Image(systemName: filled ? Self.cheio(symbol) : symbol)
                .font(.system(size: size * 0.85, weight: .semibold)).foregroundStyle(tint)
        }
    }
}
