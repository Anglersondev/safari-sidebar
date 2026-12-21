import SwiftUI

/// Uma pasta da barra: criada aqui ou vinda dos favoritos do Safari.
enum PastaRef: Hashable {
    case minha(UUID), safari(String)
    /// Só a do Safari usa: a cor, o ícone e se está aberta ficam guardados aqui, porque o arquivo dele não muda.
    var id: String { switch self { case .minha(let u): u.uuidString; case .safari(let s): s } }
}

enum ItemDePasta: Identifiable {
    case link(Link), pasta(PastaRef)
    var id: String { switch self { case .link(let l): "l" + l.id.uuidString; case .pasta(let p): "p" + p.id } }
    var link: Link? { if case .link(let l) = self { l } else { nil } }
}

struct PastaVista {
    var nome: String
    var cor: String?
    var simbolo: String?
    var aberta: Bool
}

@MainActor
extension Store {
    func pasta(_ p: PastaRef) -> PastaVista? {
        switch p {
        case .minha(let id):
            return active.folders.first { $0.id == id }.map { PastaVista(nome: $0.name, cor: $0.colorHex, simbolo: $0.symbol, aberta: !$0.collapsed) }
        case .safari(let id):
            let e = library.pastasDoSafari?[id]
            return FavoritosDoSafari.shared.item(id).map { PastaVista(nome: $0.titulo, cor: e?.cor, simbolo: e?.simbolo, aberta: e?.aberta ?? false) }
        }
    }

    func itens(_ p: PastaRef) -> [ItemDePasta] {
        switch p {
        case .minha(let id): return folders(parent: id).map { .pasta(.minha($0.id)) } + links(in: id).map(ItemDePasta.link)
        case .safari(let id): return Self.itens(FavoritosDoSafari.shared.item(id)?.filhos ?? [])
        }
    }

    static func itens(_ l: [ItemDoSafari]) -> [ItemDePasta] {
        l.compactMap { i in i.filhos != nil ? .pasta(.safari(i.id)) : i.link.map(ItemDePasta.link) }
    }

    /// Tudo o que aparece em Favoritos: os guardados aqui e, depois, os do Safari que ainda não estão neles.
    var favoritos: [ItemDePasta] {
        let meus = pinned
        guard Prefs.favoritosDoSafari else { return meus.map(ItemDePasta.link) }
        let ja = Set(meus.map { $0.url.urlKey })
        return meus.map(ItemDePasta.link) + Self.itens(FavoritosDoSafari.shared.itens.filter { i in i.url.map { !ja.contains($0.urlKey) } ?? true })
    }

    func enfeitar(_ p: PastaRef, _ muda: (inout Enfeite) -> Void) {
        switch p {
        case .minha(let id):
            guard let i = library.spaces[activeIndex].folders.firstIndex(where: { $0.id == id }) else { return }
            let f = library.spaces[activeIndex].folders[i]
            var e = Enfeite(cor: f.colorHex, simbolo: f.symbol, aberta: !f.collapsed)
            muda(&e)
            library.spaces[activeIndex].folders[i].colorHex = e.cor
            library.spaces[activeIndex].folders[i].symbol = e.simbolo
            library.spaces[activeIndex].folders[i].collapsed = !(e.aberta ?? false)
        case .safari(let id):
            var e = library.pastasDoSafari?[id] ?? Enfeite()
            muda(&e)
            library.pastasDoSafari = (library.pastasDoSafari ?? [:]).merging([id: e]) { $1 }
        }
    }

    func tem(_ link: UUID) -> Bool { active.links.contains { $0.id == link } }
    /// O que vai junto ao arrastar: o que é daqui vai pelo id; o do Safari, como um site.
    func arrasto(_ l: Link) -> String { tem(l.id) ? l.id.uuidString : l.url }
}

struct IconeDePasta: View {
    let vista: PastaVista
    var aberta: Bool?
    var tamanho: CGFloat = 13

    var body: some View {
        if let s = vista.simbolo {
            SpaceIcon(symbol: s, size: tamanho + 1, tint: tinta, filled: true)
        } else {
            Image(systemName: vista.cor == nil && !(aberta ?? vista.aberta) ? "folder" : "folder.fill")
                .font(.system(size: tamanho)).foregroundStyle(tinta)
        }
    }
    private var tinta: Color { vista.cor.map { Color(hex: $0) } ?? .secondary }
}

/// Cor e ícone, no botão direito de um espaço ou de uma pasta.
struct MenuCorEIcone: View {
    let cor: String?
    var padrao = false   // pastas podem voltar ao desenho comum
    let mudarCor: (String?) -> Void
    let mudarIcone: (String?) -> Void

    var body: some View {
        Menu(T("Cor")) {
            if padrao { Button(T("Padrão")) { mudarCor(nil) }; Divider() }
            ForEach(Theme.palette, id: \.hex) { p in
                Button { mudarCor(p.hex) } label: {
                    Label { Text(T(p.name)) } icon: { Image(nsImage: Self.bola(p.hex, marcada: cor == p.hex)) }
                }
            }
            Divider()
            Button(T("Outra cor…")) { SeletorCor.shared.abrir(cor ?? Theme.palette[0].hex) { mudarCor($0) } }
        }
        Menu(T("Ícone")) {
            if padrao { Button(T("Padrão")) { mudarIcone(nil) }; Divider() }
            ForEach(Theme.emojis, id: \.self) { e in Button(e) { mudarIcone(e) } }
            Divider()
            ForEach(Theme.symbols, id: \.self) { s in Button { mudarIcone(s) } label: { Label(s, systemImage: s) } }
        }
    }

