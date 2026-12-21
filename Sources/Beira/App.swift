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
            SettingsWindow.shared.configurar()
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
