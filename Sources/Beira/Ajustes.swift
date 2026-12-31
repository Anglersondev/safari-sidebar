import AppKit
import SwiftUI

enum AbaAjustes: String, CaseIterable, Identifiable {
    case geral, barra, pastas, aparencia, memoria, atalhos, permissoes, sobre
    var id: String { rawValue }
    var nome: String {
        switch self {
        case .geral: T("Geral")
        case .barra: T("Barra lateral")
        case .pastas: T("Pastas")
        case .aparencia: T("Aparência")
        case .memoria: T("Memória Leve")
        case .atalhos: T("Atalhos")
        case .permissoes: T("Permissões")
        case .sobre: T("Sobre")
        }
    }
    var icone: String {
        switch self {
        case .geral: "gearshape"
        case .barra: "sidebar.left"
        case .pastas: "folder"
        case .aparencia: "paintbrush"
        case .memoria: "memorychip"
        case .atalhos: "keyboard"
        case .permissoes: "lock.shield"
        case .sobre: "info.circle"
        }
    }
}

@MainActor
final class AjustesModelo: ObservableObject {
    static let shared = AjustesModelo()
    @Published var aba: AbaAjustes = .geral
    @Published var busca = ""

    @Published var alvo: String?

    /// Se uma opção depende de outra desligada, leve ao controle que a revela.
    func abrirResultado(_ destino: AbaAjustes, titulo: String) {
        let controle: String
        switch titulo {
        case T("Histórico do Safari") where Prefs.novaAba != .busca && Prefs.historicoNovaAba:
            controle = T("Ao clicar em Nova aba")
        case T("Histórico do Safari") where !Prefs.historicoNovaAba:
            controle = T("Mostrar histórico na Nova aba")
        case T("Espaço na barra recolhida") where Prefs.placement != .attached || !Prefs.autoEsconder:
            controle = Prefs.placement == .attached ? T("Como a barra fica") : T("Posição")
        case T("Tempo para recolher") where Prefs.placement == .attached && Prefs.modoBarra == .aberta:
            controle = T("Como a barra fica")
        case T("Tempo para recolher") where Prefs.placement == .screenEdge && Prefs.trigger != .edge:
            controle = T("Quando mostrar")
        case T("Como a barra fica") where Prefs.placement != .attached,
             T("Quando mostrar") where Prefs.placement != .screenEdge:
            controle = T("Posição")
        case T("Tampar as abas verticais do Safari") where Prefs.placement != .attached || Prefs.side != .left:
            controle = Prefs.placement != .attached ? T("Posição") : T("Lado")
        case T("Abrir espaço empurrando a janela") where Prefs.placement != .attached || Prefs.autoEsconder:
            controle = Prefs.placement != .attached ? T("Posição") : T("Como a barra fica")
        case T("Sumir enquanto a janela anda") where Prefs.placement != .attached:
            controle = T("Posição")
        case T("Jeito dos favoritos") where !Prefs.mostrarFavoritos:
            controle = T("Mostrar os favoritos")
        case T("Altura dos favoritos") where !Prefs.mostrarFavoritos || !Prefs.favoritosComo.permiteRolagem:
            controle = Prefs.mostrarFavoritos ? T("Jeito dos favoritos") : T("Mostrar os favoritos")
        case T("Altura do espaço") where !Prefs.espacoComo.permiteRolagem:
            controle = T("Pastas do espaço")
        case T("Destaque") where !Prefs.corNaAba:
            controle = T("Mostrar cor na aba atual")
        case T("Intensidade da cor") where Prefs.fundo != .vidro:
            controle = T("Tipo de fundo")
        case T("Segunda cor (degradê)") where Prefs.corFundo.isEmpty,
             T("Intensidade da cor") where Prefs.corFundo.isEmpty:
            controle = T("Cor do fundo")
        case T("Força da economia") where !MemoriaLeve.shared.config.limpeza:
            controle = T("Economizar memória sem fechar nada")
        default: controle = titulo
        }
        abrir(destino, alvo: controle)
    }

    func abrir(_ destino: AbaAjustes, alvo: String? = nil) {
        self.alvo = alvo
        busca = ""
        aba = destino
    }
}

@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    static let shared = SettingsWindow()
    static let tamanho = NSSize(width: 820, height: 640)
    private var window: NSWindow?
    var aberta: Bool { window?.isVisible == true || window?.isMiniaturized == true }

    /// A Aparência tem a prévia ao lado das opções.
    static func tamanho(_ a: AbaAjustes) -> NSSize {
        guard a == .aparencia || a == .pastas else { return tamanho }
        let tela = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1440, height: 900)
        return NSSize(width: min(tamanho.width + PreviaAoVivo.largura, tela.width), height: min(880, tela.height))
    }

    /// Muda de tamanho pelo meio, com o topo parado, sem sair da tela.
    func ajustarTamanho(_ a: AbaAjustes) {
        guard let w = window else { return }
        var f = w.frame; let t = Self.tamanho(a)
        f.origin.x -= (t.width - f.width) / 2; f.origin.y -= t.height - f.height; f.size = t
        if let v = w.screen?.visibleFrame {
            f.origin.x = max(v.minX, min(f.origin.x, v.maxX - f.width)); f.origin.y = max(v.minY, min(f.origin.y, v.maxY - f.height))
        }
        w.setFrame(f, display: true)
    }

    /// Mudanças de aparência sem salvar: pergunta, em vez de perder calado.
    func windowShouldClose(_ w: NSWindow) -> Bool {
        guard Rascunho.shared.mudou else { return true }
        let a = NSAlert()
        a.messageText = T("Salvar as mudanças na aparência?")
        a.informativeText = T("Sem salvar, as barras voltam a ser como eram.")
        a.addButton(withTitle: T("Salvar")); a.addButton(withTitle: T("Cancelar")); a.addButton(withTitle: T("Descartar"))
        a.beginSheetModal(for: w) { r in
            MainActor.assumeIsolated {
                if r == .alertSecondButtonReturn { return }
                if r == .alertFirstButtonReturn { Rascunho.shared.salvar() } else { Rascunho.shared.descartar() }
                w.close()
            }
        }
        return false
    }

    func windowWillClose(_ note: Notification) {
        if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.close() }
        if Rascunho.shared.mudou { Rascunho.shared.descartar() }
        Rascunho.shared.terminar()
        if !Assistente.shared.aberto { NSApp.setActivationPolicy(.accessory) }
        Faxina.soltar(window); window = nil
    }

    func show(_ aba: AbaAjustes? = nil) {
        if let aba { AjustesModelo.shared.abrir(aba) }
        if window == nil {
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: Self.tamanho),
                             styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: true)
            w.title = T("Ajustes do {app}")
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.isOpaque = true
            w.backgroundColor = .windowBackgroundColor
            let host = NSHostingView(rootView: AjustesView().environmentObject(AppState.shared).noIdioma().ignoresSafeArea())
            host.sizingOptions = []
            host.frame = NSRect(origin: .zero, size: Self.tamanho)
            host.autoresizingMask = [.width, .height]
            w.contentView = host
            window = w
            ajustarTamanho(AjustesModelo.shared.aba)
            w.center()
        }
        // Com ícone no Dock enquanto a janela está aberta.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.title = T("Ajustes do {app}")
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        window?.makeKeyAndOrderFront(nil)
    }
}

// MARK: - Janela

struct AjustesView: View {
    @ObservedObject private var modelo = AjustesModelo.shared
    @ObservedObject private var rascunho = Rascunho.shared

    var body: some View {
        let t = SettingsWindow.tamanho(modelo.aba)
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(AbaAjustes.allCases) { a in
                    Button { modelo.abrir(a) } label: {
                        VStack(spacing: 7) {
                            Image(systemName: a.icone).font(.system(size: 18)).frame(height: 22)
                            Text(a.nome).font(.system(size: 12.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(modelo.aba == a ? .primary : .secondary)
                        .frame(maxWidth: .infinity).frame(height: 60)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(modelo.aba == a ? 0.09 : 0)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(modelo.aba == a ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16).frame(maxWidth: 906)
            .padding(.top, 32).padding(.bottom, 10)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(T("Buscar nos Ajustes"), text: $modelo.busca).textFieldStyle(.plain)
                    .onExitCommand { modelo.busca = "" }
                if !modelo.busca.isEmpty {
                    Button { modelo.busca = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain).accessibilityLabel(T("Limpar a busca"))
                }
            }
            .padding(.horizontal, 10).frame(width: 340, height: 28)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .padding(.bottom, 10)
            Divider()
            HStack(spacing: 0) {
            ScrollViewReader { leitor in
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    if !modelo.busca.isEmpty { ResultadosDaBusca() } else {
                    switch modelo.aba {
                    case .geral: AbaGeral()
                    case .barra: AbaBarra()
                    case .pastas: AbaPastas()
                    case .aparencia: AbaAparencia()
                    case .memoria: AbaMemoria()
                    case .atalhos: AbaAtalhos()
                    case .permissoes: AbaPermissoes()
                    case .sobre: AbaSobre()
                    }
                    }
                }
                .padding(.horizontal, 32).padding(.vertical, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RolagemFina())
            }
            .id(modelo.aba)
            .task(id: modelo.alvo) {
                guard let alvo = modelo.alvo else { return }
                // Espere a janela mudar de tamanho e os controles avançados aparecerem.
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                leitor.scrollTo(alvo, anchor: .center)
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { modelo.alvo = nil }
            }
            }
            if modelo.aba == .aparencia || modelo.aba == .pastas { PreviaAoVivo() }
            }
            if modelo.aba == .aparencia || rascunho.mudou { BarraSalvar() }
        }
        .buttonStyle(BotaoAjuste()).controlSize(.large)
        .frame(width: t.width, height: t.height)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: modelo.aba) { _, a in SettingsWindow.shared.ajustarTamanho(a) }
    }
}

// MARK: - Peças

private struct DestaqueDaBusca: ViewModifier {
    let nome: String
    @ObservedObject private var modelo = AjustesModelo.shared

