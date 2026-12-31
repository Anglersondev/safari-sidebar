import AppKit
import SwiftUI

/// Painel que recebe teclado sem ativar o app: o navegador continua em primeiro plano.
final class KeyablePanel: NSPanel {
    var onEscape: (() -> Void)?
    var onKey: ((NSEvent) -> Bool)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
    override func keyDown(with event: NSEvent) {
        if onKey?(event) == true { return }
        super.keyDown(with: event)
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if onKey?(event) == true { return true }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor
func makeGlassPanel<V: View>(size: NSSize, radius: CGFloat = 14, material: NSVisualEffectView.Material = .hudWindow,
                             @ViewBuilder content: () -> V) -> KeyablePanel {
    let panel = KeyablePanel(contentRect: NSRect(origin: .zero, size: size),
                             styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                             backing: .buffered, defer: true)
    panel.isFloatingPanel = true
    panel.level = .floating
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.hidesOnDeactivate = false
    panel.isMovableByWindowBackground = false
    panel.animationBehavior = .none

    let glass = Vidro(raio: radius)
    glass.material = material
    glass.blendingMode = .behindWindow
    glass.state = .active
    glass.wantsLayer = true
    glass.layer?.cornerCurve = .continuous
    glass.layer?.masksToBounds = true

    // Camada de cor entre o vidro e o conteúdo: transparente no vidro puro, tingida ou sólida conforme os Ajustes.
    let tinta = Tinta(frame: NSRect(origin: .zero, size: size))
    tinta.autoresizingMask = [.width, .height]
    glass.conteudo.addSubview(tinta)

    let host = NSHostingView(rootView: content().noIdioma())
    // Quem manda no tamanho é o painel. Sem isto a largura da barra aberta vira o mínimo da janela
    // e a barrinha recolhida fica com um espaço preto ao lado.
    host.sizingOptions = []
    host.translatesAutoresizingMaskIntoConstraints = false
    glass.conteudo.addSubview(host)
    NSLayoutConstraint.activate([
        host.leadingAnchor.constraint(equalTo: glass.leadingAnchor),
        host.trailingAnchor.constraint(equalTo: glass.trailingAnchor),
        host.topAnchor.constraint(equalTo: glass.topAnchor),
        host.bottomAnchor.constraint(equalTo: glass.bottomAnchor),
    ])
    glass.recorte = nil
    panel.contentView = glass
    Aparencia.registrar(panel, tinta)
    return panel
}

/// Vidro da barra e o formato dela. Solta: retângulo de cantos redondos. Colada no Safari: um "L" que
/// contorna a barra de ferramentas e preenche o cantinho redondo da janela, para as duas parecerem uma só.
/// O recorte fica transparente de verdade: os cliques ali vão para o Safari.
final class Vidro: NSVisualEffectView {
    let conteudo = NSView()
    private let raio: CGFloat
    private var tamanho = NSSize.zero
    /// Raio dos cantos das janelas do sistema, com uma pequena sobra para não aparecer um fio do fundo.
    static let raioDaJanela: CGFloat = { if #available(macOS 26, *) { 22 } else { 12 } }()

    var recorte: CGSize? { didSet { formatar() } }

    /// Sem recorte: solta (os quatro cantos), por cima da faixa do Safari (só os de baixo) ou recolhida (nenhum,
    /// porque quem faz o canto é o fundo da faixa).
    enum Cantos { case todos, baixo, nenhum }
    var cantos = Cantos.todos { didSet { if cantos != oldValue { formatar() } } }
    private var raioSolto: CGFloat { switch cantos { case .todos: raio; case .baixo: Self.cantoDaJanela; case .nenhum: 0 } }
    private var quais: CACornerMask { cantos == .baixo ? [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        : [.layerMinXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMinYCorner, .layerMaxXMaxYCorner] }

    /// O canto de baixo da janela do navegador, medido na tela.
    static let cantoDaJanela: CGFloat = { if #available(macOS 27, *) { 17 } else if #available(macOS 26, *) { 18 } else { 10 } }()

    private func formatar() {
        layer?.cornerRadius = recorte == nil ? raioSolto : Self.raioDaJanela - 4
        layer?.maskedCorners = recorte == nil ? quais
            : recorte == .zero ? [.layerMinXMinYCorner] : [.layerMinXMinYCorner, .layerMinXMaxYCorner]
        if let r = recorte, r != .zero {
            maskImage = Self.molde(r)
        } else if recorte == nil, cantos != .nenhum {
            maskImage = Self.redondo(raioSolto, soEmbaixo: cantos == .baixo)
        } else { maskImage = nil }
        tamanho = .zero
        needsLayout = true
    }

    /// Beiradas escondidas enquanto a janela do navegador mexe, vidro e conteúdo juntos. Nada sai do lugar.
    var margens = Margens() { didSet { if margens != oldValue { esconderMargens() } } }
    private let miolo: CALayer = { let c = CALayer(); c.backgroundColor = .black; return c }()

    private func esconderMargens() {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        miolo.frame = CGRect(x: margens.esquerda, y: margens.baixo, width: max(0, bounds.width - margens.esquerda - margens.direita),
                             height: max(0, bounds.height - margens.cima - margens.baixo))
        layer?.mask = margens == Margens() ? nil : miolo
        CATransaction.commit()
    }

    init(raio: CGFloat) {
        self.raio = raio
        super.init(frame: .zero)
        wantsLayer = true
        conteudo.wantsLayer = true
        conteudo.autoresizingMask = [.width, .height]
        addSubview(conteudo)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        guard tamanho != bounds.size else { return }
        tamanho = bounds.size
        conteudo.frame = bounds
        if let r = recorte, r != .zero {
            let m = CAShapeLayer()
            m.path = Self.contorno(bounds.size, r)
            conteudo.layer?.mask = m
        } else { conteudo.layer?.mask = nil }
        // O vidro arredonda o fundo, mas não os filhos: sem isto a cor sólida aparece quadrada nos cantos.
        conteudo.layer?.cornerRadius = recorte == nil ? raioSolto : 0
        conteudo.layer?.maskedCorners = quais
        conteudo.layer?.cornerCurve = .continuous
        conteudo.layer?.masksToBounds = recorte == nil
        if margens != Margens() { esconderMargens() }
        window?.invalidateShadow()
    }

    /// Máscara de cantos redondos que estica com a janela; também dá à sombra o formato certo.
    static func redondo(_ r: CGFloat, soEmbaixo: Bool = false) -> NSImage {
        let img = NSImage(size: NSSize(width: r * 2 + 1, height: r * 2 + 1), flipped: false) { rect in
            NSColor.black.setFill(); NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
            if soEmbaixo { NSRect(x: 0, y: r, width: rect.width, height: rect.height - r).fill() }
            return true
        }
        img.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
        img.resizingMode = .stretch
        return img
    }

    /// Origem embaixo, à esquerda. Avança 1 pt sobre a borda do Safari, para não sobrar um fio do fundo na emenda.
    static func contorno(_ t: CGSize, _ r: CGSize) -> CGPath {
        let x = t.width - r.width + 1, y = t.height - r.height, q = min(raioDaJanela, r.width, r.height)
        let p = CGMutablePath()
        p.move(to: .zero)
        p.addLine(to: CGPoint(x: t.width, y: 0))
        p.addLine(to: CGPoint(x: t.width, y: y))
        p.addLine(to: CGPoint(x: x, y: y))
        p.addLine(to: CGPoint(x: x, y: t.height - q))
        p.addArc(tangent1End: CGPoint(x: x, y: t.height), tangent2End: CGPoint(x: x + q, y: t.height), radius: q)
        p.addLine(to: CGPoint(x: 0, y: t.height))
        p.closeSubpath()
        return p
    }

    /// O mesmo contorno como molde esticável, que é o que o vidro do sistema aceita.
    private static func molde(_ r: CGSize) -> NSImage {
        let t = CGSize(width: r.width + 3, height: r.height + 3)
        let img = NSImage(size: t, flipped: false) { _ in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            c.addPath(contorno(t, r)); c.setFillColor(.black); c.fillPath()
            return true
        }
        img.capInsets = NSEdgeInsets(top: r.height + 1, left: 1, bottom: 1, right: r.width)
        img.resizingMode = .stretch
        return img
    }
}

/// Quanto esconder de cada beirada da barrinha enquanto a janela do navegador anda ou muda de tamanho.
/// O sistema só conta a posição nova um instante depois, e a barrinha passaria da borda da janela. Escondida
/// a beirada, aparece ali a faixa do próprio Safari, que tem a mesma cor.
struct Margens: Equatable {
    var esquerda: CGFloat = 0, direita: CGFloat = 0, cima: CGFloat = 0, baixo: CGFloat = 0
    /// Folga parada: não encosta nos ícones nem na seleção redonda (38 de 51 pontos).
    static let folga: CGFloat = 6
    static let limite: CGFloat = 14
    static let devagar: CGFloat = 4

    /// Esconde mais do lado que ficaria para fora, conforme a velocidade, e nada do lado para onde a
    /// janela cresce. Parada, volta à folga aos poucos.
    func seguindo(de a: NSRect, para b: NSRect) -> Margens {
        // Movendo bem devagar, a barra não chega a passar da borda: esconder e mostrar a beirada é que pareceria um tremor.
        let passo = max(abs(b.minX - a.minX), abs(b.maxX - a.maxX), abs(b.minY - a.minY), abs(b.maxY - a.maxY))
        if self == Margens() && passo < Self.devagar { return self }
        func lado(_ antes: CGFloat, _ andou: CGFloat) -> CGFloat {
            if andou < 0 { return 0 }
            if andou == 0 && antes < Self.folga { return min(Self.folga, antes + 0.5) }
            return max(Self.folga, min(Self.limite, max(antes * 0.85, andou * 2)))
        }
        return Margens(esquerda: lado(esquerda, b.minX - a.minX), direita: lado(direita, a.minX - b.minX),
                       cima: lado(cima, a.maxY - b.maxY), baixo: lado(baixo, b.minY - a.minY))
    }
}

/// A cor da faixa recolhida, de borda a borda: vai até a linha do Safari e contorna o canto da janela.
/// Só desenho, atrás da barrinha. Os cliques passam direto, então a borda das abas e o canto da janela
/// continuam sendo do Safari para puxar.
@MainActor
final class FundoDaFaixa {
    private let painel: NSPanel
    private let cor = Tinta(frame: .zero)
    private var naTela = false
    var margens = Margens() { didSet { if margens != oldValue { recortar() } } }

    init() {
        painel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        painel.isFloatingPanel = true
        painel.level = .floating
        painel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        painel.isOpaque = false; painel.backgroundColor = .clear; painel.hasShadow = false
        painel.hidesOnDeactivate = false; painel.ignoresMouseEvents = true; painel.animationBehavior = .none
        painel.contentView = cor
        Self.arredondar(cor.layer, Vidro.cantoDaJanela)
        pintar()
    }

    /// O fundo cobre também o traço nativo. A área de arrasto continua livre.
    static func area(janela win: NSRect, faixa: CGFloat, barra: CGFloat) -> NSRect {
        NSRect(x: win.minX, y: win.minY, width: max(20, faixa), height: max(200, win.height - barra))
    }

    /// Só o canto de baixo, à esquerda, que é o da janela.
    static func arredondar(_ l: CALayer?, _ raio: CGFloat) {
        l?.maskedCorners = [.layerMinXMinYCorner]; l?.cornerCurve = .continuous; l?.cornerRadius = raio
    }

    func pintar() { cor.cor = Faixa.fundo }

    func seguir(_ win: NSRect?, faixa: CGFloat, barra: CGFloat, atras p: NSPanel) {
        guard let win, faixa >= 20 else { return sumir() }
        let f = Self.area(janela: win, faixa: faixa, barra: barra)
        if painel.frame.size == f.size {
            if painel.frame.origin != f.origin { painel.setFrameOrigin(f.origin) }
        } else { painel.setFrame(f, display: true); recortar() }
        let cheia = painel.screen.map { abs($0.frame.width - win.width) < 2 && abs($0.frame.height - win.height) < 2 } ?? false
        let raio = cheia ? 0 : Vidro.cantoDaJanela
        if cor.layer?.cornerRadius != raio { cor.layer?.cornerRadius = raio }
        guard !naTela else { return }
        naTela = true
        painel.alphaValue = 1
        painel.order(.below, relativeTo: p.windowNumber)
    }

    func alfa(_ a: CGFloat, _ tempo: TimeInterval = 0.14) {
        guard naTela else { return }
        if a == 0 { painel.alphaValue = 0; return }
        NSAnimationContext.runAnimationGroup { $0.duration = tempo; painel.animator().alphaValue = a }
    }

    func sumir() {
        guard naTela else { return }
        naTela = false
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.14; painel.animator().alphaValue = 0 }, completionHandler: { [weak self] in
            MainActor.assumeIsolated { if self?.naTela == false { self?.painel.orderOut(nil) } }
        })
    }

    private func recortar() {
        guard let l = cor.layer else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        if margens == Margens() { l.mask = nil } else {
            let m = l.mask ?? { let c = CALayer(); c.backgroundColor = .black; return c }()
            m.frame = CGRect(x: margens.esquerda, y: margens.baixo, width: max(0, cor.bounds.width - margens.esquerda - margens.direita),
                             height: max(0, cor.bounds.height - margens.cima - margens.baixo))
            l.mask = m
        }
        CATransaction.commit()
    }
}

/// Fundo pintado com cor dinâmica (acompanha claro/escuro sem reabrir a janela).
final class Tinta: NSView {
    var cor: NSColor = .clear { didSet { needsDisplay = true } }
    /// Com uma segunda cor, o fundo vai em degradê: a primeira em cima, esta embaixo.
    var cor2: NSColor? { didSet { needsDisplay = true } }
    private var degrade: CAGradientLayer?
    override var wantsUpdateLayer: Bool { true }
    override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true }
    required init?(coder: NSCoder) { fatalError() }
    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = cor2 == nil ? cor.cgColor : nil
            guard let cor2 else { degrade?.removeFromSuperlayer(); degrade = nil; return }
            let g = degrade ?? CAGradientLayer()
            if degrade == nil {
                g.startPoint = CGPoint(x: 0.5, y: 0); g.endPoint = CGPoint(x: 0.5, y: 1)   // de baixo para cima
                g.frame = bounds; g.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
                layer?.addSublayer(g); degrade = g
            }
            g.colors = [cor2.cgColor, cor.cgColor]
        }
    }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Aplica "Vidro" ou "Sólido" e a cor personalizada a todas as janelas do app.
@MainActor
enum Aparencia {
    private final class Caixa { weak var panel: NSPanel?; weak var tinta: Tinta? }
    private static var caixas: [Caixa] = []

