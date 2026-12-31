import SwiftUI

/// Uma pasta da barra: criada aqui ou vinda dos favoritos do Safari.
enum PastaRef: Hashable {
    case minha(UUID), safari(String)
    /// Só a do Safari usa: a cor, o ícone e se está aberta ficam guardados aqui, porque o arquivo dele não muda.
    var id: String { switch self { case .minha(let u): u.uuidString; case .safari(let s): s } }
    /// Os links soltos dos Favoritos: cor, ícone e tempo ficam guardados como os de uma pasta do Safari.
    static let dosFavoritos = "favoritos"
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
    var fundo: String?

    func estilo(_ padrao: CorDoConteudo) -> CorDoConteudo {
        guard let fundo else { return padrao }
        return fundo.isEmpty ? .pasta : .fundo
    }

    func fundoDosSites(_ padrao: CorDoConteudo, corPadrao: String) -> String? {
        guard estilo(padrao) == .fundo else { return nil }
        return fundo ?? cor ?? (corPadrao.isEmpty ? Theme.azulDasPastas : corPadrao)
    }
}

@MainActor
extension Store {
    func pasta(_ p: PastaRef) -> PastaVista? {
        switch p {
        case .minha(let id):
            return library.spaces.lazy.compactMap { $0.folders.first { $0.id == id } }.first.map { PastaVista(nome: $0.name, cor: $0.colorHex, simbolo: $0.symbol, aberta: !$0.collapsed, fundo: $0.backgroundHex) }
        case .safari(PastaRef.dosFavoritos):
            let e = library.pastasDoSafari?[PastaRef.dosFavoritos]
            return PastaVista(nome: T("Favoritos"), cor: e?.cor, simbolo: e?.simbolo, aberta: !favoritosFechados, fundo: e?.fundo)
        case .safari(let id):
            let e = library.pastasDoSafari?[id]
            return FavoritosDoSafari.shared.item(id).map { PastaVista(nome: $0.titulo, cor: e?.cor, simbolo: e?.simbolo, aberta: e?.aberta ?? false, fundo: e?.fundo) }
        }
    }

    var itensDoEspaco: [ItemDePasta] {
        folders(parent: nil).map { .pasta(.minha($0.id)) } + links(in: nil).map(ItemDePasta.link)
    }

    func itens(_ p: PastaRef) -> [ItemDePasta] {
        switch p {
        case .minha(let id): return folders(parent: id).map { .pasta(.minha($0.id)) } + links(in: id).map(ItemDePasta.link)
        case .safari(let id): return itens(FavoritosDoSafari.shared.item(id)?.filhos ?? [])
        }
    }

    private func itens(_ l: [ItemDoSafari]) -> [ItemDePasta] {
        soltos(l).filter { !oculto($0.chave) }.compactMap { i in i.filhos != nil ? .pasta(.safari(i.id)) : i.link.map(ItemDePasta.link) }
    }

    /// Troca cada pasta solta pelo que tem nela.
    func soltos(_ l: [ItemDoSafari]) -> [ItemDoSafari] {
        l.flatMap { i in if let f = i.filhos, library.pastasDoSafari?[i.id]?.solta == true, !oculto(i.id) { soltos(f) } else { [i] } }
    }
    func soltar(pastaDoSafari id: String, _ sim: Bool = true) { enfeitar(.safari(id)) { $0.solta = sim ? true : nil } }
    /// As que a pessoa soltou e ainda existem no Safari, para poder juntar de novo.
    var pastasSoltas: [ItemDoSafari] {
        (library.pastasDoSafari ?? [:]).filter { $0.value.solta == true && $0.value.oculto != true }.keys.compactMap(FavoritosDoSafari.shared.item).sorted { $0.titulo < $1.titulo }
    }

    // MARK: Tirar daqui o que é do Safari (lá, nada muda)