    func body(content: Content) -> some View {
        content.id(nome)
            .background(Color.accentColor.opacity(modelo.alvo == nome ? 0.15 : 0), in: RoundedRectangle(cornerRadius: 9))
    }
}

struct Secao<C: View>: View {
    let titulo: String
    let rodape: String?
    let conteudo: C
    init(_ titulo: String, rodape: String? = nil, @ViewBuilder conteudo: () -> C) {
        self.titulo = titulo; self.rodape = rodape; self.conteudo = conteudo()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(titulo).font(.system(size: 19, weight: .semibold))
                .modifier(DestaqueDaBusca(nome: [T("Idioma"), T("Posição"), T("Estilo")].contains(titulo) ? "secao-" + titulo : titulo))
            VStack(spacing: 0) { conteudo }
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.primary.opacity(0.045)))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
            if let rodape { Text(rodape).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

struct Separador: View {
    var body: some View { Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1).padding(.horizontal, 12) }
}

struct Linha<Direita: View, Baixo: View>: View {
    let icone: String, titulo: String, texto: String?
    var ancora: String?
    let direita: Direita, baixo: Baixo
    init(_ icone: String, _ titulo: String, _ texto: String? = nil,
         ancora: String? = nil, @ViewBuilder direita: () -> Direita = { EmptyView() }, @ViewBuilder baixo: () -> Baixo = { EmptyView() }) {
        self.icone = icone; self.titulo = titulo; self.texto = texto; self.ancora = ancora
        self.direita = direita(); self.baixo = baixo()
    }
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icone).font(.system(size: 19)).frame(width: 28).foregroundStyle(.primary.opacity(0.85))
            VStack(alignment: .leading, spacing: 4) {
                Text(titulo).font(.system(size: 13.5, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                if let texto {
                    Text(texto).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                baixo
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            direita
        }
        .padding(.horizontal, 14).padding(.vertical, 13)
        .modifier(DestaqueDaBusca(nome: ancora ?? titulo))
    }
}

/// Visual do estado, como botão (Pilula) ou só informação.
struct Selo: View {
    let ok: Bool, texto: String
    var body: some View {
        HStack(spacing: 7) {
            if ok {
                Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white, .green)
            } else {
                Image(systemName: "circle").foregroundStyle(.secondary)
            }
            Text(texto).font(.system(size: 12.5, weight: .medium))
        }
        .font(.system(size: 15))
        .frame(width: 112, height: 30)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ok ? Color.green.opacity(0.16) : Color.primary.opacity(0.07)))
    }
}

struct Pilula: View {
    let nome: String
    @Binding var ligado: Bool
    var body: some View {
        Button { ligado.toggle() } label: { Selo(ok: ligado, texto: ligado ? T("Ativado") : T("Desativado")).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityRepresentation { Toggle(nome, isOn: $ligado) }
    }
}

struct BarraValor: View {
    let rotulo: String
    @Binding var valor: Double
    let faixa: ClosedRange<Double>
    let passo: Double
    /// Sem o nome, quando a linha já o traz em cima.
    var soValor = false
    let formato: (Double) -> String

    var body: some View {
        GeometryReader { g in
            let f = min(max((valor - faixa.lowerBound) / (faixa.upperBound - faixa.lowerBound), 0), 1)
            ZStack(alignment: .leading) {
                Color.accentColor.opacity(0.2)
                // Escala em vez de largura: só transform.
                Color.accentColor.opacity(0.45).scaleEffect(x: f, anchor: .leading)
                HStack { if !soValor { Text(rotulo) }; Spacer(); Text(formato(valor)).monospacedDigit() }
                    .font(.system(size: 12.5, weight: .medium)).padding(.horizontal, 9)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                let p = min(max(v.location.x / g.size.width, 0), 1)
                let bruto = Double(p) * (faixa.upperBound - faixa.lowerBound)
                let n = min(faixa.lowerBound + (bruto / passo).rounded() * passo, faixa.upperBound)
                if n != valor { valor = n }
            })
        }
        .environment(\.layoutDirection, .leftToRight)   // o arraste é sempre da esquerda para a direita
        .frame(height: 28).padding(.top, 5)
        .accessibilityRepresentation { Slider(value: $valor, in: faixa, step: passo) { Text(rotulo) } }
    }
}

/// Botão do painel, na mesma altura e forma das pílulas.
struct BotaoAjuste: ButtonStyle {
    @Environment(\.isEnabled) private var ligado
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: 12.5, weight: .medium)).lineLimit(1)
            .foregroundStyle(c.role == .destructive ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
            .padding(.horizontal, 14).frame(minWidth: 84).frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(c.isPressed ? 0.16 : 0.09)))
            .contentShape(Rectangle())
            .opacity(ligado ? 1 : 0.4)
    }
}

/// Cores prontas em bolinhas; a última abre o seletor do Mac para qualquer cor.
struct Amostras: View {
    let nome: String
    let cores: [(nome: String, hex: String)]
    @Binding var hex: String
    var vazio = Color(nsColor: .windowBackgroundColor)
    /// A letra da bolinha sem cor: "A" de automático.
    var marcaVazio = "A"
    /// A cor de fábrica desta fileira.
    var padrao = ""

    private func igual(_ h: String) -> Bool { h.caseInsensitiveCompare(hex) == .orderedSame }

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            bolas
            if !igual(padrao) { VoltarAoPadrao { hex = padrao } }
        }
    }

    private var bolas: some View {
        let propria = !cores.contains { igual($0.hex) }
        return HStack(spacing: 9) {
            ForEach(cores, id: \.hex) { c in
                bola(c.nome, AnyShapeStyle(c.hex.isEmpty ? vazio : c.hex == Faixa.safari ? Color(nsColor: NSColor(hex: "#DEDEDE")!) : Color(hex: c.hex)), igual(c.hex), auto: c.hex.isEmpty) { hex = c.hex }
            }
            bola(T("Outra cor…"), propria ? AnyShapeStyle(Color(hex: hex)) : AnyShapeStyle(
                AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center)), propria, auto: false) {
                SeletorCor.shared.abrir(hex) { hex = $0 }
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .contain).accessibilityLabel(nome)
    }

    private func bola(_ n: String, _ cor: AnyShapeStyle, _ sim: Bool, auto: Bool, _ acao: @escaping () -> Void) -> some View {
        Button(action: acao) {
            Circle().fill(cor).frame(width: 22, height: 22)
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.22)))
                .overlay { if auto { Text(marcaVazio).font(.system(size: 11, weight: .bold)).foregroundStyle(.white).shadow(radius: 1) } }
                .padding(3).overlay(Circle().strokeBorder(Color.accentColor, lineWidth: 2).opacity(sim ? 1 : 0))
                .contentShape(Circle())
        }
        .buttonStyle(.plain).help(n).accessibilityLabel(n).accessibilityAddTraits(sim ? .isSelected : [])
    }
}

// MARK: - Abas

struct AbaGeral: View {
    @EnvironmentObject var state: AppState
    @AppStorage("liveTabs") private var liveTabs = true
    @AppStorage("iconeMenu") private var iconeMenu = true
    @AppStorage("buscador") private var buscador = Buscador.google
    @AppStorage("novaAbaSite") private var novaAbaSite = ""
    @AppStorage("novaAba") private var novaAba = NovaAba.safari
    @AppStorage("sugestoes") private var sugestoes = true
    @AppStorage("nuvem") private var nuvem = false

    var body: some View {
        Secao(T("Início")) {
            Linha("power", T("Abrir ao ligar o Mac"), T("O {app} já fica pronto ao lado do navegador."), direita: {
                Pilula(nome: T("Abrir ao ligar o Mac"), ligado: Binding(get: { state.launchAtLogin }, set: { state.launchAtLogin = $0 }))
            })
            Separador()
            Linha("square.on.square", T("Mostrar as abas abertas do navegador"), T("As abas do navegador aparecem na barra. Fechar no {app} fecha lá também."), direita: {
                Pilula(nome: T("Mostrar as abas abertas do navegador"), ligado: Binding(get: { liveTabs }, set: { state.setLiveTabs($0) }))
            })
            Separador()
            Linha("plus", T("Ao clicar em Nova aba"), novaAba == .safari ? T("O Safari controla o histórico e as sugestões na barra de endereço.") : nil, direita: { EscolhaDaNovaAba().labelsHidden().fixedSize() })
            Separador()
            Linha("magnifyingglass", T("Buscador"), novaAba == .safari ? Atalho.busca.combo.label + " · " + Idioma.app : T("Abre em Nova aba e faz as pesquisas."), direita: {
                HStack(spacing: 8) {
                    if buscador == .outro {
                        TextField("", text: $novaAbaSite, prompt: Text(verbatim: "https://…"))
                            .labelsHidden().textFieldStyle(.roundedBorder).frame(width: 170)
                            .accessibilityLabel(T("Outro site…"))
                    }
                    EscolhaDoBuscador().labelsHidden().fixedSize()
                }
            })
            Separador()
            Linha("text.magnifyingglass", T("Sugestões de pesquisa"), T("O que você digita na busca vai para o buscador."), direita: {
                Pilula(nome: T("Sugestões de pesquisa"), ligado: $sugestoes)
            })
            Separador()
            AjustesDoHistorico()
            Separador()
            Linha("menubar.rectangle", T("Mostrar na barra de menus"), T("Sem o ícone, abra o {app} de novo para ver os ajustes."), direita: {
                Pilula(nome: T("Mostrar na barra de menus"), ligado: $iconeMenu)
            })
            .onChange(of: iconeMenu) { (NSApp.delegate as? AppDelegate)?.mostrarIcone() }
        }
        AjustesDosOutros()
        AjustesDaNuvem()
        Secao(T("Idioma")) {
            Linha("globe", T("Idioma"), direita: {
                Picker(T("Idioma"), selection: Binding(get: { Idioma.escolhido }, set: { Idioma.escolher($0) })) {
                    OpcoesDeIdioma()
                }.labelsHidden().fixedSize()
            })
        }
        Secao(T("Seus dados"), rodape: nuvem ? T("Não coletamos nada. Tudo fica nos seus Macs e no seu iCloud.") : T("Não coletamos nada. Tudo fica neste Mac.")) {
            Linha("folder", T("Abas salvas e ajustes"), direita: {
                Button(T("Mostrar no Finder")) { NSWorkspace.shared.activateFileViewerSelecting([Store.shared.directory]) }
            })
            Separador()
            Linha("square.and.arrow.down", T("Biblioteca"), direita: {
                HStack { Button(T("Importar…")) { state.importBackup() }; Button(T("Exportar…")) { state.exportLibrary() } }
            })
            Separador()
            Linha("arrow.uturn.backward", T("Voltar tudo ao padrão"), T("A aparência e o jeito da barra voltam ao começo. Sites, pastas, ícones e cores que você escolheu ficam."), direita: {
                Button(T("Voltar ao padrão")) { Padrao.confirmar() }
            })
            Separador()
            Linha("trash", T("Desinstalar o {app}"), direita: {
                Button(T("Desinstalar"), role: .destructive) { Instalador.desinstalar() }
            })
        }
    }
}

