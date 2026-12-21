import AppKit
import SwiftUI

@main
enum BeiraMain {
    static func main() {
        let app = NSApplication.shared
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), CommandLine.arguments.count > i + 1 {
            MainActor.assumeIsolated { Snapshot.run(to: CommandLine.arguments[i + 1]) }
            return
        }
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ note: Notification) {
        BrowserBridge.startWatching()
        Store.shared.dailyBackup()
        SidebarController.shared.setUp()
        MemoriaLeve.shared.start()
        // Primeira vez (ou vindo do instalador): a configuração inicial com todas as permissões.
        if CommandLine.arguments.contains("--configurar") || !UserDefaults.standard.bool(forKey: "configurado") {
            ConfiguracaoWindow.shared.show()
        }

        let hk = HotKeys.shared
        hk.register(HotKeys.toggleSidebar) { SidebarController.shared.toggle() }
        hk.register(HotKeys.commandPanel) { CommandPanelController.shared.toggle() }
        hk.register(HotKeys.smartSave) { AppState.shared.smartSave() }
        hk.register(HotKeys.smartCopy) { AppState.shared.smartCopy() }
        hk.register(HotKeys.saveAllTabs) { AppState.shared.saveAllTabs() }
        // Mesmos atalhos do script: ⌃⌥R abre o painel, ⌃⌥S suspende a aba agora.
        hk.register(HotKeys.memoriaPainel) { MemoriaPanelController.shared.toggle() }
        hk.register(HotKeys.suspenderAgora) { MemoriaLeve.shared.suspenderAgora() }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: "Beira")
        statusItem.menu = buildMenu()

        if !UserDefaults.standard.bool(forKey: "welcomed") {
            UserDefaults.standard.set(true, forKey: "welcomed")
            AppState.shared.show("A Beira aparece ao lado do seu navegador. \(HotKeys.toggleSidebar.label) mostra e esconde.")
        }
    }

    func applicationWillTerminate(_ note: Notification) { Store.shared.saveNow() }

    /// Links abertos pelo esquema beira://save?url=…&title=…
    func application(_ app: NSApplication, open urls: [URL]) {
        for u in urls where u.scheme == "beira" {
            let items = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems ?? []
            if let link = items.first(where: { $0.name == "url" })?.value {
                Store.shared.save(title: items.first(where: { $0.name == "title" })?.value ?? link, url: link)
                AppState.shared.show("Salvo em \(Store.shared.active.name)")
            }
        }
    }

    private func buildMenu() -> NSMenu {
        let m = NSMenu()
        func add(_ title: String, _ key: String = "", _ mods: NSEvent.ModifierFlags = [.command, .option], _ action: @escaping () -> Void) {
            let item = ClosureMenuItem(title: title, keyEquivalent: key, action: action)
            item.keyEquivalentModifierMask = mods
            m.addItem(item)
        }
        add("Mostrar barra lateral", "b") { SidebarController.shared.show(focus: true) }
        add("Command Panel", "k") { CommandPanelController.shared.show() }
        m.addItem(.separator())
        add("Salvar a aba atual", "s") { AppState.shared.smartSave() }
        add("Copiar link da aba atual", "c", [.command, .option, .shift]) { AppState.shared.smartCopy() }
        add("Salvar todas as abas", "t") { AppState.shared.saveAllTabs() }
        m.addItem(.separator())
        add("Importar backup…") { AppState.shared.importBackup() }
        add("Exportar biblioteca…") { AppState.shared.exportLibrary() }
        add("Ajustes…", ",", [.command]) { SettingsWindow.shared.show() }
        m.addItem(.separator())
        add("Sair", "q", [.command]) { NSApp.terminate(nil) }
        return m
    }
}

