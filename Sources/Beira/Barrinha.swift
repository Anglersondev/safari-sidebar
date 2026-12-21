import AppKit
import SwiftUI

/// Barra recolhida: imita a faixa de abas verticais do Safari (mesma largura, cor, ícones e
/// seleção redonda) e fica por cima dela. Passar o mouse abre a barra inteira.
struct Barrinha: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs

    @AppStorage("mostrarFavoritos") private var mostrarFavoritos = true
    @AppStorage("favoritosComo") private var favoritosComo = FavoritosComo.icones
    @Local private var alvo = false
    @ObservedObject private var safari = FavoritosDoSafari.shared
    private var favoritos: [ItemDePasta] { mostrarFavoritos ? store.favoritos : [] }

    private var abas: [LiveTab] { state.abasDaqui.filter { $0.window == 1 } }

    var body: some View {
        ZStack(alignment: .trailing) {
            // Tem de ser a cor exata da faixa do Safari, medida na tela: ao lado e embaixo a barrinha deixa uma
            // folga (para arrastar a borda das abas e o canto da janela), que só some com a cor igual.
            Self.cor(cs, escuro: 0x262626, claro: 0xDEDEDE)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 17) {
                    // Muitos, ou recolhidos: uma pastinha só, para as abas continuarem à vista.
                    if !favoritos.isEmpty && (store.favoritosFechados || favoritosComo == .lado || favoritos.count > 5) {
                        PastaNaBarrinha(alvo: .favoritos, links: favoritos.compactMap(\.link), nome: T("Favoritos"))
                    } else {
                        ForEach(favoritos) { i in
                            switch i {
                            case .link(let l): icone(l.url, ativo: false).help(l.title).botao { state.activate(l) }
                            case .pasta(let p):
                                if let v = store.pasta(p) { PastaNaBarrinha(alvo: .pasta(p), links: store.itens(p).compactMap(\.link), nome: v.nome, vista: v) }
                            }
                        }
                    }
                    if !favoritos.isEmpty && !abas.isEmpty {
                        Rectangle().fill(Self.cor(cs, escuro: 0x484848, claro: 0xD6D6D6)).frame(width: 20, height: 1)
                    }
                    ForEach(abas) { t in
                        icone(t.url, ativo: t.active).help(t.title).botao { BrowserBridge.focus(t) }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 14).padding(.bottom, 24)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .safeAreaInset(edge: .bottom) {
                Button { SidebarController.shared.toggle() } label: {
                    Image(systemName: "sidebar.left").font(.system(size: 14))
                        .foregroundStyle(Self.cor(cs, escuro: 0xA8A8A8, claro: 0x6E6E6E))
                        .frame(width: 32, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(T("Abrir a barra inteira"))
                .frame(maxWidth: .infinity).padding(.bottom, 10)
            }
            // A linha que separa a faixa da página é a do próprio Safari, deixada à vista.
        }
        // Arrastando, a barra não abre: um site solto aqui já vai para os favoritos (ou, ocultos, para o espaço).
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color(hex: store.active.colorHex), lineWidth: 2)
                .padding(2).opacity(alvo ? 1 : 0).animation(.easeOut(duration: 0.12), value: alvo).allowsHitTesting(false)
        }
        .dropDestination(for: Solto.self) { itens, _ in mostrarFavoritos ? state.favoritar(itens) : state.guardar(itens) } isTargeted: { alvo = $0 }
    }

    private func icone(_ url: String, ativo: Bool) -> some View {
        Favicon(url: url, size: 20)
            .frame(width: 20, height: 20)
            .background {
                if ativo {
                    Circle().fill(Self.cor(cs, escuro: 0x1F1F1F, claro: 0xFFFFFF))
                        .overlay(Circle().strokeBorder(Self.cor(cs, escuro: 0x4F4F4F, claro: 0xD0D0D0), lineWidth: 1))
                        .frame(width: 38, height: 38)
                }
            }
            .frame(width: 38, height: 20)
            .contentShape(Rectangle())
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

/// Clicar abre a lista ao lado da barrinha.
private struct PastaNaBarrinha: View {
    let alvo: AlvoAoLado
    let links: [Link]
    let nome: String
    var vista: PastaVista?
    @Local private var area = CGRect.zero

    var body: some View {
        MiniPasta(links: links, lado: 26, vista: vista).help(nome)
            .frame(width: 38, height: 26)
            .botao { FavoritosAoLado.shared.alternar(alvo, area) }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { area = $0 }
            .accessibilityElement().accessibilityLabel(nome).accessibilityAddTraits(.isButton)
    }
}

/// Conteúdo da barra lateral: a barra inteira ou a barrinha, com troca suave por opacidade.
/// A barra inteira tem largura fixa para não se espremer enquanto o painel abre.
struct RaizDaBarra: View {
    @EnvironmentObject var state: AppState
    @AppStorage("fonte") private var fonte = ""
    @AppStorage("tamanhoTexto") private var tamanhoTexto = 1.0
    @AppStorage("linhas") private var linhas = AlturaDasLinhas.normal

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Recolhida há um tempo, a barra inteira sai da memória; volta quando o mouse chega.
            if !state.mini || state.montada {
                SidebarView()
                    .id("\(fonte) \(tamanhoTexto) \(linhas)")
                    .environment(\.layoutDirection, Idioma.direcao)
                    .frame(width: state.larguraCheia)
                    .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .opacity(state.mini ? 0 : 1)
                    .allowsHitTesting(!state.mini)
            }
            // Sempre montada, só troca a opacidade: saindo da tela com transição, um vaivém rápido do mouse
            // podia deixar a barrinha presa por cima da barra aberta.
            if Prefs.placement == .attached {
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
