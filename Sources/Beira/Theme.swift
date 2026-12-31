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

    /// A cor de quem marca a aba atual: cinza, a não ser que a pessoa peça cor.
    static func marcaDaAba(_ destaque: String, _ espaco: String, comCor: Bool) -> Color {
        comCor ? Color(hex: destaque.isEmpty ? espaco : destaque) : Color.primary.opacity(0.55)
    }

    static let emojis = ["😴", "🏠", "💼", "📚", "🎮", "✈️", "🌿", "🎵", "⭐️", "❤️", "🛒", "🎓", "🍕", "🔥", "🧠", "🏝️"]

    enum Surface { case tile, tileHover, hover, selected, field }

    /// A cor pastel de cada site: a mesma a cada abertura.
    static func corDoSite(_ url: String) -> String {
        let h = URL(string: url)?.host?.replacingOccurrences(of: "www.", with: "") ?? url
        return palette[h.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 997 } % (palette.count - 1)].hex   // sem o grafite
    }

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
    /// Cantos das linhas e dos quadrinhos, como a pessoa escolheu nos Ajustes.
    static var radius: CGFloat { Prefs.cantos.raio }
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

enum Cantos: String, CaseIterable, Identifiable {
    case retos, suaves, redondos
    var id: String { rawValue }
    var raio: CGFloat { switch self { case .retos: 3; case .suaves: 10; case .redondos: 18 } }
    var nome: String { switch self { case .retos: T("Retos"); case .suaves: T("Suaves"); case .redondos: T("Redondos") } }
}

/// Como fica marcada a aba em que a pessoa está.
enum Selecao: String, CaseIterable, Identifiable {
    case cartao, suave, barra
    var id: String { rawValue }
    var nome: String { switch self { case .cartao: T("Cartão"); case .suave: T("Suave"); case .barra: T("Barra") } }
}

/// Conjuntos prontos das peças do desenho da lista. As cores são dos temas.
enum Estilo: String, CaseIterable, Identifiable {
    case classico, limpo, colorido, projetos
    var id: String { rawValue }
    var nome: String { switch self { case .classico: T("Clássico"); case .limpo: T("Limpo"); case .colorido: T("Colorido"); case .projetos: T("Projetos") } }

    struct Pecas: Equatable { var icones = false, linhas = false, selecao = Selecao.cartao, maiusculas = false, cantos = Cantos.suaves }
    var pecas: Pecas {
        switch self {
        case .classico: Pecas()
        case .limpo: Pecas(selecao: .suave)
        case .colorido: Pecas(icones: true, linhas: true, selecao: .suave)
        case .projetos: Pecas(linhas: true, selecao: .barra, maiusculas: true, cantos: .retos)
        }
    }

    static func usado(_ d: UserDefaults = .standard) -> Estilo? {
        let p = Pecas(icones: d.bool(forKey: "fundoIcones"), linhas: d.bool(forKey: "linhasNasPastas"),
                      selecao: d.string(forKey: "selecao").flatMap(Selecao.init) ?? .cartao,
                      maiusculas: d.bool(forKey: "titulosMaiusculos"), cantos: d.string(forKey: "cantos").flatMap(Cantos.init) ?? .suaves)
        return allCases.first { $0.pecas == p }
    }

    func usar(_ d: UserDefaults = .standard) {
        let p = pecas
        d.set(p.icones, forKey: "fundoIcones"); d.set(p.linhas, forKey: "linhasNasPastas"); d.set(p.selecao.rawValue, forKey: "selecao")
        d.set(p.maiusculas, forKey: "titulosMaiusculos"); d.set(p.cantos.rawValue, forKey: "cantos")
    }
}

/// O quadrinho pastel atrás do ícone de um site, para quem liga. Não muda o tamanho da linha.
struct FundoDoIcone: ViewModifier {
    @Environment(\.corDoGrupo) private var grupo
    let url: String
    @AppStorage("fundoIcones") private var ligado = false

    func body(content: Content) -> some View {
        content.background {
            if let grupo {
                RoundedRectangle(cornerRadius: min(Theme.radius, 7), style: .continuous)
                    .fill(grupo.opacity(0.15)).frame(width: 24, height: 24)
            } else if ligado {
                let c = Color(hex: Theme.corDoSite(url)), f = RoundedRectangle(cornerRadius: min(Theme.radius, 8), style: .continuous)
                f.fill(c.opacity(0.2)).overlay(f.strokeBorder(c.opacity(0.5), lineWidth: 1)).frame(width: 25, height: 25)
            }
        }
    }
}

