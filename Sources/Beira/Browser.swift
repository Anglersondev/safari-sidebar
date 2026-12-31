import AppKit
import os

/// Navegadores suportados via Apple Events. Nunca abrimos um navegador só para ler abas:
/// os scripts rodam apenas nos que já estão em execução.
enum Browser: String, CaseIterable {
    case safari = "com.apple.Safari"
    case safariTP = "com.apple.SafariTechnologyPreview"
    case chrome = "com.google.Chrome"
    case brave = "com.brave.Browser"
    case edge = "com.microsoft.edgemac"
    case vivaldi = "com.vivaldi.Vivaldi"
    case arc = "company.thebrowser.Browser"

    var isSafari: Bool { self == .safari || self == .safariTP }
    /// Perguntar ao Mac quem está aberto é caro, e a barra confere várias vezes por segundo: a resposta vale um segundo.
    var app: NSRunningApplication? { abertos.withLockUnchecked { $0.ver(self).app } }
    var pid: pid_t? { abertos.withLockUnchecked { $0.ver(self).pid } }
    var isRunning: Bool { app != nil }
    var name: String { app?.localizedName ?? rawValue }
    var icon: NSImage? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: rawValue).map { NSWorkspace.shared.icon(forFile: $0.path) }
    }
    static var running: [Browser] { allCases.filter(\.isRunning) }
}

private struct Abertos {
    private var vistos: [Browser: (app: NSRunningApplication?, pid: pid_t?, em: TimeInterval)] = [:]
    mutating func ver(_ b: Browser) -> (app: NSRunningApplication?, pid: pid_t?, em: TimeInterval) {
        let agora = ProcessInfo.processInfo.systemUptime
        if let v = vistos[b], agora - v.em < 1 { return v }
        let a = NSRunningApplication.runningApplications(withBundleIdentifier: b.rawValue).first
        let v = (a, a?.processIdentifier, agora)
        vistos[b] = v
        return v
    }
}
private let abertos = OSAllocatedUnfairLock(uncheckedState: Abertos())

enum BrowserBridge {
    private static let queue = DispatchQueue(label: "beira.applescript", qos: .userInitiated)
    private static let US = "\u{1F}", RS = "\u{1E}"

    /// Último navegador que esteve em primeiro plano: é para ele que mandamos links e de onde vêm Smart Save/Copy.
    @MainActor static var lastBrowser: Browser?