    func oculto(_ id: String) -> Bool { library.pastasDoSafari?[id]?.oculto ?? false }
    func ocultar(_ id: String, _ sim: Bool = true) { enfeitar(.safari(id)) { $0.oculto = sim ? true : nil } }
    var temOcultos: Bool { library.pastasDoSafari?.values.contains { $0.oculto == true } ?? false }
    func mostrarOcultos() { for (id, e) in library.pastasDoSafari ?? [:] where e.oculto == true { ocultar(id, false) } }

    /// Copia uma pasta do Safari, com as de dentro, para o espaço aberto.
    @discardableResult
    func trazer(pastaDoSafari id: String, dentroDe pai: UUID? = nil) -> UUID? {
        guard let p = FavoritosDoSafari.shared.item(id) else { return nil }
        let ja = folders(parent: pai).first { $0.name == p.titulo }, e = library.pastasDoSafari?[id]
        let f = ja ?? addFolder(name: p.titulo, parent: pai)
        if ja == nil { enfeitar(.minha(f.id)) { $0.cor = e?.cor; $0.fundo = e?.fundo; $0.simbolo = e?.simbolo; $0.aberta = false } }
        for i in p.filhos ?? [] where !oculto(i.chave) {
            if i.filhos != nil { trazer(pastaDoSafari: i.id, dentroDe: f.id) } else if let u = i.url { copiar(title: i.titulo, url: u, folder: f.id) }
        }
        return f.id
    }

    /// Tudo o que aparece em Favoritos: os guardados aqui e, depois, os do Safari que ainda não estão neles.
    var favoritos: [ItemDePasta] {
        let meus = pinned
        guard Prefs.favoritosDoSafari else { return meus.map(ItemDePasta.link) }
        // Um site só aparece uma vez, mesmo que também esteja numa pasta solta.
        var ja = Set(meus.map { $0.url.urlKey })
        return meus.map(ItemDePasta.link) + itens(FavoritosDoSafari.shared.itens).filter { i in i.link.map { ja.insert($0.url.urlKey).inserted } ?? true }
    }

    func suspender(_ p: PastaRef) -> Int? {
        switch p {
        case .minha(let id): library.spaces.lazy.compactMap { $0.folders.first { $0.id == id } }.first?.suspender
        case .safari: nil
        }
    }

    func setSuspender(_ p: PastaRef, _ segundos: Int?) {
        switch p {
        case .minha(let id): setSuspender(folder: id, segundos)
        case .safari: break
        }
    }

    func enfeitar(_ p: PastaRef, _ muda: (inout Enfeite) -> Void) {
        switch p {
        case .minha(let id):
            guard let e = library.spaces.firstIndex(where: { $0.folders.contains { $0.id == id } }),
                  let i = library.spaces[e].folders.firstIndex(where: { $0.id == id }) else { return }
            let f = library.spaces[e].folders[i]
            var enfeite = Enfeite(cor: f.colorHex, fundo: f.backgroundHex, simbolo: f.symbol, aberta: !f.collapsed)
            muda(&enfeite)
            var nova = f
            nova.colorHex = enfeite.cor; nova.backgroundHex = enfeite.fundo; nova.symbol = enfeite.simbolo; nova.collapsed = !(enfeite.aberta ?? false)
            library.spaces[e].folders[i] = nova
        case .safari(let id):
            var e = library.pastasDoSafari?[id] ?? Enfeite()
            muda(&e)
            library.pastasDoSafari = (library.pastasDoSafari ?? [:]).merging([id: e]) { $1 }
        }
    }

    func tem(_ id: UUID) -> Bool { link(id) != nil }
}

struct IconeDePasta: View {
    let vista: PastaVista
    var aberta: Bool?
    var tamanho: CGFloat = 13
    @AppStorage("corPastas") private var padrao = ""
    @AppStorage("fundoIcones") private var fundo = false
    @AppStorage("estiloIcone") private var estilo = EstiloIcone.sozinho

