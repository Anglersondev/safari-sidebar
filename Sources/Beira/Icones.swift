import Accessibility
import AppKit
import SwiftUI

/// O que pode ter cor e ícone próprios.
enum Enfeitado: Hashable { case espaco(UUID), pasta(PastaRef) }

/// Todos os emojis, por assunto, mais os símbolos do sistema. A lista fica em Resources/emojis.txt, na ordem do Unicode,
/// e a busca usa os nomes que o macOS já traz em cada idioma. Nada disso ocupa memória com o painel fechado.
enum Icones {
    enum Grupo: Int, CaseIterable, Identifiable {
        case recentes, pessoas, natureza, comida, atividades, lugares, objetos, sinais, bandeiras, desenhos
        var id: Int { rawValue }
        var nome: String {
            switch self {
            case .recentes: T("Recentes")
            case .pessoas: T("Carinhas e pessoas")
            case .natureza: T("Animais e natureza")
            case .comida: T("Comida e bebida")
            case .atividades: T("Atividades")
            case .lugares: T("Viagem e lugares")
            case .objetos: T("Objetos")
            case .sinais: T("Símbolos")
            case .bandeiras: T("Bandeiras")
            case .desenhos: T("Ícones")
            }
        }
        var simbolo: String {
            switch self {
            case .recentes: "clock"
            case .pessoas: "face.smiling"
            case .natureza: "pawprint"
            case .comida: "fork.knife"
            case .atividades: "soccerball"
            case .lugares: "car"
            case .objetos: "lightbulb"
            case .sinais: "heart"
            case .bandeiras: "flag"
            case .desenhos: "square.on.circle"
            }
        }
    }

    static let desenhos = """
        house building.2 building.columns briefcase case suitcase cart bag creditcard banknote chart.bar chart.pie doc.text doc \
        folder tray archivebox calendar clock alarm bell envelope paperplane phone message bubble.left.and.bubble.right person \
        person.2 person.3 graduationcap book books.vertical bookmark newspaper pencil paintbrush paintpalette hammer \
        wrench.and.screwdriver gearshape cpu desktopcomputer laptopcomputer iphone gamecontroller headphones music.note music.mic \
        film video camera photo tv play.rectangle mic globe map mappin airplane car bus tram bicycle fuelpump ferry bed.double \
        fork.knife cup.and.saucer wineglass birthday.cake leaf tree pawprint flame drop bolt sun.max moon cloud snowflake umbrella \
        heart star sparkles crown trophy flag tag key lock shield cross pills stethoscope dumbbell figure.run soccerball gift \
        puzzlepiece theatermasks lightbulb atom link number at checkmark.seal exclamationmark.triangle square.stack circle triangle hexagon
        """.split(separator: " ").map(String.init)

    /// Uma linha por grupo, de pessoas a bandeiras.
    static func ler() -> [[String]] {
        guard let u = Bundle.main.url(forResource: "emojis", withExtension: "txt"), let s = try? String(contentsOf: u, encoding: .utf8) else { return [Theme.emojis] }
        return s.split(separator: "\n").map { $0.split(separator: " ").map(String.init) }
    }

    /// Este Mac desenha o emoji (um mais novo que o sistema viraria um quadradinho, ou se separaria em vários).
    static func existe(_ e: String) -> Bool {
        let l = CTLineCreateWithAttributedString(NSAttributedString(string: e, attributes: [.font: fonte]))
        guard CTLineGetGlyphCount(l) == 1, let r = (CTLineGetGlyphRuns(l) as? [CTRun])?.first,
              let f = (CTRunGetAttributes(r) as NSDictionary)[kCTFontAttributeName] else { return false }
        return CTFontCopyPostScriptName(f as! CTFont) as String == "AppleColorEmoji"
    }
    private static let fonte = NSFont(name: "AppleColorEmoji", size: 12) ?? .systemFont(ofSize: 12)

    /// Tom de pele de 1 a 5; quem não aceita fica como está.
    static func comTom(_ e: String, _ tom: Int) -> String {
        guard (1...5).contains(tom), let m = Unicode.Scalar(UInt32(0x1F3FA + tom)) else { return e }
        var s = String.UnicodeScalarView(), base = false
        for u in e.unicodeScalars {
            if base && u.value == 0xFE0F { continue }
            s.append(u)
            base = u.properties.isEmojiModifierBase
            if base { s.append(m) }
        }
        let r = String(s)
        return r != e && existe(r) ? r : e
    }

