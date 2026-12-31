import CoreTransferable
import SwiftUI

/// O que anda pela barra com o mouse: algo guardado aqui, algo dos favoritos do Safari, ou um site de qualquer lugar.
/// Na viagem é sempre só um endereço, que o Safari e os outros apps também entendem; a barra lembra de que item ele é.
enum Solto: Transferable, Hashable {
    case salvo(UUID), site(String), doSafari(String), pasta(PastaRef), espaco(UUID)

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(importing: { (u: URL) in await AppState.shared.oQueE(u.absoluteString) })
        ProxyRepresentation(importing: { (s: String) in await AppState.shared.oQueE(s) })
    }
}

/// Favoritos no topo da barra: ícones ou lista ali mesmo, ou uma linha que abre tudo ao lado.
/// Traz os guardados aqui e, se a pessoa quiser, os do próprio Safari com as pastas dele.
struct PastaFavoritos: View {
    var maximo: CGFloat? = 330
    @AppStorage("titulosMaiusculos") private var maiusculas = false
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @ObservedObject private var safari = FavoritosDoSafari.shared
    @Environment(\.colorScheme) private var cs
    @AppStorage("destaque") private var destaque = ""
    @AppStorage("mostrarFavoritos") private var mostrar = true
    @AppStorage("favoritosComo") private var como = FavoritosComo.icones
    @AppStorage("favoritosCompactos") private var compacta = true
    @AppStorage("pastaAoPassar") private var aoPassar = true
    @Local private var hover = false
    @Local private var alvo = false
    @Local private var area = CGRect.zero

    var body: some View {
        let itens = store.favoritos, aoLado = como == .lado
        let fechada = aoLado || store.favoritosFechados
        let cor = Color(hex: destaque.isEmpty ? store.active.colorHex : destaque)
        VStack(spacing: 0) {
            cabecalho(itens, fechada, aoLado, cor)
            if !fechada {
                ConteudoDosFavoritos(itens: itens, grade: como == .icones, maximo: maximo)
                    .padding(.bottom, 4)
                    .transition(.opacity.combined(with: .offset(y: -6)))
            }
        }
        .background {
            // Só a linha que abre ao lado é um botão; aberta aqui, a lista fica solta na barra, como no Finder.
            if aoLado {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.fill(hover || state.aoLado == .favoritos ? .tileHover : .tile, cs))
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(cor, lineWidth: 2).opacity(alvo ? 1 : 0).allowsHitTesting(false)
        }
        .animation(.easeOut(duration: 0.12), value: alvo)
        .onHover { hover = $0 }
        .dropDestination(for: Solto.self) { itens, _ in state.favoritar(itens) } isTargeted: { alvo = $0 }
    }