    var body: some View {
        if let s = vista.simbolo, !SpaceIcon.isEmoji(s), estilo == .sozinho {
            let cor = vista.cor ?? (padrao.isEmpty ? nil : padrao)
            SpaceIcon(symbol: s, size: tamanho * 1.3, tint: cor.map { Color(hex: $0) } ?? .primary.opacity(0.75))
                .frame(width: tamanho * 1.6, height: tamanho * 1.6)
                .background((fundo ? vista.cor : nil).map { Color(hex: $0).opacity(0.22) } ?? .clear, in: RoundedRectangle(cornerRadius: tamanho * 0.42, style: .continuous))
        } else if let s = vista.simbolo, SpaceIcon.isEmoji(s) {
            // Emoji não muda de cor: a cor escolhida vai na linha inteira (ou atrás dele, no estilo com fundo nos ícones).
            SpaceIcon(symbol: s, size: tamanho + 1)
                .frame(width: tamanho * 1.6, height: tamanho * 1.6)
                .background((fundo ? vista.cor : nil).map { Color(hex: $0).opacity(0.32) } ?? .clear, in: RoundedRectangle(cornerRadius: tamanho * 0.42, style: .continuous))
        } else {
            DesenhoDePasta(cor: Color(hex: vista.cor ?? (padrao.isEmpty ? Theme.azulDasPastas : padrao)), aberta: aberta ?? vista.aberta, altura: tamanho * 1.22, simbolo: vista.simbolo)
        }
    }
}

/// Pasta colorida: o fundo com a aba, uma folha e a frente, que se inclina quando ela abre.
struct DesenhoDePasta: View {
    let cor: Color
    let aberta: Bool
    let altura: CGFloat
    var simbolo: String?

    var body: some View {
        let l = altura * 1.24, r = altura * 0.17
        ZStack(alignment: .bottom) {
            Fundo(raio: r).fill(cor).overlay { Fundo(raio: r).fill(.black.opacity(0.22)) }
            RoundedRectangle(cornerRadius: r * 0.6, style: .continuous).fill(.white.opacity(0.92))
                .frame(width: l * 0.8, height: altura * 0.62).offset(y: aberta ? -altura * 0.2 : -altura * 0.12)
            RoundedRectangle(cornerRadius: r, style: .continuous).fill(cor)
                .overlay { RoundedRectangle(cornerRadius: r, style: .continuous).fill(LinearGradient(colors: [.white.opacity(0.34), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom)) }
                .overlay { RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(.white.opacity(0.28), lineWidth: 0.5) }
                .overlay {
                    // Gravado num tom mais escuro da própria pasta; numa pasta quase preta, num tom claro.
                    if let simbolo {
                        Image(systemName: SpaceIcon.cheio(simbolo)).resizable().scaledToFit().frame(width: l * 0.56, height: altura * 0.5)
                            .foregroundStyle(cor.escura ? .white.opacity(0.75) : .black.opacity(0.5))
                    }
                }
                .frame(width: l, height: altura * 0.7)
                .scaleEffect(x: aberta ? 1.06 : 1, y: aberta ? 0.8 : 1, anchor: .bottom)
        }
        .frame(width: l, height: altura)
    }

    private struct Fundo: Shape {
        let raio: CGFloat
        func path(in q: CGRect) -> Path {
            let aba = q.height * 0.16, meio = q.width * 0.44, rampa = q.height * 0.16
            var p = Path()
            p.move(to: CGPoint(x: q.minX, y: q.maxY - raio))
            p.addLine(to: CGPoint(x: q.minX, y: q.minY + raio))
            p.addQuadCurve(to: CGPoint(x: q.minX + raio, y: q.minY), control: CGPoint(x: q.minX, y: q.minY))
            p.addLine(to: CGPoint(x: meio - rampa, y: q.minY))
            p.addCurve(to: CGPoint(x: meio + rampa, y: q.minY + aba), control1: CGPoint(x: meio, y: q.minY), control2: CGPoint(x: meio, y: q.minY + aba))
            p.addLine(to: CGPoint(x: q.maxX - raio, y: q.minY + aba))
            p.addQuadCurve(to: CGPoint(x: q.maxX, y: q.minY + aba + raio), control: CGPoint(x: q.maxX, y: q.minY + aba))
            p.addLine(to: CGPoint(x: q.maxX, y: q.maxY - raio))
            p.addQuadCurve(to: CGPoint(x: q.maxX - raio, y: q.maxY), control: CGPoint(x: q.maxX, y: q.maxY))
            p.addLine(to: CGPoint(x: q.minX + raio, y: q.maxY))
            p.addQuadCurve(to: CGPoint(x: q.minX, y: q.maxY - raio), control: CGPoint(x: q.minX, y: q.maxY))
            p.closeSubpath()
            return p
        }
    }
}

/// Cor e ícone, no botão direito de um espaço ou de uma pasta: as cores ali mesmo, o resto no painel.
struct MenuCorEIcone: View {
    @EnvironmentObject var store: Store
    let alvo: Enfeitado
    let cor: String?
    /// A linha a que o painel se prende.
    let area: CGRect
    let mudarCor: (String?) -> Void

