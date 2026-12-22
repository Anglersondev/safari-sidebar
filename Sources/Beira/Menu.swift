import AppKit

/// Menu do topo da tela, igual ao de qualquer app do Mac. É ele que faz ⌘C, ⌘V, ⌘A e ⌘W funcionarem.
@MainActor
enum MenuPrincipal {
    /// `arquivo` preenche as ações do app; vazio enquanto a configuração guiada não terminou.
    static func montar(arquivo: ((NSMenu) -> Void)?) -> NSMenu {
        let barra = NSMenu()
        func menu(_ titulo: String, _ itens: (NSMenu) -> Void) {
            let i = NSMenuItem(title: titulo, action: nil, keyEquivalent: ""), m = NSMenu(title: titulo)
            itens(m); i.submenu = m; barra.addItem(i)
        }
        func sistema(_ m: NSMenu, _ titulo: String, _ acao: Selector, _ tecla: String = "", _ mods: NSEvent.ModifierFlags = .command) {
            m.addItem(withTitle: titulo, action: acao, keyEquivalent: tecla).keyEquivalentModifierMask = mods
        }
        /// Só com o app na frente: digitando na barra, ⌘Q e ⌘H são para o Safari.
        func daqui(_ m: NSMenu, _ titulo: String, _ tecla: String, _ mods: NSEvent.ModifierFlags = .command, _ acao: @escaping () -> Void) {
            let i = ClosureMenuItem(title: titulo, keyEquivalent: tecla, action: acao)
            i.keyEquivalentModifierMask = mods
            i.soNaFrente = true
            m.addItem(i)
        }
        menu(Idioma.app) { m in
            // Antes da configuração guiada terminar não há Ajustes: vale a janela comum do Mac.
            if arquivo != nil { daqui(m, T("Sobre o App {app}"), "") { SettingsWindow.shared.show(.sobre) } }
            else { sistema(m, T("Sobre o App {app}"), #selector(NSApplication.orderFrontStandardAboutPanel(_:))) }
            m.addItem(.separator())
            if arquivo != nil {
                daqui(m, T("Ajustes…"), ",") { SettingsWindow.shared.show() }
                m.addItem(.separator())
            }
            daqui(m, T("Ocultar {app}"), "h") { NSApp.hide(nil) }
            daqui(m, T("Ocultar Outros"), "h", [.command, .option]) { NSApp.hideOtherApplications(nil) }
            sistema(m, T("Mostrar Tudo"), #selector(NSApplication.unhideAllApplications(_:)))
            m.addItem(.separator())
            daqui(m, T("Encerrar {app}"), "q") { NSApp.terminate(nil) }
        }
        menu(T("Arquivo")) { m in
            if let arquivo { arquivo(m); m.addItem(.separator()) }
            sistema(m, T("Fechar"), #selector(NSWindow.performClose(_:)), "w")
        }
        menu(T("Editar")) { m in
            sistema(m, T("Desfazer"), Selector(("undo:")), "z")
            sistema(m, T("Refazer"), Selector(("redo:")), "z", [.command, .shift])
            m.addItem(.separator())
            sistema(m, T("Cortar"), #selector(NSText.cut(_:)), "x")
            sistema(m, T("Copiar"), #selector(NSText.copy(_:)), "c")
            sistema(m, T("Colar"), #selector(NSText.paste(_:)), "v")
            sistema(m, T("Selecionar Tudo"), #selector(NSText.selectAll(_:)), "a")
        }
        menu(T("Janela")) { m in
            sistema(m, T("Minimizar"), #selector(NSWindow.performMiniaturize(_:)), "m")
            sistema(m, T("Trazer Todas para a Frente"), #selector(NSApplication.arrangeInFront(_:)))
        }
        return barra
    }
}

final class ClosureMenuItem: NSMenuItem, NSMenuItemValidation {
    private let handler: () -> Void
    var soNaFrente = false
    init(title: String, keyEquivalent: String, action: @escaping () -> Void) {
        handler = action
        super.init(title: title, action: #selector(fire), keyEquivalent: keyEquivalent)
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func fire() { handler() }
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        // `NSApp.isActive` não serve: fica verdadeiro com o teclado na barra e o Safari na frente.
        !soNaFrente || NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier
    }
}