    private func cabecalho(_ itens: [ItemDePasta], _ fechada: Bool, _ aoLado: Bool, _ cor: Color) -> some View {
        let links = itens.compactMap(\.link), botoes = hover || itens.isEmpty
        return HStack(spacing: 9) {
            if aoLado { EstrelaFavoritos(cor: cor) }
            Text(T("Favoritos")).font(.barra(maiusculas ? 11 : aoLado ? 13.5 : 12.5, .semibold)).textCase(maiusculas ? .uppercase : nil).lineLimit(1).layoutPriority(1)
                .foregroundStyle(aoLado ? .primary : .secondary)
            // O aviso de que é preciso atualizar fica no menu; aqui, só um ponto.
            if Prefs.favoritosDoSafari && safari.semAcesso { Circle().fill(.orange).frame(width: 6, height: 6).help(T("Os favoritos do Safari mudaram")) }
            Spacer(minLength: 0)
            // Menos ícones quando o título é comprido, para ele nunca ser cortado.
            ViewThatFits(in: .horizontal) {
                ForEach([4, 3, 2], id: \.self) { n in
                    HStack(spacing: 5) {
                        if fechada { ForEach(links.prefix(n)) { Favicon(url: $0.url, size: 14) } }
                    }
                }
            }
            .opacity(botoes ? 0 : 1)
            SetaDaSecao(aoLado: aoLado, fechada: fechada)
        }
        .padding(.leading, 9).padding(.trailing, 11).frame(height: aoLado ? 40 : 30)
        .botao {
            if aoLado { FavoritosAoLado.shared.alternar(.favoritos, area) } else { withAnimation(Theme.spring) { store.alternarFavoritos() } }
        }
        // Por cima do botão, e sempre montados: um menu que some junto com o mouse perderia a escolha.
        .overlay(alignment: .trailing) {
            BotaoMais { menu(links) }
            .padding(.trailing, 27)
            .opacity(botoes ? 1 : 0).allowsHitTesting(botoes)
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { area = $0 }
        .onHover { if aoLado && (aoPassar || !$0) { FavoritosAoLado.shared.mouse($0, .favoritos, area) } }
        .contextMenu { menu(links) }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }

    @ViewBuilder private func menu(_ links: [Link]) -> some View {
        Button(T("Adicionar aos favoritos")) { state.favoritarAtual() }
        if !links.isEmpty { Button(T("Abrir todos os links")) { links.forEach(state.open) } }
        opcoes
        Button(T("Ocultar os favoritos")) { withAnimation(Theme.spring) { mostrar = false; Prefs.mostrarEspaco = true } }
    }

    @ViewBuilder private var opcoes: some View {
        // Em linha, já vem com separadores em volta.
        Picker(T("Favoritos"), selection: $como.animation(Theme.spring)) {
            ForEach(FavoritosComo.allCases) { Label($0.nome, systemImage: $0.simbolo).tag($0) }
        }
        .pickerStyle(.inline).labelsHidden()
        if como.permiteRolagem { AlturaDaLista(titulo: T("Altura dos favoritos"), compacta: $compacta) }
        EscolhaCorDaPasta()
        if Prefs.favoritosDoSafari {
            Menu(T("Favoritos do Safari")) {
                // O que está marcado aparece aqui; desmarcar não mexe no Safari.
                ForEach(store.soltos(safari.itens), id: \.chave) { i in
                    Toggle(isOn: Binding(get: { !store.oculto(i.chave) }, set: { v in withAnimation(Theme.spring) { store.ocultar(i.chave, !v) } })) {
                        Label(i.titulo, systemImage: i.filhos == nil ? "globe" : "folder")
                    }
                }
                Divider()
                if store.temOcultos { Button(T("Mostrar todos de novo")) { withAnimation(Theme.spring) { store.mostrarOcultos() } } }
                Button(T("Desconectar")) { safari.desconectar() }
            }
            ForEach(store.pastasSoltas, id: \.id) { p in
                Button(T("Juntar de novo na pasta “%1”", p.titulo)) { withAnimation(Theme.spring) { store.soltar(pastaDoSafari: p.id, false) } }
            }
            Button(safari.semAcesso ? T("Os favoritos do Safari mudaram") + " · " + T("Atualizar") : T("Atualizar")) { Task { if await !safari.ler() { safari.conectar() } } }
        } else { Button(T("Importar do Safari…")) { safari.conectar() } }
        Button(T("Ajustes…")) { SettingsWindow.shared.show(.pastas) }
    }

}

struct SetaDaSecao: View {
    let aoLado: Bool
    let fechada: Bool
    var body: some View {
        Image(systemName: aoLado ? (Prefs.side == .left ? "chevron.right" : "chevron.left") : (fechada ? "chevron.down" : "chevron.up"))
            .font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
    }
}

/// O miolo dos favoritos, igual na barra e na lista ao lado: os sites e as pastas.
struct ConteudoDosFavoritos: View {
    @EnvironmentObject var store: Store
    let itens: [ItemDePasta]
    let grade: Bool
    let maximo: CGFloat?
    var lista = FavoritosAoLado.shared
    var aoAbrir: () -> Void = {}
    var body: some View {
        let linha = Lista.altura
        let sites = grade ? itens.reduce(0) { $0 + ($1.link == nil ? 0 : 1) } : 0
        VStack(alignment: .leading, spacing: 4) {
            if itens.isEmpty { FavoritosVazios() }
            if !itens.isEmpty {
                Rolavel(maximo: maximo, estimativa: CGFloat((sites + 2) / 3) * 50 + CGFloat(itens.count - sites) * (linha + 2)) {
                    ListaDeItens(itens: itens, grade: grade, pasta: store.pasta(.safari(PastaRef.dosFavoritos)), altura: linha, lista: lista, aoAbrir: aoAbrir)
                        .modifier(TextoDaLista(aoLado: lista.pai != nil))
                }
            }
        }
    }
}

/// Os favoritos desenhados como um espaço: os soltos sob o título "Favoritos" e cada pasta com o seu título grande.
struct FavoritosComoEspaco: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @ObservedObject private var safari = FavoritosDoSafari.shared
    @AppStorage("destaque") private var destaque = ""
    @AppStorage("mostrarFavoritos") private var mostrar = true
    @AppStorage("favoritosComo") private var como = FavoritosComo.espaco
    @Local private var alvo = false