private struct AjustesDosFavoritos: View {
    @ObservedObject private var safari = FavoritosDoSafari.shared
    @AppStorage("mostrarFavoritos") private var mostrar = true
    @AppStorage("favoritosComo") private var como = FavoritosComo.icones
    @AppStorage("favoritosDoSafari") private var doSafari = false
    @AppStorage("pastaAoPassar") private var aoPassar = true
    @AppStorage("espacoComo") private var espaco = FavoritosComo.lista
    @AppStorage("espacoCompacto") private var espacoCompacto = true
    @AppStorage("favoritosCompactos") private var favoritosCompactos = true
    @AppStorage("abrirFavorito") private var abrir = AbrirFavorito.aberta
    @AppStorage("mostrarEspaco") private var mostrarEspaco = true
    @Local private var passos = false

    var body: some View {
        Secao(T("Favoritos")) {
            Linha("sidebar.squares.left", T("O que aparece na barra"), T("Nada é apagado: é só o que fica à vista."), direita: {
                Picker(T("O que aparece na barra"), selection: Binding(
                    get: { !mostrar ? 2 : mostrarEspaco ? 0 : 1 },
                    set: { n in withAnimation(Theme.spring) { mostrar = n != 2; mostrarEspaco = n != 1 } })) {
                    Text(T("Favoritos e espaço")).tag(0)
                    Text(T("Só os favoritos")).tag(1)
                    Text(T("Só o espaço")).tag(2)
                }.labelsHidden().fixedSize()
            })
            Separador()
            Linha("star", T("Mostrar os favoritos"), T("Ocultos, eles continuam guardados."), direita: {
                Pilula(nome: T("Mostrar os favoritos"), ligado: $mostrar)
            })
            if mostrar {
                Separador()
                Linha("rectangle.grid.1x2", T("Jeito dos favoritos"), T("Escolha pelo desenho. A prévia ao lado mostra na hora."), baixo: {
                    Cartoes(opcoes: FavoritosComo.allCases.map { ($0, $0.nome) }, escolha: $como) { DesenhoDosFavoritos(como: $0) }.padding(.top, 6)
                })
                if como.permiteRolagem {
                    Separador()
                    altura(T("Altura dos favoritos"), $favoritosCompactos)
                }
            }
            Separador()
            Linha("folder", T("Pastas do espaço"), baixo: {
                Cartoes(opcoes: FavoritosComo.modosDoEspaco.map { ($0, $0.nome) }, escolha: $espaco) { DesenhoDosFavoritos(como: $0) }.padding(.top, 6)
            })
            if espaco.permiteRolagem {
                Separador()
                altura(T("Altura do espaço"), $espacoCompacto)
            }
            Separador()
            Linha("cursorarrow.click", T("Ao clicar em um site do espaço"), direita: {
                MenuSitesDoEspaco().labelsHidden().fixedSize()
            })
            Separador()
            Linha("paintpalette", T("Onde aplicar a cor"), direita: {
                EscolhaCorDaPasta().pickerStyle(.segmented).labelsHidden().fixedSize()
            })
            if espaco.abreAoLado || (mostrar && como.abreAoLado) {
                Separador()
                Linha("cursorarrow.rays", T("Abrir pastas ao passar o mouse"), T("A pasta abre ao lado, sem clicar."), direita: {
                    Pilula(nome: T("Abrir pastas ao passar o mouse"), ligado: $aoPassar)
                })
            }
            Separador()
            Linha("safari", T("Favoritos do Safari"), safari.semAcesso ? T("Os favoritos do Safari mudaram") : T("Com as mesmas pastas. O que mudar no Safari muda aqui."), direita: {
                HStack {
                    if doSafari {
                        Button(T("Desconectar")) { safari.desconectar(); passos = false }
                        Button(T("Atualizar")) { Task { if await !safari.ler() { safari.conectar() } } }
                    } else { Button(T("Conectar")) { safari.conectar() } }
                }
            })
            // O Mac deixou de permitir (acontece ao reiniciar): dá para liberar de vez nos Ajustes dele.
            if doSafari && (safari.semAcesso || passos) {
                Separador()
                VStack(alignment: .leading, spacing: 8) {
                    if passos {
                        Text("1. " + T("Em {acessoDisco}, clique em + e escolha o {app}."))
                        Text("2. " + T("Clique em “{escolherPastas}” e escolha a pasta Safari. Se ela não aparecer, aperte ⇧⌘G e cole o caminho, já copiado."))
                    }
                    Button(T("Nunca perguntar de novo")) { passos = true; safari.liberarSempre() }
                }
                .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 58).padding(.trailing, 14).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
            }
            Separador()
            Linha("cursorarrow.click", T("Ao clicar num favorito"), direita: {
                Picker(T("Ao clicar num favorito"), selection: $abrir) {
                    ForEach(AbrirFavorito.allCases) { Text($0.nome).tag($0) }
                }.labelsHidden().fixedSize()
            })
        }
    }

    private func altura(_ titulo: String, _ compacta: Binding<Bool>) -> some View {
        Linha("arrow.up.and.down", titulo, direita: {
            AlturaDaLista(titulo: titulo, compacta: compacta).pickerStyle(.segmented).labelsHidden().fixedSize()
        })
    }
}

struct EscolhaCorDaPasta: View {
    @AppStorage("corDoConteudo") private var cor = CorDoConteudo.pasta
    var body: some View {
        Picker(T("Onde aplicar a cor"), selection: $cor) {
            ForEach(CorDoConteudo.allCases) { Text($0.nome).tag($0) }
        }
    }
}

struct AlturaDaLista: View {
    let titulo: String
    @Binding var compacta: Bool
    var body: some View {
        Picker(titulo, selection: $compacta) {
            Text(T("Compacta")).tag(true)
            Text(T("Mostrar Tudo")).tag(false)
        }
    }
}

struct AbaPastas: View {
    var body: some View {
        OpcoesDaFaixa()
        AjustesSitesAbertos()
        AjustesDosFavoritos()
        AjustesDosIcones()
        AjustesDosEspacos()
        AjustesDeCadaPasta()
    }
}

private struct AjustesDosIcones: View {
    @AppStorage("estiloIcone") private var estilo = EstiloIcone.sozinho
    var body: some View {
        Secao(T("Ícones")) {
            Linha("app.badge", T("Ícone das pastas"), T("Vale para as pastas em que você escolheu um desenho."), baixo: {
                Cartoes(opcoes: EstiloIcone.allCases.map { ($0, $0.nome) }, escolha: $estilo) { DesenhoDoIcone(estilo: $0) }.padding(.top, 6)
            })
        }
    }
}

/// Cor, ícone, nome e "Suspender após" de cada espaço e pasta, o mesmo que está no "..." da barra.
private struct AjustesDeCadaPasta: View {
    @ObservedObject private var store = Store.shared
    @ObservedObject private var safari = FavoritosDoSafari.shared
    @AppStorage("favoritosDoSafari") private var doSafari = false
    @Local private var mais = false

    private struct Item: Identifiable {
        let id: String, alvo: Enfeitado, nivel: Int
    }

    /// As pastas na ordem em que aparecem, cada uma depois da de cima.
    private func pastas(_ e: Space, _ pai: UUID?, _ nivel: Int) -> [Item] {
        e.folders.filter { $0.parentID == pai }.sorted { $0.order < $1.order }.flatMap {
            [Item(id: $0.id.uuidString, alvo: .pasta(.minha($0.id)), nivel: nivel)] + pastas(e, $0.id, nivel + 1)
        }
    }

    private func doSafari(_ lista: [ItemDoSafari], _ nivel: Int) -> [Item] {
        lista.filter { $0.filhos != nil || (mais && nivel == 1) }.flatMap {
            [Item(id: $0.id, alvo: .pasta(.safari($0.id)), nivel: nivel)] + doSafari($0.filhos ?? [], nivel + 1)
        }
    }

    var body: some View {
        let dosEspacos = store.library.spaces.flatMap { [Item(id: $0.id.uuidString, alvo: .espaco($0.id), nivel: 0)] + pastas($0, nil, 1) }
        let favoritos = [Item(id: "favoritos", alvo: .pasta(.safari(PastaRef.dosFavoritos)), nivel: 0)] + (doSafari ? doSafari(safari.itens, 1) : [])
        Secao(T("Cor, ícone e suspensão"), rodape: T("Clique no ícone para mudar a cor e o desenho. O tempo é o de suspender as abas.")) {
            ForEach(Array((dosEspacos + favoritos).enumerated()), id: \.element.id) { n, i in
                if n > 0 { Separador() }
                LinhaDaPasta(alvo: i.alvo, nivel: i.nivel, mais: mais)
            }
            if doSafari {
                Separador()
                Linha("slider.horizontal.3", T("Mais opções"), T("O que mostrar dos Favoritos do Safari."), direita: {
                    Pilula(nome: T("Mais opções"), ligado: $mais)
                })
            }
        }
    }
}