final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void
    init(title: String, keyEquivalent: String, action: @escaping () -> Void) {
        handler = action
        super.init(title: title, action: #selector(fire), keyEquivalent: keyEquivalent)
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func fire() { handler() }
}

// MARK: - Ajustes

@MainActor
final class SettingsWindow {
    static let shared = SettingsWindow()
    private var window: NSWindow?

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 620),
                             styleMask: [.titled, .closable], backing: .buffered, defer: true)
            w.title = "Ajustes da Beira"
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: SettingsView().environmentObject(AppState.shared))
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @EnvironmentObject var state: AppState
    @AppStorage("side") private var side: SidebarSide = .left
    @AppStorage("trigger") private var trigger: TriggerMode = .edge
    @AppStorage("width") private var width: Double = 248
    @AppStorage("liveTabs") private var liveTabs = true
    @AppStorage("placement") private var placement: Placement = .attached
    @AppStorage("makeRoom") private var makeRoom = true
    @AppStorage("cobrirAbas") private var cobrirAbas = true
    @AppStorage("larguraAbas") private var larguraAbas = 54.0
    @AppStorage("autoEsconder") private var autoEsconder = true
    @AppStorage("fixaOculta") private var fixaOculta = false
    @AppStorage("mostrarEmTelaCheia") private var mostrarEmTelaCheia = false
    @Local private var acesso = Acesso.permitido

    var body: some View {
        Form {
            Section("Barra lateral") {
                Picker("Posição", selection: $placement) {
                    Text("Grudada no navegador").tag(Placement.attached)
                    Text("Na borda da tela").tag(Placement.screenEdge)
                }
                Picker("Lado", selection: $side) {
                    Text("Esquerda").tag(SidebarSide.left); Text("Direita").tag(SidebarSide.right)
                }.pickerStyle(.segmented)
                if placement == .attached {
                    Picker("Barra lateral", selection: Binding(
                        get: { Prefs.modoBarra },
                        set: { Prefs.modoBarra = $0; autoEsconder = Prefs.autoEsconder; fixaOculta = Prefs.fixaOculta })) {
                        ForEach(ModoBarra.allCases) { Text($0.nome).tag($0) }
                    }
                    Text("Recolhida, ela fica igual à faixa de abas do Safari. Fixa recolhida só abre pelo botão de baixo ou por \(HotKeys.toggleSidebar.label).")
                        .font(.caption).foregroundStyle(.secondary)
                    if !autoEsconder {
                        Toggle("Abrir espaço empurrando a janela do navegador", isOn: $makeRoom)
                    }
                    if side == .left {
                        Toggle("Tampar as abas verticais do Safari", isOn: $cobrirAbas)
                        if cobrirAbas && !acesso {
                            Slider(value: $larguraAbas, in: 30...380, step: 2) { Text("Largura das abas do Safari") }
                        } else if cobrirAbas {
                            Text("Medida automática pela Acessibilidade: acompanha a largura e o layout das abas do Safari.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Picker("Quando mostrar", selection: $trigger) {
                        Text("Ao encostar o mouse na borda").tag(TriggerMode.edge)
                        Text("Só pelo atalho").tag(TriggerMode.shortcut)
                        Text("Sempre visível").tag(TriggerMode.always)
                    }
                }
                Toggle("Aparecer com o navegador em tela cheia (some só no vídeo)", isOn: $mostrarEmTelaCheia)
                Slider(value: $width, in: 220...380, step: 4) { Text("Largura") }
                Toggle("Mostrar abas abertas dos navegadores", isOn: Binding(get: { liveTabs }, set: { state.setLiveTabs($0) }))
            }
            AparenciaSettings()
            MemoriaSettings()
            Section("Atalhos globais") {
                LabeledContent("Mostrar / ocultar barra", value: HotKeys.toggleSidebar.label)
                LabeledContent("Command Panel", value: HotKeys.commandPanel.label)
                LabeledContent("Salvar aba atual (Smart Save)", value: HotKeys.smartSave.label)
                LabeledContent("Copiar link atual (Smart Copy)", value: HotKeys.smartCopy.label)
                LabeledContent("Salvar todas as abas", value: HotKeys.saveAllTabs.label)
                LabeledContent("Painel Memória Leve", value: HotKeys.memoriaPainel.label)
                LabeledContent("Suspender a aba agora", value: HotKeys.suspenderAgora.label)
                LabeledContent("Abrir item fixado (barra em foco)", value: "⌘1 … ⌘9")
            }
            Section("Permissões") {
                LabeledContent("Acessibilidade") {
                    if acesso {
                        Label("Permitida", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Button("Permitir…") { Acesso.pedir(); Acesso.abrirAjustes("Privacy_Accessibility") }
                    }
                }
                LabeledContent("Controle do navegador") {
                    Button("Abrir Automação…") { Acesso.abrirAjustes("Privacy_Automation") }
                }
                Button("Abrir a configuração inicial…") { ConfiguracaoWindow.shared.show() }
                Text("A Acessibilidade deixa a Beira ler a janela do Safari por dentro: tampa as abas verticais na medida certa, acompanha quando você muda a largura ou o layout delas e nunca tampa a página. Se a Beira já aparece ligada lá e continua pedindo, desligue e ligue de novo.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Sistema") {
                Toggle("Abrir ao iniciar sessão", isOn: Binding(get: { state.launchAtLogin }, set: { state.launchAtLogin = $0 }))
                HStack {
                    Button("Mostrar dados no Finder") { NSWorkspace.shared.activateFileViewerSelecting([Store.shared.directory]) }
                    Spacer()
                    Text("Sem telemetria. Tudo fica neste Mac.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 700)
        .onChange(of: side) { SidebarController.shared.relayout() }
        .onChange(of: width) { SidebarController.shared.relayout() }
        .onChange(of: cobrirAbas) { SidebarController.shared.relayout() }
        .onChange(of: autoEsconder) { SidebarController.shared.hide(); SidebarController.shared.relayout() }
        .onChange(of: fixaOculta) { SidebarController.shared.relayout() }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            if acesso != Acesso.permitido { acesso = Acesso.permitido; SidebarController.shared.relayout() }
        }
        .onChange(of: larguraAbas) { SidebarController.shared.relayout() }
        .onChange(of: trigger) { _, v in
            if v == .always { SidebarController.shared.show() } else { SidebarController.shared.hide() }
        }
        .onChange(of: placement) { SidebarController.shared.hide(); SidebarController.shared.relayout() }
    }
}

struct MemoriaSettings: View {
    @ObservedObject var ml = MemoriaLeve.shared

    var body: some View {
        Group {
            Section("Memória Leve") {
                Toggle("Economizar memória em todo site, sem suspender", isOn: $ml.config.limpeza)
                if ml.config.limpeza {
                    Picker("Força da economia", selection: $ml.config.nivelPadrao) {
                        Text("Baixo").tag(0); Text("Médio").tag(1); Text("Alto").tag(2)
                    }.pickerStyle(.segmented)
                    Text(MemoriaLeve.ajudaNivel[ml.config.nivelPadrao] + " Vale para as abas em segundo plano.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Picker("Suspender abas em segundo plano após", selection: $ml.config.padrao) {
                    Text("Nunca").tag(0)
                    ForEach(MemoriaLeve.tempos, id: \.self) { n in Text(n < 60 ? "\(n) s" : "\(n / 60) min").tag(n) }
                }
                Toggle("Não suspender com mídia tocando", isOn: $ml.config.protegerMidia)
                Toggle("Não suspender com formulário editado ou campo em uso", isOn: $ml.config.protegerEdicao)
                Text("Suspender fecha a aba no navegador (libera a memória de verdade) e a deixa na barra para reabrir na mesma posição. Ajustes por site: \(HotKeys.memoriaPainel.label).")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ListaDeSites(titulo: "Nunca mexer (exceções)",
                         dica: "Esses sites nunca são limpos nem suspensos. Bom para música, vídeo e chamadas.",
                         sites: $ml.config.excecoes)
            ListaDeSites(titulo: "Economia Alta sempre (sites pesados)",
                         dica: "Esses sites recebem a economia mais forte quando ficam em segundo plano.",
                         sites: $ml.config.intensivos)
        }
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
        Section {
            ForEach(sites, id: \.self) { s in
                HStack(spacing: 9) {
                    Favicon(url: "https://\(s)", size: 16).frame(width: 18)
                    Text(s)
                    Spacer()
                    Button { withAnimation(.easeOut(duration: 0.15)) { sites.removeAll { $0 == s } } } label: {
                        Image(systemName: "minus.circle.fill").font(.system(size: 15)).foregroundStyle(.red.opacity(0.85))
                    }
                    .buttonStyle(.plain).help("Remover \(s)")
                }
            }
            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill").font(.system(size: 15)).foregroundStyle(.green.opacity(0.85))
                TextField("", text: $novo, prompt: Text("Adicionar site, ex.: netflix.com"))
                    .labelsHidden().textFieldStyle(.plain).onSubmit(adicionar)
                Button("Adicionar", action: adicionar).disabled(novo.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if let atual = siteAtual, !sites.contains(atual) {
                Button("Adicionar o site aberto agora: \(atual)") { withAnimation(.easeOut(duration: 0.15)) { sites.append(atual) } }
                    .buttonStyle(.link)
            }
            if !aviso.isEmpty { Text(aviso).font(.caption).foregroundStyle(.orange) }
        } header: {
            Text(titulo)
        } footer: {
            Text(dica).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func adicionar() {
        let lista = MemoriaLeve.dominios(novo)
        guard !lista.isEmpty else { aviso = "Não reconheci um site. Escreva assim: netflix.com"; return }
        let novos = lista.filter { !sites.contains($0) }
        aviso = novos.isEmpty ? "Já está na lista." : ""
        withAnimation(.easeOut(duration: 0.15)) { sites.append(contentsOf: novos) }
        novo = ""
    }
}

struct AparenciaSettings: View {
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
        Section("Cores e aparência") {
            Picker("Fundo", selection: $fundo) {
                Text("Vidro").tag(Fundo.vidro)
                Text("Sólido").tag(Fundo.solido)
            }.pickerStyle(.segmented)
            Picker("Cor do fundo", selection: $corFundo) {
                ForEach(CoresProntas.fundo, id: \.hex) { Text($0.nome).tag($0.hex) }
                if !CoresProntas.fundo.contains(where: { $0.hex == corFundo }) { Text("Personalizada").tag(corFundo) }
            }
            ColorPicker("Escolher qualquer cor de fundo", selection: cor($corFundo, padrao: .windowBackgroundColor), supportsOpacity: false)
            if fundo == .vidro && !corFundo.isEmpty {
                Slider(value: $intensidade, in: 0.05...0.95) { Text("Intensidade sobre o vidro") }
            }
            ColorPicker("Cor do espaço “\(store.active.name)”", selection: Binding(
                get: { Color(hex: store.active.colorHex) },
                set: { store.setSpace(store.active.id, color: NSColor($0).hex) }), supportsOpacity: false)
            Picker("Destaque", selection: $destaque) {
                Text("Cor do espaço").tag("")
                ForEach(Theme.palette, id: \.hex) { Text($0.name).tag($0.hex) }
                if !destaque.isEmpty && !Theme.palette.contains(where: { $0.hex == destaque }) { Text("Personalizado").tag(destaque) }
            }
            ColorPicker("Escolher qualquer cor de destaque", selection: cor($destaque, padrao: .controlAccentColor), supportsOpacity: false)
            Button("Voltar às cores padrão") {
                fundo = .vidro; corFundo = ""; intensidade = 0.35; destaque = ""
            }
        }
        .onChange(of: fundo) { Aparencia.aplicarTodos() }
        .onChange(of: corFundo) { Aparencia.aplicarTodos() }
        .onChange(of: intensidade) { Aparencia.aplicarTodos() }
    }
}