    var body: some View {
        let itens = store.favoritos
        let soltos = itens.compactMap(\.link), pastas = itens.compactMap { i -> PastaRef? in if case .pasta(let p) = i { p } else { nil } }
        let dosFavoritos = PastaRef.safari(PastaRef.dosFavoritos)
        VStack(alignment: .leading, spacing: 6) {
            if !soltos.isEmpty || pastas.isEmpty, let v = store.pasta(dosFavoritos) {
                Secao(ref: dosFavoritos, vista: v, aberta: v.aberta, itens: soltos.map(ItemDePasta.link), opcoes: AnyView(opcoes)) {
                    store.alternarFavoritos()
                }
            }
            ForEach(pastas, id: \.self) { p in
                if let v = store.pasta(p) {
                    // Uma pasta principal começa aberta, como um espaço.
                    let aberta = store.library.pastasDoSafari?[p.id]?.aberta ?? true
                    Secao(ref: p, vista: v, aberta: aberta, itens: store.itens(p), opcoes: AnyView(opcoes)) {
                        store.enfeitar(p) { $0.aberta = !aberta }
                    }
                }
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Color(hex: destaque.isEmpty ? store.active.colorHex : destaque), lineWidth: 2)
                .opacity(alvo ? 1 : 0).allowsHitTesting(false)
        }
        .dropDestination(for: Solto.self) { itens, _ in state.favoritar(itens) } isTargeted: { alvo = $0 }
        .onAppear { FavoritosAoLado.shared.fechar() }
    }

    @ViewBuilder private var opcoes: some View {
        Button(T("Adicionar aos favoritos")) { state.favoritarAtual() }
        Picker(T("Favoritos"), selection: $como.animation(Theme.spring)) {
            ForEach(FavoritosComo.allCases) { Label($0.nome, systemImage: $0.simbolo).tag($0) }
        }
        if Prefs.favoritosDoSafari {
            if store.temOcultos { Button(T("Mostrar todos de novo")) { withAnimation(Theme.spring) { store.mostrarOcultos() } } }
            Button(T("Atualizar")) { Task { if await !safari.ler() { safari.conectar() } } }
        } else { Button(T("Importar do Safari…")) { safari.conectar() } }
        Button(T("Ocultar os favoritos")) { withAnimation(Theme.spring) { mostrar = false; Prefs.mostrarEspaco = true } }
    }

    private struct Secao: View {
        @EnvironmentObject var store: Store
        @EnvironmentObject var state: AppState
        @AppStorage("titulosMaiusculos") private var maiusculas = false
        @AppStorage("fundoIcones") private var fundoIcones = false
        @AppStorage("destaque") private var destaque = ""
        let ref: PastaRef
        let vista: PastaVista
        let aberta: Bool
        let itens: [ItemDePasta]
        let opcoes: AnyView
        let alternar: () -> Void
        @Local private var hover = false
        @Local private var area = CGRect.zero

        private var raiz: Bool { ref.id == PastaRef.dosFavoritos }
        private var cor: Color { Color(hex: vista.cor ?? (destaque.isEmpty ? store.active.colorHex : destaque)) }

