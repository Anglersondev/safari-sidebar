import AppKit
import SwiftUI
import ServiceManagement
import UniformTypeIdentifiers

enum SidebarSide: String, CaseIterable { case left, right }
enum TriggerMode: String, CaseIterable { case edge, shortcut, always }
enum Placement: String, CaseIterable { case attached, screenEdge }

/// Ajuste gravado no Mac, lido na hora. `@AppStorage` só se atualiza dentro de uma tela: fora dela,
/// depois de gravar uma vez, continua devolvendo o próprio valor mesmo que os Ajustes o tenham mudado.
@propertyWrapper struct Ajuste<V> {
    private let ler: () -> V, gravar: (V) -> Void
    var wrappedValue: V { get { ler() } nonmutating set { gravar(newValue) } }

    init(wrappedValue padrao: V, _ chave: String) {
        ler = { UserDefaults.standard.object(forKey: chave) as? V ?? padrao }
        gravar = { UserDefaults.standard.set($0, forKey: chave) }
    }
    init(wrappedValue padrao: V, _ chave: String) where V: RawRepresentable, V.RawValue == String {
        ler = { UserDefaults.standard.string(forKey: chave).flatMap(V.init(rawValue:)) ?? padrao }
        gravar = { UserDefaults.standard.set($0.rawValue, forKey: chave) }
    }
}

enum Prefs {
    @Ajuste("side") static var side: SidebarSide = .left
    @Ajuste("trigger") static var trigger: TriggerMode = .edge
    @Ajuste("width") static var width: Double = 248
    @Ajuste("liveTabs") static var liveTabs = true
    /// Ícone lá em cima, na barra de menus do Mac.
    @Ajuste("iconeMenu") static var iconeMenu = true
    /// Pasta de favoritos na barra e na barrinha. Oculta, os favoritos continuam na biblioteca.
    @Ajuste("mostrarFavoritos") static var mostrarFavoritos = true
    @Ajuste("favoritosComo") static var favoritosComo: FavoritosComo = .icones
    /// A parte do espaço (nome, pastas e sites salvos). Sem os favoritos, ela aparece de qualquer jeito.
    @Ajuste("mostrarEspaco") static var mostrarEspaco = true
    /// A aba atual colorida: de fábrica ela é neutra.
    @Ajuste("corNaAba") static var corNaAba = false
    static var espacoVisivel: Bool { mostrarEspaco || !mostrarFavoritos }
    /// Mostra também os favoritos do próprio Safari, com as pastas dele.
    @Ajuste("favoritosDoSafari") static var favoritosDoSafari = false
    /// Passar o mouse numa pasta fechada mostra o que tem nela, ao lado da barra.
    @Ajuste("pastaAoPassar") static var pastaAoPassar = true
    /// Cada aba aparece só no espaço em que foi aberta.
    @Ajuste("abasPorEspaco") static var abasPorEspaco = true
    /// Sincroniza a biblioteca pelo iCloud Drive da pessoa.
    @Ajuste("nuvem") static var nuvem = false
    @Ajuste("espacoComo") static var espacoComo: FavoritosComo = .lista
    @Ajuste("espacoCompacto") static var espacoCompacto = true
    @Ajuste("favoritosCompactos") static var favoritosCompactos = true
    @Ajuste("corDoConteudo") static var corDoConteudo: CorDoConteudo = .pasta
    @Ajuste("mostrarFechadas") static var mostrarFechadas = true
    /// Partes da barra que a pessoa pode tirar.
    @Ajuste("mostrarSetas") static var mostrarSetas = true
    @Ajuste("mostrarEndereco") static var mostrarEndereco = false
    @Ajuste("mostrarDownloads") static var mostrarDownloads = true
    /// Some enquanto a janela do navegador anda e volta no lugar: nenhuma tremida, em troca de sair de vista.
    @Ajuste("sumirAoMover") static var sumirAoMover = true
    @Ajuste("iconesRecentes") static var iconesRecentes: [String] = []
    @Ajuste("tomDePele") static var tomDePele = 0
    @Ajuste("estiloIcone") static var estiloIcone: EstiloIcone = .sozinho
    @Ajuste("espacoNaFaixa") static var espacoNaFaixa: EspacoNaFaixa = .icone
    @Ajuste("abrirSiteEspaco") static var abrirSiteEspaco: AbrirFavorito = .aberta
    @Ajuste("abrirFavorito") static var abrirFavorito: AbrirFavorito = .aberta
    /// O que a Nova aba abre e quem faz as pesquisas; `novaAbaSite` só vale com "Outro site…".
    @Ajuste("buscador") static var buscador: Buscador = .google
    @Ajuste("novaAbaSite") static var novaAbaSite = ""
    @Ajuste("novaAba") static var novaAba: NovaAba = .safari
    @Ajuste("historicoNovaAba") static var historicoNovaAba = true
    @Ajuste("sugestoes") static var sugestoes = true
    @Ajuste("placement") static var placement: Placement = .attached
    @Ajuste("makeRoom") static var makeRoom = true
    /// Grudada: a barra fica por cima da faixa de abas verticais do Safari, tampando ela.
    @Ajuste("cobrirAbas") static var cobrirAbas = true
    @Ajuste("larguraAbas") static var larguraAbas = 54.0  // largura da faixa de abas do Safari
    /// Recolhe para os ícones, com ou sem as abas verticais do Safari.
    @Ajuste("autoEsconder") static var autoEsconder = true
    @Ajuste("larguraFaixa") static var larguraFaixa = 52.0
    @Ajuste("tempoRecolher") static var tempoRecolher: TempoRecolher = .normal
    /// Navegador em tela cheia: some (padrão). Ligado, só some no vídeo em tela cheia.
    @Ajuste("mostrarEmTelaCheia") static var mostrarEmTelaCheia = false