/// Um visual pronto: fundo, destaque e cor das pastas de uma vez.
struct Tema: Identifiable, Equatable {
    let nome: String, fundo: Fundo, cor: String, destaque: String, pastas: String
    /// Segunda cor: o fundo vai em degradê de uma à outra. Vazio = liso.
    var cor2 = ""
    var intensidade = 0.8
    var texto = ""
    /// Número de um tema que a pessoa guardou; nil = pronto.
    var meu: Int?
    var borda: Visual.Borda?
    var id: String { nome }
    var titulo: String { meu.map { T("Meu tema %1", $0) } ?? T(nome) }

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
        Tema(nome: "Preto", fundo: .solido, cor: "#101012", destaque: "#8FB4FF", pastas: "#5E8BFF"),
        Tema(nome: "Oceano", fundo: .solido, cor: "#0F3B4C", destaque: "#4FD1B5", pastas: "#2EC4D6"),
        Tema(nome: "Vinho", fundo: .solido, cor: "#3A1C2B", destaque: "#FF8FBB", pastas: "#C2577F"),
        Tema(nome: "Menta", fundo: .solido, cor: "#E3F4E8", destaque: "#2FA36B", pastas: "#3DC98A"),
        Tema(nome: "Lavanda", fundo: .solido, cor: "#EEE9FB", destaque: "#8B6BE8", pastas: "#9D7BFF"),
        Tema(nome: "Pêssego", fundo: .solido, cor: "#FFEBD9", destaque: "#E9804A", pastas: "#F2A26B"),
        Tema(nome: "Aurora", fundo: .solido, cor: "#15213F", destaque: "#8FB4FF", pastas: "#9D7BFF", cor2: "#43205A"),
        Tema(nome: "Entardecer", fundo: .solido, cor: "#FFE8D6", destaque: "#FF6FA8", pastas: "#FF8A65", cor2: "#F4D9F2"),
        Tema(nome: "Lagoa", fundo: .solido, cor: "#DDF5EE", destaque: "#1FA6B8", pastas: "#3DC98A", cor2: "#DAE6FC"),
        Tema(nome: "Neon", fundo: .solido, cor: "#14101F", destaque: "#4FD1B5", pastas: "#FF6FA8", cor2: "#0C333F"),
        Tema(nome: "Neve", fundo: .solido, cor: "#FFFFFF", destaque: "#5E8BFF", pastas: "#5E8BFF"),
        Tema(nome: "Papel", fundo: .solido, cor: "#F7F5F0", destaque: "#57575C", pastas: "#8C93A3"),
    ]

    // MARK: Os temas que a pessoa guardou

    struct Guardado: Codable { var numero: Int; var visual: Visual }
    static let chaveDosMeus = "meusTemas"

    static func guardados(_ dados: Data?) -> [Guardado] { dados.flatMap { try? JSONDecoder().decode([Guardado].self, from: $0) } ?? [] }

    static func meus(_ dados: Data?) -> [Tema] {
        guardados(dados).map { g in
            let v = g.visual
            return Tema(nome: "meu-\(g.numero)", fundo: Fundo(rawValue: v.fundo) ?? .vidro, cor: v.cor, destaque: v.destaque, pastas: v.pastas,
                        cor2: v.cor2 ?? "", intensidade: v.intensidade, texto: v.texto, meu: g.numero, borda: v.borda)
        }
    }

    static var todos: [Tema] { prontos + meus(UserDefaults.standard.data(forKey: chaveDosMeus)) }

    /// Mesmo desenho na tela (a força da cor não conta).
    func igual(_ v: Visual) -> Bool {
        borda == v.borda && fundo.rawValue == v.fundo && cor.caseInsensitiveCompare(v.cor) == .orderedSame && destaque.caseInsensitiveCompare(v.destaque) == .orderedSame
            && pastas.caseInsensitiveCompare(v.pastas) == .orderedSame && cor2.caseInsensitiveCompare(v.cor2 ?? "") == .orderedSame && texto.caseInsensitiveCompare(v.texto) == .orderedSame
    }

    static func guardarAtual(_ d: UserDefaults = .standard) {
        var l = guardados(d.data(forKey: chaveDosMeus))
        l.append(Guardado(numero: (l.map(\.numero).max() ?? 0) + 1, visual: Visual(d)))
        d.set(try? JSONEncoder().encode(l), forKey: chaveDosMeus)
    }

    static func apagar(_ numero: Int, _ d: UserDefaults = .standard) {
        d.set(try? JSONEncoder().encode(guardados(d.data(forKey: chaveDosMeus)).filter { $0.numero != numero }), forKey: chaveDosMeus)
    }

    var emUso: Bool {
        borda == Visual.Borda.ler(.standard) && Prefs.fundo == fundo && Prefs.corFundo.caseInsensitiveCompare(cor) == .orderedSame
            && Prefs.destaque.caseInsensitiveCompare(destaque) == .orderedSame && Prefs.corPastas.caseInsensitiveCompare(pastas) == .orderedSame
            && Prefs.corFundo2.caseInsensitiveCompare(cor2) == .orderedSame
    }

    @MainActor func usar() {
        Visual(self).usar()
        Aparencia.aplicarTodos()
        AppState.shared.objectWillChange.send()
    }
}

