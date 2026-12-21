import AppKit
import Combine
import SwiftUI

@main
enum BeiraMain {
    static func main() {
        if !CommandLine.arguments.contains("--snapshot") { Idioma.alinharSistema() }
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
    private var trocaDeIdioma: AnyCancellable?

    private var ligado = false

    func applicationDidFinishLaunching(_ note: Notification) {
        BrowserBridge.startWatching()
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
            else if !abertoNoLogin { SettingsWindow.shared.show() }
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
        statusItem.button?.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: Idioma.app)
        statusItem.menu = buildMenu()
        mostrarIcone()
        trocaDeIdioma = AppState.shared.$idioma.dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.statusItem.menu = self?.buildMenu() }
        }

    }

    /// Escondido, os ajustes abrem pela engrenagem da barra ou abrindo o app de novo.
    func mostrarIcone() { statusItem?.isVisible = Prefs.iconeMenu }

    func applicationWillTerminate(_ note: Notification) { if ligado { Store.shared.saveNow() } }

    /// Links abertos pelo esquema safari-sidebar://save?url=…&title=…
    func application(_ app: NSApplication, open urls: [URL]) {
        for u in urls where u.scheme == "safari-sidebar" {
            let items = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems ?? []
            if let link = items.first(where: { $0.name == "url" })?.value {
                Store.shared.save(title: items.first(where: { $0.name == "title" })?.value ?? link, url: link)
                AppState.shared.show(T("Salvo em %1", Store.shared.active.name))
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
        add(T("Mostrar barra lateral"), "b") { SidebarController.shared.show(focus: true) }
        add(T("Command Panel"), "k") { CommandPanelController.shared.show() }
        m.addItem(.separator())
        add(T("Salvar a aba atual"), "s") { AppState.shared.smartSave() }
        add(T("Copiar o link atual"), "c", [.command, .option, .shift]) { AppState.shared.smartCopy() }
        add(T("Salvar todas as abas"), "t") { AppState.shared.saveAllTabs() }
        m.addItem(.separator())
        add(T("Importar backup…")) { AppState.shared.importBackup() }
        add(T("Exportar biblioteca…")) { AppState.shared.exportLibrary() }
        add(T("Ajustes…"), ",", [.command]) { SettingsWindow.shared.show() }
        m.addItem(.separator())
        add(T("Sair"), "q", [.command]) { NSApp.terminate(nil) }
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