    static func registrar(_ panel: NSPanel, _ tinta: Tinta) {
        let c = Caixa(); c.panel = panel; c.tinta = tinta
        caixas.append(c)
        aplicar(c)
    }

    static func aplicarTodos() {
        caixas.removeAll { $0.panel == nil }
        caixas.forEach(aplicar)
        SidebarController.shared.pintarFaixa()   // recolhida, a barra acompanha
    }

    static var corPersonalizada: NSColor? { NSColor(hex: Prefs.corFundo) }

    /// Com cor forte, o texto acompanha a cor (escuro sobre cor clara e vice-versa); nil segue o sistema.
    static var esquemaForcado: ColorScheme? {
        guard let cor = corPersonalizada, Prefs.fundo == .solido || Prefs.intensidade >= 0.5 else { return nil }
        return Faixa.esquema(cor)
    }

    private static func aplicar(_ c: Caixa) {
        guard let panel = c.panel, let tinta = c.tinta else { return }
        let cor = corPersonalizada
        let solido = Prefs.fundo == .solido
        let forca = solido ? 1 : min(max(Prefs.intensidade, 0), 1)
        if solido {
            tinta.cor = cor ?? .windowBackgroundColor
        } else {
            tinta.cor = cor?.withAlphaComponent(forca) ?? .clear
        }
        tinta.cor2 = cor == nil ? nil : NSColor(hex: Prefs.corFundo2)?.withAlphaComponent(forca)
        panel.appearance = esquemaForcado.flatMap { NSAppearance(named: $0 == .dark ? .darkAqua : .aqua) }
        tinta.needsDisplay = true
    }
}

extension NSColor {
    convenience init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                  blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    var hex: String {
        guard let c = usingColorSpace(.sRGB) else { return "" }
        return String(format: "#%02X%02X%02X", Int(round(c.redComponent * 255)), Int(round(c.greenComponent * 255)), Int(round(c.blueComponent * 255)))
    }
}

private func screenWithMouse() -> NSScreen {
    let p = NSEvent.mouseLocation
    return NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
}

// MARK: - Barra lateral

@MainActor
final class SidebarController {
    static let shared = SidebarController()
    private(set) var visible = false
    private var panel: KeyablePanel!
    private var monitors: [Any] = []
    private var hideWork: DispatchWorkItem?
    private let state = AppState.shared

