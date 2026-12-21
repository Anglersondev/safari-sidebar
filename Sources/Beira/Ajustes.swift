import AppKit
import SwiftUI

enum AbaAjustes: String, CaseIterable, Identifiable {
    case geral, barra, aparencia, memoria, atalhos, permissoes
    var id: String { rawValue }
    var nome: String {
        switch self {
        case .geral: "Geral"
        case .barra: "Barra lateral"
        case .aparencia: "Aparência"
        case .memoria: "Memória Leve"
        case .atalhos: "Atalhos"
        case .permissoes: "Permissões"
        }
    }
    var icone: String {
        switch self {
        case .geral: "gearshape"
        case .barra: "sidebar.left"
        case .aparencia: "paintbrush"
        case .memoria: "memorychip"
        case .atalhos: "keyboard"
        case .permissoes: "lock.shield"
        }
    }
}

@MainActor
final class AjustesModelo: ObservableObject {
    static let shared = AjustesModelo()
    @Published var aba: AbaAjustes = .geral
    /// Ligado pelo instalador e na primeira vez: a aba Permissões pede tudo em sequência.
    @Published var pedirTudo = false
}

@MainActor
final class SettingsWindow {
    static let shared = SettingsWindow()
    static let tamanho = NSSize(width: 820, height: 640)
    private var window: NSWindow?

    func show(_ aba: AbaAjustes? = nil) {
        if let aba { AjustesModelo.shared.aba = aba }
        if window == nil {
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: Self.tamanho),
                             styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: true)
            w.title = "Ajustes da Beira"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            let vidro = NSVisualEffectView(frame: NSRect(origin: .zero, size: Self.tamanho))
            vidro.material = .hudWindow
            vidro.blendingMode = .behindWindow
            vidro.state = .active
            let host = NSHostingView(rootView: AjustesView().environmentObject(AppState.shared).ignoresSafeArea())
            host.sizingOptions = []
            host.frame = vidro.bounds
            host.autoresizingMask = [.width, .height]
            vidro.addSubview(host)
            w.contentView = vidro
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func configurar() {
        UserDefaults.standard.set(true, forKey: "configurado")
        AjustesModelo.shared.pedirTudo = true
        show(.permissoes)
    }
}

// MARK: - Janela

struct AjustesView: View {
    @ObservedObject private var modelo = AjustesModelo.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(AbaAjustes.allCases) { a in
                    Button { modelo.aba = a } label: {
                        VStack(spacing: 7) {
                            Image(systemName: a.icone).font(.system(size: 18)).frame(height: 22)
                            Text(a.nome).font(.system(size: 12.5, weight: .medium))
                        }
                        .foregroundStyle(modelo.aba == a ? .primary : .secondary)
                        .frame(width: 112, height: 60)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(modelo.aba == a ? 0.09 : 0)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(modelo.aba == a ? .isSelected : [])
                }
            }
            .padding(.top, 32).padding(.bottom, 10)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    switch modelo.aba {
                    case .geral: AbaGeral()
                    case .barra: AbaBarra()
                    case .aparencia: AbaAparencia()
                    case .memoria: AbaMemoria()
                    case .atalhos: AbaAtalhos()
                    case .permissoes: AbaPermissoes()
                    }
                }
                .padding(.horizontal, 32).padding(.vertical, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(modelo.aba)
        }
        .frame(width: SettingsWindow.tamanho.width, height: SettingsWindow.tamanho.height)
    }
}

// MARK: - Peças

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
            VStack(spacing: 0) { conteudo }
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.primary.opacity(0.045)))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
            if let rodape { Text(rodape).font(.callout).foregroundStyle(.secondary) }
        }
    }
}

struct Separador: View {
    var body: some View { Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1).padding(.horizontal, 12) }
}

