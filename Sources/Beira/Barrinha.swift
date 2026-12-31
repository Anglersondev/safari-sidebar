import AppKit
import SwiftUI

/// As cores da barra recolhida: a própria, se a pessoa escolheu; senão a da barra aberta; senão a do Safari.
enum Faixa {
    /// "safari" em `corFaixa`: não acompanha a barra aberta.
    static let safari = "safari"

    static func cor(escuro: Bool) -> NSColor {
        // A exata da faixa do Safari, medida na tela.
        let base = NSColor(hex: escuro ? "#262626" : "#DEDEDE")!
        if let propria = NSColor(hex: Prefs.corFaixa) { return propria }
        guard Prefs.corFaixa != safari, let c = NSColor(hex: Prefs.corFundo) else { return base }
        // No vidro a cor tem uma força; aqui não há vidro, então ela se mistura à do Safari na mesma medida.
        return Prefs.fundo == .solido ? c : base.blended(withFraction: min(max(Prefs.intensidade, 0), 1), of: c) ?? c
    }

    static var fundo: NSColor {
        NSColor(name: nil) { cor(escuro: $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua) }
    }

    /// Claro ou escuro conforme a cor que ficou, para os ícones e os nomes aparecerem.
    static func esquema(_ c: NSColor) -> ColorScheme {
        guard let c = c.usingColorSpace(.sRGB) else { return .light }
        return 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent < 0.5 ? .dark : .light
    }
}

/// Barra recolhida: imita a faixa de abas verticais do Safari (mesma largura, cor, ícones e
/// seleção redonda) e fica por cima dela. Passar o mouse abre a barra inteira.
struct Barrinha: View {
    var larguraPrevia: CGFloat?
    @Environment(\.colorScheme) private var cs
    // Só para redesenhar quando uma delas muda.
    @AppStorage("corFaixa") private var corFaixa = ""
    @AppStorage("corFundo") private var corFundo = ""
    @AppStorage("fundo") private var fundo: Fundo = .vidro
    @AppStorage("intensidade") private var intensidade = 0.35
    var body: some View {
        let _ = (corFaixa, corFundo, fundo, intensidade)
        let c = Faixa.cor(escuro: cs == .dark)
        ConteudoDaBarrinha(fundo: Color(nsColor: c), larguraPrevia: larguraPrevia)
            .environment(\.colorScheme, Faixa.esquema(c))
            .overlay { BordaDaBarra() }
    }
}

private struct ConteudoDaBarrinha: View {
    let fundo: Color
    let larguraPrevia: CGFloat?
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs
    @AppStorage("corFaixa") private var corFaixa = ""
    @AppStorage("corTextoFaixa") private var corPropria = ""
    @AppStorage("corTexto") private var corDaAberta = ""
    @AppStorage("destaque") private var destaque = ""
    @AppStorage("corNaAba") private var corNaAba = false
    /// Com fundo próprio, a letra da barra aberta podia sumir nele: aí vale a automática.
    private var corTexto: String { !corPropria.isEmpty ? corPropria : corFaixa.isEmpty ? corDaAberta : "" }
    @AppStorage("fonte") private var fonte = ""
    @AppStorage("fonteFaixa") private var fonteFaixa = ""
    @AppStorage("tamanhoTextoFaixa") private var tamanhoTexto = 1.0
    @AppStorage("tamanhoIcones") private var tamanhoIcones = 1.0
    @AppStorage("nomesNaFaixa") private var nomes = false
    private var lado: CGFloat { (20 * tamanhoIcones).rounded() }
    private var largura: CGFloat { max(20, (larguraPrevia ?? state.larguraMini) - Self.sobra * 2) }
    /// O fundo passa um pouco da área dos cliques: sem isto os ícones ficariam fora do centro dele.
    private static let sobra: CGFloat = SidebarController.bordaLivre

    @AppStorage("mostrarFavoritos") private var mostrarFavoritos = true
    @AppStorage("favoritosComo") private var favoritosComo = FavoritosComo.icones
    @Local private var alvo = false
    @ObservedObject private var safari = FavoritosDoSafari.shared
    private var favoritos: [ItemDePasta] { mostrarFavoritos ? store.favoritos : [] }

    private var abas: [LiveTab] { state.abasDaqui.filter { $0.window == 1 } }

