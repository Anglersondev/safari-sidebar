import AppKit
import ApplicationServices

/// Permissão para ler a janela do navegador por dentro: onde a página começa, a largura real das
/// abas verticais do Safari e a altura da barra de ferramentas. Sem ela, usa as medidas dos Ajustes.
/// O nome nos Ajustes do Sistema depende do macOS (ver `nomeNoMac`). A partir do 27.3 ela é dada app
/// por app, e o app pede só o navegador, nunca o Mac inteiro.
enum Acesso {
    static var porApp: Bool { if #available(macOS 27.3, *) { true } else { false } }
    static var nomeNoMac: String {
        if #available(macOS 27.3, *) { return "protecao" }
        if #available(macOS 27, *) { return "dispositivo" }
        return "acessibilidade"
    }

    static func permitido(_ b: Browser) -> Bool { consultar(b, perguntar: false) }

    private static func consultar(_ b: Browser, perguntar: Bool) -> Bool {
        var o: [String: Any] = ["AXTrustedCheckOptionPrompt": perguntar]
        if #available(macOS 27.3, *) { o[kAXTrustedCheckOptionTargetBundleIdentifier as String] = b.rawValue }
        return AXIsProcessTrustedWithOptions(o as CFDictionary)
    }

    /// Leva a pessoa até onde se libera. Do 27.3 em diante o Mac não mostra aviso nenhum para apps sem uma
    /// autorização especial da Apple (registro: `phase=notEntitled`): a permissão só se dá nos Ajustes do Mac.
    @MainActor static func pedir(_ b: Browser) {
        guard porApp else { _ = consultar(b, perguntar: true); return }
        aparecerNosRecentes()
        abrirAjustes("Privacy_Accessibility")
    }

    static let registrar = "--registrar-acesso"
    /// O botão + dos Ajustes lista quem consultou a permissão nos últimos minutos, mas o Mac só anota a
    /// primeira consulta de cada processo. Uma cópia rápida do app, sem janela, anota de novo.
    private static func aparecerNosRecentes() {
        guard let u = Bundle.main.executableURL else { return }
        let p = Process()
        p.executableURL = u; p.arguments = [registrar]
        try? p.run()
    }
    static func consultarUmaVez() { _ = permitido(.safari) }

    /// Abre a janela de ajustes do navegador pelo item de menu ⌘, (usa a mesma permissão).
    @discardableResult static func abrirPreferencias(pid: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        guard let barra = elemento(app, kAXMenuBarAttribute), let menus = filhos(barra), menus.count > 1,
              let menu = filhos(menus[1])?.first else { return false }   // 0 é o menu da maçã
        for item in filhos(menu) ?? [] where texto(item, kAXMenuItemCmdCharAttribute) == "," {
            return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
        }
        return false
    }

    /// Aciona o item de menu com esse atalho (só ⌘), em qualquer idioma. Apagado no menu, não há o que fazer: conta como feito.
    static func escolherNoMenu(pid: pid_t, atalho: String, aceitarDesativado: Bool = true) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        guard let barra = elemento(app, kAXMenuBarAttribute), let menus = filhos(barra) else { return false }
        for m in menus.dropFirst(2) {
            for item in filhos(m)?.first.flatMap(filhos) ?? [] where texto(item, kAXMenuItemCmdCharAttribute)?.uppercased() == atalho.uppercased() && numero(item, kAXMenuItemCmdModifiersAttribute) == 0 {
                if numero(item, kAXEnabledAttribute) == 0 { return aceitarDesativado }
                return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
            }
        }
        return false
    }

    private static func numero(_ e: AXUIElement, _ atributo: String) -> Int? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, atributo as CFString, &v) == .success ? (v as? NSNumber)?.intValue : nil
    }

    @MainActor static func abrirAjustes(_ painel: String) {
        if let u = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(painel)") {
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
            if let lista = filhos(e) { fila.append(contentsOf: lista.prefix(400)) }
        }
        guard let pagina = melhor, !pagina.isNull else { return nil }
        // A janela mexeu no meio da medida: os números não combinam entre si, fica valendo a medida anterior.
        guard quadro(janela) == jf else { return nil }
        return Medida(janela: jf, faixa: max(0, pagina.minX - jf.minX), barra: max(0, pagina.minY - jf.minY))
    }

    private static func filhos(_ e: AXUIElement) -> [AXUIElement]? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &v) == .success ? v as? [AXUIElement] : nil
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