    /// Um símbolo do sistema sairia cinza no menu: a bolinha é desenhada na cor de verdade.
    static func bola(_ hex: String, marcada: Bool) -> NSImage {
        let i = NSImage(size: NSSize(width: 14, height: 14), flipped: false) { r in
            NSColor(Color(hex: hex)).setFill()
            NSBezierPath(ovalIn: r.insetBy(dx: 1, dy: 1)).fill()
            if marcada { NSColor.white.setFill(); NSBezierPath(ovalIn: r.insetBy(dx: 4.5, dy: 4.5)).fill() }
            return true
        }
        i.isTemplate = false
        return i
    }
}

/// Uma pasta e, aberta, o que tem nela. Passar o mouse mostra ao lado; clicar abre embaixo.
struct NoDePasta: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @ObservedObject private var safari = FavoritosDoSafari.shared
    @AppStorage("pastaAoPassar") private var aoPassar = true
    let ref: PastaRef
    var altura = Theme.rowHeight
    /// Já dentro da lista ao lado: ali as pastas só abrem embaixo.
    var noPainel = false
    var aoAbrir: () -> Void = {}
    @Local private var targeted = false
    @Local private var area = CGRect.zero

    var body: some View {
        if let v = store.pasta(ref) {
            VStack(alignment: .leading, spacing: 2) {
                linha(v)
                if v.aberta {
                    VStack(alignment: .leading, spacing: 2) {
                        ListaDeItens(itens: store.itens(ref), altura: altura, noPainel: noPainel, aoAbrir: aoAbrir)
                    }
                    .padding(.leading, 14)
                    .transition(.opacity.combined(with: .offset(y: -6)))
                }
            }
        }
    }

    private var minha: UUID? { if case .minha(let id) = ref { id } else { nil } }

    private func linha(_ v: PastaVista) -> some View {
        HStack(spacing: 10) {
            IconeDePasta(vista: v).frame(width: 20)
            if let id = minha, state.editingID == id {
                InlineRename(initial: v.nome) { store.renameFolder(id, to: $0) }
            } else {
                Text(v.nome).font(.system(size: 13.5, weight: .medium)).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").font(.system(size: 9, weight: .semibold)).foregroundStyle(.tertiary)
                .rotationEffect(.degrees(v.aberta ? (Idioma.direcao == .rightToLeft ? -90 : 90) : 0))
        }
        .surfaceRow(targeted: targeted || state.aoLado == .pasta(ref), height: altura)
        .botao(minha == nil || state.editingID != minha) {
            if !noPainel { FavoritosAoLado.shared.fechar() }
            withAnimation(Theme.spring) { store.enfeitar(ref) { $0.aberta = !v.aberta } }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { area = $0 }
        .onHover { if !noPainel && (aoPassar || !$0) { FavoritosAoLado.shared.mouse($0 && !v.aberta, .pasta(ref), area) } }
        .dropDestination(for: Solto.self) { itens, _ in soltar(itens) } isTargeted: { targeted = $0 && minha != nil }
        .contextMenu {
            Button(T("Abrir todos os links")) { store.itens(ref).compactMap(\.link).forEach(state.open) }
            MenuCorEIcone(cor: v.cor, padrao: true, mudarCor: { c in store.enfeitar(ref) { $0.cor = c } }, mudarIcone: { s in store.enfeitar(ref) { $0.simbolo = s } })
            if let id = minha {
                Button(T("Renomear")) { state.editingID = id }
                Button(T("Nova subpasta")) { let f = store.addFolder(name: T("Nova pasta"), parent: id); state.editingID = f.id }
                Divider()
                Button(T("Apagar pasta (links vão para a lixeira)"), role: .destructive) { store.deleteFolder(id) }
            }
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }

    private func soltar(_ itens: [Solto]) -> Bool {
        guard let id = minha else { return false }
        var ok = false
        for i in itens {
            switch i {
            case .salvo(let l): store.update(l) { $0.folderID = id; $0.pinned = false }; ok = true
            case .site(let url): if store.save(title: state.titulo(de: url), url: url, folder: id) != nil { ok = true }
            }
        }
        return ok
    }
}

/// Sites e pastas, um por linha.
struct ListaDeItens: View {
    let itens: [ItemDePasta]
    var altura = Theme.rowHeight
    var noPainel = false
    var aoAbrir: () -> Void = {}

    var body: some View {
        ForEach(itens) { i in
            switch i {
            case .link(let l):
                if l.pinned { FavoriteRow(link: l, altura: altura, aoAbrir: aoAbrir) } else { LinkRow(link: l, altura: altura, aoAbrir: aoAbrir) }
            case .pasta(let p): NoDePasta(ref: p, altura: altura, noPainel: noPainel, aoAbrir: aoAbrir)
            }
        }
    }
}

/// Cresce com o conteúdo até um limite; daí em diante rola por dentro, sem empurrar o resto.
struct Rolavel<C: View>: View {
    let maximo: CGFloat
    let conteudo: C
    @Local private var altura: CGFloat

    init(maximo: CGFloat, estimativa: CGFloat, @ViewBuilder _ conteudo: () -> C) {
        self.maximo = maximo; self.conteudo = conteudo(); _altura = Local(initialValue: estimativa)
    }

    var body: some View {
        ScrollView { LazyVStack(alignment: .leading, spacing: 2) { conteudo }.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { altura = $0 } }
            .scrollIndicators(.never).scrollBounceBehavior(.basedOnSize)
            .frame(height: min(max(altura, 1), maximo))
    }
}