        var body: some View {
            VStack(alignment: .leading, spacing: 2) {
                titulo
                if aberta {
                    VStack(alignment: .leading, spacing: 1) {
                        if raiz && itens.isEmpty { FavoritosVazios() }
                        ListaDeItens(itens: itens, pasta: vista, altura: Theme.rowHeight - 4)
                    }
                    .padding(.leading, 19)
                    .overlay(alignment: .leading) { Capsule().fill(cor.opacity(0.45)).frame(width: 1.5).padding(.leading, 15).padding(.vertical, 5) }
                    .transition(.opacity.combined(with: .offset(y: -6)))
                }
            }
        }

        @ViewBuilder private func menu(_ links: [Link]) -> some View {
            if raiz { Button(T("Adicionar aos favoritos")) { state.favoritarAtual() } }
            if !links.isEmpty { Button(T("Abrir todos os links")) { links.forEach(state.open) } }
            MenuCorEIcone(alvo: .pasta(ref), cor: vista.cor, area: area) { c in store.enfeitar(ref) { $0.cor = c } }
            if !raiz {
                if Prefs.espacoVisivel { Button(T("Copiar para o espaço")) { state.guardar([.pasta(ref)]) } }
                Button(T("Remover dos favoritos")) { withAnimation(Theme.spring) { store.ocultar(ref.id) } }
            }
            Divider()
            opcoes
        }