/// Desenhada para dentro do painel. Nunca reduz a área que cobre as abas do Safari.
struct BordaDaBarra: View {
    @AppStorage("espessuraBorda") private var espessura = 0.0
    @AppStorage("corBorda") private var cor = ""
    @AppStorage("side") private var lado: SidebarSide = .left
    var body: some View {
        Rectangle().fill(cor.isEmpty ? Color.accentColor : Color(hex: cor))
            .frame(width: Visual.Borda.espessuraSegura(espessura))
            .frame(maxWidth: .infinity, alignment: lado == .left ? .trailing : .leading)
            .environment(\.layoutDirection, .leftToRight)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Fundo da barra: degradê na cor do espaço, com um brilho suave no topo e borda luminosa.
struct SpaceBackground: View {
    let hex: String
    var borda = true
    @Environment(\.colorScheme) private var cs

    var body: some View {
        let c = hex.isEmpty ? Color.clear : Color(hex: hex)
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
enum CorNasPastas: String, CaseIterable, Identifiable {
    case sempre, passar
    var id: String { rawValue }
    var nome: String { switch self { case .sempre: T("Sempre visível"); case .passar: T("Ao passar o mouse") } }
}

/// O fundo suave de uma linha com cor própria (pasta ou título): sempre à vista ou só com o mouse em cima.
struct FundoDaCor: View {
    let cor: Color
    var destacado = false
    var mouse = false
    @AppStorage("corNasPastas") private var quando = CorNasPastas.sempre
    @Environment(\.colorScheme) private var cs

    var body: some View {
        RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
            .fill(cor.opacity((cs == .dark ? 0.24 : 0.17) + (destacado ? 0.2 : mouse ? 0.09 : 0)))
            .opacity(quando == .sempre || mouse || destacado ? 1 : 0)
    }
}

struct SurfaceRow: ViewModifier {
    var selected = false
    /// Cor da pasta: toma o lugar do fundo cinza.
    var tinta: Color?
    var targeted = false
    var height: CGFloat = Theme.rowHeight
    var margem: CGFloat = 9
    @Local private var hover = false
    @AppStorage("destaque") private var destaque = ""
    @AppStorage("corNaAba") private var corNaAba = false
    @AppStorage("selecao") private var selecao = Selecao.cartao
    @ObservedObject private var store = Store.shared
    @Environment(\.colorScheme) private var cs

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, margem).frame(height: height)
            .background {
                if let tinta { FundoDaCor(cor: tinta, destacado: targeted, mouse: hover) }
            }
            .background {
                // A aba atual é neutra; com "Mostrar cor na aba atual", leva o destaque ou a cor do espaço.
                let marca = Theme.marcaDaAba(destaque, store.active.colorHex, comCor: corNaAba), cartao = selecao == .cartao
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .fill(selected ? (cartao ? Theme.fill(.selected, cs) : selecao == .suave ? Color.primary.opacity(0.09) : marca.opacity(0.14))
                          : targeted ? Color.accentColor.opacity(0.3) : Theme.fill(.hover, cs))
                    .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                        .fill(marca.opacity(selected && cartao && corNaAba ? (cs == .dark ? 0.38 : 0.26) : 0)))
                    .overlay(alignment: .leading) {
                        if selected && selecao == .barra { Capsule().fill(marca).frame(width: 3).padding(.vertical, 7) }
                    }
                    .opacity(tinta != nil ? 0 : selected || targeted || hover ? 1 : 0)
                    .shadow(color: .black.opacity(selected && cartao ? (cs == .dark ? 0.25 : 0.08) : 0), radius: 2, y: 1)
            }
            .contentShape(Rectangle())
            .onHover { hover = $0 }
            .animation(.easeOut(duration: 0.12), value: hover)
    }
}

extension View {
    func surfaceRow(selected: Bool = false, targeted: Bool = false, height: CGFloat = Theme.rowHeight, margem: CGFloat = 9, tinta: Color? = nil) -> some View {
        modifier(SurfaceRow(selected: selected, tinta: tinta, targeted: targeted, height: height, margem: margem))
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
        // Uma barra dentro de um parâmetro ou fragmento pode mudar a página.
        if !s.contains("?") && !s.contains("#") {
            while s.hasSuffix("/") { s.removeLast() }
        }
        return s
    }
}

/// Ícone de espaço: aceita emoji (estilo Zen) ou nome de SF Symbol.
extension Color {
    var escura: Bool { (NSColor(self).usingColorSpace(.sRGB)?.brightnessComponent ?? 1) < 0.4 }
}

/// Como o desenho escolhido aparece numa pasta: gravado nela ou sozinho no lugar dela.
enum EstiloIcone: String, CaseIterable, Identifiable {
    case pasta, sozinho
    var id: String { rawValue }
    var nome: String { switch self { case .pasta: T("Na pasta"); case .sozinho: T("Só o ícone") } }
}

struct SpaceIcon: View {
    let symbol: String
    var size: CGFloat = 13
    var tint: Color = .secondary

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
            // Traço fino, como na lateral do Finder.
            Image(systemName: symbol).font(.system(size: size * 0.95, weight: .regular)).foregroundStyle(tint)
        }
    }
}