    /// Nomes dos emojis no idioma do app, do próprio macOS; sem eles, os do Unicode, em inglês.
    static func nomes(_ idioma: String) -> [String: String] {
        let mac = ["nb": "no", "pt-BR": "pt_BR", "pt-PT": "pt_PT", "zh-Hans": "zh_CN", "zh-Hant": "zh_TW"][idioma] ?? idioma
        let u = URL(fileURLWithPath: "/System/Library/PrivateFrameworks/CoreEmoji.framework/Versions/A/Resources/\(mac).lproj/AppleName.strings")
        guard let d = try? Data(contentsOf: u), let l = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: String] else { return [:] }
        return Dictionary(l.map { (chave($0), $1) }) { a, _ in a }
    }

    /// Palavras com que o macOS acha cada emoji ("cachorro" e "pet", não só "rosto de cão"), nos idiomas em que ele tem.
    /// O formato não é público: se um macOS futuro mudar, a conferência falha e a busca fica só com os nomes.
    static func palavras(_ idioma: String, nomes: [String: String]) -> [String: [String]] {
        let mac = ["en": "en_GB", "nb": "no", "pt-BR": "pt_BR", "pt-PT": "pt_BR", "zh-Hans": "zh_CN", "zh-Hant": "zh_TW"][idioma] ?? idioma
        let pasta = URL(fileURLWithPath: "/System/Library/PrivateFrameworks/CoreEmoji.framework/Versions/A/Resources")
        guard let d = try? Data(contentsOf: pasta.appendingPathComponent("\(mac).lproj/term_index.plist")),
              let termos = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: [Int]],
              let t = try? [UInt8](Data(contentsOf: pasta.appendingPathComponent("emojimeta.dat"))) else { return [:] }
        func emoji(_ id: Int) -> String? {
            let i = 2 + 16 * id   // os números começam em 1
            guard id > 0, i + 4 <= t.count else { return nil }
            let o = (0..<4).reduce(0) { $0 | Int(t[i + $1]) << (8 * $1) }
            guard o < t.count, let fim = t[o...].prefix(48).firstIndex(of: 0) else { return nil }
            return String(bytes: t[o..<fim], encoding: .utf8).map(chave)
        }
        var r: [String: [String]] = [:]
        let l = Locale(identifier: idioma)
        for (termo, ids) in termos {
            let p = limpo(termo, l)
            for id in ids { if let e = emoji(id) { r[e, default: []].append(p) } }
        }
        // Cada um destes tem de estar ligado a uma palavra do próprio nome.
        let certo = ["🍕", "🐶", "🚗", "🌹"].allSatisfy { e in
            guard let n = nomes[e].map({ limpo($0, l) }) else { return true }
            return r[e]?.contains { $0.count > (n.contains(" ") ? 1 : 0) && n.contains($0) } == true
        }
        return certo ? r : [:]
    }

    static func chave(_ e: String) -> String { String(String.UnicodeScalarView(e.unicodeScalars.filter { $0.value != 0xFE0F })) }

    private static func limpo(_ s: String, _ l: Locale) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: l) }

    static func achar(_ busca: String, em todos: [String], nomes: [String: String], palavras: [String: [String]] = [:], idioma: Locale) -> [String] {
        let termos = limpo(busca, idioma).split(separator: " ")
        guard !termos.isEmpty else { return [] }
        var inicio: [String] = [], meio: [String] = [], outros: [String] = []
        for e in todos {
            let n = limpo(nomes[chave(e)] ?? e.unicodeScalars.compactMap(\.properties.name).joined(separator: " "), idioma)
            guard termos.allSatisfy({ n.contains($0) }) else {
                if let p = palavras[chave(e)], termos.allSatisfy({ t in n.contains(t) || p.contains { $0.hasPrefix(t) } }) { outros.append(e) }
                continue
            }
            if n.hasPrefix(termos[0]) { inicio.append(e) } else { meio.append(e) }
        }
        return inicio + meio + outros
    }
}

@MainActor
final class IconesModelo: ObservableObject {
    @Published var busca = "" { didSet { procurar() } }
    @Published var grupo: Icones.Grupo
    @Published var tom = Prefs.tomDePele { didSet { Prefs.tomDePele = tom } }
    @Published private(set) var achados: [String] = []
    private let grupos = Icones.ler()
    private var prontos: [Icones.Grupo: [String]] = [:]
    private var nomes: [String: String]?, palavras: [String: [String]] = [:]