        private var titulo: some View {
            let links = itens.compactMap(\.link)
            return HStack(spacing: 10) {
                Group {
                    if let s = vista.simbolo {
                        SpaceIcon(symbol: s, size: 15, tint: cor)
                    } else if raiz {
                        Image(systemName: "star.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(cor)
                    } else {
                        IconeDePasta(vista: vista, aberta: aberta, tamanho: 14)
                    }
                }
                .frame(width: 26, height: 26)
                .background(cor.opacity(fundoIcones ? 0.2 : 0), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Nome(vista.nome).font(.barra(maiusculas ? 12.5 : 15, .bold)).textCase(maiusculas ? .uppercase : nil).foregroundStyle(Color.primary)
                Spacer(minLength: hover ? 40 : 14)
                if !hover {
                    HStack(spacing: 8) {
                        if !aberta && !links.isEmpty { Text("\(links.count)").font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(.tertiary) }
                    }
                    .padding(.trailing, 16)
                }
            }
            .padding(.horizontal, 6).frame(height: 40)
            // Sem cor escolhida, só o fundo de quando o mouse está em cima.
            .background { if let c = vista.cor { FundoDaCor(cor: Color(hex: c), mouse: hover) } else { FundoNeutro(mouse: hover) } }
            .botao { withAnimation(Theme.spring) { alternar() } }
            .overlay(alignment: .trailing) {
                HStack(spacing: 1) {
                    BotaoMais { menu(links) }.opacity(hover ? 1 : 0).allowsHitTesting(hover)
                    SetaDaSecao(aoLado: false, fechada: !aberta).frame(width: 20)
                        .allowsHitTesting(false)
                }
                .padding(.trailing, 5)
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { area = $0 }
            .animation(.easeOut(duration: 0.12), value: hover)
            .onHover { hover = $0 }
            .contextMenu { menu(links) }
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
        }
    }
}

struct FundoNeutro: View {
    let mouse: Bool
    @Environment(\.colorScheme) private var cs
    var body: some View {
        RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).fill(Theme.fill(.hover, cs)).opacity(mouse ? 1 : 0)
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
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .strokeBorder(.primary.opacity(0.16), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
    }
}

enum AlvoAoLado: Equatable {
    case favoritos, espaco, pasta(PastaRef), icone(Enfeitado)
    var editando: Bool { if case .icone = self { true } else { false } }
}

/// O que abre ao lado da barra: todos os favoritos ou uma pasta. Clicar num site abre e fecha a lista.
struct PainelAoLado: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @ObservedObject private var safari = FavoritosDoSafari.shared
    @AppStorage("destaque") private var destaque = ""
    let alvo: AlvoAoLado
    var dono = FavoritosAoLado.shared
    nonisolated static let espaco = "listaAoLado"

    var body: some View {
        if case .icone(let e) = alvo { PainelDeIcone(alvo: e) } else { lista.modifier(IndicesDeSites()) }
    }

    private var lista: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch alvo {
            case .icone: EmptyView()
            case .favoritos:
                titulo(T("Favoritos")) { EstrelaFavoritos(cor: Color(hex: destaque.isEmpty ? store.active.colorHex : destaque)) }
                ConteudoDosFavoritos(itens: store.favoritos, grade: false, maximo: 460, lista: dono.filho) { FavoritosAoLado.shared.fechar() }
            case .espaco:
                titulo(store.active.name) {
                    SpaceIcon(symbol: store.active.symbol, size: 14, tint: Color(hex: store.active.colorHex))
                }
                let itens = store.itensDoEspaco
                if itens.isEmpty {
                    Text(T("Pasta vazia")).font(.system(size: 12)).foregroundStyle(.secondary).padding(9)
                } else {
                    Rolavel(maximo: 460, estimativa: CGFloat(itens.count) * (Lista.altura + 2)) {
                        ListaDeItens(itens: itens, altura: Lista.altura, lista: dono.filho) { FavoritosAoLado.shared.fechar() }
                    }
                }
            case .pasta(let ref):
                if let v = store.pasta(ref) {
                    let itens = store.itens(ref)
                    titulo(v.nome) { IconeDePasta(vista: v, aberta: true, tamanho: 14).frame(width: 22, height: 22) }
                    if itens.isEmpty {
                        Text(T("Pasta vazia")).font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 9).padding(.bottom, 6)
                    } else {
                        Rolavel(maximo: 460, estimativa: CGFloat(itens.count) * (Lista.altura + 2)) {
                            ListaDeItens(itens: itens, pasta: v, altura: Lista.altura, lista: dono.filho) { FavoritosAoLado.shared.fechar() }
                        }
                    }
                }
            }
        }
        .padding(8).frame(width: Lista.largura).coordinateSpace(name: Self.espaco)
        .dropDestination(for: Solto.self) { itens, _ in
            switch alvo {
            case .favoritos: state.favoritar(itens)
            case .espaco: state.guardar(itens)
            default: false
            }
        }
    }

    private func titulo(_ nome: String, @ViewBuilder _ icone: () -> some View) -> some View {
        HStack(spacing: 9) {
            icone()
            Text(nome).font(.lista(14, .bold)).lineLimit(1)
            Spacer(minLength: 0)
            if case .pasta(.safari(let id)) = alvo {
                IconButton("arrow.up.left.and.arrow.down.right", size: 10, help: T("Mostrar só o que tem dentro")) {
                    FavoritosAoLado.shared.fechar()
                    withAnimation(Theme.spring) { store.soltar(pastaDoSafari: id) }
                }
            }
            if case .pasta(let ref) = alvo {
                IconButton("paintpalette", size: 11, help: T("Cor e ícone…")) { dono.alternar(.icone(.pasta(ref)), dono.area) }
            }
            if alvo == .favoritos { IconButton("plus", size: 11, help: T("Adicionar aos favoritos")) { state.favoritarAtual() } }
        }
        .padding(.horizontal, 7).frame(height: 30)
    }
}

/// Abre e fecha a lista ao lado da barra ou da barrinha. É um `NSPopover` só para as duas, que decide
/// aqui o que o fecha: clique fora, Esc, abrir um site, a barra recolher, outro clique ou, aberto só de
/// passar o mouse, o mouse sair. Uma subpasta abre ao lado da lista em que está, no `filho`, e assim por diante.
@MainActor
final class FavoritosAoLado: NSObject, NSPopoverDelegate {
    static let shared = FavoritosAoLado(pai: nil)
    private(set) weak var pai: FavoritosAoLado?
    /// Na raiz, a escolha Lista tem precedência sobre as antigas preferências de clique e de hover.
    func abreSubpainel(aberta: Bool) -> Bool { pai != nil && !aberta }
    private(set) lazy var filho = FavoritosAoLado(pai: self)
    private init(pai: FavoritosAoLado?) { self.pai = pai }