struct Linha<Direita: View, Baixo: View>: View {
    let icone: String, titulo: String, texto: String?
    let direita: Direita, baixo: Baixo
    init(_ icone: String, _ titulo: String, _ texto: String? = nil,
         @ViewBuilder direita: () -> Direita = { EmptyView() }, @ViewBuilder baixo: () -> Baixo = { EmptyView() }) {
        self.icone = icone; self.titulo = titulo; self.texto = texto
        self.direita = direita(); self.baixo = baixo()
    }
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icone).font(.system(size: 19)).frame(width: 28).foregroundStyle(.primary.opacity(0.85))
            VStack(alignment: .leading, spacing: 4) {
                Text(titulo).font(.system(size: 13.5, weight: .semibold))
                if let texto {
                    Text(texto).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                baixo
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            direita
        }
        .padding(.horizontal, 14).padding(.vertical, 13)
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
        Button { ligado.toggle() } label: { Selo(ok: ligado, texto: ligado ? "Ativado" : "Desativado").contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityRepresentation { Toggle(nome, isOn: $ligado) }
    }
}

struct BarraValor: View {
    let rotulo: String
    @Binding var valor: Double
    let faixa: ClosedRange<Double>
    let passo: Double
    let formato: (Double) -> String

    var body: some View {
        GeometryReader { g in
            let f = min(max((valor - faixa.lowerBound) / (faixa.upperBound - faixa.lowerBound), 0), 1)
            ZStack(alignment: .leading) {
                Color.accentColor.opacity(0.2)
                // Escala em vez de largura: só transform.
                Color.accentColor.opacity(0.45).scaleEffect(x: f, anchor: .leading)
                HStack { Text(rotulo); Spacer(); Text(formato(valor)).monospacedDigit() }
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
        .frame(height: 28).padding(.top, 5)
        .accessibilityRepresentation { Slider(value: $valor, in: faixa, step: passo) { Text(rotulo) } }
    }
}

// MARK: - Abas

struct AbaGeral: View {
    @EnvironmentObject var state: AppState
    @AppStorage("liveTabs") private var liveTabs = true

    var body: some View {
        Secao("Início") {
            Linha("power", "Abrir ao ligar o Mac", "A Beira já fica pronta ao lado do navegador.", direita: {
                Pilula(nome: "Abrir ao ligar o Mac", ligado: Binding(get: { state.launchAtLogin }, set: { state.launchAtLogin = $0 }))
            })
            Separador()
            Linha("square.on.square", "Mostrar as abas abertas do navegador", "Espelha as abas na barra. Fechar na Beira fecha no navegador.", direita: {
                Pilula(nome: "Mostrar as abas abertas", ligado: Binding(get: { liveTabs }, set: { state.setLiveTabs($0) }))
            })
        }
        Secao("Seus dados", rodape: "Sem telemetria. Tudo fica neste Mac.") {
            Linha("folder", "Abas salvas e ajustes", direita: {
                Button("Mostrar no Finder") { NSWorkspace.shared.activateFileViewerSelecting([Store.shared.directory]) }
            })
            Separador()
            Linha("square.and.arrow.down", "Biblioteca", direita: {
                HStack { Button("Importar…") { state.importBackup() }; Button("Exportar…") { state.exportLibrary() } }
            })
        }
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
    @AppStorage("fixaOculta") private var fixaOculta = false
    @AppStorage("mostrarEmTelaCheia") private var mostrarEmTelaCheia = false
    @Local private var acesso = Acesso.permitido

    var body: some View {
        Secao("Como a barra fica") {
            if placement == .attached {
                Linha("sidebar.left", "Modo", "Fixa recolhida não abre com o mouse: só pelo botão de baixo ou por \(HotKeys.toggleSidebar.label).", direita: {
                    Picker("Modo", selection: Binding(get: { Prefs.modoBarra }, set: {
                        Prefs.modoBarra = $0; autoEsconder = Prefs.autoEsconder; fixaOculta = Prefs.fixaOculta
                    })) { ForEach(ModoBarra.allCases) { Text($0.nome).tag($0) } }.labelsHidden().fixedSize()
                })
            } else {
                Linha("cursorarrow.motionlines", "Quando mostrar", direita: {
                    Picker("Quando mostrar", selection: $trigger) {
                        Text("Ao encostar o mouse na borda").tag(TriggerMode.edge)
                        Text("Só pelo atalho").tag(TriggerMode.shortcut)
                        Text("Sempre visível").tag(TriggerMode.always)
                    }.labelsHidden().fixedSize()
                })
            }
            Separador()
            Linha("macwindow", "Posição", direita: {
                Picker("Posição", selection: $placement) {
                    Text("Grudada no navegador").tag(Placement.attached)
                    Text("Na borda da tela").tag(Placement.screenEdge)
                }.labelsHidden().fixedSize()
            })
            Separador()
            Linha("arrow.left.and.right", "Lado", direita: {
                Picker("Lado", selection: $side) {
                    Text("Esquerda").tag(SidebarSide.left); Text("Direita").tag(SidebarSide.right)
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
            })
            Separador()
            Linha("ruler", "Tamanho da barra aberta", baixo: {
                BarraValor(rotulo: "Largura", valor: $width, faixa: 220...380, passo: 4) { "\(Int($0)) pt" }
            })
        }
        Secao("Navegador") {
            if placement == .attached && side == .left {
                Linha("rectangle.lefthalf.inset.filled", "Tampar as abas verticais do Safari",
                      acesso ? "Acompanha a largura das abas do Safari pela Acessibilidade." : "Sem a Acessibilidade, acerte a largura à mão.", direita: {
                    Pilula(nome: "Tampar as abas verticais do Safari", ligado: $cobrirAbas)
                }, baixo: {
                    if cobrirAbas && !acesso {
                        BarraValor(rotulo: "Largura das abas do Safari", valor: $larguraAbas, faixa: 30...380, passo: 1) { "\(Int($0)) pt" }
                    }
                })
                Separador()
            }
            if placement == .attached && !autoEsconder {
                Linha("arrow.right.to.line", "Abrir espaço empurrando a janela", "A janela do navegador anda para o lado e nada fica por baixo.", direita: {
                    Pilula(nome: "Abrir espaço empurrando a janela", ligado: $makeRoom)
                })
                Separador()
            }
            Linha("play.rectangle", "Aparecer em tela cheia", "Desligado, some em qualquer tela cheia. Ligado, some só no vídeo.", direita: {
                Pilula(nome: "Aparecer em tela cheia", ligado: $mostrarEmTelaCheia)
            })
        }
        .onChange(of: side) { SidebarController.shared.relayout() }
        .onChange(of: width) { SidebarController.shared.relayout() }
        .onChange(of: cobrirAbas) { SidebarController.shared.relayout() }
        .onChange(of: larguraAbas) { SidebarController.shared.relayout() }
        .onChange(of: autoEsconder) { SidebarController.shared.hide(); SidebarController.shared.relayout() }
        .onChange(of: fixaOculta) { SidebarController.shared.relayout() }
        .onChange(of: placement) { SidebarController.shared.hide(); SidebarController.shared.relayout() }
        .onChange(of: trigger) { _, v in
            if v == .always { SidebarController.shared.show() } else { SidebarController.shared.hide() }
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            if acesso != Acesso.permitido { acesso = Acesso.permitido; SidebarController.shared.relayout() }
        }
    }
}

struct AbaAparencia: View {
    @AppStorage("fundo") private var fundo: Fundo = .vidro
    @AppStorage("corFundo") private var corFundo = ""
    @AppStorage("intensidade") private var intensidade = 0.35
    @AppStorage("destaque") private var destaque = ""
    @ObservedObject private var store = Store.shared

    private func cor(_ hex: Binding<String>, padrao: NSColor) -> Binding<Color> {
        Binding(get: { Color(nsColor: NSColor(hex: hex.wrappedValue) ?? padrao) },
                set: { hex.wrappedValue = NSColor($0).hex })
    }

    var body: some View {
        Secao("Fundo") {
            Linha("drop", "Material", "Vidro deixa ver o que está atrás. Sólido é uma cor lisa.", direita: {
                Picker("Material", selection: $fundo) {
                    Text("Vidro").tag(Fundo.vidro); Text("Sólido").tag(Fundo.solido)
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
            })
            Separador()
            Linha("paintpalette", "Cor do fundo", "Escolha uma pronta ou qualquer cor.", direita: {
                Picker("Cor do fundo", selection: $corFundo) {
                    ForEach(CoresProntas.fundo, id: \.hex) { Text($0.nome).tag($0.hex) }
                    if !CoresProntas.fundo.contains(where: { $0.hex == corFundo }) { Text("Personalizada").tag(corFundo) }
                }.labelsHidden().fixedSize()
                ColorPicker("Cor do fundo", selection: cor($corFundo, padrao: .windowBackgroundColor), supportsOpacity: false).labelsHidden()
            })
            if fundo == .vidro && !corFundo.isEmpty {
                Separador()
                Linha("circle.lefthalf.filled", "Intensidade da cor", baixo: {
                    BarraValor(rotulo: "Sobre o vidro", valor: $intensidade, faixa: 0.05...0.95, passo: 0.05) { "\(Int(($0 * 100).rounded()))%" }
                })
            }
        }
        .onChange(of: fundo) { Aparencia.aplicarTodos() }
        .onChange(of: corFundo) { Aparencia.aplicarTodos() }
        .onChange(of: intensidade) { Aparencia.aplicarTodos() }
        Secao("Cores") {
            Linha("circle.hexagongrid", "Cor do espaço “\(store.active.name)”", direita: {
                ColorPicker("Cor do espaço", selection: Binding(
                    get: { Color(hex: store.active.colorHex) },
                    set: { store.setSpace(store.active.id, color: NSColor($0).hex) }), supportsOpacity: false).labelsHidden()
            })
            Separador()
            Linha("sparkles", "Destaque", direita: {
                Picker("Destaque", selection: $destaque) {
                    Text("Cor do espaço").tag("")
                    ForEach(Theme.palette, id: \.hex) { Text($0.name).tag($0.hex) }
                    if !destaque.isEmpty && !Theme.palette.contains(where: { $0.hex == destaque }) { Text("Personalizado").tag(destaque) }
                }.labelsHidden().fixedSize()
                ColorPicker("Destaque", selection: cor($destaque, padrao: .controlAccentColor), supportsOpacity: false).labelsHidden()
            })
            Separador()
            Linha("arrow.counterclockwise", "Cores padrão", direita: {
                Button("Restaurar") { fundo = .vidro; corFundo = ""; intensidade = 0.35; destaque = "" }
            })
        }
    }
}

struct AbaMemoria: View {
    @ObservedObject var ml = MemoriaLeve.shared

    var body: some View {
        Secao("Economia de memória") {
            Linha("leaf", "Economizar em todo site, sem suspender", "Limpa o que as abas em segundo plano não estão usando.", direita: {
                Pilula(nome: "Economizar em todo site", ligado: $ml.config.limpeza)
            })
            if ml.config.limpeza {
                Separador()
                Linha("speedometer", "Força da economia", MemoriaLeve.ajudaNivel[ml.config.nivelPadrao], direita: {
                    Picker("Força", selection: $ml.config.nivelPadrao) {
                        Text("Baixo").tag(0); Text("Médio").tag(1); Text("Alto").tag(2)
                    }.pickerStyle(.segmented).labelsHidden().fixedSize()
                })
            }
        }
        Secao("Suspender abas", rodape: "Ajustes por site: \(HotKeys.memoriaPainel.label).") {
            Linha("moon.zzz", "Suspender em segundo plano após", "Fecha a aba no navegador e a deixa na barra para reabrir na mesma posição.", direita: {
                Picker("Suspender após", selection: $ml.config.padrao) {
                    Text("Nunca").tag(0)
                    ForEach(MemoriaLeve.tempos, id: \.self) { n in Text(n < 60 ? "\(n) s" : "\(n / 60) min").tag(n) }
                }.labelsHidden().fixedSize()
            })
            Separador()
            Linha("speaker.wave.2", "Proteger mídia tocando", "Não suspende enquanto toca som ou vídeo.", direita: {
                Pilula(nome: "Proteger mídia tocando", ligado: $ml.config.protegerMidia)
            })
            Separador()
            Linha("square.and.pencil", "Proteger formulários", "Não suspende com formulário editado ou campo em uso.", direita: {
                Pilula(nome: "Proteger formulários", ligado: $ml.config.protegerEdicao)
            })
        }
        ListaDeSites(titulo: "Nunca mexer (exceções)",
                     dica: "Nunca são limpos nem suspensos. Bom para música, vídeo e chamadas.", sites: $ml.config.excecoes)
        ListaDeSites(titulo: "Economia Alta sempre (sites pesados)",
                     dica: "Recebem a economia mais forte quando ficam em segundo plano.", sites: $ml.config.intensivos)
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
                    .buttonStyle(.plain).help("Remover \(s)")
                }
                .padding(.horizontal, 14).padding(.vertical, 9)
                Separador()
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: "plus.circle.fill").font(.system(size: 15)).foregroundStyle(.green).frame(width: 20)
                    TextField("", text: $novo, prompt: Text("Adicionar site, ex.: netflix.com"))
                        .labelsHidden().textFieldStyle(.plain).onSubmit(adicionar)
                    Button("Adicionar", action: adicionar).disabled(novo.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if let atual = siteAtual, !sites.contains(atual) {
                    Button("Adicionar o site aberto agora: \(atual)") { sites.append(atual) }.buttonStyle(.link)
                }
                if !aviso.isEmpty { Text(aviso).font(.caption).foregroundStyle(.orange) }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
        }
    }

    private func adicionar() {
        let lista = MemoriaLeve.dominios(novo)
        guard !lista.isEmpty else { aviso = "Não reconheci um site. Escreva assim: netflix.com"; return }
        let novos = lista.filter { !sites.contains($0) }
        aviso = novos.isEmpty ? "Já está na lista." : ""
        sites.append(contentsOf: novos)
        novo = ""
    }
}

struct AbaAtalhos: View {
    private let itens: [(String, String, String)] = [
        ("sidebar.left", "Mostrar ou recolher a barra", HotKeys.toggleSidebar.label),
        ("command", "Command Panel", HotKeys.commandPanel.label),
        ("bookmark", "Salvar a aba atual", HotKeys.smartSave.label),
        ("link", "Copiar o link atual", HotKeys.smartCopy.label),
        ("square.stack", "Salvar todas as abas", HotKeys.saveAllTabs.label),
        ("memorychip", "Painel Memória Leve", HotKeys.memoriaPainel.label),
        ("moon.zzz", "Suspender a aba agora", HotKeys.suspenderAgora.label),
        ("pin", "Abrir item fixado (barra em foco)", "⌘1 … ⌘9"),
    ]
    var body: some View {
        Secao("Atalhos do teclado") {
            ForEach(itens.indices, id: \.self) { i in
                if i > 0 { Separador() }
                Linha(itens[i].0, itens[i].1, direita: {
                    Text(itens[i].2).font(.system(size: 13, weight: .medium)).padding(.horizontal, 10).padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.08)))
                })
            }
        }
    }
}