    /// Modo grudado: escondida pelo atalho até o usuário pedir de novo.
    private var collapsed = false
    private var followTimer: Timer?
    private var mexeuEm: CFTimeInterval = 0, semMedida = 0
    private var attachedWindow: Int?
    /// Ligado só enquanto a janela do navegador anda: a barra vai junto a cada quadro da tela.
    private var elo: CADisplayLink?
    private weak var telaDoElo: NSScreen?
    private var andouEm: CFTimeInterval = 0
    /// Para onde a barra está deslizando, e até quando.
    private var deslize: (alvo: NSRect, ate: CFTimeInterval) = (.zero, 0)
    /// Medida real da janela do navegador (Acessibilidade): faixa de abas e barra de ferramentas.
    private var medida: Acesso.Medida?
    private var medidaPid: pid_t = 0
    private var medindo = false
    private var medidaEm = Date.distantPast
    private var ultimaCobertura: CGFloat = -1
    /// Janela do navegador na frente (para o gatilho do mouse); nil quando ele não está na frente.
    private var janelaAtual: NSRect?
    /// Mostrada pelo atalho: não some ao afastar o mouse até ele passar por ela.
    private var peloAtalho = false
    private var abrirWork: DispatchWorkItem?
    private let gap: CGFloat = 6
    let debug = ProcessInfo.processInfo.environment["BEIRA_DEBUG"] != nil