    private var pop: NSPopover?
    private var alvo: AlvoAoLado?
    private var monitores: [Any] = []
    private var espera: DispatchWorkItem?
    private var vigia: Timer?
    private var fora = 0
    /// Onde a lista de agora está presa, para trocá-la por outra no mesmo lugar.
    private(set) var area = CGRect.zero
    var janela: NSWindow? { pop?.contentViewController?.view.window }
    /// A lista aberta mais para o lado. (Só olha o `filho` de quem está aberto, para não criar um atrás do outro.)
    var ultima: FavoritosAoLado { pop != nil && filho.pop != nil ? filho.ultima : self }
    var editando: Bool { pop != nil && (alvo?.editando == true || filho.editando) }
    private static var escEm: TimeInterval = 0

    /// Clique. `area`: a linha (ou o ícone da barrinha), medida a partir do alto da barra.
    func alternar(_ a: AlvoAoLado, _ area: CGRect) {
        espera?.cancel(); espera = nil
        if pop != nil, alvo == a {
            // Já aberto pelo mouse: o clique só o deixa fixo.
            if vigia != nil { fixar() } else { fechar() }
        } else { abrir(a, area, peloMouse: false) }
    }

    /// Quem clica quer a lista parada, e também as de antes dela.
    private func fixar() {
        vigia?.invalidate(); vigia = nil
        pai?.fixar()
    }

    /// Mouse entrou ou saiu de uma linha. Abre depois de um instante; quem fecha é o `vigia`.
    func mouse(_ dentro: Bool, _ a: AlvoAoLado, _ area: CGRect) {
        espera?.cancel(); espera = nil
        // Aberto por clique, fica até a pessoa fechar.
        guard dentro, alvo != a, pop == nil || vigia != nil else { return }
        let w = DispatchWorkItem { [weak self] in
            self?.espera = nil
            guard NSEvent.pressedMouseButtons == 0, AppState.shared.editingID == nil else { return }
            self?.abrir(a, area, peloMouse: true)
        }
        espera = w
        DispatchQueue.main.asyncAfter(deadline: .now() + (pop == nil ? 0.3 : 0.2), execute: w)
    }

