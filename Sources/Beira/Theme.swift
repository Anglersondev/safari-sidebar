import SwiftUI

/// Linguagem visual: cada espaço tem uma cor que tinge o vidro inteiro da barra,
/// e as superfícies são camadas translúcidas de branco (claro) ou de luz baixa (escuro).
enum Theme {
    static let palette: [(name: String, hex: String)] = [
        ("Azul", "#5E8BFF"), ("Lilás", "#9D7BFF"), ("Rosa", "#FF6FA8"), ("Coral", "#FF8A65"),
        ("Âmbar", "#F6B73C"), ("Verde", "#3DC98A"), ("Água", "#2EC4D6"), ("Grafite", "#8C93A3"),
    ]
    static let symbols = ["house", "briefcase", "star", "book", "heart", "leaf", "airplane",
                          "gamecontroller", "cart", "graduationcap", "sparkles", "music.note", "camera", "hammer"]

    enum Surface { case tile, tileHover, hover, selected, field }

    static func fill(_ s: Surface, _ cs: ColorScheme) -> Color {
        let dark = cs == .dark
        switch s {
        case .tile: return .white.opacity(dark ? 0.08 : 0.45)
        case .tileHover: return .white.opacity(dark ? 0.13 : 0.62)
        case .hover: return .white.opacity(dark ? 0.07 : 0.32)
        case .selected: return .white.opacity(dark ? 0.17 : 0.88)
        case .field: return dark ? .black.opacity(0.22) : .white.opacity(0.42)
        }
    }

    static let rowHeight: CGFloat = 34
    static let radius: CGFloat = 10
    static let spring = Animation.spring(response: 0.34, dampingFraction: 0.86)
}

/// Fundo da barra: degradê na cor do espaço, com um brilho suave no topo e borda luminosa.
struct SpaceBackground: View {
    let hex: String
    @Environment(\.colorScheme) private var cs

    var body: some View {
        let c = Color(hex: hex)
        let dark = cs == .dark
        ZStack {
            LinearGradient(colors: [c.opacity(dark ? 0.50 : 0.55), c.opacity(dark ? 0.22 : 0.26)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            LinearGradient(colors: [.white.opacity(dark ? 0.05 : 0.28), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.45))
        }
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(dark ? 0.12 : 0.45), lineWidth: 1)
        )
        .animation(.easeInOut(duration: 0.3), value: hex)
    }
}

/// Fundo de uma linha: transparente, hover sutil, pílula branca quando selecionada.
struct SurfaceRow: ViewModifier {
    var selected = false
    var targeted = false
    var height: CGFloat = Theme.rowHeight
    @Local private var hover = false
    @Environment(\.colorScheme) private var cs

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 10).frame(height: height)
            .background {
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .fill(selected ? Theme.fill(.selected, cs) : targeted ? Color.accentColor.opacity(0.3) : Theme.fill(.hover, cs))
                    .opacity(selected || targeted || hover ? 1 : 0)
                    .shadow(color: .black.opacity(selected ? (cs == .dark ? 0.25 : 0.08) : 0), radius: 2, y: 1)
            }
            .contentShape(Rectangle())
            .onHover { hover = $0 }
            .animation(.easeOut(duration: 0.12), value: hover)
    }
}

extension View {
    func surfaceRow(selected: Bool = false, targeted: Bool = false, height: CGFloat = Theme.rowHeight) -> some View {
        modifier(SurfaceRow(selected: selected, targeted: targeted, height: height))
    }
}

extension String {
    /// Comparação tolerante de URLs (ignora barra final e www).
    var urlKey: String {
        var s = lowercased().replacingOccurrences(of: "://www.", with: "://")
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }
}