    func setUp() {
        state.mini = usaBarrinha
        // Material de barra lateral do macOS: deixa a cor do papel de parede atravessar, como no Zen.
        panel = makeGlassPanel(size: NSSize(width: Prefs.width, height: 600), radius: 12, material: .sidebar) {
            RaizDaBarra().environmentObject(AppState.shared).environmentObject(Store.shared)
        }
        panel.onEscape = { [weak self] in if Prefs.placement == .screenEdge { self?.hide() } }
        panel.onKey = { [weak self] e in self?.handleKey(e) ?? false }
        let handler: (NSEvent) -> Void = { [weak self] e in
            if e.type == .leftMouseDown || e.type == .leftMouseDragged { self?.segurou() }
            AppState.shared.pessoaMexeu(clicou: e.type == .leftMouseDown)
            self?.mouseMoved()
        }
        ouvir = handler
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { handler($0); return $0 } as Any)
        // Deslize horizontal com dois dedos troca de espaço.
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel]) { [weak self] e in
            self?.handleScroll(e); return e
        } as Any)
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.relayout() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.acordar() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.acordar() }
        }
        relayout()
    }

    // MARK: Posição

    private func edgeFrame(on screen: NSScreen) -> NSRect {
        let vf = screen.visibleFrame.insetBy(dx: 8, dy: 8)
        let w = CGFloat(Prefs.width)
        let x = Prefs.side == .left ? vf.minX : vf.maxX - w
        return NSRect(x: x, y: vf.minY, width: w, height: vf.height)
    }

    /// Janela da frente do navegador, lida do servidor de janelas (não precisa de permissão).
    var janelaParaBusca: NSRect? { browserWindow()?.frame }

    private func browserWindow() -> (frame: NSRect, number: Int)? {
        guard let b = BrowserBridge.preferred, let pid = b.pid,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        var candidatas: [Janela] = []
        for w in list {
            guard (w[kCGWindowOwnerPID as String] as? pid_t) == pid,
                  (w[kCGWindowLayer as String] as? Int) == 0,
                  ((w[kCGWindowAlpha as String] as? Double) ?? 1) > 0.1,
                  let dict = w[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: dict as CFDictionary),
                  r.width >= 480, r.height >= 320 else { continue }
            let number = w[kCGWindowNumber as String] as? Int ?? 0
            candidatas.append((NSRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height), number))
        }
        // Janela nova na frente (⌘N, ou os ajustes do Safari): pergunta ao Safari se é de navegação.
        if b.isSafari, let f = candidatas.first, !BrowserBridge.janelas.contains(f.number), !Self.flutuaSobreOutra(0, candidatas),
           f.number != janelaPerguntada.numero || Date().timeIntervalSince(janelaPerguntada.quando) > 2 {
            janelaPerguntada = (f.number, Date())
            BrowserBridge.lerJanelas(b)
        }
        return Self.janelaDeNavegacao(candidatas, conhecidas: BrowserBridge.janelas)
    }

    typealias Janela = (frame: NSRect, number: Int)
    private var janelaPerguntada: (numero: Int, quando: Date) = (0, .distantPast)

    /// A janela de navegação da frente. A lista de sugestões do endereço também é uma janela do navegador,
    /// na frente e grande o bastante para enganar: a barra pulava para dentro dela quando a pessoa digitava.
    static func janelaDeNavegacao(_ janelas: [Janela], conhecidas: Set<Int>) -> Janela? {
        if let j = janelas.first(where: { conhecidas.contains($0.number) }) { return j }
        return janelas.indices.first { !flutuaSobreOutra($0, janelas) }.map { janelas[$0] }
    }

    /// Menor que uma janela do mesmo navegador logo atrás e quase toda em cima dela: é lista, folha ou ajustes.
    private static func flutuaSobreOutra(_ i: Int, _ janelas: [Janela]) -> Bool {
        let f = janelas[i].frame
        return janelas[(i + 1)...].contains { atras in
            guard f.width < atras.frame.width, f.height < atras.frame.height else { return false }
            let c = f.intersection(atras.frame)
            return !c.isNull && c.width * c.height > f.width * f.height * 0.8
        }
    }

    struct Cobertura: Equatable { var largura: CGFloat; var barra: CGFloat }

    /// Quanto da borda esquerda da janela a barra tampa (a faixa de abas verticais do Safari)
    /// e a altura da barra de ferramentas acima dela. Com Acessibilidade vem da medida real:
    /// acompanha quando a faixa muda de largura e some sozinha se as abas voltarem para cima.
    private var cobertura: Cobertura { guardada?.cobertura ?? lerCobertura() }
    private var barraAtual: CGFloat { guardada?.barra ?? lerBarra() }
    /// Durante o arrasto as duas ficam guardadas entre uma conferida e outra (20 por segundo):
    /// perguntar pelo navegador a cada quadro custava mais do que mover a barra.
    private var guardada: (cobertura: Cobertura, barra: CGFloat)?

    private func lerCobertura() -> Cobertura {
        let nada = Cobertura(largura: 0, barra: 0)
        guard Prefs.cobrirAbas, Prefs.side == .left,
              let b = BrowserBridge.preferred, b == .safari || b == .safariTP else { return nada }
        if let m = medida, medidaPid == b.pid {
            return m.faixa >= 20 ? Cobertura(largura: m.faixa, barra: m.barra) : nada
        }
        return Cobertura(largura: CGFloat(Prefs.larguraAbas), barra: Self.barraFerramentas)
    }

    /// Altura da barra de ferramentas do navegador da frente (medida real quando houver).
    private func lerBarra() -> CGFloat {
        let b = BrowserBridge.preferred
        if let m = medida, medidaPid == b?.pid { return m.barra }
        return b == .safari || b == .safariTP ? Self.barraFerramentas : 80
    }

    /// Largura da barra: se a faixa do Safari for mais larga, a barra cresce para tampar tudo.
    private func largura(_ c: Cobertura) -> CGFloat { max(CGFloat(Prefs.width), c.largura) }

    private var usaBarrinha: Bool { Prefs.placement == .attached && Prefs.modoBarra == .mouse }

    /// A largura pedida inclui a borda. Nunca deixa uma parte das abas nativas à vista.
    static func larguraRecolhida(_ pedida: CGFloat, faixa: CGFloat) -> CGFloat {
        max(Visual.Borda.larguraSegura(pedida), faixa)
    }

    /// Sem faixa nativa, usa a lateral livre ou fica sobre a página. A borda externa não muda ao abrir.
    static func compacta(janela win: NSRect, tela: NSRect, lado: SidebarSide, barra: CGFloat,
                         recolhida: CGFloat = 52, aberta: CGFloat? = nil) -> NSRect {
        let largura = aberta ?? recolhida
        var f = flutuante(janela: win, largura: largura, lado: lado, barra: barra)
        let x = lado == .left ? win.minX - recolhida - 4 : win.maxX + 4
        if x >= tela.minX && x + recolhida <= tela.maxX {
            f.origin.x = lado == .left ? x : x + recolhida - largura
        }
        return f
    }

    /// A barrinha cobre a faixa do Safari: começa embaixo da barra de ferramentas e para um pouco
    /// antes do fim da janela, onde a faixa do Safari (da mesma cor) contorna o canto arredondado.
    /// Deixa livre a borda direita da faixa (a linha do Safari), para dar para arrastar e alargar as abas.
    static let bordaLivre: CGFloat = 3
    static func barrinha(janela win: NSRect, faixa: CGFloat, barra: CGFloat) -> NSRect {
        let baixo: CGFloat = 12
        return NSRect(x: win.minX, y: win.minY + baixo, width: max(20, faixa - bordaLivre),
                      height: max(200, win.height - barra - baixo))
    }

    private func attachedFrame(to win: NSRect) -> NSRect {
        let screen = NSScreen.screens.first { $0.frame.intersects(win) }?.visibleFrame ?? win
        let c = cobertura
        if usaBarrinha {
            let estreita = Self.larguraRecolhida(Prefs.larguraFaixa, faixa: c.largura)
            if c.largura < 20 {
                return Self.compacta(janela: win, tela: screen, lado: Prefs.side, barra: barraAtual,
                                     recolhida: estreita, aberta: state.mini ? nil : largura(c))
            }
            var f = Self.barrinha(janela: win, faixa: estreita, barra: c.barra)
            // Aberta, vai até o fim da janela; recolhida, para antes, e o canto continua livre para puxar.
            if !state.mini { f.size.width = largura(c); f.size.height += f.minY - win.minY; f.origin.y = win.minY }
            return f
        }
        return Self.encaixe(janela: win, tela: screen, largura: largura(c), lado: Prefs.side,
                            cobertura: c.largura, barra: c.barra, folga: gap)
    }

    /// Vídeo em tela cheia: a janela do navegador ocupa a tela inteira e a página ocupa a janela
    /// inteira (sem faixa de abas nem barra de ferramentas). Sem medida atual, na dúvida, some.
    static func telaCheiaDeVideo(janela win: NSRect, tela: NSRect, medida m: Acesso.Medida?) -> Bool {
        guard abs(win.width - tela.width) < 2, abs(win.height - tela.height) < 2 else { return false }
        guard let m, abs(m.janela.width - win.width) < 2, abs(m.janela.height - win.height) < 2 else { return true }
        return m.faixa < 20 && m.barra < 10
    }

    /// Tela cheia (vídeo, apresentação, navegação): a barra some. Se a pessoa preferir, só no vídeo.
    private func emTelaCheia(_ win: NSRect) -> Bool {
        guard let tela = NSScreen.screens.first(where: { $0.frame.intersects(win) })?.frame,
              abs(win.width - tela.width) < 2, abs(win.height - tela.height) < 2 else { return false }
        guard Prefs.mostrarEmTelaCheia else { return true }
        let atual = medidaPid == BrowserBridge.preferred?.pid ? medida : nil
        return Self.telaCheiaDeVideo(janela: win, tela: tela, medida: atual)
    }

    /// A pergunta ao sistema sobre a Acessibilidade fica guardada por 2 s (o acompanhamento roda 20 vezes por segundo).
    private var confiavel = false
    private var confiavelEm = Date.distantPast
    private var acessoLiberado: Bool {
        if Date().timeIntervalSince(confiavelEm) > 2 { confiavel = Acesso.permitido(BrowserBridge.preferred ?? .safari); confiavelEm = Date() }
        return confiavel
    }

    /// Mede a janela do navegador em segundo plano, no máximo uma vez por segundo.
    private func pedirMedida(urgente: Bool = false) {
        // Arrastando a borda das abas, ou a janela mudou de tamanho (ex.: vídeo em tela cheia): mede logo.
        // Só andando, sem mudar de tamanho, não há o que medir: não ocupa o navegador no meio do arrasto.
        let andando = CACurrentMediaTime() - andouEm < 0.2
        // Sem conseguir a medida nova depois de umas tentativas, volta ao ritmo normal em vez de insistir.
        let intervalo = urgente && semMedida < 6 ? 0.05 : NSEvent.pressedMouseButtons != 0 && !andando ? 0.12 : 0.9
        guard !medindo, Date().timeIntervalSince(medidaEm) > intervalo, acessoLiberado,
              let pid = BrowserBridge.preferred?.pid else { return }
        medindo = true
        DispatchQueue.global(qos: .utility).async {
            let m = Acesso.medir(pid: pid)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let s = SidebarController.shared
                    s.medindo = false
                    s.medidaEm = Date()
                    guard let m else { s.semMedida += 1; return }
                    let serve = s.janelaAtual.map { abs($0.width - m.janela.width) <= 2 && abs($0.height - m.janela.height) <= 2 } ?? false
                    s.semMedida = serve ? 0 : s.semMedida + 1
                    let mudou = s.medidaPid != pid || s.medida.map { abs($0.faixa - m.faixa) > 1 || abs($0.barra - m.barra) > 1 } ?? true
                    if s.debug && mudou { NSLog("Beira medida faixa=\(m.faixa) barra=\(m.barra) janela=\(m.janela)") }
                    s.medida = m
                    s.medidaPid = pid
                    if mudou { s.follow() }
                }
            }
        }
    }

    /// Altura da barra de ferramentas do Safari com abas verticais: a barra começa logo abaixo dela,
    /// deixando os botões da janela e o endereço à vista.
    nonisolated static let barraFerramentas: CGFloat = 52

    /// Posição grudada. Com cobertura, a borda direita da barra fica exatamente sobre a borda
    /// das abas do navegador e o resto dela fica fora da janela, sem tampar a página.
    static func encaixe(janela win: NSRect, tela screen: NSRect, largura w: CGFloat, lado: SidebarSide,
                        cobertura c: CGFloat, barra: CGFloat = barraFerramentas, folga gap: CGFloat) -> NSRect {
        if c > 0 && lado == .left {
            let x = max(screen.minX, win.minX + c - w)
            // Com parte da barra para fora, ela sobe até o topo da janela, para as duas parecerem uma só.
            let topo = win.minX - x >= 1 ? win.maxY : win.maxY - barra
            return NSRect(x: x, y: win.minY, width: w, height: max(240, topo - win.minY))
        }
        var x = lado == .left ? win.minX - w - gap : win.maxX + gap
        // Sem espaço (ex.: navegador em tela cheia): a barra fica por cima da borda da janela.
        if x < screen.minX { x = win.minX + gap }
        if x + w > screen.maxX { x = win.maxX - w - gap }
        return NSRect(x: x, y: win.minY, width: w, height: win.height)
    }

    /// Canto de cima, à direita, que a barra deixa livre para a barra de ferramentas do Safari.
    /// Zero quando ela cabe inteira dentro da janela (as abas do Safari são tão largas quanto ela).
    static func recorte(barra f: NSRect, janela win: NSRect, ferramentas: CGFloat) -> CGSize {
        win.minX - f.minX >= 1 ? CGSize(width: max(0, f.maxX - win.minX), height: ferramentas) : .zero
    }

    /// Modo que some sozinha: a barra flutua por cima da borda da janela, abaixo da barra de
    /// ferramentas, com uma pequena margem, como a barra compacta do Zen.
    static func flutuante(janela win: NSRect, largura w: CGFloat, lado: SidebarSide, barra: CGFloat) -> NSRect {
        let m: CGFloat = 6
        let x = lado == .left ? win.minX + m : win.maxX - w - m
        return NSRect(x: x, y: win.minY + m, width: w, height: max(240, win.height - barra - m - 4))
    }

    /// Onde a borda esquerda da janela do navegador deve ficar para a barra caber (lado esquerdo).
    static func bordaIdeal(tela screen: NSRect, largura w: CGFloat, cobertura c: CGFloat, folga gap: CGFloat) -> CGFloat {
        screen.minX + (c > 0 ? w - c : w + gap + 4)
    }

    /// Empurra a janela do navegador para abrir espaço para a barra, uma vez por janela.
    private func makeRoom(for win: NSRect) {
        guard Prefs.makeRoom, let b = BrowserBridge.preferred,
              let display = NSScreen.screens.first(where: { $0.frame.intersects(win) }) else { return }
        // Tela cheia: não mexe na janela.
        if win.height >= display.frame.height - 1 { return }
        let screen = display.visibleFrame
        let cob = cobertura
        let need = largura(cob) + gap + 4
        let c = cob.largura
        var target = win
        if Prefs.autoEsconder {
            if c < 20 { return }
            // A barra flutua por cima: devolve a largura que tinha sido aberta para ela.
            if Prefs.side == .left {
                guard win.minX > screen.minX + 1, win.minX < screen.minX + need + 8 else { return }
                target.origin.x = screen.minX
                target.size.width = min(win.maxX, screen.maxX) - screen.minX
            } else {
                guard win.maxX < screen.maxX - 1, win.maxX > screen.maxX - need - 8 else { return }
                target.origin.x = max(win.minX, screen.minX)
                target.size.width = screen.maxX - target.minX
            }
            if debug { NSLog("Beira makeRoom (devolve) \(win) -> \(target)") }
            BrowserBridge.setBounds(b, target)
            return
        }
        if Prefs.side == .left {
            let alvo = Self.bordaIdeal(tela: screen, largura: largura(cob), cobertura: c, folga: gap)
            // Cobrindo as abas, também encosta de volta uma janela que estava longe da borda por causa da barra.
            let mover = c > 0 ? abs(win.minX - alvo) > 1 && win.minX < screen.minX + need + 8 : win.minX < alvo
            guard mover else { return }
            target.origin.x = alvo
            target.size.width = min(win.maxX, screen.maxX) - alvo
        } else {
            guard win.maxX + need > screen.maxX else { return }
            target.size.width = screen.maxX - need - max(win.minX, screen.minX)
            target.origin.x = max(win.minX, screen.minX)
        }
        guard target.width >= 640 else { return }
        if debug { NSLog("Beira makeRoom \(win) -> \(target)") }
        BrowserBridge.setBounds(b, target)
    }

    private func targetFrame() -> NSRect? {
        if Prefs.placement == .attached {
            guard let win = browserWindow() else { return nil }
            return attachedFrame(to: win.frame)
        }
        return edgeFrame(on: screenWithMouse())
    }

    // MARK: Mostrar e esconder

    func toggle() {
        if Prefs.placement == .attached && usaBarrinha && visible {
            if state.mini { peloAtalho = true; expandir(); panel.makeKey() } else { recolher() }
        } else if Prefs.placement == .attached && Prefs.autoEsconder {
            if visible { hide() } else if let win = browserWindow() {
                hideWork?.cancel(); hideWork = nil
                peloAtalho = true
                present(at: attachedFrame(to: win.frame))
                panel.makeKey()
            }
        } else if Prefs.placement == .attached {
            collapsed = visible
            if collapsed { hide() } else { follow(); panel.makeKey() }
        } else {
            visible ? hide() : show(focus: true)
        }
    }

    func show(focus: Bool = false) {
        hideWork?.cancel()
        collapsed = false
        guard let frame = targetFrame() ?? (Prefs.placement == .attached ? edgeFrame(on: screenWithMouse()) : nil) else { return }
        present(at: frame)
        if focus { panel.makeKey() }
    }

    private func present(at frame: NSRect) {
        if !visible {
            desmonte?.cancel(); desmonte = nil
            if state.emRepouso { state.emRepouso = false }
            if state.mini && state.montada { desmontarDepois() }
        }
        if CACurrentMediaTime() >= deslize.ate { formatar() }
        let c = cobertura
        let larguraDeFundo = usaBarrinha ? Self.larguraRecolhida(Prefs.larguraFaixa, faixa: c.largura) : c.largura
        fundoDaFaixa.seguir(Prefs.placement == .attached && c.largura >= 20 ? janelaAtual : nil,
                            faixa: larguraDeFundo, barra: c.barra, atras: panel)
        if !state.mini && abs(state.larguraCheia - frame.width) > 0.5 { state.larguraCheia = frame.width }
        if state.mini && abs(state.larguraMini - frame.width) > 0.5 { state.larguraMini = frame.width }
        let sombra = !state.mini && state.recorte == nil   // colada, a sombra marcaria a emenda
        if panel.hasShadow != sombra { panel.hasShadow = sombra }
        if !visible && state.mini {
            // A barrinha aparece no lugar da faixa do Safari, sem deslizar.
            visible = true
            panel.setFrame(frame, display: false)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.1
                panel.animator().alphaValue = 1
            }
            state.startPolling()
        } else if !visible {
            visible = true
            let offset: CGFloat = Prefs.side == .left ? -12 : 12
            panel.setFrame(frame.offsetBy(dx: offset, dy: 0), display: false)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            deslizar(ate: frame, 0.18)
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(frame, display: true)
                panel.animator().alphaValue = 1
            }
            state.startPolling()
        } else if CACurrentMediaTime() < deslize.ate {
            // Abrindo ou fechando: deixa terminar, a não ser que a janela tenha andado.
            guard frame != deslize.alvo else { return }
            deslize.ate = 0
            NSAnimationContext.runAnimationGroup { $0.duration = 0; panel.animator().setFrame(frame, display: true) }
        } else if panel.frame.size == frame.size {
            if panel.frame.origin != frame.origin { panel.setFrameOrigin(frame.origin) }
        } else {
            panel.setFrame(frame, display: true)
        }
    }

    private let fundoDaFaixa = FundoDaFaixa()
    /// Um tema também pode mudar a largura compacta.
    func pintarFaixa() {
        fundoDaFaixa.pintar()
        if visible, Prefs.placement == .attached, let win = janelaAtual { posicionar(win) }
    }

    private func formatar() {
        let sobreFaixa = usaBarrinha && cobertura.largura >= 20
        let gaveta = sobreFaixa && !state.mini
        if state.gaveta != gaveta { state.gaveta = gaveta }
        (panel.contentView as? Vidro)?.cantos = !sobreFaixa ? .todos : gaveta ? .baixo : .nenhum
    }

    private func deslizar(ate f: NSRect, _ duracao: TimeInterval) { deslize = (f, CACurrentMediaTime() + duracao) }

    var frame: NSRect { panel.frame }

    /// Barrinha → barra inteira, abrindo para a direita por cima da página.
    private func expandir() {
        guard let win = janelaAtual, state.mini else { return }
        FavoritosAoLado.shared.fechar()
        abrirWork?.cancel(); abrirWork = nil
        hideWork?.cancel(); hideWork = nil
        let c = cobertura
        state.larguraCheia = largura(c)
        montar()
        state.mini = false
        margens = Margens()
        panel.hasShadow = true
        formatar()
        let f = attachedFrame(to: win)
        deslizar(ate: f, 0.16)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(f, display: true)
        }
    }

    /// Barra inteira → barrinha de novo.
    private func recolher() {
        guard let win = janelaAtual, !state.mini else { return }
        FavoritosAoLado.shared.fechar()
        hideWork?.cancel(); hideWork = nil
        peloAtalho = false
        MemoriaPanelController.shared.hide()
        state.editingID = nil
        state.mini = true
        let f = attachedFrame(to: win)
        state.larguraMini = f.width
        deslizar(ate: f, 0.14)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(f, display: true)
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated { if self?.state.mini == true { self?.panel.hasShadow = false } }
        })
        desmontarDepois()
    }

    // Só com a barrinha na tela, a barra inteira (linhas, menus, ícones) não precisa ficar na memória.
    private var desmonte: DispatchWorkItem?
    private func montar() {
        desmonte?.cancel(); desmonte = nil
        if !state.montada { state.montada = true }
    }
    private func desmontarDepois() {
        desmonte?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self, !self.visible || self.state.mini else { return }
            self.desmonte = nil
            if !self.visible {
                self.state.emRepouso = true
                FaviconCache.shared.liberar()
            }
            if self.state.montada { self.state.montada = false }
            Faxina.devolver()
        }
        desmonte = w
        DispatchQueue.main.asyncAfter(deadline: .now() + (visible ? 5 : 3), execute: w)
    }

    func hide() {
        hideWork?.cancel(); hideWork = nil
        guard visible else { return }
        FavoritosAoLado.shared.fechar()
        peloAtalho = false
        abrirWork?.cancel(); abrirWork = nil
        MemoriaPanelController.shared.hide()
        if Prefs.placement == .screenEdge && Prefs.trigger == .always { return }
        visible = false
        desmontarDepois()
        fundoDaFaixa.sumir()
        state.stopPolling()
        state.editingID = nil
        let offset: CGFloat = Prefs.side == .left ? -12 : 12
        let end = panel.frame.offsetBy(dx: offset, dy: 0)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(end, display: true)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated { if self?.visible == false { self?.panel.orderOut(nil) } }
        })
    }

    /// Reaplica as preferências (lado, largura, posição).
    func relayout() {
        // Na configuração guiada a permissão pode aparecer liberada antes de a barra existir.
        guard panel != nil else { return }
        hideWork?.cancel(); hideWork = nil
        abrirWork?.cancel(); abrirWork = nil
        collapsed = false
        followTimer?.invalidate(); followTimer = nil
        pararElo()
        attachedWindow = nil
        vestir(nil)   // o acompanhamento põe de volta se for o caso
        seguirMouse(true)
        state.mini = usaBarrinha && (!visible || state.mini)
        if Prefs.placement == .attached {
            acordar()
        } else if Prefs.trigger == .always {
            show()
        } else if visible, let f = targetFrame() {
            panel.setFrame(f, display: true)
        }
    }

    // MARK: Só o preciso com outro app na frente

    private var ouvir: ((NSEvent) -> Void)?
    private var mouseDeFora: Any?
    /// O mouse fora das nossas janelas só importa com o navegador na frente: cada movimento dele acorda o app.
    private func seguirMouse(_ sim: Bool) {
        guard sim != (mouseDeFora != nil) else { return }
        if let m = mouseDeFora { NSEvent.removeMonitor(m); mouseDeFora = nil }
        else if let ouvir { mouseDeFora = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown, .leftMouseDragged], handler: ouvir) }
    }

    /// O app da frente. Perguntar ao Mac custa caro: vale por 2 s, e a troca de app avisa na hora.
    private struct DaFrente { let nosso: Bool, comum: Bool, navegador: Bool, nome: String, em: CFTimeInterval }
    private var daFrente: DaFrente?
    private func appDaFrente() -> DaFrente {
        if let f = daFrente, CACurrentMediaTime() - f.em < 2 { return f }
        let a = NSWorkspace.shared.frontmostApplication, id = a?.bundleIdentifier
        let f = DaFrente(nosso: a?.processIdentifier == ProcessInfo.processInfo.processIdentifier, comum: a?.activationPolicy == .regular,
                         navegador: id.flatMap(Browser.init(rawValue:)) != nil, nome: id ?? "-", em: CACurrentMediaTime())
        daFrente = f
        return f
    }

    /// Confere já, e várias vezes por segundo por um instante. Com a janela parada, o ritmo cai sozinho.
    private func acordar() {
        mexeuEm = CACurrentMediaTime(); daFrente = nil
        guard Prefs.placement == .attached else { return seguirMouse(true) }
        follow()
        marcar()
    }

    private func marcar() {
        followTimer?.invalidate()
        // Com outro app na frente, a volta do navegador avisa sozinha; esta conferida é só por garantia.
        let t = mouseDeFora == nil ? 3 : Ritmo.posicao(calma: CACurrentMediaTime() - mexeuEm, poupando: Ritmo.poupando)
        followTimer = Timer.scheduledTimer(withTimeInterval: t, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.follow(); self?.marcar() }
        }
        followTimer?.tolerance = t / 10
    }

    /// Modo grudado: aparece junto do navegador quando ele está na frente e acompanha a janela.
    private func follow() {
        guardada = nil
        guard Prefs.placement == .attached else { return }
        let front = appDaFrente(), browserFront = front.navegador
        // Apps sem janela principal (diálogos do sistema, utilitários da barra de menus) não mudam nada.
        if front.nosso || !front.comum { return seguirMouse(true) }
        seguirMouse(browserFront)
        if debug { NSLog("Beira follow front=\(front.nome) browserFront=\(browserFront) collapsed=\(collapsed) win=\(String(describing: browserWindow()))") }
        guard browserFront, !collapsed, let win = browserWindow() else {
            janelaAtual = nil
            if visible { hide() }
            return
        }
        let mudouTamanho = medida.map { abs($0.janela.width - win.frame.width) > 2 || abs($0.janela.height - win.frame.height) > 2 } ?? true
        pedirMedida(urgente: mudouTamanho)
        // Tela cheia (vídeo etc.): a barra some e o mouse não abre ela.
        if emTelaCheia(win.frame) {
            janelaAtual = nil
            if visible { hide() }
            return
        }
        // Começou a andar: daqui em diante, quadro a quadro.
        if visible, win.number == attachedWindow, let antes = janelaAtual, antes != win.frame { acompanhar() }
        // Janela nova, ou a faixa de abas do Safari mudou de largura: reencaixa a janela.
        let c = cobertura.largura
        if win.number != attachedWindow || abs(c - ultimaCobertura) > 2 {
            attachedWindow = win.number
            ultimaCobertura = c
            makeRoom(for: win.frame)
        }
        posicionar(win.frame)
    }

    /// Põe a barra no lugar certo da janela do navegador.
    private func posicionar(_ win: NSRect) {
        if win != janelaAtual { mexeuEm = CACurrentMediaTime(); semMedida = 0 }
        janelaAtual = win
        if usaBarrinha {
            // Recolhida, a barra fica como a faixa do Safari; aberta, acompanha a janela.
            if !visible { state.mini = true; peloAtalho = false }
            present(at: attachedFrame(to: win))
            return
        }
        if state.mini { state.mini = false }
        let f = attachedFrame(to: win), m = cobertura
        vestir(m.largura > 0 ? Self.recorte(barra: f, janela: win, ferramentas: m.barra) : nil)
        present(at: f)
    }

    // MARK: Acompanhar a janela enquanto ela anda

    /// Mouse apertado na barra de ferramentas ou numa borda do navegador: já liga, sem esperar a próxima conferida.
    private func segurou() {
        // Já acompanhando: o mouse andou, e a janela com ele. Confere agora, sem esperar o próximo quadro.
        if elo != nil { return colar() }
        if CACurrentMediaTime() - mexeuEm > 3 { acordar() }
        guard visible, Prefs.placement == .attached, let win = janelaAtual,
              Self.mexeNaJanela(NSEvent.mouseLocation, janela: win, barra: barraAtual) else { return }
        // Aberta pelo mouse a caminho da borda: recolhe, para não passear por cima da página.
        if usaBarrinha && !state.mini { recolher() }
        acompanhar()
    }

    /// Lugares por onde se arrasta a janela ou se muda o tamanho dela.
    static func mexeNaJanela(_ p: NSPoint, janela win: NSRect, barra: CGFloat) -> Bool {
        let b: CGFloat = 12
        guard win.insetBy(dx: -b, dy: -b).contains(p) else { return false }
        return p.y >= win.maxY - barra - b || !win.insetBy(dx: b, dy: b).contains(p)
    }

    private func acompanhar() {
        andouEm = CACurrentMediaTime()
        guard elo == nil else { return }
        ligarElo()
    }

    private func ligarElo() {
        elo?.invalidate()
        telaDoElo = panel.screen ?? NSScreen.main
        elo = telaDoElo?.displayLink(target: self, selector: #selector(quadro))
        elo?.add(to: .main, forMode: .common)
        // A janela anda no meio do quadro. Olhando só uma vez por quadro, a barra chegava sempre um quadro depois.
        let v = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
        v.schedule(deadline: .now(), repeating: .milliseconds(Ritmo.poupando ? 6 : 2), leeway: .nanoseconds(0))
        v.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.colar() } }
        vigia?.cancel(); vigia = v
        v.resume()
    }
    private var vigia: DispatchSourceTimer?
    /// Onde a janela estava no quadro anterior.
    private var noQuadro: NSRect?

    private func pararElo() {
        elo?.invalidate(); elo = nil; guardada = nil; noQuadro = nil
        vigia?.cancel(); vigia = nil
        margens = Margens()
        guard sumida else { return }
        sumida = false
        if visible { NSAnimationContext.runAnimationGroup { $0.duration = 0.14; panel.animator().alphaValue = 1 }; fundoDaFaixa.alfa(1) }
    }

    private var margens = Margens() { didSet { (panel.contentView as? Vidro)?.margens = state.mini ? margens : Margens(); fundoDaFaixa.margens = margens } }

    /// Fora de vista enquanto a janela anda, se a pessoa preferir assim.
    private var sumida = false

    @objc private func quadro(_ l: CADisplayLink) {
        colar()
        guard elo != nil, let win = janelaAtual else { return }
        margens = margens.seguindo(de: noQuadro ?? win, para: win)
        noQuadro = win
        if CACurrentMediaTime() - andouEm > (sumida ? 0.12 : 0.4), NSEvent.pressedMouseButtons == 0 { pararElo() }
    }

    /// Põe a barra onde a janela está neste instante, e manda para a tela na hora.
    private func colar() {
        guard visible, Prefs.placement == .attached, let n = attachedWindow, let win = Self.quadroDaJanela(n) else { return pararElo() }
        if win != janelaAtual {
            andouEm = CACurrentMediaTime()
            if Prefs.sumirAoMover && cobertura.largura < 20 && !sumida { sumida = true; FavoritosAoLado.shared.fechar(); panel.alphaValue = 0; fundoDaFaixa.alfa(0); vigia?.cancel(); vigia = nil }   // fora de vista, um quadro de atraso não importa
            if guardada == nil { guardada = (lerCobertura(), lerBarra()) }
            posicionar(win)
            CATransaction.flush()
            // Passou para outro monitor: segue no ritmo dele.
            if let t = panel.screen, t !== telaDoElo { ligarElo() }
        }
    }

    /// Posição de uma janela só, bem mais barata do que listar todas.
    private static func quadroDaJanela(_ n: Int) -> NSRect? {
        var id = UnsafeRawPointer(bitPattern: n)
        guard let ids = CFArrayCreate(nil, &id, 1, nil),
              let w = (CGWindowListCreateDescriptionFromArray(ids) as? [[String: Any]])?.first,
              let d = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: d as CFDictionary) else { return nil }
        return NSRect(x: r.minX, y: (NSScreen.screens.first?.frame.height ?? 0) - r.maxY, width: r.width, height: r.height)
    }

    /// Colada na janela do Safari (com o recorte) ou solta, com os quatro cantos redondos (nil).
    private func vestir(_ r: CGSize?) {
        guard state.recorte != r else { return }
        state.recorte = r
        (panel.contentView as? Vidro)?.recorte = r
    }

    /// Gatilho de borda (modo "borda da tela"): encosta o mouse na borda para abrir; afasta para fechar.
    private func mouseMoved() {
        let grudada = Prefs.placement == .attached && Prefs.autoEsconder
        guard grudada || (Prefs.placement == .screenEdge && Prefs.trigger == .edge) else { return }
        let p = NSEvent.mouseLocation
        if grudada {
            guard let win = janelaAtual, !collapsed else { return }
            if visible && state.mini {
                // Dá tempo de clicar em um ícone antes de expandir.
                if naBarrinha(p, win) && NSEvent.pressedMouseButtons == 0 {
                    if abrirWork == nil {
                        montar()   // já vai preparando a barra inteira enquanto espera
                        let work = DispatchWorkItem { [weak self] in
                            self?.abrirWork = nil
                            if let self, Prefs.modoBarra == .mouse, let win = self.janelaAtual, NSEvent.pressedMouseButtons == 0,
                               self.naBarrinha(NSEvent.mouseLocation, win) { self.expandir() }
                        }
                        abrirWork = work
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
                    }
                } else if abrirWork != nil { abrirWork?.cancel(); abrirWork = nil; desmontarDepois() }
                return
            }
            if !visible { return }
        } else if !visible {
            let screen = screenWithMouse().frame
            guard NSEvent.pressedMouseButtons == 0 else { return }
            let atEdge = Prefs.side == .left ? p.x <= screen.minX + 1 : p.x >= screen.maxX - 2
            if atEdge && p.y > screen.minY + 40 && p.y < screen.maxY - 40 { show() }
            return
        }
        let zone = panel.frame.insetBy(dx: grudada ? -14 : -36, dy: grudada ? -14 : -36)
        let dentro = NSMouseInRect(p, zone, false)
        if dentro { peloAtalho = false }
        if dentro || peloAtalho || sobreJanelaNossa(p) || state.editingID != nil || FavoritosAoLado.shared.editando || (NSColorPanel.sharedColorPanelExists && NSColorPanel.shared.isVisible) || NSApp.modalWindow != nil || hasOpenMenu {
            hideWork?.cancel(); hideWork = nil
        } else if hideWork == nil {
            let work = DispatchWorkItem { [weak self] in
                self?.hideWork = nil
                if grudada && self?.usaBarrinha == true { self?.recolher() } else { self?.hide() }
            }
            hideWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Prefs.tempoRecolher.segundos, execute: work)
        }
    }

    private func naBarrinha(_ p: NSPoint, _ win: NSRect) -> Bool {
        Self.abreCom(p, barrinha: panel.frame, janela: win, tela: panel.screen?.frame ?? win)
    }

    /// Rente à borda da janela a pessoa quer mudar o tamanho dela, não abrir a barra.
    /// Encostada no canto da tela não há o que puxar, e ali o mouse abre normalmente.
    static func abreCom(_ p: NSPoint, barrinha f: NSRect, janela win: NSRect, tela: NSRect) -> Bool {
        guard NSMouseInRect(p, f, false) else { return false }
        return f.maxX <= win.minX || win.minX <= tela.minX + 1 || p.x > win.minX + 5
    }

    private var swipeX: CGFloat = 0
    private var swipeLocked = false

    private func handleScroll(_ e: NSEvent) {
        guard e.window === panel, e.hasPreciseScrollingDeltas else { return }
        if e.phase == .began { swipeX = 0; swipeLocked = false }
        if abs(e.scrollingDeltaX) > abs(e.scrollingDeltaY) * 1.5 { swipeX += e.scrollingDeltaX }
        if !swipeLocked && abs(swipeX) > 70 {
            swipeLocked = true
            state.switchSpace(by: swipeX < 0 ? 1 : -1)
        }
        if e.phase == .ended || e.phase == .cancelled { swipeX = 0 }
    }

    /// Onde se prendem as janelinhas que abrem ao lado.
    var vista: NSView? { panel.contentView }

    /// Edição inline precisa da sua janela como janela-chave: a barra ou a lista aberta ao lado dela.
    @discardableResult func focusForTyping() -> NSWindow? {
        let j = FavoritosAoLado.shared.ultima.janela ?? panel
        j?.makeKey()
        return j
    }

    /// Popover da Memória Leve, painel de opções etc.: mexer neles não esconde a barra.
    private func sobreJanelaNossa(_ p: NSPoint) -> Bool {
        NSApp.windows.contains { $0.isVisible && !$0.ignoresMouseEvents && $0 !== panel && $0.level.rawValue >= panel.level.rawValue && $0.frame.insetBy(dx: -10, dy: -10).contains(p) }
    }

    private var hasOpenMenu: Bool {
        NSApp.windows.contains { $0.isVisible && $0.className.contains("Menu") && $0 !== panel }
    }

    private func handleKey(_ e: NSEvent) -> Bool {
        let mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if Prefs.mostrarFavoritos, mods == .command, let ch = e.charactersIgnoringModifiers, let n = Int(ch), (1...9).contains(n) {
            state.openPinned(number: n); return true
        }
        if mods == .command, e.charactersIgnoringModifiers == "k" { CommandPanelController.shared.show(); return true }
        return false
    }
}