    private func abrir(_ a: AlvoAoLado, _ area: CGRect, peloMouse: Bool) {
        let trocando = pop != nil
        if trocando { pop?.animates = false; fechar() }
        guard let v = pai == nil ? SidebarController.shared.vista : pai?.pop?.contentViewController?.view else { return }
        let state = AppState.shared
        let host = NSHostingController(rootView: PainelAoLado(alvo: a, dono: self).modifier(TextoDaLista(aoLado: true)).environmentObject(state.store).environmentObject(state)
            .environment(\.layoutDirection, Idioma.direcao))
        host.sizingOptions = .preferredContentSize
        let p = NSPopover()
        p.behavior = .applicationDefined
        p.animates = !trocando
        p.contentViewController = host
        p.delegate = self
        let r = v.isFlipped ? area : NSRect(x: area.minX, y: v.bounds.height - area.maxY, width: area.width, height: area.height)
        p.show(relativeTo: r, of: v, preferredEdge: Prefs.side == .left ? .maxX : .minX)
        Lista.pintar(p, escuro: NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
        pop = p; alvo = a; self.area = area
        if pai == nil { state.aoLado = a } else { state.aoLadoDentro.append(a) }
        if !peloMouse { fixar() } else if let w = v.window { vigiar(w.convertToScreen(v.convert(r, to: nil))) }
        // Clique fora ou Esc fecha. O clique na própria linha fica com ela, senão fecharia e abriria de novo.
        monitores = [
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated { self?.fechar() }
            },
            NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self, weak v] e in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if e.type == .keyDown {
                        // Esc fecha uma lista por vez, da última para a primeira.
                        if e.keyCode == 53, AppState.shared.editingID == nil, self.filho.pop == nil, Self.escEm != e.timestamp { Self.escEm = e.timestamp; self.fechar() }
                    } else if e.window === v?.window {
                        if let v, !r.contains(v.convert(e.locationInWindow, from: nil)) { self.fechar() }
                    } else if let w = e.window, !self.dentro(w) { self.fechar() }
                }
                return e
            },
        ].compactMap { $0 }
    }

    /// Aberto só de passar o mouse: fecha quando ele sai da linha e da lista por um instante.
    /// Com um menu aberto o relógio para sozinho, então escolher algo no botão direito não fecha nada.
    private func vigiar(_ linha: NSRect) {
        fora = 0
        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let p = NSEvent.mouseLocation
                let sobre = linha.insetBy(dx: -4, dy: -2).contains(p) || AppState.shared.editingID != nil
                    || NSApp.windows.contains { $0.isVisible && self.dentro($0) && $0.frame.insetBy(dx: -10, dy: -10).contains(p) }
                self.fora = sobre ? 0 : self.fora + 1
                if self.fora >= 4 { self.fechar() }
            }
        }
        RunLoop.main.add(t, forMode: .default)
        vigia = t
    }

    /// Na lista ou numa janelinha aberta a partir dela (Memória Leve do site).
    private func dentro(_ w: NSWindow) -> Bool {
        var atual: NSWindow? = w
        while let a = atual { if a === janela { return true }; atual = a.parent }
        return false
    }

    func fechar() {
        espera?.cancel(); espera = nil
        guard let p = pop else { return }
        let temFilho = filho.pop != nil
        // Solta já: o aviso de fechado chega depois da animação, quando outra lista pode estar aberta.
        limpar()
        // Com outra lista presa nela, o macOS recusaria o pedido comum.
        if temFilho { p.close() } else { p.performClose(nil) }
    }

    func popoverDidClose(_ n: Notification) {
        if let p = n.object as? NSPopover, p === pop { limpar() }
    }

    private func limpar() {
        vigia?.invalidate(); vigia = nil
        monitores.forEach(NSEvent.removeMonitor); monitores = []
        pop = nil
        if filho.pop != nil { filho.fechar() }
        if pai == nil { AppState.shared.aoLado = nil } else { AppState.shared.aoLadoDentro.removeAll { $0 == alvo } }
        alvo = nil
    }
}

struct FavoritesGrid: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var store: Store
    let links: [Link]

    @AppStorage("favoritosPorLinha") private var porLinha = 3

    var body: some View {
        let colunas = links.count <= 2 ? max(links.count, 1) : min(max(porLinha, 3), 6)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: colunas), spacing: 6) {
            ForEach(Array(links.enumerated()), id: \.element.id) { i, link in
                if state.editingID == link.id {
                    InlineRename(initial: link.title) { nome in store.update(link.id) { $0.title = nome } }
                } else { FavoriteTile(link: link, number: i + 1) }
            }
        }
    }
}

/// Favorito com nome, numa linha igual à das abas salvas.
struct FavoriteRow: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @AppStorage("destaque") private var destaque = ""
    let link: Link
    var altura: CGFloat = 34
    var aoAbrir: () -> Void = {}
    @Local private var alvo = false

    var body: some View {
        LinkRow(link: link, altura: altura, aoAbrir: aoAbrir)
            // Soltar em cima: fica no lugar deste, como nos ícones. Os do Safari seguem a ordem dele.
            .overlay {
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .strokeBorder(Color(hex: destaque.isEmpty ? store.active.colorHex : destaque), lineWidth: 2)
                    .opacity(alvo ? 1 : 0).allowsHitTesting(false)
            }
            .dropDestination(for: Solto.self) { itens, _ in
                state.favoritar(itens, noLugarDe: store.tem(link.id) ? link.id : nil)
            } isTargeted: { alvo = $0 }
    }
}

struct FavoriteTile: View {
    @Environment(\.sitesAbertos) private var sites
    @Environment(\.corDoGrupo) private var grupo
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs
    let link: Link
    let number: Int
    @Local private var hover = false
    @Local private var pressed = false
    @Local private var alvo = false
    @AppStorage("fundoIcones") private var fundoIcones = false
    @AppStorage("destaque") private var destaque = ""
    @AppStorage("corNaAba") private var corNaAba = false

