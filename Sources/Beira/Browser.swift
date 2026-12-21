import AppKit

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
    var app: NSRunningApplication? { NSRunningApplication.runningApplications(withBundleIdentifier: rawValue).first }
    var isRunning: Bool { app != nil }
    var name: String { app?.localizedName ?? rawValue }
    var icon: NSImage? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: rawValue).map { NSWorkspace.shared.icon(forFile: $0.path) }
    }
    static var running: [Browser] { allCases.filter(\.isRunning) }
}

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

    private static func tabsScript(_ b: Browser) -> String {
        let titleKey = b.isSafari ? "name" : "title"
        let current = b.isSafari ? "index of current tab of w" : "active tab index of w"
        return """
        tell application id "\(b.rawValue)"
          set out to ""
          set wi to 0
          repeat with w in windows
            set wi to wi + 1
            \(b.isSafari ? "set out to out & \"J\(US)\" & (id of w) & \"\(RS)\"" : "")
            set ct to 0
            try
              set ct to \(current)
            end try
            set ti to 0
            repeat with t in tabs of w
              set ti to ti + 1
              set u to ""
              set n to ""
              try
                set u to URL of t
                set n to \(titleKey) of t
              end try
              set out to out & wi & "\(US)" & ti & "\(US)" & (ti = ct) & "\(US)" & n & "\(US)" & u & "\(RS)"
            end repeat
          end repeat
          return out
        end tell
        """
    }

    static func parse(_ raw: String, browser: Browser) -> [LiveTab] {
        raw.components(separatedBy: RS).compactMap { row in
            let f = row.components(separatedBy: US)
            guard f.count == 5, let w = Int(f[0]), let i = Int(f[1]), !f[4].isEmpty, f[4] != "missing value" else { return nil }
            return LiveTab(browser: browser, window: w, index: i, title: f[3].isEmpty ? f[4] : f[3], url: f[4], active: f[2] == "true")
        }
    }

    /// Janelas de navegação do Safari, pelo número que o sistema dá a cada uma. Serve para não confundir
    /// com elas a lista de sugestões do endereço ou a janela de ajustes, que também são janelas dele.
    @MainActor private(set) static var janelas: Set<Int> = []

    static func janelas(_ raw: String) -> Set<Int> {
        Set(raw.components(separatedBy: RS).compactMap { row in
            let f = row.components(separatedBy: US)
            return f.count == 2 && f[0].hasSuffix("J") ? Int(f[1]) : nil
        })
    }

    /// Só os números das janelas (leve), para quando aparece na frente uma que ainda não conhecemos.
    @MainActor static func lerJanelas(_ b: Browser) {
        guard b.isSafari, !snapshotMode else { return }
        queue.async {
            guard let raw = run("tell application id \"\(b.rawValue)\"\nset out to \"\"\nrepeat with w in windows\nset out to out & \"J\(US)\" & (id of w) & \"\(RS)\"\nend repeat\nreturn out\nend tell") else { return }
            let n = janelas(raw)
            DispatchQueue.main.async { MainActor.assumeIsolated { janelas = n } }
        }
    }

    /// Lê as abas de todos os navegadores em execução.
    static func liveTabs(_ browsers: [Browser]) async -> [LiveTab] {
        await withCheckedContinuation { cont in
            queue.async {
                var all: [LiveTab] = []
                for b in browsers {
                    guard let raw = run(tabsScript(b)) else { continue }
                    all += parse(raw, browser: b)
                    if b.isSafari {
                        let n = janelas(raw)
                        DispatchQueue.main.async { MainActor.assumeIsolated { janelas = n } }
                    }
                }
                cont.resume(returning: all)
            }
        }
    }

    /// Aba em foco do navegador (Smart Save / Smart Copy).
    static func currentTab(_ b: Browser) async -> (title: String, url: String)? {
        let script = b.isSafari
            ? "tell application id \"\(b.rawValue)\" to return (name of current tab of front window) & \"\(US)\" & (URL of current tab of front window)"
            : "tell application id \"\(b.rawValue)\" to return (title of active tab of front window) & \"\(US)\" & (URL of active tab of front window)"
        return await withCheckedContinuation { cont in
            queue.async {
                guard let raw = run(script) else { return cont.resume(returning: nil) }
                let f = raw.components(separatedBy: US)
                cont.resume(returning: f.count == 2 && !f[1].isEmpty ? (f[0], f[1]) : nil)
            }
        }
    }

    static func focus(_ t: LiveTab) {
        let script = t.browser.isSafari
            ? "tell application id \"\(t.browser.rawValue)\"\nset current tab of window \(t.window) to tab \(t.index) of window \(t.window)\nset index of window \(t.window) to 1\nactivate\nend tell"
            : "tell application id \"\(t.browser.rawValue)\"\nset active tab index of window \(t.window) to \(t.index)\nset index of window \(t.window) to 1\nactivate\nend tell"
        queue.async { _ = run(script) }
    }

    // MARK: JavaScript nas abas (exige "Permitir JavaScript dos Eventos Apple" no navegador)

    static func asString(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    enum JSResult { case ok(String), moved, notAllowed }

    /// Executa JS numa aba específica, conferindo antes se a URL ainda é a mesma.
    static func runJS(_ b: Browser, window: Int, index: Int, url: String, js: String) async -> JSResult {
        let tab = "tab \(index) of window \(window)"
        let exec = b.isSafari ? "do JavaScript \(asString(js)) in t" : "execute t javascript \(asString(js))"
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

    /// JS na aba da frente da janela da frente.
    static func runJSFront(_ b: Browser, js: String) async -> JSResult {
        let tab = b.isSafari ? "current tab of front window" : "active tab of front window"
        let exec = b.isSafari ? "do JavaScript \(asString(js)) in t" : "execute t javascript \(asString(js))"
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

    /// Testa o JavaScript dos Eventos Apple na aba da frente, dizendo por que falhou.
    static func testarJS(_ b: Browser) async -> EstadoJS {
        let tab = b.isSafari ? "current tab" : "active tab"
        let exec = b.isSafari ? "do JavaScript \"1+1\" in t" : "execute t javascript \"1+1\""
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

    /// Abre a janela de ajustes do Safari por um comando do próprio Safari. Só precisa da permissão de controlá-lo.
    static func abrirAjustesDoSafari() async -> Bool {
        await withCheckedContinuation { cont in
            queue.async {
                var err: NSDictionary?
                NSAppleScript(source: "with timeout of 5 seconds\ntell application id \"com.apple.Safari\" to show extensions preferences \"\"\nend timeout")?.executeAndReturnError(&err)
                cont.resume(returning: err == nil)
            }
        }
    }

    /// Fecha (em todas as janelas) as abas cujas URLs estão no conjunto.
    static func closeTabs(_ b: Browser, urls: Set<String>) {
        guard !urls.isEmpty else { return }
        let list = urls.map { "\"" + $0.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" }.joined(separator: ", ")
        let script = """
        tell application id "\(b.rawValue)"
          set targets to {\(list)}
          repeat with w in windows
            set n to count of tabs of w
            repeat with i from n to 1 by -1
              try
                if (URL of tab i of w) is in targets then close tab i of w
              end try
            end repeat
          end repeat
        end tell
        """
        queue.async { _ = run(script) }
    }

    /// Fecha exatamente esta aba, só se ela ainda estiver no mesmo lugar com a mesma URL.
    static func closeChecked(_ t: LiveTab) {
        let s = "tell application id \"\(t.browser.rawValue)\"\nset tb to tab \(t.index) of window \(t.window)\nif (URL of tb) is \(asString(t.url)) then close tb\nend tell"
        queue.async { _ = run(s) }
    }

    /// Fecha a aba no navegador de verdade. Confere o endereço: se as abas mudaram de lugar desde
    /// a última leitura, procura a mesma aba na janela em vez de fechar outra.
    static func close(_ t: LiveTab) {
        let u = asString(t.url)
        let s = """
        tell application id "\(t.browser.rawValue)"
          set w to window \(t.window)
          set tb to missing value
          try
            if (URL of tab \(t.index) of w) is \(u) then set tb to tab \(t.index) of w
          end try
          if tb is missing value then
            repeat with x in tabs of w
              if (URL of x) is \(u) then
                set tb to x
                exit repeat
              end if
            end repeat
          end if
          if tb is not missing value then close tb
        end tell
        """
        queue.async { _ = run(s) }
    }

    /// Move/redimensiona a janela da frente (coordenadas Cocoa convertidas para as do AppleScript, origem no topo).
    @MainActor static func setBounds(_ b: Browser, _ r: NSRect) {
        let h = NSScreen.screens.first?.frame.height ?? 0
        let l = Int(r.minX), t = Int(h - r.maxY), rr = Int(r.maxX), bb = Int(h - r.minY)
        queue.async { _ = run("tell application id \"\(b.rawValue)\" to set bounds of front window to {\(l), \(t), \(rr), \(bb)}") }
    }

    enum Nav { case back, forward, reload }

    /// Voltar / avançar / recarregar a aba da frente. No Safari, voltar e avançar usam JavaScript,
    /// que exige "Permitir JavaScript dos Eventos Apple" no menu Desenvolvedor.
    static func navigate(_ b: Browser, _ nav: Nav) async -> Bool {
        let id = b.rawValue
        let script: String
        if b.isSafari {
            switch nav {
            case .back: script = "tell application id \"\(id)\" to do JavaScript \"history.back()\" in current tab of front window"
            case .forward: script = "tell application id \"\(id)\" to do JavaScript \"history.forward()\" in current tab of front window"
            case .reload: script = "tell application id \"\(id)\" to set URL of current tab of front window to (URL of current tab of front window)"
            }
        } else {
            let verb = nav == .back ? "go back" : nav == .forward ? "go forward" : "reload"
            script = "tell application id \"\(id)\" to \(verb) active tab of front window"
        }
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