private struct LinhaDaPasta: View {
    @ObservedObject private var store = Store.shared
    @ObservedObject private var safari = FavoritosDoSafari.shared
    let alvo: Enfeitado
    let nivel: Int
    let mais: Bool
    @Local private var painel = false
    @Local private var nome = ""
    @FocusState private var digitando: Bool

    private var espaco: Space? { if case .espaco(let id) = alvo { store.library.spaces.first { $0.id == id } } else { nil } }
    private var pasta: PastaRef? { if case .pasta(let p) = alvo { p } else { nil } }
    private var minha: UUID? { if case .minha(let id) = pasta { id } else { nil } }
    private var doSafari: String? { if case .safari(let id) = pasta, id != PastaRef.dosFavoritos { id } else { nil } }
    /// Um favorito solto do Safari só pode ser mostrado ou escondido.
    private var solto: ItemDoSafari? { doSafari.flatMap { id in safari.itens.first { $0.id == id && $0.filhos == nil } } }
    private var chave: String { solto?.chave ?? doSafari ?? "" }

    private var titulo: String { espaco?.name ?? solto?.titulo ?? pasta.flatMap { store.pasta($0)?.nome } ?? "" }

    private var tempo: Binding<Int> {
        Binding(get: { (espaco.map { $0.suspender } ?? pasta.flatMap { store.suspender($0) }) ?? -1 }, set: { n in
            let v = n < 0 ? nil : n
            if let e = espaco { store.setSuspender(space: e.id, v) } else if let p = pasta { store.setSuspender(p, v) }
        })
    }

    private func renomear() {
        if let e = espaco { store.renameSpace(e.id, to: nome) } else if let id = minha { store.renameFolder(id, to: nome) }
        nome = titulo
    }

    var body: some View {
        HStack(spacing: 10) {
            if solto != nil {
                Image(systemName: "globe").font(.system(size: 13)).foregroundStyle(.secondary).frame(width: 30, height: 28)
            } else {
                Button { painel = true } label: { icone.frame(width: 30, height: 28).contentShape(Rectangle()) }
                    .buttonStyle(.plain).help(T("Cor e ícone…")).accessibilityLabel(T("Cor e ícone…") + " " + titulo)
                    .popover(isPresented: $painel) {
                        PainelDeIcone(alvo: alvo, naBarra: false).environmentObject(store).environmentObject(AppState.shared)
                    }
            }
            if espaco != nil || minha != nil {
                TextField(titulo, text: $nome).textFieldStyle(.plain).font(.system(size: 13.5, weight: nivel == 0 ? .semibold : .regular))
                    .focused($digitando).onSubmit(renomear).onChange(of: digitando) { if !digitando { renomear() } }
                    .onAppear { nome = titulo }.onChange(of: titulo) { nome = titulo }
            } else {
                Text(titulo).font(.system(size: 13.5, weight: nivel == 0 ? .semibold : .regular)).lineLimit(1)
                Spacer(minLength: 0)
            }
            if doSafari != nil && mais {
                if solto == nil {
                    Toggle(T("Mostrar só o que tem dentro"), isOn: Binding(
                        get: { store.library.pastasDoSafari?[chave]?.solta == true }, set: { store.soltar(pastaDoSafari: chave, $0) }))
                        .toggleStyle(.checkbox).font(.system(size: 11.5))
                }
                Toggle(T("Mostrar"), isOn: Binding(get: { !store.oculto(chave) }, set: { store.ocultar(chave, !$0) }))
                    .toggleStyle(.checkbox).font(.system(size: 11.5))
            }
            if espaco != nil || minha != nil {
                Picker(T("Suspender após"), selection: tempo) {
                    Text(T("Padrão")).tag(-1)
                    Text(T("Nunca")).tag(0)
                    ForEach(MemoriaLeve.tempos, id: \.self) { Text(MemoriaLeve.fmt($0)).tag($0) }
                }.labelsHidden().frame(width: 110)
            }
        }
        .padding(.leading, 12 + CGFloat(nivel) * 22).padding(.trailing, 14).padding(.vertical, 6)
    }

    @ViewBuilder private var icone: some View {
        if let e = espaco {
            SpaceIcon(symbol: e.symbol, size: 16, tint: e.colorHex.isEmpty ? .primary : Color(hex: e.colorHex))
                .overlay(alignment: .bottomTrailing) { if !e.colorHex.isEmpty { Circle().fill(Color(hex: e.colorHex)).frame(width: 7, height: 7).offset(x: 4, y: 2) } }
        } else if let p = pasta, let v = store.pasta(p) {
            IconeDePasta(vista: v, aberta: false, tamanho: 14)
                .overlay(alignment: .bottomTrailing) { if let c = v.cor { Circle().fill(Color(hex: c)).frame(width: 7, height: 7).offset(x: 4, y: 2) } }
        }
    }
}

private struct AjustesDosEspacos: View {
    @AppStorage("abasPorEspaco") private var separar = true
    var body: some View {
        Secao(T("Espaços")) {
            Linha("square.on.square", T("Cada espaço com as suas abas"), T("A aba aparece só no espaço em que foi aberta. Os favoritos aparecem em todos."), direita: {
                Pilula(nome: T("Cada espaço com as suas abas"), ligado: $separar)
            })
        }
    }
}

private struct AjustesDaNuvem: View {
    @EnvironmentObject var state: AppState
    @ObservedObject private var nuvem = Nuvem.shared
    @Local private var backups: [URL] = []

    private var situacao: String {
        switch nuvem.estado {
        case .desligada: T("Espaços, pastas e favoritos iguais em todos os seus Macs.")
        case .salvo: T("Salvo no iCloud")
        case .enviando: T("Enviando ao iCloud…")
        case .semDrive: T("Ligue o iCloud Drive nos Ajustes do Mac.")
        case .negado: T("O Mac não deixou usar o iCloud Drive.")
        case .falhou: T("Não foi possível salvar")
        }
    }

    var body: some View {
        Secao("iCloud") {
            Linha("icloud", T("Sincronizar com o iCloud"), situacao, direita: {
                HStack {
                    if nuvem.estado == .falhou { Button(T("Tentar de novo")) { Task { await nuvem.sincronizar() } } }
                    if nuvem.estado == .negado { Button(T("Abrir Ajustes")) { Acesso.abrirAjustes("Privacy_FilesAndFolders") }.fixedSize() }
                    Pilula(nome: T("Sincronizar com o iCloud"), ligado: Binding(get: { nuvem.estado != .desligada }, set: { $0 ? nuvem.ligar() : nuvem.desligar() }))
                }
            })
            Separador()
            Linha("clock.arrow.circlepath", T("Cópia de segurança"), T("Uma cópia por dia e outra antes de apagar. Ficam as 10 últimas, mais uma por semana e por mês."), direita: {
                Menu(T("Restaurar…")) {
                    if Store.shared.podeDesfazer {
                        Button(T("Desfazer a restauração")) { fazer { try Store.shared.desfazerRestauracao() } }
                        Divider()
                    }
                    ForEach(backups, id: \.self) { u in Button(Self.dia(u)) { fazer { try Store.shared.restaurar(u) } } }
                }
                .fixedSize().disabled(backups.isEmpty && !Store.shared.podeDesfazer)
            })
        }
        .onAppear { backups = Store.shared.backups() }
        .onChange(of: nuvem.estado) { backups = Store.shared.backups() }
    }

    private func fazer(_ f: () throws -> Void) {
        do { try withAnimation(Theme.spring) { try f() }; state.show(T("Biblioteca restaurada")) } catch { state.show(T("Arquivo não reconhecido")) }
        backups = Store.shared.backups()
    }

    /// library-2026-12-21.json, na data do idioma da pessoa.
    private static func dia(_ u: URL) -> String {
        let origem = u.deletingLastPathComponent().path == Nuvem.shared.pastaDeBackups.path ? "iCloud" : "Mac"
        let d = String(u.deletingPathExtension().lastPathComponent.dropFirst(8))
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = d.count > 10 ? "yyyy-MM-dd-HHmmss" : "yyyy-MM-dd"
        return origem + " · " + (f.date(from: d)?.formatted(Date.FormatStyle(date: .long, time: d.count > 10 ? .shortened : .omitted, locale: Idioma.locale)) ?? d)
    }
}

/// Nos dois caminhos naturais dos Ajustes, as três opções ficam sempre à vista ao usar a faixa.
private struct OpcoesDaFaixa: View {
    @AppStorage("placement") private var posicao = Placement.attached
    @AppStorage("autoEsconder") private var recolher = true
    @AppStorage("espacoNaFaixa") private var escolha = EspacoNaFaixa.icone
    @ObservedObject private var store = Store.shared