    var body: some View {
        Button(T("Cor e ícone…")) { FavoritosAoLado.shared.alternar(.icone(alvo), area) }
        if case .pasta(let ref) = alvo {
            paleta(T("Cor da pasta"), atual: cor, mudar: mudarCor)
            paleta(T("Cor do fundo"), atual: store.pasta(ref)?.fundo, fundo: true) { cor in
                store.enfeitar(ref) { $0.fundo = cor }
            }
        } else { paleta(T("Cor"), atual: cor, mudar: mudarCor) }
    }

    private func paleta(_ titulo: String, atual: String?, fundo: Bool = false, mudar: @escaping (String?) -> Void) -> some View {
        Menu(titulo) {
            Button(T("Voltar ao padrão")) { mudar(nil) }
            if fundo { Button(T("Sem fundo")) { mudar("") } }
            Divider()
            ForEach(Theme.palette, id: \.hex) { p in
                Button { mudar(p.hex) } label: {
                    Label { Text(T(p.name)) } icon: { Image(nsImage: Self.bola(p.hex, marcada: atual == p.hex)) }
                }
            }
            Divider()
            Button(T("Outra cor…")) { SeletorCor.shared.abrir(atual.flatMap { $0.isEmpty ? nil : $0 } ?? Theme.palette[0].hex) { mudar($0) } }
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

/// "Suspender após" só deste espaço ou desta pasta, no botão direito.
struct MenuSuspender: View {
    let atual: Int?
    let mudar: (Int?) -> Void

    var body: some View {
        Picker(T("Suspender após"), selection: Binding(get: { atual ?? -1 }, set: { mudar($0 < 0 ? nil : $0) })) {
            Text(T("Padrão")).tag(-1)
            Text(T("Nunca")).tag(0)
            ForEach(MemoriaLeve.tempos, id: \.self) { Text(MemoriaLeve.fmt($0)).tag($0) }
        }
    }
}

/// Lembra, na linha do espaço ou da pasta, que ali o tempo é outro.
struct SeloSuspender: View {
    let segundos: Int
    var curto = false

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "moon.zzz").font(.system(size: 9, weight: .semibold))
            if !curto { Text(segundos == 0 ? T("Nunca") : MemoriaLeve.fmt(segundos)).font(.system(size: 10, weight: .medium)).monospacedDigit() }
        }
        .foregroundStyle(.tertiary).lineLimit(1).fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(T("Suspender após") + " " + (segundos == 0 ? T("Nunca") : MemoriaLeve.fmt(segundos)))
    }
}

/// A cor é herdada pelos sites e substituída a cada subpasta.
private struct CorDoGrupo: EnvironmentKey { static let defaultValue: Color? = nil }

extension EnvironmentValues {
    /// A pasta mais próxima escolhe a cor do ícone.
    var corDoGrupo: Color? {
        get { self[CorDoGrupo.self] }
        set { self[CorDoGrupo.self] = newValue }
    }
}

struct NoDePasta: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @ObservedObject private var safari = FavoritosDoSafari.shared
    @AppStorage("pastaAoPassar") private var aoPassar = true
    @AppStorage("linhasNasPastas") private var linhas = false
    @AppStorage("corDoConteudo") private var estilo = CorDoConteudo.pasta
    @AppStorage("corPastas") private var corPastas = ""
    @Environment(\.daLista) private var daLista
    let ref: PastaRef
    var grade = false
    var altura = Theme.rowHeight
    /// Quem mostra esta pasta ao lado: a barra ou, numa subpasta, a lista em que ela está.
    var lista = FavoritosAoLado.shared
    var aoAbrir: () -> Void = {}
    @Local private var targeted = false
    @Local private var hover = false
    @Local private var area = CGRect.zero