// MARK: - Command Panel

@MainActor
final class CommandPanelController {
    static let shared = CommandPanelController()
    private var panel: KeyablePanel?
    private var observador: NSObjectProtocol?
    let model = CommandModel()
    /// Onde se digita, enquanto a busca está na tela.
    var campo: NSTextView? { panel?.firstResponder as? NSTextView }

    func toggle() { panel?.isVisible == true ? hide() : show() }

    private var topo: CGFloat = 0

    /// A busca da Nova aba acompanha o topo da janela. O atalho de busca global continua central.
    static func moldura(novaAba: Bool, tela: NSRect, janela: NSRect?, altura: CGFloat) -> NSRect {
        let parte = janela?.intersection(tela)
        let area = novaAba ? parte.flatMap { $0.width > 280 && $0.height > 180 ? $0 : nil } ?? tela : tela
        let largura = min(640, max(1, area.width - 24))
        let y = novaAba ? area.maxY - 8 : tela.minY + tela.height * 0.62 + 210
        let h = min(altura, max(1, tela.height - 20))
        return NSRect(x: area.midX - largura / 2, y: max(tela.minY + 8, min(tela.maxY - 8, y) - h),
                      width: largura, height: h)
    }

    func show(novaAba: Bool = false) {
        if panel == nil {
            panel = makeGlassPanel(size: NSSize(width: 640, height: 420), radius: 22) {
                CommandView(model: CommandPanelController.shared.model).environmentObject(Store.shared)
            }
            panel?.onEscape = { [weak self] in self?.hide() }
            observador = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.hide() }
            }
        }
        guard let panel else { return }
        let vf = screenWithMouse().visibleFrame
        let janela = novaAba ? SidebarController.shared.janelaParaBusca : nil
        model.reset(); model.novaAba = novaAba
        model.encerrar(); model.carregar()
        let f = Self.moldura(novaAba: novaAba, tela: vf, janela: janela, altura: model.altura)
        topo = f.maxY
        panel.setFrame(f, display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.makeKey()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.12; panel.animator().alphaValue = 1 }
        if novaAba { Sugestoes.shared.ligar() }
    }

    func hide() {
        guard let antiga = panel else { return }
        panel = nil
        if let observador { NotificationCenter.default.removeObserver(observador); self.observador = nil }
        antiga.orderOut(nil)
        model.encerrar()
        Faxina.soltar(antiga)
    }

    /// Cresce para baixo, com o alto parado no mesmo lugar. Fora da atualização da tela que pediu, para não
    /// atrapalhar o que está sendo digitado; e a sombra é refeita, senão fica a do tamanho antigo.
    func altura(_ h: CGFloat) {
        DispatchQueue.main.async { [weak self] in
            guard let self, let panel = self.panel, abs(panel.frame.height - h) > 0.5 else { return }
            let f = panel.frame
            let topo = self.topo == 0 ? f.maxY : self.topo
            let altura = min(h, max(56, topo - (panel.screen?.visibleFrame.minY ?? (topo - h)) - 4))
            panel.setFrame(NSRect(x: f.minX, y: topo - altura, width: f.width, height: altura), display: true)
            panel.contentView?.layoutSubtreeIfNeeded()
            panel.invalidateShadow()
        }
    }
}