    var body: some View {
        if posicao == .attached && recolher {
            VStack(alignment: .leading, spacing: 9) {
                Text(T("Espaço na barra recolhida")).font(.system(size: 19, weight: .semibold))
                HStack(spacing: 10) {
                    ForEach(EspacoNaFaixa.allCases) { opcao in cartao(opcao) }
                }.fixedSize(horizontal: false, vertical: true)
                Text(T("Aplica-se a todos os espaços. Os Favoritos continuam como estão."))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .modifier(DestaqueDaBusca(nome: T("Espaço na barra recolhida")))
        }
    }

    private func cartao(_ opcao: EspacoNaFaixa) -> some View {
        let selecionada = escolha == opcao
        let forma = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return Button { escolha = opcao } label: {
            HStack(spacing: 9) {
                Group {
                    switch opcao {
                    case .icone:
                        SpaceIcon(symbol: store.active.symbol, size: 20,
                                  tint: store.active.colorHex.isEmpty ? .primary : Color(hex: store.active.colorHex))
                    case .pastas:
                        DesenhoDePasta(cor: Color(hex: Theme.azulDasPastas), aberta: true, altura: 17)
                    case .oculto:
                        Image(systemName: opcao.simbolo).font(.system(size: 18, weight: .medium))
                    }
                }
                .frame(width: 26).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(opcao.nome).font(.system(size: 13, weight: .semibold))
                    Text(opcao.explicacao).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: selecionada ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 17)).foregroundStyle(selecionada ? Color.accentColor : .secondary)
                    .accessibilityHidden(true)
            }
            .padding(12).frame(maxWidth: .infinity, minHeight: 68, maxHeight: .infinity)
            .background(forma.fill(selecionada ? Color.accentColor.opacity(0.1) : Color.primary.opacity(0.04)))
            .overlay(forma.strokeBorder(selecionada ? Color.accentColor : Color.primary.opacity(0.1), lineWidth: selecionada ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(selecionada ? .isSelected : [])
    }
}

struct AbaBarra: View {
    @AppStorage("side") private var side: SidebarSide = .left
    @AppStorage("trigger") private var trigger: TriggerMode = .edge
    @AppStorage("width") private var width: Double = 248
    @AppStorage("placement") private var placement: Placement = .attached
    @AppStorage("makeRoom") private var makeRoom = true
    @AppStorage("cobrirAbas") private var cobrirAbas = true
    @AppStorage("larguraAbas") private var larguraAbas = 54.0
    @AppStorage("autoEsconder") private var autoEsconder = true
    @AppStorage("tempoRecolher") private var tempoRecolher: TempoRecolher = .normal
    @AppStorage("mostrarEmTelaCheia") private var mostrarEmTelaCheia = false
    @AppStorage("sumirAoMover") private var sumirAoMover = true
    @AppStorage("mostrarFavoritos") private var mostrarFavoritos = true
    @AppStorage("mostrarEndereco") private var mostrarEndereco = false
    @AppStorage("mostrarSetas") private var mostrarSetas = true
    @AppStorage("mostrarDownloads") private var mostrarDownloads = true
    @ObservedObject private var permissoes = Permissoes.shared
    private var acesso: Bool { permissoes.acesso }

    var body: some View {
        if placement == .attached {
            VStack(alignment: .leading, spacing: 10) {
                Text(T("Como a barra fica")).font(.system(size: 19, weight: .semibold)).modifier(DestaqueDaBusca(nome: T("Como a barra fica")))
                CartoesDeModo(modo: Binding(get: { Prefs.modoBarra }, set: {
                    Prefs.modoBarra = $0; autoEsconder = Prefs.autoEsconder
                }))
            }
        }
        OpcoesDaFaixa()
        if (placement == .attached && autoEsconder) || (placement == .screenEdge && trigger == .edge) {
            Linha("timer", T("Tempo para recolher"), direita: {
                HStack(spacing: 4) {
                    ForEach(TempoRecolher.allCases, id: \.self) { tempo in
                        OpcaoDaBarra(nome: tempo.rotulo, selecionada: tempo == tempoRecolher) { tempoRecolher = tempo }
                    }
                }
                .frame(maxWidth: 414)
                .accessibilityElement(children: .contain).accessibilityLabel(T("Tempo para recolher"))
            })
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 11))
            .onChange(of: tempoRecolher) { SidebarController.shared.relayout() }
        }
        Secao(T("O que aparece na barra")) {
            Linha("star", T("Favoritos"), direita: { Pilula(nome: T("Favoritos"), ligado: $mostrarFavoritos) })
            Separador()
            Linha("link", T("Barra de endereço"), direita: { Pilula(nome: T("Barra de endereço"), ligado: $mostrarEndereco) })
            Separador()
            Linha("arrow.left.arrow.right", T("Voltar, avançar e recarregar"), direita: { Pilula(nome: T("Voltar, avançar e recarregar"), ligado: $mostrarSetas) })
            Separador()
            Linha("square.and.arrow.down", T("Botão de Downloads"), direita: { Pilula(nome: T("Botão de Downloads"), ligado: $mostrarDownloads) })
        }
        Secao(T("Posição")) {
            if placement == .screenEdge {
                Linha("cursorarrow.motionlines", T("Quando mostrar"), direita: {
                    Picker(T("Quando mostrar"), selection: $trigger) {
                        Text(T("Ao encostar o mouse na borda")).tag(TriggerMode.edge)
                        Text(T("Só pelo atalho")).tag(TriggerMode.shortcut)
                        Text(T("Sempre visível")).tag(TriggerMode.always)
                    }.labelsHidden().fixedSize()
                })
                Separador()
            }
            Linha("macwindow", T("Posição"), direita: {
                Picker(T("Posição"), selection: $placement) {
                    Text(T("Grudada no navegador")).tag(Placement.attached)
                    Text(T("Na borda da tela")).tag(Placement.screenEdge)
                }.labelsHidden().fixedSize()
            })
            Separador()
            Linha("arrow.left.and.right", T("Lado"), direita: {
                Picker(T("Lado"), selection: $side) {
                    Text(T("Esquerda")).tag(SidebarSide.left); Text(T("Direita")).tag(SidebarSide.right)
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
            })
            Separador()
            Linha("ruler", T("Tamanho da barra aberta"), baixo: {
                TamanhosDaBarra(valor: $width, tamanhos: [220, 248, 320])
                BarraValor(rotulo: T("Largura"), valor: $width, faixa: 220...380, passo: 4) { "\(Int($0)) pt" }
            })
        }
        Secao(T("Navegador")) {
            if placement == .attached && side == .left {
                Linha("rectangle.lefthalf.inset.filled", T("Tampar as abas verticais do Safari"),
                      acesso ? T("Acompanha sozinha a largura das abas do Safari.") : T("Sem a permissão, acerte a largura à mão."), direita: {
                    Pilula(nome: T("Tampar as abas verticais do Safari"), ligado: $cobrirAbas)
                }, baixo: {
                    if cobrirAbas && !acesso {
                        BarraValor(rotulo: T("Largura das abas do Safari"), valor: $larguraAbas, faixa: 30...380, passo: 1) { "\(Int($0)) pt" }
                    }
                })
                Separador()
            }
            if placement == .attached && !autoEsconder {
                Linha("arrow.right.to.line", T("Abrir espaço empurrando a janela"), T("A janela do navegador anda para o lado e nada fica por baixo."), direita: {
                    Pilula(nome: T("Abrir espaço empurrando a janela"), ligado: $makeRoom)
                })
                Separador()
            }
            if placement == .attached {
                Linha("macwindow.on.rectangle", T("Sumir enquanto a janela anda"), T("Volta para o lugar quando você solta a janela, sem tremer."), direita: {
                    Pilula(nome: T("Sumir enquanto a janela anda"), ligado: $sumirAoMover)
                })
                Separador()
            }
            Linha("play.rectangle", T("Aparecer em tela cheia"), T("Desligado, some em qualquer tela cheia. Ligado, some só no vídeo."), direita: {
                Pilula(nome: T("Aparecer em tela cheia"), ligado: $mostrarEmTelaCheia)
            })
        }
        .onChange(of: side) { SidebarController.shared.relayout() }
        .onChange(of: width) { SidebarController.shared.relayout() }
        .onChange(of: cobrirAbas) { SidebarController.shared.relayout() }
        .onChange(of: larguraAbas) { SidebarController.shared.relayout() }
        .onChange(of: autoEsconder) { SidebarController.shared.hide(); SidebarController.shared.relayout() }
        .onChange(of: placement) { SidebarController.shared.hide(); SidebarController.shared.relayout() }
        .onChange(of: trigger) { _, v in
            if v == .always { SidebarController.shared.show() } else { SidebarController.shared.hide() }
        }
        .task { while !Task.isCancelled { await permissoes.atualizar(); try? await Task.sleep(for: .seconds(1)) } }
    }
}

struct AbaAparencia: View {
    @AppStorage("fundo") private var fundo: Fundo = .vidro
    @AppStorage("corFundo") private var corFundo = ""
    @AppStorage("intensidade") private var intensidade = 0.35
    @AppStorage("destaque") private var destaque = ""
    @AppStorage("corPastas") private var corPastas = ""
    @AppStorage("fonte") private var fonte = ""
    @AppStorage("tamanhoTexto") private var tamanhoTexto = 1.0
    @AppStorage("linhas") private var linhas = AlturaDasLinhas.normal
    @ObservedObject private var store = Store.shared
    @AppStorage("corTexto") private var corTexto = ""
    @AppStorage("meusTemas") private var meusTemas = Data()
    @AppStorage("corFundo2") private var corFundo2 = ""
    @AppStorage("corNaAba") private var corNaAba = false
    @Local private var maisOpcoes = false
    @Local private var fontes: [String] = []