    /// Os dois jeitos da barra grudada, para os menus.
    static var modoBarra: ModoBarra {
        get { autoEsconder ? .mouse : .aberta }
        set { autoEsconder = newValue == .mouse }
    }
    /// Aparência das janelas: vidro (translúcido) ou sólido, com cor do sistema ou personalizada.
    @Ajuste("fundo") static var fundo: Fundo = .vidro
    @Ajuste("corFundo") static var corFundo = ""          // hex; vazio = cor do sistema
    @Ajuste("intensidade") static var intensidade = 0.35  // força da cor sobre o vidro
    @Ajuste("destaque") static var destaque = ""          // hex; vazio = cor do espaço
    @Ajuste("corPastas") static var corPastas = ""        // hex; vazio = azul
    /// Letra da barra: vazio = do sistema; "redonda", "serifa", "mono" ou o nome de uma fonte do Mac.
    @Ajuste("fonte") static var fonte = ""
    @Ajuste("tamanhoTexto") static var tamanhoTexto = 1.0
    @Ajuste("linhas") static var linhas: AlturaDasLinhas = .normal
    @Ajuste("cantos") static var cantos: Cantos = .suaves
    @Ajuste("corFundo2") static var corFundo2 = ""        // segunda cor do degradê; vazio = liso
    @Ajuste("corTexto") static var corTexto = ""          // hex; vazio = conforme o fundo
    /// Barra recolhida. Vazio = como na barra aberta; no fundo, "safari" = sempre a cor da faixa do Safari.
    @Ajuste("corFaixa") static var corFaixa = ""
    @Ajuste("corTextoFaixa") static var corTextoFaixa = ""
    @Ajuste("fonteFaixa") static var fonteFaixa = ""
    @Ajuste("tamanhoTextoFaixa") static var tamanhoTextoFaixa = 1.0
    @Ajuste("tamanhoIcones") static var tamanhoIcones = 1.0
    @Ajuste("nomesNaFaixa") static var nomesNaFaixa = false
    /// Listas dos favoritos. Vazio = como na barra aberta. O fundo e a opacidade são das que abrem ao lado.
    @Ajuste("corLista") static var corLista = ""
    @Ajuste("opacidadeLista") static var opacidadeLista = 0.9
    @Ajuste("corTextoLista") static var corTextoLista = ""
    @Ajuste("fonteLista") static var fonteLista = ""
    @Ajuste("tamanhoTextoLista") static var tamanhoTextoLista = 1.0
    /// Pergunta uma vez por dia ao GitHub se saiu versão nova.
    @Ajuste("avisarVersao") static var avisarVersao = true
}

