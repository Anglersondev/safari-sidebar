import AppKit
import Combine
import SwiftUI

@main
enum BeiraMain {
    static func main() {
        if CommandLine.arguments.contains(Acesso.registrar) { Acesso.consultarUmaVez(); return }
        if CommandLine.arguments.count == 2, CommandLine.arguments[1] == Sugestoes.comando { Sugestoes.sozinho(); return }
        if CommandLine.arguments.count == 5, CommandLine.arguments[1] == BuscaDeIcone.comando { BuscaDeIcone.sozinho(Array(CommandLine.arguments[2...])); return }
        if !CommandLine.arguments.contains("--snapshot") { Idioma.alinharSistema() }
        let app = NSApplication.shared
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), CommandLine.arguments.count > i + 1 {
            MainActor.assumeIsolated {
                if CommandLine.arguments.contains("--conferir") { Snapshot.conferir(to: CommandLine.arguments[i + 1]) }
                else if CommandLine.arguments.contains("--vitrine") { Snapshot.vitrine(to: CommandLine.arguments[i + 1]) } else { Snapshot.run(to: CommandLine.arguments[i + 1]) }
            }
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
    private var trocaDeIdioma: AnyCancellable?
    private var visibilidadeDasFechadas: AnyCancellable?

    private var ligado = false

    func applicationDidFinishLaunching(_ note: Notification) {
        Rascunho.shared.recuperar()
        BrowserBridge.startWatching()
        montarMenus()
        trocaDeIdioma = AppState.shared.$idioma.dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.montarMenus() }
        }
        visibilidadeDasFechadas = NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification, object: UserDefaults.standard)
            .map { _ in Prefs.mostrarFechadas }.prepend(Prefs.mostrarFechadas).removeDuplicates().dropFirst()
            .receive(on: RunLoop.main).sink { [weak self] _ in
                MainActor.assumeIsolated { self?.montarMenus() }
            }
        // Aberto do instalador: só mostra a janela de instalar, sem ligar a barra.
        if Instalador.precisa { return Assistente.shared.mostrar(.instalar) }
        // Primeira vez (ou vindo do instalador): a barra só liga depois do primeiro passo,
        // para o aviso do Mac não aparecer antes da explicação.
        if CommandLine.arguments.contains("--configurar") || !UserDefaults.standard.bool(forKey: "configurado") {
            Assistente.shared.aoLiberarNavegador = { [weak self] in self?.ligar() }
            Assistente.shared.mostrar(.navegador)
        } else {
            ligar()
            // Aberto pela pessoa: sempre aparece uma janela. A barrinha imita a do Safari e, sozinha,
            // parece que nada abriu. Ao ligar o Mac, abre quieto.
            if CommandLine.arguments.contains("--atualizado") { Assistente.shared.mostrar(.pronto) }
            else if !abertoNoLogin && !CommandLine.arguments.contains("--background") { SettingsWindow.shared.show() }
        }
    }

    /// Dois cliques no app já aberto (Finder, Launchpad, Spotlight).
    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if Assistente.shared.aberto { Assistente.shared.trazer() } else { SettingsWindow.shared.show() }
        return false
    }

    private var abertoNoLogin: Bool {
        if let e = NSAppleEventManager.shared().currentAppleEvent, e.eventID == AEEventID(kAEOpenApplication),
           e.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem) { return true }
        // Reaberto pelo macOS junto com a sessão: o Dock acabou de nascer.
        let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.launchDate
        return dock.map { Date().timeIntervalSince($0) < 60 } ?? false
    }

    private func ligar() {
        guard !ligado else { return }
        ligado = true
        Store.shared.dailyBackup()
        SidebarController.shared.setUp()
        MemoriaLeve.shared.start()
        AppState.shared.ajustarAtalhos()
        Nuvem.shared.comecar()
        Visuais.shared.comecar()
        Novidade.shared.comecar()

        let hk = HotKeys.shared
        hk.register(.barra) { SidebarController.shared.toggle() }
        hk.register(.busca) { CommandPanelController.shared.toggle() }
        hk.register(.salvar) { AppState.shared.smartSave() }
        hk.register(.copiar) { AppState.shared.smartCopy() }
        hk.register(.salvarTodas) { AppState.shared.saveAllTabs() }
        hk.register(.reabrir) { AppState.shared.reabrirFechada() }
        // Mesmos atalhos do script: ⌃⌥R abre o painel, ⌃⌥S suspende a aba agora.
        hk.register(.memoria) { MemoriaPanelController.shared.toggle() }
        hk.register(.suspender) { MemoriaLeve.shared.suspenderAgora() }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: Idioma.app)
        mostrarIcone()
        montarMenus()
    }

    /// O do topo da tela e o do ícone da barra de menus.
    func montarMenus() {
        NSApp.mainMenu = MenuPrincipal.montar(arquivo: ligado ? { [weak self] in self?.acoes(em: $0) } : nil)
        statusItem?.menu = buildMenu()
    }

    /// Escondido, os ajustes abrem pela engrenagem da barra ou abrindo o app de novo.
    func mostrarIcone() { statusItem?.isVisible = Prefs.iconeMenu }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard ligado, !Store.shared.saveNow() else { return .terminateNow }
        let aviso = NSAlert()
        aviso.messageText = T("Não foi possível salvar")
        aviso.informativeText = Store.shared.erroAoSalvar ?? ""
        aviso.addButton(withTitle: T("Cancelar"))
        aviso.addButton(withTitle: T("Exportar…"))
        aviso.addButton(withTitle: T("Sair")).hasDestructiveAction = true
        switch aviso.runModal() {
        case .alertThirdButtonReturn: return .terminateNow
        case .alertSecondButtonReturn: AppState.shared.exportLibrary(); return .terminateCancel
        default: return .terminateCancel
        }
    }

    func applicationWillTerminate(_ note: Notification) { if ligado { Store.shared.saveNow(); AppState.shared.lembrarAbas() } }

    /// Links abertos pelo esquema safari-sidebar://save?url=…&title=…
    func application(_ app: NSApplication, open urls: [URL]) {
        for u in urls where u.scheme == "safari-sidebar" {
            let items = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems ?? []
            if let link = items.first(where: { $0.name == "url" })?.value {
                let titulo = items.first(where: { $0.name == "title" })?.value ?? link
                if Prefs.espacoVisivel {
                    Store.shared.save(title: titulo, url: link)
                    AppState.shared.show(T("Salvo em %1", Store.shared.active.name))
                } else if Store.shared.favoritar(title: titulo, url: link) != nil {
                    AppState.shared.show(T("Salvo em %1", T("Favoritos")))
                }
            }
        }
    }

    private func acoes(em m: NSMenu) {
        func add(_ title: String, _ atalho: Atalho? = nil, _ action: @escaping () -> Void) {
            let t = atalho?.combo.noMenu
            let item = ClosureMenuItem(title: title, keyEquivalent: t?.tecla ?? "", action: action)
            item.keyEquivalentModifierMask = t?.mods ?? []
            m.addItem(item)
        }
        add(T("Mostrar barra lateral"), .barra) { SidebarController.shared.show(focus: true) }
        add(T("Buscar abas e sites"), .busca) { CommandPanelController.shared.show() }
        m.addItem(.separator())
        add(T("Salvar a aba atual"), .salvar) { AppState.shared.smartSave() }
        add(T("Copiar o link atual"), .copiar) { AppState.shared.smartCopy() }
        add(T("Salvar todas as abas"), .salvarTodas) { AppState.shared.saveAllTabs() }
        if Prefs.mostrarFechadas { add(T("Reabrir aba fechada"), .reabrir) { AppState.shared.reabrirFechada() } }
        m.addItem(.separator())
        add(T("Importar cópia de segurança…")) { AppState.shared.importBackup() }
        add(T("Exportar biblioteca…")) { AppState.shared.exportLibrary() }
    }

    private func buildMenu() -> NSMenu {
        let m = NSMenu()
        acoes(em: m)
        let ajustes = ClosureMenuItem(title: T("Ajustes…"), keyEquivalent: ",") { SettingsWindow.shared.show() }
        let sair = ClosureMenuItem(title: T("Sair"), keyEquivalent: "q") { NSApp.terminate(nil) }
        [ajustes, .separator(), sair].forEach(m.addItem)
        return m
    }
}