    var body: some View {
        if let v = store.pasta(ref) {
            VStack(alignment: .leading, spacing: 2) {
                linha(v)
                if v.aberta {
                    let icones = v.estilo(estilo) == .icones
                    let cor = Color(hex: v.cor ?? (corPastas.isEmpty ? Theme.azulDasPastas : corPastas))
                    VStack(alignment: .leading, spacing: 2) {
                        ListaDeItens(itens: store.itens(ref), grade: grade, pasta: v, altura: altura, lista: lista, aoAbrir: aoAbrir)
                    }
                    .padding(.leading, 14)
                    .overlay(alignment: .leading) {
                        if icones || linhas {
                            Capsule().fill(icones ? cor.opacity(0.72) : Color.primary.opacity(0.18))
                                .frame(width: icones ? 2 : 1.5).padding(.leading, 9).padding(.vertical, 4)
                                .allowsHitTesting(false)
                        }
                    }
                    .transition(.opacity.combined(with: .offset(y: -6)))
                }
            }
        }
    }

    private var minha: UUID? { if case .minha(let id) = ref { id } else { nil } }
    // Só linhas dentro de um painel lateral podem abrir outro painel.
    private var noPainel: Bool { lista.pai != nil }

    private func linha(_ v: PastaVista) -> some View {
        // Com a pasta aberta embaixo, o clique só a recolhe.
        let lateral = lista.abreSubpainel(aberta: v.aberta)
        let aoLado = noPainel && state.aoLadoDentro.contains(.pasta(ref))
        return HStack(spacing: 10) {
            IconeDePasta(vista: v).frame(width: 20)
            if let id = minha, state.editingID == id {
                InlineRename(initial: v.nome) { store.renameFolder(id, to: $0) }
                Spacer(minLength: 14)
            } else if let t = store.suspender(ref), !hover {
                // O nome vem primeiro: sem lugar para os dois, fica só a lua.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { nome(v).fixedSize(); Spacer(minLength: 6); SeloSuspender(segundos: t) }
                    HStack(spacing: 6) { nome(v); Spacer(minLength: 6); SeloSuspender(segundos: t, curto: true) }
                }
                .padding(.trailing, 45)
            } else {
                nome(v)
                // Reserva o espaço do menu e da seta, sem deslocar o título ao passar o mouse.
                Spacer(minLength: minha != nil || hover ? 36 : 14)
            }
        }
        .miolo(altura)
        .pegavel(minha == nil || state.editingID != minha, item: { state.arrasto(.pasta(ref)) }) {
            if lateral { lista.alternar(.pasta(ref), area) } else { abrirEmbaixo(!v.aberta) }
        }
        .overlay(alignment: .trailing) {
            HStack(spacing: 0) {
                if !(minha != nil && state.editingID == minha) {
                    BotaoMais { opcoesDaPasta(v) }
                        .opacity(minha != nil || hover ? 1 : 0)
                        .allowsHitTesting(minha != nil || hover)
                }
                Image(systemName: v.aberta ? "chevron.up" : "chevron.down")
                    .font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                    .frame(width: 28, height: altura)
                    .botao { abrirEmbaixo(!v.aberta) }
                    .accessibilityLabel(v.nome).accessibilityValue(v.aberta ? T("Fechar") : T("Abrir embaixo"))
            }
        }
        .surfaceRow(targeted: targeted || aoLado, height: altura, margem: 0, tinta: v.cor.map { Color(hex: $0) })
        // Na lista ao lado, a janela tem uma folga em volta que não conta.
        .onGeometryChange(for: CGRect.self) { [naBarra = lista.pai == nil] in $0.frame(in: naBarra ? .global : .named(PainelAoLado.espaco)) } action: { area = $0 }
        // Quem prefere abrir embaixo não quer a lista surgindo ao lado só de passar o mouse.
        .onHover {
            hover = $0
            if noPainel && (aoPassar || !$0) { lista.mouse($0 && lateral, .pasta(ref), area) }
        }
        .dropDestination(for: Solto.self) { itens, _ in soltar(itens) } isTargeted: { targeted = $0 && minha != nil }
        .contextMenu { opcoesDaPasta(v) }
        .accessibilityElement(children: .contain)
    }

    /// As mesmas no botão \"...\" e no botão direito.
    @ViewBuilder private func opcoesDaPasta(_ v: PastaVista) -> some View {
            if minha != nil {
                MenuEspacoNaFaixa()
                MenuSitesDoEspaco()
                MenuSitesAbertos()
                Divider()
            }
            Button(T("Abrir todos os links")) { store.itens(ref).compactMap(\.link).forEach(state.open) }
            Divider()
            MenuCorEIcone(alvo: .pasta(ref), cor: v.cor, area: lista.pai == nil ? area : FavoritosAoLado.shared.area) { c in store.enfeitar(ref) { $0.cor = c } }
            if minha != nil {
                MenuSuspender(atual: store.suspender(ref)) { store.setSuspender(ref, $0) }
                Button(T("Suspender as abas abertas")) { state.suspender(store.itens(ref).compactMap(\.link)) }
            }
            Divider()
            if let id = minha {
                Button(T("Renomear")) { state.editingID = id }
                Button(T("Nova subpasta")) {
                    // Aberta, para o nome da nova aparecer e poder ser digitado.
                    abrirEmbaixo(true)
                    let f = store.addFolder(name: T("Nova pasta"), parent: id)
                    state.editingID = f.id
                }
                Divider()
                Button(T("Apagar pasta (links vão para a lixeira)"), role: .destructive) { store.deleteFolder(id) }
            } else if case .safari(let id) = ref {
                Button(T("Mostrar só o que tem dentro")) { FavoritosAoLado.shared.fechar(); withAnimation(Theme.spring) { store.soltar(pastaDoSafari: id) } }
                if Prefs.espacoVisivel { Button(T("Copiar para o espaço")) { state.guardar([.pasta(ref)]) } }
                Divider()
                Button(T("Remover dos favoritos")) { withAnimation(Theme.spring) { store.ocultar(id) } }
            }
    }

    private func nome(_ v: PastaVista) -> some View {
        Text(v.nome).lineLimit(1).truncationMode(.tail)
            .font(daLista ? .lista(13.5, .semibold) : .barra(13.5, .semibold))
    }

    private func abrirEmbaixo(_ sim: Bool) {
        lista.fechar()
        withAnimation(Theme.spring) { store.enfeitar(ref) { $0.aberta = sim } }
    }

    private func soltar(_ itens: [Solto]) -> Bool {
        guard let id = minha else { return false }
        var ok = false
        for i in itens {
            switch i {
            case .salvo(let l):
                // Um favorito é copiado: ele continua nos Favoritos.
                if let f = store.link(l), f.pinned { store.copiar(title: f.title, url: f.url, folder: id) } else { store.guardar(l, pasta: id) }
                ok = true
            case .site(let url): if store.save(title: state.titulo(de: url), url: url, folder: id) != nil { ok = true }
            case .doSafari(let s): if state.trazer(site: s, pasta: id) { ok = true }
            case .pasta(.minha(let f)): withAnimation(Theme.spring) { store.moverPasta(f, noLugarDe: id) }; ok = true
            case .pasta(.safari(let f)): store.trazer(pastaDoSafari: f, dentroDe: id); ok = true
            case .espaco: continue
            }
        }
        return ok
    }
}