// MARK: - Toast

@MainActor
final class Toast {
    static let shared = Toast()
    private var panel: NSPanel?
    private var work: DispatchWorkItem?
    private let label = NSTextField(labelWithString: "")

    func show(_ text: String) {
        if panel == nil {
            let p = makeGlassPanel(size: NSSize(width: 300, height: 44), radius: 22) { EmptyView() }
            p.ignoresMouseEvents = true
            p.level = .statusBar
            label.font = .systemFont(ofSize: 13, weight: .medium)
            label.alignment = .center
            label.translatesAutoresizingMaskIntoConstraints = false
            p.contentView?.addSubview(label)
            NSLayoutConstraint.activate([
                label.centerXAnchor.constraint(equalTo: p.contentView!.centerXAnchor),
                label.centerYAnchor.constraint(equalTo: p.contentView!.centerYAnchor),
                label.widthAnchor.constraint(lessThanOrEqualTo: p.contentView!.widthAnchor, constant: -24),
            ])
            panel = p
        }
        guard let panel else { return }
        label.stringValue = text
        let w = min(max(label.intrinsicContentSize.width + 48, 180), 420)
        let vf = screenWithMouse().visibleFrame
        panel.setFrame(NSRect(x: vf.midX - w / 2, y: vf.minY + 72, width: w, height: 44), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.15; panel.animator().alphaValue = 1 }
        work?.cancel()
        let w2 = DispatchWorkItem { [weak self] in
            guard let panel = self?.panel else { return }
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.25; panel.animator().alphaValue = 0 }, completionHandler: { panel.orderOut(nil) })
        }
        work = w2
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: w2)
    }
}