enum EspacoNaFaixa: String, CaseIterable, Identifiable {
    case icone, pastas, oculto
    var id: Self { self }
    var simbolo: String {
        switch self {
        case .icone: "briefcase.fill"
        case .pastas: "folder.fill"
        case .oculto: "eye.slash"
        }
    }
    var explicacao: String {
        switch self {
        case .icone: T("Só o ícone do espaço")
        case .pastas: T("Pastas principais do espaço")
        case .oculto: T("Sem ícone nem pastas do espaço")
        }
    }
    var nome: String {
        switch self {
        case .icone: T("Ícone do espaço")
        case .pastas: T("Pastas")
        case .oculto: T("Ocultar")
        }
    }
}

enum AbrirFavorito: String, CaseIterable, Identifiable {
    static func destino(_ link: Link, comando: Bool = false) -> Self {
        comando ? .nova : (link.pinned ? Prefs.abrirFavorito : Prefs.abrirSiteEspaco)
    }

    case aberta, nova, atual
    var id: String { rawValue }
    var nome: String {
        switch self {
        case .aberta: T("Ir para a aba já aberta")
        case .nova: T("Sempre abrir nova aba")
        case .atual: T("Abrir na aba atual")
        }
    }
}

/// Como a pasta de favoritos mostra os sites: ícones ou lista dentro da barra, ou uma lista que abre ao lado.
enum FavoritosComo: String, CaseIterable, Identifiable {
    case icones, lista, lado, espaco
    static let modosDoEspaco: [Self] = [.icones, .lista, .lado]
    var abreAoLado: Bool { self == .lado }
    var permiteRolagem: Bool { self == .lista || self == .icones }
    var id: String { rawValue }
    var nome: String {
        switch self {
        case .icones: T("Ícones")
        case .lista: T("Lista")
        case .lado: T("Abrir ao lado")
        case .espaco: T("Igual a um espaço")
        }
    }
    var simbolo: String {
        switch self {
        case .icones: "square.grid.2x2"
        case .lista: "list.bullet"
        case .lado: Prefs.side == .left ? "rectangle.righthalf.inset.filled" : "rectangle.lefthalf.inset.filled"
        case .espaco: "list.bullet.indent"
        }
    }
}

enum CorDoConteudo: String, CaseIterable, Identifiable {
    case pasta, icones, fundo
    var id: String { rawValue }
    var nome: String {
        switch self {
        case .pasta: T("Só na pasta")
        case .icones: T("Ícones")
        case .fundo: T("Fundo")
        }
    }
}

enum Fundo: String { case vidro, solido }

enum TempoRecolher: String, CaseIterable {
    case rapido, normal, lento
    var segundos: TimeInterval {
        switch self { case .rapido: 0.15; case .normal: 0.35; case .lento: 1 }
    }
    var nome: String {
        switch self { case .rapido: T("Rápido"); case .normal: T("Normal"); case .lento: T("Lento") }
    }
    var rotulo: String {
        nome + " · " + segundos.formatted(.number.locale(Idioma.locale)) + " s"
    }
}

enum ModoBarra: String, CaseIterable, Identifiable {
    case mouse, aberta
    var id: String { rawValue }
    var nome: String {
        switch self {
        case .aberta: T("Sempre aberta")
        case .mouse: T("Recolher para ícones")
        }
    }
}