/// Sites e pastas, um por linha.
struct ListaDeItens: View {
    let itens: [ItemDePasta]
    var grade = false
    var pasta: PastaVista?
    var altura = Theme.rowHeight
    var lista = FavoritosAoLado.shared
    var aoAbrir: () -> Void = {}
    @Environment(\.colorScheme) private var esquema

    @AppStorage("corDoConteudo") private var estilo = CorDoConteudo.pasta
    @AppStorage("corPastas") private var corPastas = ""

    private var tinta: Color? {
        pasta?.fundoDosSites(estilo, corPadrao: corPastas).map { Color(hex: $0).opacity(esquema == .dark ? 0.105 : 0.065) }
    }

    var body: some View {
        let cor = pasta?.cor ?? (corPastas.isEmpty ? Theme.azulDasPastas : corPastas)
        linhas.environment(\.corDoGrupo, pasta?.estilo(estilo) == .icones ? Color(hex: cor) : nil)
    }

    @ViewBuilder private var linhas: some View {
        if grade {
            let links = itens.compactMap(\.link)
            if !links.isEmpty {
                FavoritesGrid(links: links)
                    .background(tinta ?? .clear, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                    .padding(.bottom, links.count == itens.count ? 0 : 4)
            }
            ForEach(itens.filter { $0.link == nil }) { linha($0) }
        } else if let tinta {
            // Só os sites diretamente nesta pasta recebem o fundo. Cada subpasta usa sua própria cor.
            ForEach(Array(itens.enumerated()), id: \.element.id) { indice, item in
                linha(item).background {
                    if item.link != nil {
                        let topo = indice == 0 || itens[indice - 1].link == nil
                        let fim = indice + 1 == itens.count || itens[indice + 1].link == nil
                        let a = topo ? Theme.radius : 0, b = fim ? Theme.radius : 0
                        UnevenRoundedRectangle(topLeadingRadius: a, bottomLeadingRadius: b, bottomTrailingRadius: b, topTrailingRadius: a)
                            .fill(tinta)
                            .padding(.top, topo ? 0 : -1).padding(.bottom, fim ? 0 : -1)
                    }
                }
            }
        } else {
            ForEach(itens) { linha($0) }
        }
    }

    @ViewBuilder private func linha(_ i: ItemDePasta) -> some View {
        switch i {
        case .link(let l):
            if l.pinned { FavoriteRow(link: l, altura: altura, aoAbrir: aoAbrir) } else { LinkRow(link: l, altura: altura, aoAbrir: aoAbrir) }
        case .pasta(let p): NoDePasta(ref: p, grade: grade, altura: altura, lista: lista, aoAbrir: aoAbrir)
        }
    }
}

/// Cresce com o conteúdo até um limite; daí em diante rola por dentro, sem empurrar o resto.
struct Rolavel<C: View>: View {
    let maximo: CGFloat?
    let conteudo: C
    @Local private var altura: CGFloat
    @Local private var fim: CGFloat = 0

    init(maximo: CGFloat?, estimativa: CGFloat, @ViewBuilder _ conteudo: () -> C) {
        self.maximo = maximo; self.conteudo = conteudo(); _altura = Local(initialValue: estimativa)
    }

    var body: some View {
        if let maximo { compacto(maximo) }
        else { VStack(alignment: .leading, spacing: 2) { conteudo } }
    }

    private func compacto(_ maximo: CGFloat) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) { conteudo }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .scrollView) } action: {
                    altura = $0.height; fim = $0.maxY
                }
        }
        .scrollIndicators(.never).scrollBounceBehavior(.basedOnSize)
        .frame(height: min(max(altura, 1), maximo))
        .mask {
            VStack(spacing: 0) {
                Color.black
                if fim > maximo + 2 { LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 5) }
            }
        }
    }
}