    @AppStorage("abrirSiteEspaco") private var abrirSite = AbrirFavorito.aberta

    var body: some View {
        let atalho = !link.pinned && abrirSite == .nova
        let encontrada = sites[link]
        let active = link.pinned ? state.activeURL?.urlKey == link.url.urlKey : !atalho && encontrada?.active == true
        let open = link.pinned ? !state.liveMatches(link).isEmpty : encontrada != nil
        let marca: MarcaDeSite = !open ? .nenhuma : (link.pinned ? .ponto : sites.marca)
        let tint = Theme.marcaDaAba(destaque, store.active.colorHex, comCor: corNaAba)
        let pastel = grupo ?? Color(hex: Theme.corDoSite(link.url))
        return Favicon(url: link.url, size: 18)
            .opacity(open || active || grupo != nil ? 1 : 0.85)
            .modifier(SinalDeSite(marca: marca, cor: link.pinned ? tint : sites.cor, grade: true))
            .frame(maxWidth: .infinity).frame(height: 44)
            .background {
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .fill(active ? AnyShapeStyle(corNaAba ? tint.opacity(cs == .dark ? 0.28 : 0.22) : Theme.fill(.selected, cs))
                          : (grupo != nil || fundoIcones) ? AnyShapeStyle(pastel.opacity(hover ? 0.28 : 0.14)) : AnyShapeStyle(Theme.fill(hover ? .tileHover : .tile, cs)))
            }
            .overlay {
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .strokeBorder(active || alvo ? tint.opacity(0.9) : pastel.opacity(0.45), lineWidth: active || alvo ? 2 : 1)
                    .opacity(active || alvo || fundoIcones ? 1 : 0)
            }
            .overlay(alignment: .topTrailing) {
                if hover && link.pinned && link.folderID == nil && number <= 9 {
                    Text("⌘\(number)").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(.secondary).padding(4)
                }
            }
            .scaleEffect(pressed ? 0.94 : 1)
            .animation(.easeOut(duration: 0.12), value: hover)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: pressed)
            .onHover { hover = $0 }
            .help(link.title + "\n" + (open && !link.pinned ? T("Aberto") + " · " : "") + link.host)
            .accessibilityElement().accessibilityLabel(link.title).accessibilityAddTraits(.isButton)
            .accessibilityValue(open && !link.pinned ? T("Aberto") : "")
            .pegavel(item: { state.arrasto(link) }) {
                pressed = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { pressed = false }
                state.activate(link)
            }
            .dropDestination(for: Solto.self) { itens, _ in
                if link.pinned { return state.favoritar(itens, noLugarDe: store.tem(link.id) ? link.id : nil) }
                return state.guardar(itens, noLugarDe: link.id)
            } isTargeted: { alvo = $0 }
            .contextMenu { LinkMenu(link: link) }
    }
}

/// Uma pasta na barrinha: até quatro ícones, sempre centralizados no quadradinho.
struct MiniPasta: View {
    let links: [Link]
    let lado: CGFloat
    var vista: PastaVista?
    @Environment(\.colorScheme) private var cs

    var body: some View {
        let quatro = Array(links.prefix(4))
        let i = quatro.count == 1 ? lado * 0.62 : (lado - 8) / 2
        Group {
            if let vista, vista.simbolo != nil || vista.cor != nil || quatro.isEmpty {
                IconeDePasta(vista: vista, aberta: true, tamanho: 14)   // com cor ou ícone próprio, vale o da pessoa
            } else if quatro.isEmpty {
                Image(systemName: "star.fill").font(.system(size: 12)).foregroundStyle(.secondary)
            } else {
                VStack(spacing: 2) {
                    ForEach(Array(stride(from: 0, to: quatro.count, by: 2)), id: \.self) { l in
                        HStack(spacing: 2) { ForEach(quatro[l..<min(l + 2, quatro.count)]) { Favicon(url: $0.url, size: i) } }
                    }
                }
            }
        }
        .frame(width: lado, height: lado)
        .background(cs == .dark ? Color.white.opacity(0.092) : .black.opacity(0.068), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}