/// Estado compartilhado e ações de alto nível (Smart Save, Smart Copy...).
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var liveTabs: [LiveTab] = []
    @Published var toast: String?
    /// As últimas abas fechadas, a mais nova primeiro.
    @Published var fechadas: [Fechada] = []
    func exibeFechadas(_ mostrar: Bool) -> Bool { mostrar && !fechadas.isEmpty }
    /// Endereços repetidos que a pessoa disse para deixar assim.
    @Published var repetidasIgnoradas: Set<String> = []
    /// Abas escolhidas para fechar, salvar ou mover juntas, pelo número de cada uma.
    @Published var escolhidas: Set<Int> = []
    var ultimaEscolhida: Int?
    @Published var idioma = Idioma.codigo
    @Published var editingID: UUID?
    @Published var filter = ""
    /// +1 quando o próximo espaço entra pela direita, -1 pela esquerda (direção da transição).
    @Published var spaceDirection = 1
    @Published var showTrash = false
    @Published var showMemoria = false
    /// O que está aberto ao lado da barra (ou da barrinha): os favoritos ou uma pasta.
    @Published var aoLado: AlvoAoLado?
    /// As subpastas abertas ao lado dela, uma dentro da outra.
    @Published var aoLadoDentro: [AlvoAoLado] = []
    /// Algo salvo ou favorito está sendo arrastado.
    @Published var arrastando = false
    private var arrastado: (url: String, item: Solto)?
    /// Barra recolhida na barrinha que imita a faixa de abas do Safari.
    @Published var mini = false
    /// Com a barrinha na tela, se a barra inteira continua pronta por baixo (mouse por perto, ou recolhida agora há pouco).
    @Published var montada = false
    /// Sem navegador visível, a janela mantém só a estrutura vazia.
    @Published var emRepouso = true
    @Published var larguraMini: CGFloat = 53
    /// Aberta por cima da faixa: encosta na barra de ferramentas e no fim da janela, sem moldura própria.
    @Published var gaveta = false
    @Published var larguraCheia: CGFloat = CGFloat(Prefs.width)
    /// Colada na janela do Safari: canto que a barra deixa livre para a barra de ferramentas dele. Solta: nil.
    @Published var recorte: CGSize?

    private var pollTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    let store = Store.shared

    // MARK: Abas ao vivo

    func startPolling() {
        guard Prefs.liveTabs, pollTask == nil else { return }
        if historico.abas.isEmpty { recuperarAbas() }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshTabs()
                guard let self, !Task.isCancelled else { return }
                let t = Ritmo.abas(grudada: Prefs.placement == .attached, calma: Date().timeIntervalSince(self.agitadaEm), poupando: Ritmo.poupando)
                self.devagarDesde = Prefs.placement == .attached && t > 1.2 ? Date() : nil
                try? await Task.sleep(for: .seconds(t))
            }
        }
    }

    /// Última mudança nas abas, ou última vez que a pessoa mexeu no mouse.
    private var agitadaEm = Date()
    /// Esperando mais do que o normal pela próxima leitura das abas.
    private var devagarDesde: Date?

    /// Mouse andando ou clicando: as abas voltam a ser lidas no ritmo normal.
    func pessoaMexeu(clicou: Bool = false) {
        agitadaEm = Date()
        guard pollTask != nil, let d = devagarDesde, clicou || Date().timeIntervalSince(d) > 1.2 else { return }
        devagarDesde = nil
        stopPolling()
        pollTask = Task { [weak self] in
            // Um clique abre ou fecha a aba um instante depois.
            if clicou { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            self?.pollTask = nil
            self?.startPolling()
        }
    }

    func stopPolling() { pollTask?.cancel(); pollTask = nil }

    var historico = Historico()
    /// Última vez que a pessoa trocou de espaço pela barra.
    var trocouEm = Date.distantPast
    var abasGravadas: [String: UUID] = [:]
    private var gravouAbas = Date()
    private var falhas = 0
    private var irParaAba: Task<Void, Never>?

    /// Grudada: só as abas da janela da frente do navegador ao lado. Borda da tela: todos os navegadores.
    func refreshTabs() async {
        var tabs: [LiveTab]
        if Prefs.placement == .attached, let b = BrowserBridge.preferred {
            let l = await BrowserBridge.lerAbas([b])
            // O navegador engasgou: fica o que já se sabia. Uma lista vazia faria todas as abas voltarem como
            // novas, no espaço aberto agora. Sem resposta várias vezes seguidas, aí sim não há abas.
            falhas = l.inteira ? 0 : falhas + 1
            if !l.inteira && falhas < 6 { return }
            tabs = l.abas.filter { $0.window == 1 }
        } else {
            tabs = await BrowserBridge.liveTabs(Browser.running)
        }
        let antes = historico.abas.map(\.espaco), numeros = historico.abas.map(\.id)
        let passo = historico.acompanhar(tabs.map(\.url), janela: tabs.first?.browser.isSafari == true && Prefs.placement == .attached ? BrowserBridge.janelaDaFrente : nil, ativa: tabs.firstIndex { $0.active && $0.window == 1 }, espaco: store.active.id)
        FavoritosDoSafari.shared.conferir()
        if !historico.fechadas.isEmpty { lembrarFechadas(historico.fechadas, titulos: liveTabs) }
        if tabs != liveTabs {
            agitadaEm = Date()
            trocarAbas(tabs, antes: numeros)
            if !escolhidas.isEmpty { escolhidas.formIntersection(historico.abas.map(\.id)) }
        } else if antes != historico.abas.map(\.espaco) { objectWillChange.send() }
        seguir(passo)
        if Date().timeIntervalSince(gravouAbas) > 30 { gravouAbas = Date(); lembrarAbas() }
    }

    // MARK: Abas salvas e suspensão

    /// Abas abertas no navegador que correspondem a este link salvo.
    func liveMatches(_ link: Link) -> [LiveTab] {
        let k = link.url.urlKey
        return liveTabs.filter { $0.url.urlKey == k }
    }

    /// Lista única para a barra inteira, a faixa de ícones e a seleção múltipla.
    /// Em “Sempre abrir nova aba” o site do espaço funciona só como atalho, mesmo se for favorito também.
    var unsavedTabs: [LiveTab] {
        let salvos = Prefs.espacoVisivel ? store.active.links.filter { !$0.isTrashed && !$0.pinned } : []
        var agrupadas = Prefs.mostrarFavoritos ? Set(store.pinned.map { $0.url.urlKey }) : []
        if Prefs.abrirSiteEspaco == .nova {
            for link in salvos { agrupadas.remove(link.url.urlKey) }
        } else {
            for link in salvos { agrupadas.insert(link.url.urlKey) }
        }
        return abasDaqui.filter { !agrupadas.contains($0.url.urlKey) }
    }

    /// A regra do espaço independe da dos favoritos. ⌘ sempre cria uma aba.
    func activate(_ link: Link) {
        let como = AbrirFavorito.destino(link, comando: NSEvent.modifierFlags.contains(.command))
        store.markOpened(link.id)
        if como != .aberta {
            if como == .nova { BrowserBridge.abrirEmNovaAba(link.url) }
            else { BrowserBridge.abrirNaAtual(link.url) }
            Task { try? await Task.sleep(for: .milliseconds(500)); await refreshTabs() }
            return
        }
        let matches = liveMatches(link)
        if let t = matches.first(where: \.active) ?? matches.first {
            levar(t, para: store.active.id)   // aberta em outro espaço: agora é usada neste
            BrowserBridge.focus(t)
        } else {
            let k = link.url.urlKey
            Task {
                // Só as abas da janela da frente ficam na barra: pode estar aberta em outra.
                if Prefs.liveTabs, Prefs.placement == .attached, let b = BrowserBridge.preferred, b.isRunning,
                   let t = await BrowserBridge.liveTabs([b]).first(where: { $0.url.urlKey == k }) { return BrowserBridge.focus(t) }
                BrowserBridge.open(link.url)
                MemoriaLeve.shared.restaurarRolagem(link.scrollY, url: link.url)
                MemoriaLeve.shared.restaurarMidia(link.midia, url: link.url)
            }
        }
        Task { try? await Task.sleep(for: .milliseconds(500)); await refreshTabs() }
    }

    /// O X de um site salvo atua só numa aba deste espaço.
    func fechar(_ link: Link) { if let t = abaParaSuspender(link) { fechar(t) } }

    /// O menu de um link age em uma única aba do espaço, mesmo com cópias em outras janelas.
    func abaParaSuspender(_ link: Link) -> LiveTab? {
        guard link.pinned || Prefs.abrirSiteEspaco != .nova else { return nil }
        let chave = link.url.urlKey
        let alvos = abasDaqui.filter { $0.url.urlKey == chave }
        return alvos.first { $0.active && $0.window == 1 } ?? alvos.first
    }

    /// Reabre uma aba suspensa (não salva) e a tira da lista.
    func reopen(_ parked: Link) {
        store.unpark(parked.id)
        BrowserBridge.open(parked.url)
        MemoriaLeve.shared.restaurarRolagem(parked.scrollY, url: parked.url)
        MemoriaLeve.shared.restaurarMidia(parked.midia, url: parked.url)
        Task { try? await Task.sleep(for: .milliseconds(600)); await refreshTabs() }
    }

    func suspendAllSaved() {
        suspender(store.library.spaces.flatMap(\.links).filter { !$0.isTrashed })
    }

    /// Suspende na hora as abas abertas destes links (de uma pasta, por exemplo), sem tirá-los de onde estão.
    func suspender(_ links: [Link]) {
        let saved = Set(links.map { $0.url.urlKey })
        Task {
            let all = await BrowserBridge.liveTabs(Browser.running)
            let ml = MemoriaLeve.shared
            let alvos = all.filter { saved.contains($0.url.urlKey) && !($0.active && $0.window == 1) && !ml.excecao(MemoriaLeve.host($0.url)) }
            // De trás para a frente, para fechar uma não mudar o lugar das outras. Quem toca som ou tem texto por enviar fica.
            var n = 0
            for t in alvos.sorted(by: { ($0.window, $0.index) > ($1.window, $1.index) }) where await ml.executar(t, modo: .susp, manual: false) { n += 1 }
            show(n == 0 ? T("Nenhuma aba salva aberta para suspender") : T("Abas suspensas: %1", n))
            await refreshTabs()
        }
    }

    func setLiveTabs(_ on: Bool) {
        Prefs.liveTabs = on
        objectWillChange.send()
        if on { startPolling() } else { stopPolling(); liveTabs = [] }
    }

    // MARK: Espaços

    func selectSpace(_ id: UUID, comAba: Bool = true) {
        let spaces = store.library.spaces
        showTrash = false   // o nome e as pastas do espaço não aparecem com a lixeira aberta
        guard let to = spaces.firstIndex(where: { $0.id == id }), id != store.active.id else { return }
        spaceDirection = to > store.activeIndex ? 1 : -1
        editingID = nil
        escolhidas = []; ultimaEscolhida = nil
        withAnimation(Theme.spring) { store.selectSpace(id) }
        guard comAba else { return }
        trocouEm = Date()
        // Passando por vários espaços, só a aba do último aparece.
        irParaAba?.cancel()
        irParaAba = Task { try? await Task.sleep(for: .milliseconds(350)); if !Task.isCancelled { mostrarAbaDaqui() } }
    }

    func switchSpace(by delta: Int) {
        let spaces = store.library.spaces
        let next = store.activeIndex + delta
        if spaces.indices.contains(next) { selectSpace(spaces[next].id) }
    }

    func newSpace() {
        let s = store.addSpace(name: T("Espaço %1", store.library.spaces.count + 1))
        selectSpace(s.id)
        editingID = s.id
        ajustarAtalhos()
    }

    /// URL da aba em foco na janela da frente do último navegador usado.
    var activeURL: String? {
        let b = BrowserBridge.preferred
        return liveTabs.first { $0.active && $0.window == 1 && $0.browser == b }?.url
    }

    // MARK: Ações

    func show(_ message: String) {
        toast = message
        Toast.shared.show(message)
    }

    /// Algo vai para o espaço: ele precisa estar à vista.
    func mostrarEspaco() {
        guard !Prefs.espacoVisivel else { return }
        Prefs.mostrarEspaco = true
        show(T("O espaço voltou a aparecer"))
    }

    func smartSave() {
        if !Prefs.espacoVisivel { return favoritarAtual() }
        guard let b = BrowserBridge.preferred else { return show(T("Abra um navegador para salvar a página")) }
        Task {
            guard let tab = await BrowserBridge.currentTab(b) else { return show(T("Não consegui ler a aba do %1", b.name)) }
            if store.save(title: tab.title, url: tab.url) != nil {
                if store.espacoFechado { withAnimation(Theme.spring) { store.alternarEspaco() } }
                show(T("Salvo em %1", store.active.name))
            }
        }
    }

    /// Botão + da pasta de favoritos: guarda a página aberta agora.
    func favoritarAtual() {
        guard let b = BrowserBridge.preferred else { return show(T("Abra um navegador para salvar a página")) }
        Task {
            guard let tab = await BrowserBridge.currentTab(b) else { return show(T("Não consegui ler a aba do %1", b.name)) }
            withAnimation(Theme.spring) {
                guard store.favoritar(title: tab.title, url: tab.url) != nil else { return }
                if store.favoritosFechados && Prefs.favoritosComo != .lado { store.alternarFavoritos() }
            }
            show(T("Salvo em %1", T("Favoritos")))
        }
    }

    /// Sites e links soltos na pasta, num favorito (fica no lugar dele) ou na barrinha.
    func favoritar(_ itens: [Solto], noLugarDe alvo: UUID? = nil) -> Bool {
        let antes = store.pinned.count
        var ok = false
        withAnimation(Theme.spring) {
            for i in itens {
                let site: (titulo: String, url: String)
                switch i {
                case .salvo(let id): store.favoritar(id, noLugarDe: alvo); ok = true; continue
                case .site(let url): site = (titulo(de: url), url)
                case .doSafari(let id):
                    // Só para mudar de lugar: solto na própria lista, sem alvo, continua como estava.
                    guard alvo != nil, let s = FavoritosDoSafari.shared.item(id), let u = s.url else { continue }
                    site = (s.titulo, u)
                case .pasta, .espaco: continue
                }
                guard let l = store.favoritar(title: site.titulo, url: site.url) else { continue }
                if let alvo { store.favoritar(l.id, noLugarDe: alvo) }
                ok = true
            }
        }
        // Só avisa quando entrou um novo; reordenar já se vê na hora.
        if store.pinned.count > antes { show(T("Salvo em %1", T("Favoritos"))) }
        return ok
    }

    /// Soltos no nome do espaço ou entre os salvos: ficam guardados nele, no lugar de `alvo` ou no fim.
    @discardableResult
    func guardar(_ itens: [Solto], noLugarDe alvo: UUID? = nil) -> Bool {
        var ok = false, novo = false, copiado = false
        withAnimation(Theme.spring) {
            for i in itens {
                var id: UUID?
                switch i {
                case .salvo(let l):
                    // Um favorito é copiado: ele continua nos Favoritos.
                    if let f = store.link(l), f.pinned {
                        id = store.copiar(title: f.title, url: f.url)?.id
                        copiado = true
                    } else {
                        if alvo == nil { store.guardar(l) }
                        id = l
                    }
                case .site(let url):
                    guard let l = store.save(title: titulo(de: url), url: url) else { continue }
                    for p in store.parked where p.url.urlKey == l.url.urlKey { store.unpark(p.id) }
                    if l.pinned { if !Prefs.mostrarFavoritos { store.guardar(l.id) } } else { id = l.id }
                    novo = true
                case .doSafari(let s): guard trazer(site: s) else { continue }; copiado = true
                case .pasta(.minha(let f)): store.moverPasta(f, noLugarDe: nil)
                case .pasta(.safari(let f)): store.trazer(pastaDoSafari: f); copiado = true
                case .espaco: continue
                }
                if let id, let alvo { store.guardar(id, noLugarDe: alvo) }
                ok = true
            }
            if ok { mostrarEspaco() }
            if ok && store.espacoFechado { store.alternarEspaco() }
        }
        if copiado { show(T("Copiado para %1", store.active.name)) } else if novo { show(T("Salvo em %1", store.active.name)) }
        return ok
    }

    func novaPasta() {
        mostrarEspaco()
        withAnimation(Theme.spring) {
            showTrash = false
            if store.espacoFechado { store.alternarEspaco() }
            editingID = store.addFolder(name: T("Nova pasta")).id
        }
    }

    /// Um site dos favoritos do Safari passa a ser daqui. No Safari, nada muda.
    func trazer(site id: String, pasta: UUID? = nil) -> Bool {
        guard let s = FavoritosDoSafari.shared.item(id), let u = s.url else { return false }
        return store.copiar(title: s.titulo, url: u, folder: pasta) != nil
    }

    /// Soltos lá embaixo, entre as abas: deixam de ser salvos ou favoritos. Um site de fora abre numa aba.
    func soltarNasAbas(_ itens: [Solto]) -> Bool {
        var ok = false
        withAnimation(Theme.spring) {
            for i in itens {
                switch i {
                case .salvo(let id):
                    guard let l = store.link(id) else { continue }
                    if showTrash { store.trash(id) } else { store.soltar(id, aberta: !liveMatches(l).isEmpty) }
                case .doSafari(let id), .pasta(.safari(let id)): store.ocultar(id)
                case .site(let url):
                    if !liveTabs.contains(where: { $0.url.urlKey == url.urlKey }) {
                        guard let u = Store.normalize(url) else { continue }
                        BrowserBridge.open(u)
                    }
                case .pasta(.minha), .espaco: continue
                }
                ok = true
            }
        }
        return ok
    }

    /// Chamado quando o arrasto começa: a barra mostra onde soltar para tirar o item dali, e lembra qual é ele.
    func arrasto(_ item: Solto, url: String? = nil) -> URL {
        let u = url.flatMap(URL.init(string:)) ?? URL(string: "safari-sidebar://item/\(UUID().uuidString)")!
        arrastado = (u.absoluteString, item)
        // Depois de o retrato da linha estar pronto, para ele sair como ela era.
        DispatchQueue.main.async { self.arrastando = self.arrastado != nil }
        return u
    }
    func arrastoAcabou() {
        arrastando = false
        // Quem recebe lê o endereço um instante depois de o botão subir.
        let u = arrastado?.url
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if !self.arrastando, self.arrastado?.url == u { self.arrastado = nil } }
    }
    /// O item que saiu daqui com esse endereço, ou um site de fora.
    func oQueE(_ url: String) -> Solto { arrastado?.url == url ? arrastado!.item : .site(url) }
    func arrasto(_ l: Link) -> URL { arrasto(store.tem(l.id) ? .salvo(l.id) : .doSafari(l.id.uuidString), url: l.url) }

    /// Nome de um site arrastado: o da aba aberta, se houver; senão o endereço curto.
    func titulo(de url: String) -> String {
        liveTabs.first { $0.url.urlKey == url.urlKey }?.title ?? URL(string: url)?.host?.replacingOccurrences(of: "www.", with: "") ?? url
    }

    func smartCopy() {
        guard let b = BrowserBridge.preferred else { return show(T("Nenhum navegador aberto")) }
        Task {
            guard let tab = await BrowserBridge.currentTab(b) else { return show(T("Não consegui ler a aba do %1", b.name)) }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(tab.url, forType: .string)
            show(T("Link copiado"))
        }
    }

    func saveAllTabs() {
        guard let b = BrowserBridge.preferred else { return show(T("Nenhum navegador aberto")) }
        mostrarEspaco()
        Task {
            let tabs = await BrowserBridge.liveTabs([b])
            guard !tabs.isEmpty else { return show(T("Nenhuma aba encontrada")) }
            let f = DateFormatter(); f.locale = Idioma.locale; f.setLocalizedDateFormatFromTemplate("dMMMjmm")
            let n = store.saveAll(tabs, folderName: T("Abas de %1", f.string(from: Date())))
            show(n == 0 ? T("Salvo em %1", store.active.name) : T("Abas salvas numa pasta nova: %1", n))
        }
    }

    func navigate(_ nav: BrowserBridge.Nav) {
        guard let b = BrowserBridge.preferred else { return }
        Task {
            var ok = await BrowserBridge.navigate(b, nav)
            if !ok && b.isSafari && nav != .reload {
                // Sem a opção de desenvolvedor nem a permissão de medir as abas: volta pelo que o app viu.
                await refreshTabs()
                if let i = liveTabs.firstIndex(where: { $0.window == 1 && $0.active }), let u = historico.mover(aba: i, nav == .back ? -1 : 1) {
                    BrowserBridge.abrirNaAtual(u); ok = true
                }
            }
            if !ok && b.isSafari && nav != .reload {
                show(T("Depois, em {desenvolvedor}, marque “{eventos}”."))
            }
            try? await Task.sleep(for: .milliseconds(400))
            await refreshTabs()
        }
    }

    func openDownloads() {
        NSWorkspace.shared.open(FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0])
    }

    func copyCurrentURL() {
        guard let url = activeURL else { return smartCopy() }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url, forType: .string)
        show(T("Link copiado"))
    }

    func open(_ link: Link) {
        store.markOpened(link.id)
        BrowserBridge.abrirEmNovaAba(link.url)
    }

    func openPinned(number n: Int) {
        let pins = store.pinned
        guard pins.indices.contains(n - 1) else { return }
        activate(pins[n - 1])
    }

    func copy(_ link: Link) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(link.url, forType: .string)
        show(T("Link copiado"))
    }

    // MARK: Arquivos

    func importBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json, UTType(filenameExtension: "ssb") ?? .data]
        panel.message = T("Escolha uma cópia de segurança feita pelo {app}")
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { show(T("Links importados: %1", try store.importFile(url))) } catch { show(T("Arquivo não reconhecido")) }
    }

    func exportLibrary() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = Idioma.app + ".json"
        panel.allowedContentTypes = [.json]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try store.exportJSON(to: url); show(T("Biblioteca exportada")) } catch { show(T("Falha ao exportar")) }
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do { newValue ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
            catch { show(T("Não consegui mudar o início automático")) }
            objectWillChange.send()
        }
    }
}