    // Com poucos recentes o painel pareceria vazio: abre logo na primeira categoria.
    init() { grupo = Prefs.iconesRecentes.count < 16 ? .pessoas : .recentes }

    func itens(_ g: Icones.Grupo) -> [String] {
        switch g {
        case .recentes: return Prefs.iconesRecentes
        case .desenhos: return Icones.desenhos
        default:
            if let p = prontos[g] { return p }
            let l = grupos.indices.contains(g.rawValue - 1) ? grupos[g.rawValue - 1].filter(Icones.existe) : []
            prontos[g] = l
            return l
        }
    }

    private func procurar() {
        guard !busca.trimmingCharacters(in: .whitespaces).isEmpty else { achados = []; return }
        if nomes == nil { nomes = Icones.nomes(Idioma.codigo); palavras = Icones.palavras(Idioma.codigo, nomes: nomes!) }
        let todos = (Icones.Grupo.pessoas.rawValue...Icones.Grupo.bandeiras.rawValue).compactMap(Icones.Grupo.init).flatMap(itens)
        achados = Array(Icones.achar(busca, em: todos, nomes: nomes ?? [:], palavras: palavras, idioma: Idioma.locale).prefix(160))
    }

    func usou(_ e: String) { Prefs.iconesRecentes = Array(([e] + Prefs.iconesRecentes.filter { $0 != e }).prefix(32)) }
}

/// Cor e ícone de um espaço ou de uma pasta: todas as cores e todos os emojis, com busca.
struct PainelDeIcone: View {
    @EnvironmentObject var store: Store
    @Environment(\.colorScheme) private var cs
    @StateObject private var modelo = IconesModelo()
    @FocusState private var digitando: Bool
    let alvo: Enfeitado
    var naBarra = true

    private var atual: (nome: String, cor: String?, simbolo: String?)? {
        switch alvo {
        case .espaco(let id): store.library.spaces.first { $0.id == id }.map { ($0.name, $0.colorHex, $0.symbol) }
        case .pasta(let p): store.pasta(p).map { ($0.nome, $0.cor, $0.simbolo) }
        }
    }
    private var pasta: PastaRef? { if case .pasta(let p) = alvo { p } else { nil } }

    private func mudar(cor: String?) {
        switch alvo {
        case .espaco(let id): store.setSpace(id, color: cor ?? Space.corPadrao)
        case .pasta(let p): store.enfeitar(p) { $0.cor = cor }
        }
    }
    private func mudar(simbolo: String?) {
        if let simbolo { modelo.usou(simbolo) }
        switch alvo {
        case .espaco(let id): store.setSpace(id, symbol: simbolo)
        case .pasta(let p): store.enfeitar(p) { $0.simbolo = simbolo }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let a = atual {
                HStack(spacing: 9) {
                    Group {
                        if let pasta, let v = store.pasta(pasta) { IconeDePasta(vista: v, aberta: true, tamanho: 17) }
                        else { SpaceIcon(symbol: a.simbolo ?? "square.stack", size: 18, tint: a.cor.flatMap { $0.isEmpty ? nil : Color(hex: $0) } ?? .primary) }
                    }.frame(width: 26, height: 24)
                    Text(a.nome).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 0)
                    if let pasta, a.simbolo != nil {
                        Button(T("Ícone padrão")) { store.enfeitar(pasta) { $0.simbolo = nil } }
                            .buttonStyle(.plain).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                    }
                }
                if let pasta, let v = store.pasta(pasta) {
                    HStack {
                        Text(T("Cor da pasta")).font(.system(size: 12, weight: .semibold))
                        Spacer()
                        if a.cor != nil { VoltarAoPadrao { mudar(cor: nil) } }
                    }
                    cores(a.cor) { mudar(cor: $0) }
                    Divider()
                    HStack {
                        Text(T("Cor do fundo")).font(.system(size: 12, weight: .semibold))
                        Spacer(minLength: 4)
                        Button(T("Padrão")) { store.enfeitar(pasta) { $0.fundo = nil } }
                            .disabled(v.fundo == nil)
                        Button(T("Sem fundo")) { store.enfeitar(pasta) { $0.fundo = "" } }
                            .disabled(v.fundo == "")
                    }
                    .controlSize(.small)
                    cores(v.fundo) { cor in store.enfeitar(pasta) { $0.fundo = cor } }
                } else {
                    cores(a.cor) { mudar(cor: $0) }
                    if a.cor?.caseInsensitiveCompare(Space.corPadrao) != .orderedSame { VoltarAoPadrao { mudar(cor: nil) } }
                }
            }
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                TextField(T("Buscar ícone"), text: $modelo.busca).textFieldStyle(.plain).font(.system(size: 12.5)).focused($digitando)
                tons
            }
            .padding(.horizontal, 9).frame(height: 28)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            HStack(spacing: 0) {
                ForEach(Icones.Grupo.allCases) { g in
                    let sim = modelo.busca.isEmpty && modelo.grupo == g
                    Image(systemName: g.simbolo).font(.system(size: 12.5, weight: .medium)).foregroundStyle(sim ? .primary : .secondary)
                        .frame(maxWidth: .infinity).frame(height: 26)
                        .background(Color.primary.opacity(sim ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .botao { modelo.busca = ""; modelo.grupo = g }
                        .help(g.nome).accessibilityLabel(g.nome).accessibilityAddTraits(sim ? .isSelected : [])
                }
            }
            grade
        }
        .padding(12).frame(width: 316)
        .onAppear { DispatchQueue.main.async { if naBarra { SidebarController.shared.focusForTyping() }; digitando = true } }
    }

