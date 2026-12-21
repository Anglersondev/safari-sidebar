import AppKit
import SwiftUI

/// Permissão de controlar o navegador (Automação), sem perguntar ou perguntando.
enum Automacao {
    enum Estado { case permitida, negada, naoPerguntada, navegadorFechado }

    /// Pode demorar (fica esperando a resposta do pedido): chame fora da thread principal.
    nonisolated static func estado(_ b: Browser, perguntar: Bool) -> Estado {
        let alvo = NSAppleEventDescriptor(bundleIdentifier: b.rawValue)
        guard let desc = alvo.aeDesc else { return .navegadorFechado }
        switch AEDeterminePermissionToAutomateTarget(desc, typeWildCard, typeWildCard, perguntar) {
        case noErr: return .permitida
        case OSStatus(errAEEventNotPermitted): return .negada
        case OSStatus(errAEEventWouldRequireUserConsent): return .naoPerguntada
        default: return .navegadorFechado
        }
    }
}

/// As três permissões num lugar só, para a configuração guiada e para os Ajustes.
@MainActor
final class Permissoes: ObservableObject {
    static let shared = Permissoes()
    @Published var automacao: Automacao.Estado = .naoPerguntada
    @Published var acesso = false
    @Published var js: BrowserBridge.EstadoJS?
    @Published var ocupado = false

    var navegador: Browser { BrowserBridge.preferred ?? .safari }
    var nome: String { navegador.app?.localizedName ?? (navegador == .safari ? "Safari" : T("Navegador")) }
    var jsOk: Bool { js == .ok || (js == nil && MemoriaLeve.shared.jsPermitido[navegador] == true) }
    var liberadas: Int { [automacao == .permitida, acesso, jsOk].filter { $0 }.count }

    /// Só consulta, nunca pergunta.
    func atualizar() async {
        guard !BrowserBridge.snapshotMode else { return }
        let b = navegador
        let a = Acesso.permitido(b)
        if a != acesso { acesso = a; SidebarController.shared.relayout() }
        guard !ocupado else { return }
        let e = await Task.detached { Automacao.estado(b, perguntar: false) }.value
        if e != automacao { automacao = e }
    }

    func pedirAutomacao() async {
        guard !ocupado else { return }
        ocupado = true; defer { ocupado = false }
        let b = navegador
        if !b.isRunning, let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: b.rawValue) {
            let c = NSWorkspace.OpenConfiguration(); c.activates = false
            _ = try? await NSWorkspace.shared.openApplication(at: u, configuration: c)
        }
        automacao = await Task.detached { Automacao.estado(b, perguntar: true) }.value
    }

    func testarJS() async {
        guard !ocupado, !BrowserBridge.snapshotMode else { return }
        ocupado = true; defer { ocupado = false }
        let b = navegador, r = await BrowserBridge.testarJS(b)
        if js != r { js = r }
        if r == .ok { MemoriaLeve.shared.jsPermitido[b] = true } else if r == .desligado { MemoriaLeve.shared.jsPermitido[b] = false }
    }
}
