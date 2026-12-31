import SwiftUI

enum MarcaDeSite: String, CaseIterable {
    case traco, ponto, nenhuma

    var nome: String {
        switch self {
        case .traco: T("Traço")
        case .ponto: T("Ponto")
        case .nenhuma: T("Sem marca")
        }
    }
}

/// Uma busca por endereço para toda a lista. Não guarda o histórico nem consulta o navegador.
struct SitesAbertos: Equatable {
    private var abas: [String: LiveTab] = [:]
    let marca: MarcaDeSite
    let hex: String

    init(_ tabs: [LiveTab], marca: MarcaDeSite = .traco, hex: String = "") {
        self.marca = marca
        self.hex = hex
        for tab in tabs {
            let key = tab.url.urlKey
            if !key.isEmpty && (abas[key] == nil || (tab.active && tab.window == 1)) {
                abas[key] = tab
            }
        }
    }

    subscript(link: Link) -> LiveTab? {
        link.isTrashed ? nil : abas[link.url.urlKey]
    }

    /// O atalho também pode indicar que há uma aba, sem ganhar os comandos de fechar e suspender.
    func abaVinculada(_ aba: LiveTab?, favorito: Bool, modo: AbrirFavorito) -> LiveTab? {
        favorito || modo != .nova ? aba : nil
    }

    var cor: Color { Self.cor(hex) }
    static func cor(_ hex: String) -> Color { hex.isEmpty ? .primary.opacity(0.62) : Color(hex: hex) }
}

private struct ChaveSitesAbertos: EnvironmentKey {
    static let defaultValue = SitesAbertos([])
}

extension EnvironmentValues {
    var sitesAbertos: SitesAbertos {
        get { self[ChaveSitesAbertos.self] }
        set { self[ChaveSitesAbertos.self] = newValue }
    }
}

struct IndicesDeSites: ViewModifier {
    @EnvironmentObject private var state: AppState
    @AppStorage("marcaSiteAberto") private var marca = MarcaDeSite.traco
    @AppStorage("corSiteAberto") private var hex = ""

    func body(content: Content) -> some View {
        content.environment(\.sitesAbertos, SitesAbertos(state.abasDaqui, marca: marca, hex: hex))
    }
}

/// Traço ao lado do favicon na lista, abaixo dele na grade. Não altera o espaço do título.
struct SinalDeSite: ViewModifier {
    let marca: MarcaDeSite
    let cor: Color
    var grade = false
    @Environment(\.layoutDirection) private var direcao

    func body(content: Content) -> some View {
        content.overlay(alignment: grade ? .bottom : .leading) {
            if marca == .traco {
                Capsule().fill(cor)
                    .frame(width: grade ? 12 : 3, height: grade ? 3 : 14)
                    .offset(x: grade ? 0 : (direcao == .rightToLeft ? 7 : -7), y: grade ? 8 : 0)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .overlay {
            if marca == .ponto {
                Color.clear.modifier(BolinhaDeAberto(aberto: true, cor: cor))
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
}

struct MenuSitesAbertos: View {
    @AppStorage("marcaSiteAberto") private var marca = MarcaDeSite.traco
    @AppStorage("corSiteAberto") private var hex = ""

    var body: some View {
        Menu {
            Picker(T("Sites abertos no espaço"), selection: $marca) {
                ForEach(MarcaDeSite.allCases, id: \.self) { Text($0.nome).tag($0) }
            }.pickerStyle(.inline).labelsHidden()
            if marca != .nenhuma {
                Divider()
                Menu(T("Cor da marca")) {
                    Button { hex = "" } label: {
                        Label(T("Neutra"), systemImage: hex.isEmpty ? "checkmark" : "circle.lefthalf.filled")
                    }
                    Divider()
                    ForEach(Theme.palette, id: \.hex) { p in
                        Button { hex = p.hex } label: {
                            Label { Text(T(p.name)) } icon: {
                                Image(nsImage: MenuCorEIcone.bola(p.hex, marcada: hex == p.hex))
                            }
                        }
                    }
                    Divider()
                    Button(T("Outra cor…")) {
                        SeletorCor.shared.abrir(hex.isEmpty ? Theme.palette[0].hex : hex) { hex = $0 }
                    }
                }
            }
        } label: {
            Label(T("Sites abertos no espaço"), systemImage: "rectangle.stack")
        }
    }
}

struct AjustesSitesAbertos: View {
    @AppStorage("marcaSiteAberto") private var marca = MarcaDeSite.traco
    @AppStorage("corSiteAberto") private var hex = ""

    var body: some View {
        Secao(T("Sites abertos no espaço")) {
            HStack(spacing: 8) {
                ForEach(MarcaDeSite.allCases, id: \.self) { opcao in
                    let ativa = marca == opcao
                    Button { marca = opcao } label: {
                        HStack(spacing: 9) {
                            Image(systemName: "globe").font(.system(size: 16))
                                .modifier(SinalDeSite(marca: opcao, cor: SitesAbertos.cor(hex)))
                                .accessibilityHidden(true)
                            Text(opcao.nome).font(.system(size: 13, weight: .medium))
                            Spacer(minLength: 0)
                            Image(systemName: ativa ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(ativa ? Color.accentColor : Color.secondary)
                                .accessibilityHidden(true)
                        }
                        .padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 8).fill(ativa ? Color.accentColor.opacity(0.1) : Color.primary.opacity(0.035)))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(ativa ? Color.accentColor : Color.primary.opacity(0.1)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(ativa ? .isSelected : [])
                }
            }.padding(12)
            Separador()
            Linha("paintpalette", T("Cor da marca"), direita: {
                Amostras(nome: T("Cor da marca"), cores: [(T("Neutra"), "")] + Theme.palette.map { (T($0.name), $0.hex) },
                         hex: $hex, vazio: .gray, marcaVazio: "–")
            }).disabled(marca == .nenhuma).opacity(marca == .nenhuma ? 0.5 : 1)
        }
    }
}