    var body: some View {
        OndeValeOTema()
        DimensoesDaBarra()
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(T("Temas prontos")).font(.system(size: 19, weight: .semibold)).modifier(DestaqueDaBusca(nome: T("Temas prontos")))
                Spacer()
                Button(T("Guardar como meu tema")) { Tema.guardarAtual() }
                    .disabled((Tema.prontos + Tema.meus(meusTemas)).contains { $0.igual(Visual()) })
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                ForEach(Tema.prontos) { CartaoDeTema(tema: $0) }
                ForEach(Tema.meus(meusTemas)) { t in
                    CartaoDeTema(tema: t).contextMenu {
                        Button(T("Apagar tema"), role: .destructive) { t.meu.map { Tema.apagar($0) } }
                    }
                }
            }
        }
        Secao(T("Cores")) {
            Linha("circle.hexagongrid", T("Cor do espaço") + ": \(store.active.name)", ancora: T("Cor do espaço"), direita: {
                Amostras(nome: T("Cor do espaço"), cores: [(T("Nenhuma"), "")] + Theme.palette.map { (T($0.name), $0.hex) }, hex: Binding(
                    get: { store.active.colorHex }, set: { Rascunho.shared.pintarEspaco(store.active.id, $0) }), marcaVazio: "–", padrao: Space.corPadrao)
            })
            Separador()
            Linha("macwindow", T("Mostrar cor na aba atual"), T("Desligado, ela fica marcada em um tom neutro."), direita: {
                Pilula(nome: T("Mostrar cor na aba atual"), ligado: $corNaAba)
            })
            if corNaAba {
                Separador()
                Linha("sparkles", T("Destaque"), direita: {
                    Amostras(nome: T("Destaque"), cores: [(T("Cor do espaço"), "")] + Theme.palette.map { (T($0.name), $0.hex) }, hex: $destaque, vazio: Color(hex: store.active.colorHex))
                })
            }
            Separador()
            Linha("folder", T("Cor das pastas"), direita: {
                Amostras(nome: T("Cor das pastas"), cores: [(T("Padrão"), "")] + Theme.palette.map { (T($0.name), $0.hex) }, hex: $corPastas, vazio: Color(hex: Theme.azulDasPastas))
            })
            Separador()
            Linha("arrow.counterclockwise", T("Cores padrão"), direita: {
                Button(T("Restaurar")) { fundo = .vidro; corFundo = ""; corFundo2 = ""; intensidade = 0.35; destaque = ""; corPastas = ""; corTexto = ""; Rascunho.shared.pintarEspaco(store.active.id, Space.corPadrao) }
            })
        }
        .onAppear {
            if AjustesModelo.shared.alvo != nil { maisOpcoes = true }
            Rascunho.shared.comecar()
            // A fonte escolhida entra mesmo que tenha sido removida do Mac, para o menu não ficar vazio.
            let l = NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }
            fontes = ["", "redonda", "serifa", "mono"].contains(fonte) || l.contains(fonte) ? l : [fonte] + l
        }
        Button { withAnimation(Theme.spring) { maisOpcoes.toggle() } } label: {
            HStack(spacing: 8) {
                Text(T("Mais opções")).font(.system(size: 19, weight: .semibold))
                Image(systemName: "chevron.forward").font(.system(size: 12, weight: .semibold)).rotationEffect(.degrees(maisOpcoes ? 90 : 0))
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        if maisOpcoes {
            SecaoDoEstilo()
            Secao(T("Texto")) {
                Linha("textformat", T("Fonte"), direita: {
                    Picker(T("Fonte"), selection: $fonte) {
                        Text(T("Do sistema")).tag("")
                        Text(T("Arredondada")).tag("redonda"); Text(T("Clássica, de livro")).tag("serifa"); Text(T("De máquina de escrever")).tag("mono")
                        Divider()
                        ForEach(fontes, id: \.self) { Text($0).tag($0) }
                    }.labelsHidden().frame(maxWidth: 210).fixedSize()
                })
                Separador()
                Linha("textformat.size", T("Tamanho do texto"), baixo: {
                    BarraValor(rotulo: T("Tamanho do texto"), valor: $tamanhoTexto, faixa: 0.85...1.3, passo: 0.05, soValor: true) { "\(Int(($0 * 100).rounded()))%" }
                })
                Separador()
                Linha("arrow.up.and.down", T("Altura das linhas"), direita: {
                    Picker(T("Altura das linhas"), selection: $linhas) {
                        ForEach(AlturaDasLinhas.allCases) { Text($0.nome).tag($0) }
                    }.pickerStyle(.segmented).labelsHidden().fixedSize()
                })
                Separador()
                Linha("character", T("Cor do texto"), direita: {
                    Amostras(nome: T("Cor do texto"), cores: CoresProntas.texto.map { (T($0.nome), $0.hex) }, hex: $corTexto)
                })
            }
            Secao(T("Fundo")) {
                Linha("drop", T("Tipo de fundo"), T("Vidro deixa ver o que está atrás. Sólido é uma cor lisa."), direita: {
                    Picker(T("Tipo de fundo"), selection: $fundo) {
                        Text(T("Vidro")).tag(Fundo.vidro); Text(T("Sólido")).tag(Fundo.solido)
                    }.pickerStyle(.segmented).labelsHidden().fixedSize()
                })
                Separador()
                Linha("paintpalette", T("Cor do fundo"), T("Escolha uma pronta ou qualquer cor."), direita: {
                    Amostras(nome: T("Cor do fundo"), cores: CoresProntas.fundo.map { (T($0.nome), $0.hex) }, hex: $corFundo)
                })
                if !corFundo.isEmpty {
                    Separador()
                    Linha("square.fill.on.square.fill", T("Segunda cor (degradê)"), direita: {
                        Amostras(nome: T("Segunda cor (degradê)"), cores: [(T("Nenhuma"), "")] + CoresProntas.fundo.filter { !$0.hex.isEmpty }.map { (T($0.nome), $0.hex) }, hex: $corFundo2, marcaVazio: "–")
                    })
                }
                if fundo == .vidro && !corFundo.isEmpty {
                    Separador()
                    Linha("circle.lefthalf.filled", T("Intensidade da cor"), baixo: {
                        BarraValor(rotulo: T("Intensidade da cor"), valor: $intensidade, faixa: 0.05...0.95, passo: 0.05, soValor: true) { "\(Int(($0 * 100).rounded()))%" }
                    })
                }
            }
            .onChange(of: fundo) { Aparencia.aplicarTodos() }
            .onChange(of: corFundo) { Aparencia.aplicarTodos() }
            .onChange(of: corFundo2) { Aparencia.aplicarTodos() }
            .onChange(of: intensidade) { Aparencia.aplicarTodos() }
            SecaoDasListas(fontes: fontes)
            SecaoDaFaixa(fontes: fontes)
        }
    }
}

/// Tira a cor escolhida e deixa como vem de fábrica.
struct VoltarAoPadrao: View {
    let acao: () -> Void

    var body: some View {
        Button(action: acao) { Label(T("Voltar ao padrão"), systemImage: "arrow.uturn.backward").font(.system(size: 11.5, weight: .medium)) }
            .buttonStyle(.link)
    }
}

/// Como as linhas, os ícones e os títulos são desenhados: um estilo pronto ou peça por peça.
private struct SecaoDoEstilo: View {
    @AppStorage("fundoIcones") private var icones = false
    @AppStorage("linhasNasPastas") private var linhas = false
    @AppStorage("selecao") private var selecao = Selecao.cartao
    @AppStorage("titulosMaiusculos") private var maiusculas = false
    @AppStorage("cantos") private var cantos = Cantos.suaves
    @AppStorage("favoritosPorLinha") private var porLinha = 3
    @AppStorage("corNasPastas") private var cor = CorNasPastas.sempre