/// Cores prontas para o fundo (vazio = cor do sistema).
enum CoresProntas {
    static let fundo: [(nome: String, hex: String)] = [
        ("Do sistema", ""), ("Grafite", "#2B2F3A"), ("Azul-noite", "#1F3A4D"), ("Café", "#3B2F28"),
        ("Floresta", "#22332B"), ("Areia", "#E8E1D6"), ("Névoa", "#DDE3EA"),
    ]
    static let texto: [(nome: String, hex: String)] = [
        ("Do sistema", ""), ("Grafite", "#2B2F3A"), ("Azul-noite", "#1F3A4D"), ("Café", "#3B2F28"),
        ("Floresta", "#22332B"), ("Areia", "#E8E1D6"), ("Névoa", "#DDE3EA"),
    ]
}

/// Abre o seletor de cores do macOS e devolve cada mudança em hex.
@MainActor
final class SeletorCor: NSObject {
    static let shared = SeletorCor()
    private var aoMudar: ((String) -> Void)?

    func abrir(_ hex: String, _ f: @escaping (String) -> Void) {
        aoMudar = f
        let p = NSColorPanel.shared
        p.showsAlpha = false
        p.isContinuous = true
        p.level = .floating
        p.color = NSColor(hex: hex) ?? .systemBlue
        p.setTarget(self)
        p.setAction(#selector(mudou(_:)))
        NSApp.activate(ignoringOtherApps: true)
        p.orderFrontRegardless()
    }

    @objc private func mudou(_ p: NSColorPanel) { aoMudar?(p.color.hex) }
}