    @MainActor static func startWatching() {
        if let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier { lastBrowser = Browser(rawValue: id) }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if let id = app?.bundleIdentifier, let b = Browser(rawValue: id) {
                MainActor.assumeIsolated { lastBrowser = b }
            }
            MainActor.assumeIsolated { AppState.shared.ajustarAtalhos() }
        }
    }

    @MainActor static var snapshotMode = false
    @MainActor static var preferred: Browser? {
        if let b = lastBrowser, b.isRunning || snapshotMode { return b }
        return Browser.running.first
    }

    // MARK: Scripts

    private static func run(_ source: String) -> String? {
        var err: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&err)
        if let err { NSLog("Beira AppleScript: \(err[NSAppleScript.errorMessage] ?? err) :: \(source.prefix(120))") }
        return result?.stringValue
    }

    /// Só para os outros navegadores: com o Safari a conversa é direta (Eventos.swift).
    private static func tabsScript(_ b: Browser) -> String {
        """
        tell application id "\(b.rawValue)"
          set out to ""
          set wi to 0
          repeat with w in windows
            set wi to wi + 1
            set ct to 0
            try
              set ct to active tab index of w
            end try
            set ti to 0
            repeat with t in tabs of w
              set ti to ti + 1
              set u to ""
              set n to ""
              try
                set u to URL of t
                set n to title of t
              end try
              set wid to ""
              set tid to ""
              try
                set wid to id of w
                set tid to id of t
              end try
              set out to out & wi & "\(US)" & ti & "\(US)" & (ti = ct) & "\(US)" & n & "\(US)" & u & "\(US)" & wid & "\(US)" & tid & "\(RS)"
            end repeat
          end repeat
          return out
        end tell
        """
    }

    static func parse(_ raw: String, browser: Browser) -> [LiveTab] {
        raw.components(separatedBy: RS).compactMap { row in
            let f = row.components(separatedBy: US)
            guard f.count == 5 || f.count == 7, let w = Int(f[0]), let i = Int(f[1]), !f[4].isEmpty, f[4] != "missing value" else { return nil }
            return LiveTab(browser: browser, window: w, index: i, title: f[3].isEmpty ? f[4] : f[3], url: f[4], active: f[2] == "true",
                           janelaID: f.count == 7 ? Int(f[5]) : nil, abaID: f.count == 7 ? Int(f[6]) : nil)
        }
    }

    /// Janelas de navegação do Safari, pelo número que o sistema dá a cada uma. Serve para não confundir
    /// com elas a lista de sugestões do endereço ou a janela de ajustes, que também são janelas dele.
    @MainActor private(set) static var janelas: Set<Int> = []
    @MainActor private(set) static var janelaDaFrente: Int?

    /// Só os números das janelas (leve), para quando aparece na frente uma que ainda não conhecemos.
    @MainActor static func lerJanelas(_ b: Browser) {
        guard b.isSafari, !snapshotMode else { return }
        queue.async {
            guard let n = Eventos.janelasDoSafari(b.rawValue).map({ Set($0) }) else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { janelas = n } }
        }
    }

    /// Lê as abas de todos os navegadores em execução.
    static func liveTabs(_ browsers: [Browser]) async -> [LiveTab] { await lerAbas(browsers).abas }

    /// `inteira` é falso quando um navegador não respondeu ou uma aba abriu ou fechou no meio da leitura.
    static func lerAbas(_ browsers: [Browser]) async -> (abas: [LiveTab], inteira: Bool) {
        await withCheckedContinuation { cont in
            queue.async {
                var all: [LiveTab] = [], inteira = true
                for b in browsers {
                    autoreleasepool {
                        if b.isSafari {
                            guard let l = Eventos.abasDoSafari(b.rawValue) else { inteira = false; return }
                            if !l.inteira { inteira = false }
                            all += l.abas.map { LiveTab(browser: b, window: $0.janela, index: $0.indice, title: $0.titulo, url: $0.url, active: $0.ativa, janelaID: l.janelas[$0.janela - 1]) }
                            let n = Set(l.janelas), frente = l.janelas.first
                            DispatchQueue.main.async { MainActor.assumeIsolated { if janelas != n { janelas = n }; janelaDaFrente = frente } }
                        } else if let raw = run(tabsScript(b)) { all += parse(raw, browser: b) } else { inteira = false }
                    }
                }
                cont.resume(returning: (all, inteira))
            }
        }
    }

    /// Quanta memória cada aba do Safari usa agora, da mais pesada para a mais leve. Só mede quando alguém pergunta.
    static func pesos() async -> [Peso] {
        if await snapshotMode { return await MainActor.run { AppState.shared.liveTabs.enumerated().map { Peso(aba: $1, bytes: Int64(897 - 131 * $0) << 20) } } }
        guard Browser.safari.app != nil else { return [] }
        return await withCheckedContinuation { cont in
            queue.async {
                let leitura = Eventos.abasDoSafari(Browser.safari.rawValue, processos: true)
                let abas = leitura?.abas ?? []
                cont.resume(returning: Peso.dividir(abas.map {
                    (LiveTab(browser: .safari, window: $0.janela, index: $0.indice, title: $0.titulo, url: $0.url, active: $0.ativa, janelaID: leitura?.janelas[$0.janela - 1]), $0.processo)
                }, medir: Peso.memoria))
            }
        }
    }

    /// Aba em foco do navegador (Smart Save / Smart Copy).
    static func currentTab(_ b: Browser) async -> (title: String, url: String)? {
        let script = "tell application id \"\(b.rawValue)\" to return (title of active tab of front window) & \"\(US)\" & (URL of active tab of front window)"
        return await withCheckedContinuation { cont in
            queue.async {
                if b.isSafari {
                    let t = Eventos.abaAtual(1), u = Eventos.url(b.rawValue, t)
                    return cont.resume(returning: u.isEmpty ? nil : (Eventos.texto(Eventos.ler(b.rawValue, Eventos.propriedade("pnam", de: t))), u))
                }
                guard let raw = run(script) else { return cont.resume(returning: nil) }
                let f = raw.components(separatedBy: US)
                cont.resume(returning: f.count == 2 && !f[1].isEmpty ? (f[0], f[1]) : nil)
            }
        }
    }

    static func focus(_ t: LiveTab) {
        if t.browser.isSafari {
            // As abas podem ter mudado de lugar desde a última leitura: confere antes de trocar.
            return queue.async {
                let app = t.browser.rawValue
                Eventos.mostrar(app, aba: Eventos.achar(app, aba: t.index, janela: t.window, url: t.url) ?? t.index, janela: t.window)
            }
        }
        let script = "tell application id \"\(t.browser.rawValue)\"\nset active tab index of window \(t.window) to \(t.index)\nset index of window \(t.window) to 1\nactivate\nend tell"
        queue.async { _ = run(script) }
    }

    // MARK: JavaScript nas abas (exige "Permitir JavaScript dos Eventos Apple" no navegador)

    static func asString(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    enum JSResult { case ok(String), moved, notAllowed }

    /// Executa JS numa aba específica, conferindo antes se a URL ainda é a mesma.
    static func runJS(_ b: Browser, window: Int, index: Int, url: String, js: String) async -> JSResult {
        if b.isSafari {
            return await noSafari(b) {
                let t = Eventos.aba(index, window)
                return Eventos.url(b.rawValue, t) == url ? t : nil
            } js: { js }
        }
        let tab = "tab \(index) of window \(window)"
        let exec = "execute t javascript \(asString(js))"
        let script = """
        tell application id "\(b.rawValue)"
          set t to \(tab)
          if (URL of t) is not \(asString(url)) then return "__beira_moved__"
          set r to \(exec)
          if r is missing value then return ""
          return r as text
        end tell
        """
        return await withCheckedContinuation { cont in
            queue.async {
                var err: NSDictionary?
                let out = NSAppleScript(source: script)?.executeAndReturnError(&err)
                if err != nil { return cont.resume(returning: .notAllowed) }
                let v = out?.stringValue ?? ""
                cont.resume(returning: v == "__beira_moved__" ? .moved : .ok(v))
            }
        }
    }

    private static func noSafari(_ b: Browser, _ aba: @escaping () -> Eventos.D?, js: @escaping () -> String) async -> JSResult {
        await withCheckedContinuation { cont in
            queue.async {
                autoreleasepool {
                    guard let t = aba() else { return cont.resume(returning: .moved) }
                    do { cont.resume(returning: .ok(try Eventos.javaScript(b.rawValue, js(), em: t))) } catch { cont.resume(returning: .notAllowed) }
                }
            }
        }
    }

    /// JS na aba da frente da janela da frente.
    static func runJSFront(_ b: Browser, js: String) async -> JSResult {
        if b.isSafari { return await noSafari(b) { Eventos.abaAtual(1) } js: { js } }
        let tab = "active tab of front window"
        let exec = "execute t javascript \(asString(js))"
        let script = "tell application id \"\(b.rawValue)\"\nset t to \(tab)\nset r to \(exec)\nif r is missing value then return \"\"\nreturn r as text\nend tell"
        return await withCheckedContinuation { cont in
            queue.async {
                var err: NSDictionary?
                let out = NSAppleScript(source: script)?.executeAndReturnError(&err)
                cont.resume(returning: err != nil ? .notAllowed : .ok(out?.stringValue ?? ""))
            }
        }
    }

    enum EstadoJS: Equatable { case ok, desligado, semSite, semAutomacao }

    private static func testarSafari(_ app: String) -> EstadoJS {
        do {
            let n = Eventos.lista(try Eventos.enviar(app, "core", "getd", Eventos.propriedade("ID  ", de: Eventos.todos("cwin")), limite: 5)).count
            // Uma janela com site: a da frente pode ser a de ajustes do próprio Safari.
            guard n > 0, let j = (1...n).first(where: { Eventos.url(app, Eventos.abaAtual($0)).hasPrefix("http") }) else { return .semSite }
            _ = try Eventos.javaScript(app, "1+1", em: Eventos.abaAtual(j))
            return .ok
        } catch let e as Eventos.Erro {
            if e.numero == -1743 { return .semAutomacao }
            return e.numero == 8 || e.mensagem.localizedCaseInsensitiveContains("javascript") ? .desligado : .semSite
        } catch { return .semSite }
    }

    /// Testa o JavaScript dos Eventos Apple na aba da frente, dizendo por que falhou.
    static func testarJS(_ b: Browser) async -> EstadoJS {
        if b.isSafari {
            return await withCheckedContinuation { cont in queue.async { cont.resume(returning: testarSafari(b.rawValue)) } }
        }
        let tab = "active tab"
        let exec = "execute t javascript \"1+1\""
        // Procura uma janela com site: a da frente pode ser a de ajustes do próprio navegador.
        let s = """
        with timeout of 5 seconds
          tell application id "\(b.rawValue)"
            set t to missing value
            repeat with w in windows
              try
                if URL of \(tab) of w starts with "http" then
                  set t to \(tab) of w
                  exit repeat
                end if
              end try
            end repeat
            if t is missing value then return "__sem_janela__"
            \(exec)
            return "ok"
          end tell
        end timeout
        """
        return await withCheckedContinuation { cont in
            queue.async {
                var err: NSDictionary?
                let r = NSAppleScript(source: s)?.executeAndReturnError(&err)
                if let err {
                    let n = err[NSAppleScript.errorNumber] as? Int ?? 0
                    let msg = err[NSAppleScript.errorMessage] as? String ?? ""
                    if n == -1743 { return cont.resume(returning: .semAutomacao) }
                    return cont.resume(returning: msg.localizedCaseInsensitiveContains("javascript") ? .desligado : .semSite)
                }
                cont.resume(returning: r?.stringValue == "__sem_janela__" ? .semSite : .ok)
            }
        }
    }

    /// Aciona os menus reais do Safari, sem ler ou copiar o conteúdo do campo de endereço.
    static func novaAbaNativa(_ b: Browser) async -> Bool {
        guard b.isSafari, let pid = b.pid, await !snapshotMode else { return false }
        return await withCheckedContinuation { cont in
            queue.async {
                guard Acesso.permitido(b),
                      Acesso.escolherNoMenu(pid: pid, atalho: "T", aceitarDesativado: false)
                else { cont.resume(returning: false); return }
                // A nova aba já existe. Se o campo já está em foco, não abra uma segunda busca.
                _ = Acesso.escolherNoMenu(pid: pid, atalho: "L", aceitarDesativado: false)
                cont.resume(returning: true)
            }
        }
    }

    /// Abre a janela de ajustes do Safari por um comando do próprio Safari. Só precisa da permissão de controlá-lo.
    static func abrirAjustesDoSafari() async -> Bool {
        await withCheckedContinuation { cont in
            queue.async {
                cont.resume(returning: (try? Eventos.enviar("com.apple.Safari", "sfri", "ssep", .init(string: ""), limite: 5)) != nil)
            }
        }
    }

    /// Uma aba que mudou de lugar não autoriza fechar outra com o mesmo endereço.
    static func confirmou(_ t: LiveTab, antes: [LiveTab], depois: [LiveTab]) -> Bool {
        func quantidade(_ abas: [LiveTab]) -> Int {
            abas.filter { $0.browser == t.browser && $0.url == t.url &&
                (t.janelaID == nil ? $0.window == t.window : $0.janelaID == t.janelaID) }.count
        }
        if let id = t.abaID, depois.contains(where: { $0.browser == t.browser && $0.abaID == id }) { return false }
        return quantidade(depois) < quantidade(antes)
    }

    @MainActor private static var fechando = Set<String>()
    @MainActor static func close(_ t: LiveTab, protegerAtiva: Bool = false) async -> Bool {
        guard !snapshotMode, fechando.insert(t.id).inserted else { return false }
        defer { fechando.remove(t.id) }
        let antes = await lerAbas([t.browser])
        guard antes.inteira, let alvo = antes.abas.first(where: t.mesmaPosicao),
              !protegerAtiva || !alvo.active else { return false }
        let enviado = await withCheckedContinuation { cont in
            queue.async {
                let app = alvo.browser.rawValue
                if alvo.browser.isSafari {
                    if let id = alvo.janelaID, Eventos.janelasDoSafari(app)?.dropFirst(alvo.window - 1).first != id {
                        cont.resume(returning: false); return
                    }
                    cont.resume(returning: Eventos.fechar(app, aba: alvo.index, janela: alvo.window, url: alvo.url))
                    return
                }
                let janela = alvo.janelaID.map { "if (id of w) is not \($0) then return \"\"" } ?? ""
                let aba = alvo.abaID.map { "if (id of tb) is not \($0) then return \"\"" } ?? ""
                let script = """
                tell application id "\(app)"
                  set w to window \(alvo.window)
                  \(janela)
                  set tb to tab \(alvo.index) of w
                  \(aba)
                  considering case
                    if (URL of tb) is not \(asString(alvo.url)) then return ""
                  end considering
                  close tb
                  return "ok"
                end tell
                """
                cont.resume(returning: run(script) == "ok")
            }
        }
        guard enviado else { return false }
        for atraso in [60, 180, 400] {
            try? await Task.sleep(for: .milliseconds(atraso))
            let depois = await lerAbas([t.browser])
            if depois.inteira && confirmou(alvo, antes: antes.abas, depois: depois.abas) { return true }
        }
        return false
    }

    /// Move/redimensiona a janela da frente (coordenadas Cocoa convertidas para as do AppleScript, origem no topo).
    @MainActor static func setBounds(_ b: Browser, _ r: NSRect) {
        let h = NSScreen.screens.first?.frame.height ?? 0
        let l = Int(r.minX), t = Int(h - r.maxY), rr = Int(r.maxX), bb = Int(h - r.minY)
        if b.isSafari { return queue.async { Eventos.moldura(b.rawValue, janela: 1, [l, t, rr, bb]) } }
        queue.async { _ = run("tell application id \"\(b.rawValue)\" to set bounds of front window to {\(l), \(t), \(rr), \(bb)}") }
    }

    /// Pede uma aba na própria janela do Safari, inclusive quando o endereço já está aberto.
    /// A URL vai como argumento do evento, nunca como parte do código do script.
    @MainActor static func abrirEmNovaAba(_ u: String) {
        guard !snapshotMode else { return }
        guard let b = preferred, b.isSafari, b.isRunning, normal(u) else { return open(u) }
        queue.async {
            let script = NSAppleScript(source: """
            on run argv
              tell application id "\(b.rawValue)"
                if (count of windows) = 0 then return false
                set w to front window
                set destino to item 1 of argv
                set nova to make new tab at end of tabs of w with properties {URL:destino}
                try
                  set current tab of w to nova
                  activate
                end try
                return true
              end tell
            end run
            """)
            let evento = Eventos.D(eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEOpenApplication),
                                   targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
            let args = Eventos.D.list()
            args.insert(Eventos.D(string: u), at: 1)
            evento.setParam(args, forKeyword: AEKeyword(keyDirectObject))
            var erro: NSDictionary?
            let abriu = script?.executeAppleEvent(evento, error: &erro).booleanValue == true
            if !abriu && (erro?[NSAppleScript.errorNumber] as? Int) != -1712 {
                Task { @MainActor in open(u) }
            }
        }
    }

    /// Troca o site da aba da frente. Sem janela aberta, abre uma.
    @MainActor static func abrirNaAtual(_ u: String) {
        guard let b = preferred, Browser.running.contains(b), Self.normal(u) else { return open(u) }
        if b.isSafari {
            queue.async {
                if Eventos.janelasDoSafari(b.rawValue)?.isEmpty ?? true { Task { @MainActor in open(u) } }
                else { Eventos.mudar(b.rawValue, Eventos.propriedade("pURL", de: Eventos.abaAtual(1)), para: Eventos.D(string: u)) }
            }
        } else {
            let s = asString(u)
            queue.async { _ = run("tell application id \"\(b.rawValue)\" to set URL of active tab of front window to \(s)") }
        }
    }
    private static func normal(_ u: String) -> Bool { u.hasPrefix("http://") || u.hasPrefix("https://") }

    enum Nav { case back, forward, reload }

    /// Voltar / avançar / recarregar a aba da frente. No Safari, voltar e avançar usam JavaScript, que exige
    /// "Permitir JavaScript dos Eventos Apple", ou o menu Histórico, com a permissão de medir as abas.
    static func navigate(_ b: Browser, _ nav: Nav) async -> Bool {
        let id = b.rawValue
        if b.isSafari {
            return await withCheckedContinuation { cont in
                queue.async {
                    let t = Eventos.abaAtual(1)
                    if nav == .reload {
                        let u = Eventos.url(id, t)
                        if !u.isEmpty { Eventos.mudar(id, Eventos.propriedade("pURL", de: t), para: .init(string: u)) }
                        return cont.resume(returning: !u.isEmpty)
                    }
                    if (try? Eventos.javaScript(id, nav == .back ? "history.back()" : "history.forward()", em: t)) != nil { return cont.resume(returning: true) }
                    guard Acesso.permitido(b), let pid = b.app?.processIdentifier else { return cont.resume(returning: false) }
                    cont.resume(returning: Acesso.escolherNoMenu(pid: pid, atalho: nav == .back ? "[" : "]"))
                }
            }
        }
        let verb = nav == .back ? "go back" : nav == .forward ? "go forward" : "reload"
        let script = "tell application id \"\(id)\" to \(verb) active tab of front window"
        return await withCheckedContinuation { cont in
            queue.async {
                var err: NSDictionary?
                _ = NSAppleScript(source: script)?.executeAndReturnError(&err)
                cont.resume(returning: err == nil)
            }
        }
    }

    /// Abre no último navegador usado (ou no padrão do sistema).
    @MainActor static func open(_ urlString: String, newWindow: Bool = false) {
        guard let url = URL(string: urlString) else { return }
        let config = NSWorkspace.OpenConfiguration()
        if let b = preferred, let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: b.rawValue), url.scheme?.hasPrefix("http") == true {
            NSWorkspace.shared.open([url], withApplicationAt: appURL, configuration: config)
        } else {
            NSWorkspace.shared.open(url)
        }
    }
}