    var body: some View {
        Secao(T("Estilo")) {
            Linha("wand.and.stars", T("Estilo"), direita: {
                Picker(T("Estilo"), selection: Binding(get: { Estilo.usado() }, set: { $0?.usar() })) {
                    ForEach(Estilo.allCases) { Text($0.nome).tag(Optional($0)) }
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
            })
            Separador()
            Linha("paintbrush", T("Cor na linha das pastas"), direita: {
                Picker(T("Cor na linha das pastas"), selection: $cor) {
                    ForEach(CorNasPastas.allCases) { Text($0.nome).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
            })
            Separador()
            Linha("app.badge", T("Fundo colorido nos ícones"), direita: { Pilula(nome: T("Fundo colorido nos ícones"), ligado: $icones) })
            Separador()
            Linha("list.bullet.indent", T("Linhas dentro das pastas"), direita: { Pilula(nome: T("Linhas dentro das pastas"), ligado: $linhas) })
            Separador()
            Linha("textformat.size.larger", T("Títulos em maiúsculas"), direita: { Pilula(nome: T("Títulos em maiúsculas"), ligado: $maiusculas) })
            Separador()
            Linha("rectangle.inset.filled", T("Item selecionado"), direita: {
                Picker(T("Item selecionado"), selection: $selecao) {
                    ForEach(Selecao.allCases) { Text($0.nome).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
            })
            Separador()
            Linha("square.on.circle", T("Cantos"), direita: {
                Picker(T("Cantos"), selection: $cantos) {
                    ForEach(Cantos.allCases) { Text($0.nome).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
            })
            Separador()
            Linha("square.grid.3x2", T("Favoritos por linha"), direita: {
                Picker(T("Favoritos por linha"), selection: $porLinha) {
                    ForEach(3...6, id: \.self) { Text("\($0)").tag($0) }
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
            })
        }
    }
}

/// As listas dos favoritos, na barra e ao lado dela.
private struct SecaoDasListas: View {
    let fontes: [String]
    @AppStorage("corLista") private var cor = ""
    @AppStorage("opacidadeLista") private var opacidade = 0.9
    @AppStorage("corTextoLista") private var corTexto = ""
    @AppStorage("fonteLista") private var fonte = ""
    @AppStorage("tamanhoTextoLista") private var tamanho = 1.0
    @AppStorage("corFundo") private var corFundo = ""

    var body: some View {
        let daAberta = T("Igual à da barra aberta")
        Secao(T("Listas dos favoritos"), rodape: T("O fundo vale para as listas que abrem ao lado.")) {
            Linha("circle.lefthalf.filled", T("Opacidade do fundo"), baixo: {
                BarraValor(rotulo: T("Opacidade do fundo"), valor: $opacidade, faixa: 0...1, passo: 0.05, soValor: true) { "\(Int(($0 * 100).rounded()))%" }
            })
            Separador()
            Linha("paintpalette", T("Cor do fundo"), ancora: "lista-Cor do fundo", direita: {
                Amostras(nome: T("Cor do fundo"), cores: [(daAberta, "")] + CoresProntas.fundo.dropFirst().map { (T($0.nome), $0.hex) }, hex: $cor,
                         vazio: corFundo.isEmpty ? Color(nsColor: .windowBackgroundColor) : Color(hex: corFundo))
            })
            Separador()
            Linha("character", T("Cor do texto"), ancora: "lista-Cor do texto", direita: {
                Amostras(nome: T("Cor do texto"), cores: [(daAberta, "")] + CoresProntas.texto.dropFirst().map { (T($0.nome), $0.hex) }, hex: $corTexto)
            })
            Separador()
            Linha("textformat", T("Fonte"), ancora: "lista-Fonte", direita: {
                Picker(T("Fonte"), selection: $fonte) {
                    Text(daAberta).tag("")
                    Divider()
                    Text(T("Do sistema")).tag("sistema")
                    Text(T("Arredondada")).tag("redonda"); Text(T("Clássica, de livro")).tag("serifa"); Text(T("De máquina de escrever")).tag("mono")
                    Divider()
                    ForEach(["", "sistema", "redonda", "serifa", "mono"].contains(fonte) || fontes.contains(fonte) ? fontes : [fonte] + fontes, id: \.self) { Text($0).tag($0) }
                }.labelsHidden().frame(maxWidth: 210).fixedSize()
            })
            Separador()
            Linha("textformat.size", T("Tamanho do texto"), ancora: "lista-Tamanho do texto", baixo: {
                BarraValor(rotulo: T("Tamanho do texto"), valor: $tamanho, faixa: 0.85...1.4, passo: 0.05, soValor: true) { "\(Int(($0 * 100).rounded()))%" }
            })
            if !cor.isEmpty || !corTexto.isEmpty || !fonte.isEmpty || tamanho != 1 || opacidade != 0.9 {
                Separador()
                Linha("arrow.counterclockwise", daAberta, direita: {
                    Button(T("Restaurar")) { cor = ""; corTexto = ""; fonte = ""; tamanho = 1; opacidade = 0.9 }
                })
            }
        }
    }
}

private struct DimensoesDaBarra: View {
    @AppStorage("larguraFaixa") private var largura = 52.0
    @AppStorage("espessuraBorda") private var espessuraBorda = 0.0
    @AppStorage("corBorda") private var corBorda = ""

    var body: some View {
        Secao(T("Barra lateral")) {
            Linha("arrow.left.and.right", T("Largura da barra recolhida"), T("Acompanha sozinha a largura das abas do Safari."), baixo: {
                TamanhosDaBarra(valor: $largura, tamanhos: [44, 52, 72])
                BarraValor(rotulo: T("Largura da barra recolhida"), valor: $largura, faixa: 44...92, passo: 2, soValor: true) { "\(Int($0)) pt" }
            })
            Separador()
            Linha("lineweight", T("Espessura da borda"), baixo: {
                BarraValor(rotulo: T("Espessura da borda"), valor: $espessuraBorda, faixa: 0...6, passo: 1, soValor: true) {
                    $0 == 0 ? T("Desligado") : "\(Int($0)) pt"
                }
            })
            Separador()
            Linha("paintpalette", T("Cor da borda"), direita: {
                Amostras(nome: T("Cor da borda"), cores: [(T("Do sistema"), "")] + Theme.palette.map { (T($0.name), $0.hex) },
                         hex: Binding(get: { corBorda }, set: { nova in
                             corBorda = nova
                             if espessuraBorda == 0 && !nova.isEmpty { espessuraBorda = 1 }
                         }), vazio: Color.accentColor)
            })
        }
        .onChange(of: largura) { SidebarController.shared.pintarFaixa() }
    }
}

private struct OpcaoDaBarra: View {
    let nome: String
    let selecionada: Bool
    let acao: () -> Void
    var body: some View {
        Button(action: acao) {
            Text(nome).font(.system(size: 12.5, weight: selecionada ? .semibold : .regular))
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 30)
                .foregroundStyle(selecionada ? Color(nsColor: .selectedMenuItemTextColor) : .primary)
                .background(selecionada ? Color(nsColor: .selectedContentBackgroundColor) : Color.primary.opacity(0.06),
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selecionada ? .isSelected : [])
    }
}

/// Os botões são atalhos. O controle deslizante também aceita larguras intermediárias.
private struct TamanhosDaBarra: View {
    @Binding var valor: Double
    let tamanhos: [Double]
    var body: some View {
        let nomes = [T("Compacta"), T("Normal"), T("Grande")]
        HStack(spacing: 6) {
            ForEach(tamanhos.indices, id: \.self) { i in
                OpcaoDaBarra(nome: nomes[i], selecionada: valor == tamanhos[i]) { valor = tamanhos[i] }
                    .accessibilityValue("\(Int(tamanhos[i])) pt")
            }
        }
    }
}

/// A barra recolhida: a faixa estreita por cima das abas do Safari.
private struct SecaoDaFaixa: View {
    let fontes: [String]
    @AppStorage("corFaixa") private var cor = ""
    @AppStorage("corTextoFaixa") private var corTexto = ""
    @AppStorage("fonteFaixa") private var fonte = ""
    @AppStorage("tamanhoTextoFaixa") private var tamanhoTexto = 1.0
    @AppStorage("tamanhoIcones") private var tamanhoIcones = 1.0
    @AppStorage("nomesNaFaixa") private var nomes = false
    @AppStorage("corFundo") private var corFundo = ""

    var body: some View {
        let daAberta = T("Igual à da barra aberta")
        Secao(T("Barra recolhida")) {
            Linha("paintpalette", T("Cor do fundo"), ancora: "faixa-Cor do fundo", direita: {
                Amostras(nome: T("Cor do fundo"), cores: [(daAberta, ""), (T("Igual ao Safari"), Faixa.safari)] + CoresProntas.fundo.dropFirst().map { (T($0.nome), $0.hex) }, hex: $cor,
                         vazio: corFundo.isEmpty ? Color(nsColor: .windowBackgroundColor) : Color(hex: corFundo))
            })
            Separador()
            Linha("character", T("Cor do texto"), ancora: "faixa-Cor do texto", direita: {
                Amostras(nome: T("Cor do texto"), cores: [(daAberta, "")] + CoresProntas.texto.dropFirst().map { (T($0.nome), $0.hex) }, hex: $corTexto)
            })
            Separador()
            Linha("square.grid.2x2", T("Tamanho dos ícones"), baixo: {
                BarraValor(rotulo: T("Tamanho dos ícones"), valor: $tamanhoIcones, faixa: 0.8...1.3, passo: 0.05, soValor: true) { "\(Int(($0 * 100).rounded()))%" }
            })
            Separador()
            Linha("text.below.photo", T("Nomes embaixo dos ícones"), direita: { Pilula(nome: T("Nomes embaixo dos ícones"), ligado: $nomes) })
            if nomes {
                Separador()
                Linha("textformat", T("Fonte"), ancora: "faixa-Fonte", direita: {
                    Picker(T("Fonte"), selection: $fonte) {
                        Text(daAberta).tag("")
                        Divider()
                        Text(T("Do sistema")).tag("sistema")
                        Text(T("Arredondada")).tag("redonda"); Text(T("Clássica, de livro")).tag("serifa"); Text(T("De máquina de escrever")).tag("mono")
                        Divider()
                        ForEach(["", "sistema", "redonda", "serifa", "mono"].contains(fonte) || fontes.contains(fonte) ? fontes : [fonte] + fontes, id: \.self) { Text($0).tag($0) }
                    }.labelsHidden().frame(maxWidth: 210).fixedSize()
                })
                Separador()
                Linha("textformat.size", T("Tamanho do texto"), ancora: "faixa-Tamanho do texto", baixo: {
                    BarraValor(rotulo: T("Tamanho do texto"), valor: $tamanhoTexto, faixa: 0.85...1.4, passo: 0.05, soValor: true) { "\(Int(($0 * 100).rounded()))%" }
                })
            }
            if !cor.isEmpty || !corTexto.isEmpty || !fonte.isEmpty || tamanhoTexto != 1 || tamanhoIcones != 1 || nomes {
                Separador()
                Linha("arrow.counterclockwise", daAberta, direita: {
                    Button(T("Restaurar")) { cor = ""; corTexto = ""; fonte = ""; tamanhoTexto = 1; tamanhoIcones = 1; nomes = false }
                })
            }
        }
        .onChange(of: cor) { SidebarController.shared.pintarFaixa() }
    }
}

/// Uma barra em miniatura, com o fundo e as cores do tema.
private struct CartaoDeTema: View {
    let tema: Tema
    @EnvironmentObject private var state: AppState

    var body: some View {
        let sim = tema.emUso, padrao = tema.cor.isEmpty
        let fundo = NSColor(hex: tema.cor) ?? .windowBackgroundColor, rgb = fundo.usingColorSpace(.sRGB) ?? .gray
        let escuro = 0.2126 * rgb.redComponent + 0.7152 * rgb.greenComponent + 0.0722 * rgb.blueComponent < 0.5
        let traco: Color = padrao ? .primary : escuro ? .white : .black
        let destaque = Color(hex: tema.destaque.isEmpty ? Store.shared.active.colorHex : tema.destaque)
        Button { tema.usar() } label: {
            VStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        DesenhoDePasta(cor: Color(hex: tema.pastas.isEmpty ? Theme.azulDasPastas : tema.pastas), aberta: false, altura: 12)
                        Capsule().fill(traco.opacity(0.55)).frame(height: 5)
                    }
                    RoundedRectangle(cornerRadius: 4, style: .continuous).fill(destaque).frame(height: 13)
                    Capsule().fill(traco.opacity(0.25)).frame(height: 5).padding(.trailing, 18)
                }
                .padding(10).frame(maxWidth: .infinity).frame(height: 66)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(LinearGradient(
                    colors: [Color(nsColor: fundo), tema.cor2.isEmpty ? Color(nsColor: fundo) : Color(hex: tema.cor2)], startPoint: .top, endPoint: .bottom)))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.primary.opacity(0.14)))
                .padding(3).overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2).opacity(sim ? 1 : 0))
                Text(tema.titulo).font(.system(size: 11.5, weight: sim ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(sim ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(tema.titulo).accessibilityAddTraits(sim ? .isSelected : [])
    }
}

struct AbaMemoria: View {
    @ObservedObject var ml = MemoriaLeve.shared
    @Local private var pesos: [Peso] = []

    var body: some View {
        Secao(T("Economia de memória")) {
            Linha("leaf", T("Economizar memória sem fechar nada"), T("Alivia as abas que você não está vendo. Tudo volta quando você abre a aba."), direita: {
                Pilula(nome: T("Economizar memória sem fechar nada"), ligado: $ml.config.limpeza)
            })
            if ml.config.limpeza {
                Separador()
                Linha("speedometer", T("Força da economia"), T(MemoriaLeve.ajudaNivel[ml.config.nivelPadrao]), direita: {
                    Picker(T("Força da economia"), selection: $ml.config.nivelPadrao) {
                        Text(T("Baixo")).tag(0); Text(T("Médio")).tag(1); Text(T("Alto")).tag(2)
                    }.pickerStyle(.segmented).labelsHidden().fixedSize()
                })
            }
        }
        // Fica nesta seção, que está sempre na tela: a lista só existe depois da primeira medida.
        .task {
            while !Task.isCancelled {
                pesos = await BrowserBridge.pesos()
                try? await Task.sleep(for: .seconds(4))
            }
        }
        AbasPesadas(pesos: $pesos)
        Secao(T("Suspender abas"), rodape: T("Ajustes por site: %1.", HotKeys.memoriaPainel.label)) {
            Linha("moon.zzz", T("Suspender abas sem uso depois de"), T("A aba fecha no navegador, mas continua na barra. Um clique abre de novo, no mesmo lugar."), direita: {
                Picker(T("Suspender após"), selection: $ml.config.padrao) {
                    Text(T("Nunca")).tag(0)
                    ForEach(MemoriaLeve.tempos, id: \.self) { n in Text(MemoriaLeve.fmt(n)).tag(n) }
                }.labelsHidden().fixedSize()
            })
            Separador()
            Linha("play.rectangle", T("Suspender quando ficar em silêncio por"),
                  T("Vídeo, música e chamadas") + " · " + T("Ao reabrir, o vídeo volta para o ponto em que parou."), direita: {
                Picker(T("Suspender quando ficar em silêncio por"), selection: $ml.config.tempoMidia) {
                    Text(T("Nunca")).tag(0)
                    ForEach([300, 600, 900, 1800, 3600], id: \.self) { n in Text(MemoriaLeve.fmt(n)).tag(n) }
                }.labelsHidden().fixedSize()
            })
            Separador()
            Linha("speaker.wave.2", T("Esperar o que está tocando"), T("A aba não é suspensa enquanto houver música ou vídeo tocando."), direita: {
                Pilula(nome: T("Esperar o que está tocando"), ligado: $ml.config.protegerMidia)
            })
            Separador()
            Linha("square.and.pencil", T("Não perder o que você escreveu"), T("A aba não é suspensa se houver algo escrito e não enviado."), direita: {
                Pilula(nome: T("Não perder o que você escreveu"), ligado: $ml.config.protegerEdicao)
            })
        }
        ListaDeSites(titulo: T("Vídeo, música e chamadas"),
                     dica: T("Sem mexer no áudio: enquanto houver som, câmera ou microfone, nada muda. Só a aba parada e em silêncio é suspensa."),
                     sites: $ml.config.midia)
        ListaDeSites(titulo: T("Sites para nunca mexer"),
                     dica: T("Nunca são limpos nem suspensos, nem em silêncio."), sites: $ml.config.excecoes)
        ListaDeSites(titulo: T("Sites pesados"),
                     dica: T("Recebem sempre a economia mais forte quando você não está neles."), sites: $ml.config.intensivos)
    }
}

/// Lista de sites com adicionar e remover: aceita endereço completo, colar vários de uma vez
/// e tem atalho para o site aberto agora.
struct ListaDeSites: View {
    let titulo: String
    let dica: String
    @Binding var sites: [String]
    @Local private var novo = ""
    @Local private var aviso = ""

    private var siteAtual: String? {
        guard let t = AppState.shared.liveTabs.first(where: { $0.active }) else { return nil }
        return MemoriaLeve.dominios(t.url).first
    }

    var body: some View {
        Secao(titulo, rodape: dica) {
            ForEach(sites, id: \.self) { s in
                HStack(spacing: 10) {
                    Favicon(url: "https://\(s)", size: 16).frame(width: 20)
                    Text(s)
                    Spacer()
                    Button { sites.removeAll { $0 == s } } label: {
                        Image(systemName: "minus.circle.fill").font(.system(size: 15)).foregroundStyle(.red.opacity(0.85))
                    }
                    .buttonStyle(.plain).help(T("Remover %1", s))
                }
                .padding(.horizontal, 14).padding(.vertical, 9)
                Separador()
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: "plus.circle.fill").font(.system(size: 15)).foregroundStyle(.green).frame(width: 20)
                    TextField("", text: $novo, prompt: Text(T("Adicionar site, ex.: netflix.com")))
                        .labelsHidden().textFieldStyle(.plain).onSubmit(adicionar)
                    Button(T("Adicionar"), action: adicionar).disabled(novo.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if let atual = siteAtual, !sites.contains(atual) {
                    Button(T("Adicionar o site aberto agora: %1", atual)) { sites.append(atual) }.buttonStyle(.link)
                }
                if !aviso.isEmpty { Text(aviso).font(.caption).foregroundStyle(.orange) }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
        }
    }

    private func adicionar() {
        let lista = MemoriaLeve.dominios(novo)
        guard !lista.isEmpty else { aviso = T("Não reconheci um site. Escreva assim: netflix.com"); return }
        let novos = lista.filter { !sites.contains($0) }
        aviso = novos.isEmpty ? T("Já está na lista.") : ""
        sites.append(contentsOf: novos)
        novo = ""
    }
}

struct AbaAtalhos: View {
    /// Esperando as teclas novas deste.
    @Local private var gravando: Atalho?
    @Local private var aviso = ""
    @Local private var ouvinte: Any?
    @Local private var versao = 0

    var body: some View {
        let _ = versao
        Secao(T("Atalhos do teclado"), rodape: T("Clique num atalho e aperte as teclas novas. Esc cancela.")) {
            ForEach(Atalho.allCases) { a in
                if a != .barra { Separador() }
                Linha(a.icone, a.nome, gravando == a && !aviso.isEmpty ? aviso : nil, direita: {
                    HStack(spacing: 8) {
                        if a.combo != a.padrao && gravando != a {
                            Button { trocar(a, nil) } label: { Image(systemName: "arrow.counterclockwise").font(.system(size: 12)).frame(width: 26, height: 26).contentShape(Rectangle()) }
                                .buttonStyle(.plain).foregroundStyle(.secondary).help(T("Voltar para %1", a.padrao.label)).accessibilityLabel(T("Voltar para %1", a.padrao.label))
                        }
                        Button { if gravando == a { parar() } else { gravar(a) } } label: {
                            tecla(gravando == a ? T("Aperte as teclas…") : a.combo.label)
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: 2).opacity(gravando == a ? 1 : 0))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel(a.nome + ", " + a.combo.label)
                    }
                })
            }
            Separador()
            Linha("square.on.square", T("Ir para um espaço"), direita: { tecla("⌃1 … ⌃9") })
            Separador()
            Linha("pin", T("Abrir um favorito (com a barra em uso)"), direita: { tecla("⌘1 … ⌘9") })
        }
        .onDisappear(perform: parar)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in parar() }
    }

    private func tecla(_ s: String) -> some View {
        Text(s).font(.system(size: 13, weight: .medium)).padding(.horizontal, 10).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.08)))
    }

    private func gravar(_ a: Atalho) {
        parar()
        gravando = a
        HotKeys.shared.soltarTudo()
        ouvinte = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            MainActor.assumeIsolated {
                if e.keyCode == 53 { parar(); return }
                guard let c = Combo(tecla: Int(e.keyCode), mods: e.modifierFlags, letra: e.characters(byApplyingModifiers: [])) else {
                    aviso = T("Use ⌘ ou ⌃ junto com outra tecla."); return
                }
                trocar(a, c)
            }
            return nil
        }
    }