struct AbaPermissoes: View {
    @ObservedObject private var ml = MemoriaLeve.shared
    @ObservedObject private var modelo = AjustesModelo.shared
    @Local private var acesso = Acesso.permitido
    @Local private var automacao: Automacao.Estado = .naoPerguntada
    @Local private var js: BrowserBridge.EstadoJS?
    @Local private var ocupado = false

    private var navegador: Browser { BrowserBridge.preferred ?? .safari }
    private var nome: String { navegador.app?.localizedName ?? (navegador == .safari ? "Safari" : "navegador") }
    private var jsOk: Bool { js == .ok || (js == nil && ml.jsPermitido[navegador] == true) }
    private var liberadas: Int { [automacao == .permitida, acesso, jsOk].filter { $0 }.count }

    var body: some View {
        Secao("Permissões", rodape: "\(liberadas) de 3 liberadas. Tudo fica só neste Mac.") {
            Linha("safari", "Controlar o \(nome)", "Espelha, troca, fecha e salva as abas.", direita: {
                if automacao == .permitida { Selo(ok: true, texto: "Liberada") } else {
                    Button(automacao == .negada ? "Abrir Ajustes" : "Permitir") {
                        if automacao == .negada { Acesso.abrirAjustes("Privacy_Automation") } else { Task { await pedirAutomacao() } }
                    }.disabled(ocupado)
                }
            }, baixo: {
                if automacao == .negada { aviso("Em Automação, ligue o \(nome) dentro da Beira.") }
                if automacao == .navegadorFechado { aviso("Abra o \(nome) para liberar.") }
            })
            Separador()
            Linha("accessibility", "Acessibilidade", "Mede as abas do Safari para a barrinha ficar na medida certa.", direita: {
                if acesso { Selo(ok: true, texto: "Liberada") } else {
                    Button("Permitir") { Acesso.pedir(); Acesso.abrirAjustes("Privacy_Accessibility") }
                }
            }, baixo: {
                if !acesso { aviso("Se a Beira já aparece ligada lá, desligue e ligue de novo.") }
            })
            Separador()
            Linha("curlybraces", "JavaScript dos Eventos Apple", "Para a Memória Leve economizar dentro das páginas.", direita: {
                if jsOk { Selo(ok: true, texto: "Liberado") } else {
                    Button("Testar") { Task { await testarJS() } }.disabled(ocupado)
                }
            }, baixo: {
                if !jsOk {
                    Text(navegador.isSafari
                         ? "1. Safari › Ajustes › Avançado: marque “Mostrar recursos para desenvolvedores web”.\n2. Ajustes › Desenvolvedor: marque “Permitir JavaScript dos Eventos Apple”.\n3. Abra um site e clique em Testar."
                         : "No menu Visualizar › Desenvolvedor, marque “Permitir JavaScript dos Eventos Apple”. Depois clique em Testar.")
                        .font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 4)
                    switch js {
                    case .desligado: aviso("Ainda está desligado no \(nome).")
                    case .semSite: aviso("Abra um site no \(nome) e teste de novo.")
                    case .semAutomacao: aviso("Libere primeiro o controle do \(nome).")
                    default: EmptyView()
                    }
                }
            })
        }
        .onAppear { atualizar(); iniciarSePedido() }
        .onChange(of: modelo.pedirTudo) { iniciarSePedido() }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in atualizar() }
        if liberadas < 3 {
            Button("Pedir todas as que faltam") { Task { await pedirTudo() } }.controlSize(.large).disabled(ocupado)
        }
    }

    private func aviso(_ t: String) -> some View { Text(t).font(.caption).foregroundStyle(.orange) }

    private func atualizar() {
        guard !BrowserBridge.snapshotMode else { return }
        if acesso != Acesso.permitido { acesso = Acesso.permitido; SidebarController.shared.relayout() }
        guard !ocupado else { return }
        let b = navegador
        Task {
            let e = await Task.detached { Automacao.estado(b, perguntar: false) }.value
            if e != automacao { automacao = e }
        }
    }

    private func iniciarSePedido() {
        guard modelo.pedirTudo else { return }
        modelo.pedirTudo = false
        Task { await pedirTudo() }
    }

    /// Uma de cada vez, para os avisos do Mac não se empilharem.
    private func pedirTudo() async {
        guard !ocupado else { return }
        await pedirAutomacao()
        if automacao == .permitida { await testarJS() }
        if !Acesso.permitido { Acesso.pedir() }
    }

    private func pedirAutomacao() async {
        ocupado = true; defer { ocupado = false }
        let b = navegador
        if !b.isRunning, let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: b.rawValue) {
            let c = NSWorkspace.OpenConfiguration(); c.activates = false
            _ = try? await NSWorkspace.shared.openApplication(at: u, configuration: c)
        }
        automacao = await Task.detached { Automacao.estado(b, perguntar: true) }.value
    }

    private func testarJS() async {
        ocupado = true; defer { ocupado = false }
        let b = navegador
        let r = await BrowserBridge.testarJS(b)
        js = r
        if r == .ok { ml.jsPermitido[b] = true } else if r == .desligado { ml.jsPermitido[b] = false }
    }
}