    var body: some View {
        ZStack(alignment: .trailing) {
            // A mesma cor do fundo da faixa, que fica atrás e vai até as bordas.
            fundo
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: nomes ? 13 : 17) {
                    // Muitos, ou recolhidos: uma pastinha só, para as abas continuarem à vista.
                    if !favoritos.isEmpty && (store.favoritosFechados || favoritosComo == .lado || favoritos.count > 5) {
                        nomeado(T("Favoritos")) { PastaNaBarrinha(alvo: .favoritos, links: favoritos.compactMap(\.link), nome: T("Favoritos"), lado: lado + 6) }
                    } else {
                        ForEach(favoritos) { i in
                            switch i {
                            case .link(let l): icone(l.url, l.title, ativo: false).help(l.title).botao { state.activate(l) }
                            case .pasta(let p):
                                if let v = store.pasta(p) { nomeado(v.nome) { PastaNaBarrinha(alvo: .pasta(p), links: store.itens(p).compactMap(\.link), nome: v.nome, vista: v, lado: lado + 6) } }
                            }
                        }
                    }
                    if !favoritos.isEmpty {
                        Rectangle().fill(Self.veu(cs, escuro: 0.156, claro: 0.036)).frame(width: 20, height: 1)
                    }
                    Button { Buscador.abrirNovaAba() } label: {
                        Image(systemName: "plus").font(.system(size: 14, weight: .medium))
                            .frame(width: 28, height: 28).background(.primary.opacity(0.075), in: Circle())
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel(T("Nova aba")).help(T("Nova aba"))
                    .contextMenu { MenuNovaAba() }
                    ForEach(state.comNumero(abas)) { n in
                        icone(n.aba.url, n.aba.title, ativo: n.aba.active).help(n.aba.title).botao { BrowserBridge.focus(n.aba) }
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity).padding(.leading, Self.sobra)
                .padding(.top, 14).padding(.bottom, 24)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .safeAreaInset(edge: .bottom) {
                Button { SidebarController.shared.toggle() } label: {
                    Image(systemName: "sidebar.left").font(.system(size: 14))
                        .foregroundStyle(corTexto.isEmpty ? Self.cor(cs, escuro: 0xA8A8A8, claro: 0x6E6E6E) : Color(hex: corTexto))
                        .frame(width: 32, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(T("Abrir a barra inteira"))
                .frame(maxWidth: .infinity).padding(.leading, Self.sobra).padding(.bottom, 10)
            }
        }
        // Arrastando, a barra não abre: um site solto aqui já vai para os favoritos (ou, ocultos, para o espaço).
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color(hex: store.active.colorHex), lineWidth: 2)
                .padding(2).opacity(alvo ? 1 : 0).animation(.easeOut(duration: 0.12), value: alvo).allowsHitTesting(false)
        }
        .dropDestination(for: Solto.self) { itens, _ in mostrarFavoritos ? state.favoritar(itens) : state.guardar(itens) } isTargeted: { alvo = $0 }
    }

    private func icone(_ url: String, _ nome: String, ativo: Bool) -> some View {
        nomeado(nome) { Favicon(url: url, size: lado) }
            .background {
                if ativo {
                    // Só o ícone: a bola do Safari. Com o nome, um cartão que abraça os dois.
                    let f = RoundedRectangle(cornerRadius: nomes ? 9 : 24, style: nomes ? .continuous : .circular)
                    f.fill(cs == .dark ? Color.black.opacity(0.18) : .white)
                        .overlay(f.fill(Color(hex: destaque.isEmpty ? store.active.colorHex : destaque).opacity(corNaAba ? (cs == .dark ? 0.38 : 0.26) : 0)))
                        .overlay(f.strokeBorder(Self.veu(cs, escuro: 0.19, claro: 0.063), lineWidth: 1))
                        .frame(width: nomes ? nil : lado + 18, height: nomes ? nil : lado + 18)
                        .padding(.vertical, nomes ? -5 : 0)
                }
            }
            .contentShape(Rectangle())
    }

    /// O ícone, com o nome embaixo quando a pessoa quer.
    @ViewBuilder private func nomeado<V: View>(_ nome: String, @ViewBuilder _ v: () -> V) -> some View {
        if nomes {
            VStack(spacing: 3) {
                v()
                Text(nome).font(.letra(fonteFaixa.isEmpty ? fonte : fonteFaixa, 9 * tamanhoTexto, .medium)).lineLimit(1)
                    .foregroundStyle(corTexto.isEmpty ? Self.veu(cs, escuro: 0.78, claro: 0.7) : Color(hex: corTexto))
                    .padding(.horizontal, 2)
            }
            .frame(width: largura)
        } else { v().frame(width: largura) }
    }

    /// Por cima de qualquer cor de fundo: um tanto de branco no escuro, de preto no claro.
    static func veu(_ cs: ColorScheme, escuro: Double, claro: Double) -> Color {
        cs == .dark ? .white.opacity(escuro) : .black.opacity(claro)
    }

    static func cor(_ cs: ColorScheme, escuro: UInt32, claro: UInt32) -> Color {
        let v = cs == .dark ? escuro : claro
        return Color(red: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

extension View {
    /// Botão de verdade: nas linhas, um `onTapGesture` perdia parte dos cliques quando a barra se redesenhava.
    /// Desligado, o conteúdo fica solto (um campo de texto não pode viver dentro de um botão).
    @ViewBuilder func botao(_ ligado: Bool = true, _ acao: @escaping () -> Void) -> some View {
        if ligado { Button(action: acao) { contentShape(Rectangle()) }.buttonStyle(.plain) } else { self }
    }
}

private struct PastaNaBarrinha: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    let alvo: AlvoAoLado
    let links: [Link]
    let nome: String
    var vista: PastaVista?
    var lado: CGFloat = 26
    @Local private var area = CGRect.zero

    var body: some View {
        MiniPasta(links: links, lado: lado, vista: vista).help(nome)
            .frame(width: lado + 12, height: lado)
            .botao {
                if Prefs.favoritosComo.abreAoLado { FavoritosAoLado.shared.alternar(alvo, area) }
                else {
                    if store.favoritosFechados { store.alternarFavoritos() }
                    if case .pasta(let p) = alvo { store.enfeitar(p) { $0.aberta = true } }
                    if state.mini { SidebarController.shared.toggle() }
                }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { area = $0 }
            .accessibilityElement().accessibilityLabel(nome).accessibilityAddTraits(.isButton)
    }
}

/// A cor de texto escolhida nos Ajustes, na barra aberta e nas listas ao lado dela.
struct CorDoTexto: ViewModifier {
    @AppStorage("corTexto") private var cor = ""
    func body(content: Content) -> some View {
        content.foregroundStyle(cor.isEmpty ? AnyShapeStyle(.foreground) : AnyShapeStyle(Color(hex: cor)))
    }
}

/// Conteúdo da barra lateral: a barra inteira ou a barrinha, com troca suave por opacidade.
/// A barra inteira tem largura fixa para não se espremer enquanto o painel abre.
struct RaizDaBarra: View {
    @EnvironmentObject var state: AppState
    @AppStorage("fonte") private var fonte = ""
    @AppStorage("tamanhoTexto") private var tamanhoTexto = 1.0
    @AppStorage("linhas") private var linhas = AlturaDasLinhas.normal
    @AppStorage("cantos") private var cantos = Cantos.suaves
    @AppStorage("fonteLista") private var fonteLista = ""
    @AppStorage("tamanhoTextoLista") private var tamanhoTextoLista = 1.0

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Recolhida há um tempo, a barra inteira sai da memória; volta quando o mouse chega.
            if !state.emRepouso && (!state.mini || state.montada) {
                SidebarView()
                    .id("\(fonte) \(tamanhoTexto) \(linhas) \(cantos) \(fonteLista) \(tamanhoTextoLista)")
                    .modifier(CorDoTexto())
                    .environment(\.layoutDirection, Idioma.direcao)
                    .frame(width: state.larguraCheia)
                    .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .opacity(state.mini ? 0 : 1)
                    .allowsHitTesting(!state.mini)
            }
            // Sempre montada, só troca a opacidade: saindo da tela com transição, um vaivém rápido do mouse
            // podia deixar a barrinha presa por cima da barra aberta.
            if !state.emRepouso && Prefs.placement == .attached && Prefs.autoEsconder {
                Barrinha().frame(width: state.larguraMini).frame(maxHeight: .infinity)
                    .opacity(state.mini ? 1 : 0).allowsHitTesting(state.mini).accessibilityHidden(!state.mini)
                    .contextMenu {
                        Picker(T("Barra lateral"), selection: Binding(get: { Prefs.modoBarra }, set: {
                            Prefs.modoBarra = $0
                            SidebarController.shared.hide(); SidebarController.shared.relayout()
                        })) { ForEach(ModoBarra.allCases) { Text($0.nome).tag($0) } }.pickerStyle(.inline)
                        Button(T("Ajustes…")) { SettingsWindow.shared.show(.barra) }
                    }
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
        // A barra cresce da esquerda; só o conteúdo segue a direção do idioma.
        .environment(\.layoutDirection, .leftToRight)
        .animation(.easeOut(duration: 0.12), value: state.mini)
    }
}
