import CoreTransferable
import SwiftUI

/// O que pode ser solto numa pasta: um link da barra (vai pelo id) ou um site de qualquer lugar.
enum Solto: Transferable, Equatable {
    case salvo(UUID), site(String)

    static func ler(_ s: String) -> Solto { UUID(uuidString: s).map(Solto.salvo) ?? .site(s) }

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(importing: { (u: URL) in Solto.site(u.absoluteString) })
        ProxyRepresentation(importing: { (s: String) in Solto.ler(s) })
    }
}

/// Pasta de favoritos no topo da barra. Aberta: os sites em ícones ou em lista. Fechada: uma linha só, com os ícones.
struct PastaFavoritos: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs
    @AppStorage("destaque") private var destaque = ""
    @AppStorage("mostrarFavoritos") private var mostrar = true
    @AppStorage("favoritosEmLista") private var emLista = false
    @Local private var hover = false
    @Local private var alvo = false

    var body: some View {
        let links = store.pinned, fechada = store.favoritosFechados
        let cor = Color(hex: destaque.isEmpty ? store.active.colorHex : destaque)
        VStack(spacing: 0) {
            cabecalho(links, fechada, cor)
            if !fechada {
                Group {
                    if links.isEmpty { vazia }
                    else if emLista { FavoritesList(links: links).transition(.opacity) }
                    else { FavoritesGrid(links: links).transition(.opacity) }
                }
                .padding(.horizontal, 7).padding(.bottom, 7)
                .transition(.opacity.combined(with: .offset(y: -6)))
            }
        }
        .background(Theme.fill(.tile, cs), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(alvo ? cor : .primary.opacity(0.06), lineWidth: alvo ? 2 : 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .animation(.easeOut(duration: 0.12), value: alvo)
        .onHover { hover = $0 }
        .dropDestination(for: Solto.self) { itens, _ in state.favoritar(itens) } isTargeted: { alvo = $0 }
    }

    private func cabecalho(_ links: [Link], _ fechada: Bool, _ cor: Color) -> some View {
        HStack(spacing: 9) {
            Image(systemName: "star.fill").font(.system(size: 10.5, weight: .bold)).foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(cor.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            Text(T("Favoritos")).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
            Spacer(minLength: 0)
            if hover && !fechada && !links.isEmpty {
                IconButton(emLista ? "square.grid.2x2" : "list.bullet", size: 11, help: emLista ? T("Ícones") : T("Lista")) {
                    withAnimation(Theme.spring) { emLista.toggle() }
                }
                .padding(.trailing, -7)
            }
            if hover || links.isEmpty {
                IconButton("plus", size: 11, help: T("Adicionar aos favoritos")) { state.favoritarAtual() }
            } else if fechada {
                HStack(spacing: 5) {
                    ForEach(links.prefix(4)) { Favicon(url: $0.url, size: 14) }
                }
                .transition(.opacity)
            }
            Image(systemName: "chevron.forward").font(.system(size: 9, weight: .semibold)).foregroundStyle(.tertiary)
                .rotationEffect(.degrees(fechada ? 0 : (Idioma.direcao == .rightToLeft ? -90 : 90)))
        }
        .padding(.leading, 9).padding(.trailing, 11).frame(height: 40)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(Theme.spring) { store.alternarFavoritos() } }
        .contextMenu {
            Button(T("Adicionar aos favoritos")) { state.favoritarAtual() }
            if !links.isEmpty { Button(T("Abrir todos os links")) { links.forEach(state.open) } }
            // Em linha, já vem com separadores em volta.
            Picker(T("Favoritos"), selection: $emLista.animation(Theme.spring)) {
                Text(T("Ícones")).tag(false); Text(T("Lista")).tag(true)
            }
            .pickerStyle(.inline).labelsHidden()
            Button(T("Ocultar os favoritos")) { withAnimation(Theme.spring) { mostrar = false } }
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }

    private var vazia: some View {
        // Espaço que não quebra: o + nunca fica sozinho na segunda linha.
        Text(T("Arraste um site para cá ou clique em +.").replacingOccurrences(of: " +", with: "\u{A0}+"))
            .font(.system(size: 11.5)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10).padding(.vertical, 12).frame(maxWidth: .infinity)
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(.primary.opacity(0.16), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
    }
}

struct FavoritesGrid: View {
    let links: [Link]
    private static let linha: CGFloat = 50, maximo = 4

    var body: some View {
        let colunas = links.count <= 2 ? max(links.count, 1) : 3
        let linhas = (links.count + colunas - 1) / colunas
        let grade = LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: colunas), spacing: 6) {
            ForEach(Array(links.enumerated()), id: \.element.id) { i, link in
                FavoriteTile(link: link, number: i + 1)
            }
        }
        // Muitos favoritos: a pasta para de crescer e rola por dentro, sem empurrar as abas.
        if linhas > Self.maximo {
            ScrollView { grade }.scrollIndicators(.never).frame(height: Self.linha * (CGFloat(Self.maximo) + 0.5))
        } else { grade }
    }
}

/// Favoritos com nome, um por linha: a mesma linha das abas salvas, um pouco mais baixa.
struct FavoritesList: View {
    let links: [Link]
    private static let linha: CGFloat = 34, maximo = 8

    var body: some View {
        let lista = VStack(spacing: 2) { ForEach(links) { FavoriteRow(link: $0) } }
        if links.count > Self.maximo {
            ScrollView { lista }.scrollIndicators(.never).frame(height: (Self.linha + 2) * (CGFloat(Self.maximo) + 0.5))
        } else { lista }
    }

    private struct FavoriteRow: View {
        @EnvironmentObject var store: Store
        @EnvironmentObject var state: AppState
        @AppStorage("destaque") private var destaque = ""
        let link: Link
        @Local private var alvo = false

        var body: some View {
            LinkRow(link: link, altura: FavoritesList.linha)
                // Soltar em cima: entra antes deste, onde aparece a linha.
                .overlay(alignment: .top) {
                    Capsule().fill(Color(hex: destaque.isEmpty ? store.active.colorHex : destaque))
                        .frame(height: 2).offset(y: -2).opacity(alvo ? 1 : 0).allowsHitTesting(false)
                }
                .dropDestination(for: Solto.self) { itens, _ in state.favoritar(itens, antesDe: link.id) } isTargeted: { alvo = $0 }
        }
    }
}

struct FavoriteTile: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs
    let link: Link
    let number: Int
    @Local private var hover = false
    @Local private var pressed = false
    @Local private var alvo = false
    @AppStorage("destaque") private var destaque = ""

    var body: some View {
        let active = state.activeURL?.urlKey == link.url.urlKey
        let open = !state.liveMatches(link).isEmpty
        let tint = Color(hex: destaque.isEmpty ? store.active.colorHex : destaque)
        Favicon(url: link.url, size: 18)
            .opacity(open || active ? 1 : 0.8)
            .frame(maxWidth: .infinity).frame(height: 44)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(active ? AnyShapeStyle(tint.opacity(cs == .dark ? 0.28 : 0.22)) : AnyShapeStyle(Theme.fill(hover ? .tileHover : .tile, cs)))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(tint.opacity(0.9), lineWidth: 2).opacity(active || alvo ? 1 : 0)
            }
            .overlay(alignment: .topTrailing) {
                if hover && number <= 9 {
                    Text("⌘\(number)").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(.secondary).padding(4)
                }
            }
            .scaleEffect(pressed ? 0.94 : 1)
            .animation(.easeOut(duration: 0.12), value: hover)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: pressed)
            .onHover { hover = $0 }
            .help("\(link.title)\n\(link.host)")
            .accessibilityElement().accessibilityLabel(link.title).accessibilityAddTraits(.isButton)
            .onTapGesture {
                pressed = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { pressed = false }
                state.activate(link)
            }
            .draggable(link.id.uuidString)
            // Soltar em cima de outro favorito: entra antes dele.
            .dropDestination(for: Solto.self) { itens, _ in state.favoritar(itens, antesDe: link.id) } isTargeted: { alvo = $0 }
            .contextMenu { LinkMenu(link: link) }
    }
}

/// Pasta fechada na barrinha: quatro ícones pequenos num quadradinho.
struct MiniPasta: View {
    let links: [Link]
    let lado: CGFloat
    @Environment(\.colorScheme) private var cs

    var body: some View {
        let i = (lado - 8) / 2
        let quatro = Array(links.prefix(4))
        VStack(spacing: 2) {
            ForEach(0..<2, id: \.self) { l in
                HStack(spacing: 2) {
                    ForEach(0..<2, id: \.self) { c in
                        let n = l * 2 + c
                        if n < quatro.count { Favicon(url: quatro[n].url, size: i) } else { Color.clear.frame(width: i, height: i) }
                    }
                }
            }
        }
        .frame(width: lado, height: lado)
        .background(Barrinha.cor(cs, escuro: 0x3A3A3A, claro: 0xD9D9D9), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}