    private func trocar(_ a: Atalho, _ c: Combo?) {
        switch HotKeys.shared.trocar(a, por: c) {
        case .ok: parar(); (NSApp.delegate as? AppDelegate)?.montarMenus(); AppState.shared.objectWillChange.send()
        case .repetido(let o): if ouvinte == nil { gravar(a) }; aviso = T("Já é o atalho de “%1”.", o.nome)
        case .ocupado: if ouvinte == nil { gravar(a) } else { HotKeys.shared.soltarTudo() }; aviso = T("Outro app já usa essas teclas.")
        }
        versao += 1
    }

    private func parar() {
        if let o = ouvinte { NSEvent.removeMonitor(o); ouvinte = nil; HotKeys.shared.religar() }
        gravando = nil; aviso = ""
    }
}

struct AbaPermissoes: View {
    @ObservedObject private var p = Permissoes.shared

    var body: some View {
        Secao(T("Permissões"), rodape: T("Liberadas: %1 de 3. Tudo fica só neste Mac.", p.liberadas)) {
            linha("safari", T("Controlar o %1", p.nome), T("Para mostrar, trocar, fechar e salvar as suas abas."), p.automacao == .permitida, .navegador)
            Separador()
            linha("ruler", T("Largura das abas do Safari"), T("Mede as abas do Safari para a barrinha ficar na medida certa."), p.acesso, .acesso)
            Separador()
            linha("curlybraces", T("Memória Leve"), T("Para a Memória Leve economizar dentro das páginas."), p.jsOk, .javascript)
        }
        .task { while !Task.isCancelled { await p.atualizar(); try? await Task.sleep(for: .seconds(1)) } }
        Button(T("Configuração guiada")) { Assistente.shared.mostrar(.navegador) }
    }

    /// O botão abre a configuração guiada direto no passo daquela permissão.
    private func linha(_ icone: String, _ titulo: String, _ texto: String, _ ok: Bool, _ passo: AssistenteModelo.Passo) -> some View {
        Linha(icone, titulo, texto, direita: {
            if ok { Selo(ok: true, texto: T("Liberada")) } else { Button(T("Permitir")) { Assistente.shared.mostrar(passo, so: true) } }
        })
    }
}
