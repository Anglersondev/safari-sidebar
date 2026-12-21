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
