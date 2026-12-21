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

/// Pasta de favoritos no topo da barra: ícones ou lista dentro dela, ou uma linha que abre a lista ao lado.
struct PastaFavoritos: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs
    @AppStorage("destaque") private var destaque = ""
    @AppStorage("mostrarFavoritos") private var mostrar = true
    @AppStorage("favoritosComo") private var como = FavoritosComo.icones
    @Local private var hover = false
    @Local private var alvo = false
    @Local private var area = CGRect.zero

    var body: some View {
        let links = store.pinned, aoLado = como == .lado
        let fechada = aoLado || store.favoritosFechados
        let cor = Color(hex: destaque.isEmpty ? store.active.colorHex : destaque)
        VStack(spacing: 0) {
            cabecalho(links, fechada, cor)
            if !fechada {
                Group {
                    if links.isEmpty { FavoritosVazios() }
                    else if como == .lista { FavoritesList(links: links).transition(.opacity) }
                    else { FavoritesGrid(links: links).transition(.opacity) }
                }
                .padding(.horizontal, 7).padding(.bottom, 7)
                .transition(.opacity.combined(with: .offset(y: -6)))
            }
        }
        .background(Theme.fill(aoLado && state.favoritosAoLado ? .tileHover : .tile, cs), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(alvo ? cor : .primary.opacity(0.06), lineWidth: alvo ? 2 : 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .animation(.easeOut(duration: 0.12), value: alvo)
        .onHover { hover = $0 }
        .dropDestination(for: Solto.self) { itens, _ in state.favoritar(itens) } isTargeted: { alvo = $0 }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { area = $0 }
        .onChange(of: como) { FavoritosAoLado.shared.fechar() }
    }

    private func cabecalho(_ links: [Link], _ fechada: Bool, _ cor: Color) -> some View {
        let botoes = hover || links.isEmpty
        return HStack(spacing: 9) {
            EstrelaFavoritos(cor: cor)
            Text(T("Favoritos")).font(.system(size: 13.5, weight: .semibold)).lineLimit(1).layoutPriority(1)
            Spacer(minLength: 0)
            // Sempre montados: um menu que some junto com o mouse perderia a escolha.
            ZStack(alignment: .trailing) {
                // Menos ícones quando o título é comprido, para ele nunca ser cortado.
                ViewThatFits(in: .horizontal) {
                    ForEach([4, 3, 2], id: \.self) { n in
                        HStack(spacing: 5) {
                            if fechada { ForEach(links.prefix(n)) { Favicon(url: $0.url, size: 14) } }
                        }
                    }
                }
                .opacity(botoes ? 0 : 1)
                HStack(spacing: 2) {
                    Menu {
                        Picker(T("Favoritos"), selection: $como.animation(Theme.spring)) {
                            ForEach(FavoritosComo.allCases) { Label($0.nome, systemImage: $0.simbolo).tag($0) }
                        }
                        .pickerStyle(.inline).labelsHidden()
                    } label: {
                        Image(systemName: como.simbolo).font(.system(size: 11, weight: .medium)).frame(width: 25, height: 25)
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().foregroundStyle(.secondary).help(como.nome)
                    IconButton("plus", size: 11, help: T("Adicionar aos favoritos")) { state.favoritarAtual() }
                }
                .opacity(botoes ? 1 : 0).allowsHitTesting(botoes)
            }
            Image(systemName: "chevron.forward").font(.system(size: 9, weight: .semibold)).foregroundStyle(.tertiary)
                .rotationEffect(.degrees(giro(fechada)))
        }
        .padding(.leading, 9).padding(.trailing, 11).frame(height: 40)
        .contentShape(Rectangle())
        .onTapGesture {
            if como == .lado { FavoritosAoLado.shared.alternar(area) } else { withAnimation(Theme.spring) { store.alternarFavoritos() } }
        }
        .contextMenu {
            Button(T("Adicionar aos favoritos")) { state.favoritarAtual() }
            if !links.isEmpty { Button(T("Abrir todos os links")) { links.forEach(state.open) } }
            // Em linha, já vem com separadores em volta.
            Picker(T("Favoritos"), selection: $como.animation(Theme.spring)) {
                ForEach(FavoritosComo.allCases) { Text($0.nome).tag($0) }
            }
            .pickerStyle(.inline).labelsHidden()
            Button(T("Ocultar os favoritos")) { withAnimation(Theme.spring) { mostrar = false } }
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }

    /// A seta aponta para baixo com a pasta aberta e, ao lado, para onde a lista abre.
    private func giro(_ fechada: Bool) -> Double {
        let direitaParaEsquerda = Idioma.direcao == .rightToLeft
        if como == .lado { return (Prefs.side == .left) == direitaParaEsquerda ? 180 : 0 }
        return fechada ? 0 : direitaParaEsquerda ? -90 : 90
    }
}

private struct EstrelaFavoritos: View {
    let cor: Color
    var body: some View {
        Image(systemName: "star.fill").font(.system(size: 10.5, weight: .bold)).foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(cor.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

private struct FavoritosVazios: View {
    var body: some View {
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

/// A lista que abre ao lado da barra. Clicar num site abre e fecha a lista.
struct PainelFavoritos: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @AppStorage("destaque") private var destaque = ""

    var body: some View {
        let links = store.pinned
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 9) {
                EstrelaFavoritos(cor: Color(hex: destaque.isEmpty ? store.active.colorHex : destaque))
                Text(T("Favoritos")).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 0)
                IconButton("plus", size: 11, help: T("Adicionar aos favoritos")) { state.favoritarAtual() }
            }
            .padding(.horizontal, 9).frame(height: 30)
            if links.isEmpty { FavoritosVazios() } else { FavoritesList(links: links, maximo: 12) { FavoritosAoLado.shared.fechar() } }
        }
        .padding(8).frame(width: 280)
        .dropDestination(for: Solto.self) { itens, _ in state.favoritar(itens) }
    }
}

/// Abre e fecha a lista ao lado da barra ou da barrinha. É um `NSPopover` só para as duas, que decide
/// aqui o que o fecha: clique fora, Esc, abrir um site, a barra recolher ou outro clique na pasta.
@MainActor
final class FavoritosAoLado: NSObject, NSPopoverDelegate {
    static let shared = FavoritosAoLado()
    private var pop: NSPopover?
    private var monitores: [Any] = []
    var janela: NSWindow? { pop?.contentViewController?.view.window }

    /// `area`: a pasta (ou o ícone da barrinha) que foi clicada, medida a partir do alto da barra.
    func alternar(_ area: CGRect) {
        if pop != nil { return fechar() }
        guard let v = SidebarController.shared.vista else { return }
        let state = AppState.shared
        let host = NSHostingController(rootView: PainelFavoritos().environmentObject(state.store).environmentObject(state)
            .environment(\.layoutDirection, Idioma.direcao))
        host.sizingOptions = .preferredContentSize
        let p = NSPopover()
        p.behavior = .applicationDefined
        p.contentViewController = host
        p.delegate = self
        let r = v.isFlipped ? area : NSRect(x: area.minX, y: v.bounds.height - area.maxY, width: area.width, height: area.height)
        p.show(relativeTo: r, of: v, preferredEdge: Prefs.side == .left ? .maxX : .minX)
        pop = p
        state.favoritosAoLado = true
        // Clique fora ou Esc fecha. O clique na própria pasta fica com ela, senão fecharia e abriria de novo.
        monitores = [
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated { self?.fechar() }
            },
            NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self, weak v] e in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if e.type == .keyDown {
                        if e.keyCode == 53 && AppState.shared.editingID == nil { self.fechar() }
                    } else if e.window === v?.window {
                        if let v, !r.contains(v.convert(e.locationInWindow, from: nil)) { self.fechar() }
                    } else if let w = e.window, !self.dentro(w) { self.fechar() }
                }
                return e
            },
        ].compactMap { $0 }
    }

    /// Na lista ou numa janelinha aberta a partir dela (Memória Leve do site).
    private func dentro(_ w: NSWindow) -> Bool {
        var atual: NSWindow? = w
        while let a = atual { if a === janela { return true }; atual = a.parent }
        return false
    }

    func fechar() { pop?.performClose(nil) }

    func popoverDidClose(_ n: Notification) {
        monitores.forEach(NSEvent.removeMonitor); monitores = []
        pop = nil
        AppState.shared.favoritosAoLado = false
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
    var maximo = 8
    var aoAbrir: () -> Void = {}
    private static let linha: CGFloat = 34

    var body: some View {
        let lista = VStack(spacing: 2) { ForEach(links) { FavoriteRow(link: $0, aoAbrir: aoAbrir) } }
        if links.count > maximo {
            ScrollView { lista }.scrollIndicators(.never).frame(height: (Self.linha + 2) * (CGFloat(maximo) + 0.5))
        } else { lista }
    }

    private struct FavoriteRow: View {
        @EnvironmentObject var store: Store
        @EnvironmentObject var state: AppState
        @AppStorage("destaque") private var destaque = ""
        let link: Link
        let aoAbrir: () -> Void
        @Local private var alvo = false

        var body: some View {
            LinkRow(link: link, altura: FavoritesList.linha, aoAbrir: aoAbrir)
                // Soltar em cima: fica no lugar deste, como nos ícones.
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color(hex: destaque.isEmpty ? store.active.colorHex : destaque), lineWidth: 2)
                        .opacity(alvo ? 1 : 0).allowsHitTesting(false)
                }
                .dropDestination(for: Solto.self) { itens, _ in state.favoritar(itens, noLugarDe: link.id) } isTargeted: { alvo = $0 }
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
            // Soltar em cima de outro favorito: fica no lugar dele.
            .dropDestination(for: Solto.self) { itens, _ in state.favoritar(itens, noLugarDe: link.id) } isTargeted: { alvo = $0 }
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
