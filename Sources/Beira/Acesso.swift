import AppKit
import ApplicationServices

/// Permissão de Acessibilidade, a mesma que o app original pede. Com ela a Beira lê a janela
/// do navegador por dentro: onde a página começa, a largura real das abas verticais do Safari
/// e a altura da barra de ferramentas. Sem ela, usa as medidas dos Ajustes.
enum Acesso {
    static var permitido: Bool { AXIsProcessTrusted() }

    /// Mostra o pedido do sistema e abre Ajustes do Sistema › Privacidade › Acessibilidade.
    @MainActor static func pedir() {
        let chave = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        if AXIsProcessTrustedWithOptions([chave: true] as CFDictionary) { return }
        abrirAjustes("Privacy_Accessibility")
    }

    @MainActor static func abrirAjustes(_ painel: String) {
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(painel)") {
            NSWorkspace.shared.open(u)
        }
    }

    /// Medidas da janela da frente: largura da faixa à esquerda da página (abas verticais)
    /// e altura da barra de ferramentas acima dela. Coordenadas da tela, origem no topo.
    struct Medida: Equatable {
        var janela: CGRect
        var faixa: CGFloat
        var barra: CGFloat
    }

    /// Lê a janela em foco do app. Não desce dentro da página (só até achar a área web),
    /// com limite de elementos e de tempo para nunca travar.
    static func medir(pid: pid_t) -> Medida? {
        guard permitido else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)
        guard let janela = elemento(app, kAXFocusedWindowAttribute) ?? elemento(app, kAXMainWindowAttribute),
              let jf = quadro(janela), jf.width > 300 else { return nil }

        var fila: [AXUIElement] = [janela]
        var melhor: CGRect?
        var vistos = 0
        while !fila.isEmpty, vistos < 900 {
            let e = fila.removeFirst()
            vistos += 1
            let papel = texto(e, kAXRoleAttribute)
            if papel == "AXWebArea" {
                // A área com rolagem que contém a página é o que se vê dela.
                var f = quadro(e)
                if let pai = elemento(e, kAXParentAttribute), texto(pai, kAXRoleAttribute) == "AXScrollArea", let pf = quadro(pai) { f = pf }
                if let f, f.width > 200, f.height > 200, f.width * f.height > (melhor.map { $0.width * $0.height } ?? 0) {
                    melhor = f.intersection(jf)
                }
                continue
            }
            var filhos: CFTypeRef?
            if AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &filhos) == .success,
               let lista = filhos as? [AXUIElement] {
                fila.append(contentsOf: lista.prefix(400))
            }
        }
        guard let pagina = melhor, !pagina.isNull else { return nil }
        return Medida(janela: jf, faixa: max(0, pagina.minX - jf.minX), barra: max(0, pagina.minY - jf.minY))
    }

    private static func elemento(_ e: AXUIElement, _ atributo: String) -> AXUIElement? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, atributo as CFString, &v) == .success, let v,
              CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    private static func texto(_ e: AXUIElement, _ atributo: String) -> String? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, atributo as CFString, &v) == .success else { return nil }
        return v as? String
    }

    private static func quadro(_ e: AXUIElement) -> CGRect? {
        var p: CFTypeRef?, s: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, kAXPositionAttribute as CFString, &p) == .success,
              AXUIElementCopyAttributeValue(e, kAXSizeAttribute as CFString, &s) == .success,
              let p, let s, CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var ponto = CGPoint.zero, tamanho = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &ponto), AXValueGetValue(s as! AXValue, .cgSize, &tamanho) else { return nil }
        return CGRect(origin: ponto, size: tamanho)
    }
}