    private func cores(_ atual: String?, aplicar: @escaping (String) -> Void) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 9), spacing: 5) {
            ForEach(Theme.cores, id: \.self) { h in
                let sim = atual?.caseInsensitiveCompare(h) == .orderedSame
                Circle().fill(Color(hex: h)).frame(width: 20, height: 20)
                    .padding(3).overlay(Circle().strokeBorder(Color.primary.opacity(sim ? 0.7 : 0), lineWidth: 2))
                    .botao { aplicar(h) }
                    .accessibilityLabel(NSColor(hex: h).map { AXNameFromColor($0.cgColor) } ?? h).accessibilityAddTraits(sim ? .isSelected : [])
            }
            Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center)).frame(width: 20, height: 20).padding(3)
                .botao { SeletorCor.shared.abrir(atual.flatMap { $0.isEmpty ? nil : $0 } ?? Theme.cores[0]) { aplicar($0) } }
                .help(T("Outra cor…")).accessibilityLabel(T("Outra cor…"))
        }
    }

    private var tons: some View {
        Menu {
            Picker(T("Tom de pele"), selection: $modelo.tom) {
                ForEach(0..<6, id: \.self) { Text(Icones.comTom("👋", $0)).tag($0) }
            }.pickerStyle(.inline).labelsHidden()
        } label: { Text(Icones.comTom("👋", modelo.tom)) }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help(T("Tom de pele"))
    }

    private var grade: some View {
        let busca = !modelo.busca.trimmingCharacters(in: .whitespaces).isEmpty
        let itens = busca ? modelo.achados : modelo.itens(modelo.grupo)
        return VStack(alignment: .leading, spacing: 4) {
            Text(busca ? T("Buscar ícone") : modelo.grupo.nome).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            ScrollView {
                if itens.isEmpty {
                    Text(T("Nenhum ícone encontrado")).font(.system(size: 12)).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 60)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 8), spacing: 2) {
                    ForEach(itens, id: \.self) { e in
                        Celula(simbolo: modelo.grupo == .recentes && !busca ? e : Icones.comTom(e, modelo.tom), marcado: atual?.simbolo == e, cor: atual?.cor) { mudar(simbolo: $0) }
                    }
                }
            }
            .scrollIndicators(.never).frame(height: pasta == nil ? 214 : 145)
            .id(busca ? -1 : modelo.grupo.rawValue)
        }
    }

    private struct Celula: View {
        let simbolo: String, marcado: Bool, cor: String?
        let acao: (String) -> Void
        @Local private var hover = false
        var body: some View {
            SpaceIcon(symbol: simbolo, size: SpaceIcon.isEmoji(simbolo) ? 21 : 19, tint: cor.flatMap { $0.isEmpty ? nil : Color(hex: $0) } ?? .primary.opacity(0.85))
                .frame(maxWidth: .infinity).frame(height: 33)
                .background(Color.primary.opacity(marcado ? 0.16 : hover ? 0.09 : 0), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .onHover { hover = $0 }
                .botao { acao(simbolo) }
                .accessibilityLabel(simbolo)
        }
    }
}
