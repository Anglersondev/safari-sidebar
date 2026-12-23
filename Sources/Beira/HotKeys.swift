import AppKit
import Carbon.HIToolbox

/// Uma combinação de teclas. `mods` no formato do Carbon.
struct Combo: Equatable {
    let key: Int, mods: Int
    /// A tecla como aparece para a pessoa: "B", "F5", "←".
    let tecla: String

    var label: String {
        (mods & controlKey != 0 ? "⌃" : "") + (mods & optionKey != 0 ? "⌥" : "") + (mods & shiftKey != 0 ? "⇧" : "") + (mods & cmdKey != 0 ? "⌘" : "") + tecla
    }

    var texto: String { "\(key)|\(mods)|\(tecla)" }
    init(key: Int, mods: Int, tecla: String) { self.key = key; self.mods = mods; self.tecla = tecla }
    init?(texto: String) {
        let p = texto.split(separator: "|", maxSplits: 2).map(String.init)
        guard p.count == 3, let k = Int(p[0]), let m = Int(p[1]) else { return nil }
        self.init(key: k, mods: m, tecla: p[2])
    }

    /// Só vale com ⌘, ⌥ ou ⌃: uma letra sozinha deixaria de poder ser digitada. As teclas F valem sozinhas.
    init?(tecla codigo: Int, mods f: NSEvent.ModifierFlags, letra: String?) {
        var m = 0
        if f.contains(.command) { m |= cmdKey }; if f.contains(.option) { m |= optionKey }
        if f.contains(.control) { m |= controlKey }; if f.contains(.shift) { m |= shiftKey }
        let nome = Self.especiais[codigo] ?? letra?.uppercased().trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !nome.isEmpty, nome.hasPrefix("F") && nome.count > 1 || m & (cmdKey | optionKey | controlKey) != 0 else { return nil }
        // ⌥ sozinho com uma letra escreve um caractere em muitos teclados (⌥C é "ç").
        if m & (cmdKey | controlKey) == 0, m & optionKey != 0, Self.especiais[codigo] == nil { return nil }
        self.init(key: codigo, mods: m, tecla: nome)
    }

    private static let especiais: [Int: String] = [
        kVK_Space: "␣", kVK_Return: "↩", kVK_Tab: "⇥", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9",
        kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19",
    ]

    /// Para mostrar ao lado do item no menu do topo da tela.
    var noMenu: (tecla: String, mods: NSEvent.ModifierFlags) {
        var f: NSEvent.ModifierFlags = []
        if mods & cmdKey != 0 { f.insert(.command) }; if mods & optionKey != 0 { f.insert(.option) }
        if mods & controlKey != 0 { f.insert(.control) }; if mods & shiftKey != 0 { f.insert(.shift) }
        return Self.especiais[key] == nil ? (tecla.lowercased(), f) : ("", [])
    }
}

/// O que se pode fazer pelo teclado, com a combinação de fábrica. A pessoa troca nos Ajustes.
enum Atalho: String, CaseIterable, Identifiable {
    case barra, busca, salvar, copiar, salvarTodas, reabrir, memoria, suspender
    var id: String { rawValue }

    var padrao: Combo {
        switch self {
        case .barra: Combo(key: kVK_ANSI_B, mods: cmdKey | optionKey, tecla: "B")
        case .busca: Combo(key: kVK_ANSI_K, mods: cmdKey | optionKey, tecla: "K")
        case .salvar: Combo(key: kVK_ANSI_S, mods: cmdKey | optionKey, tecla: "S")
        case .copiar: Combo(key: kVK_ANSI_C, mods: cmdKey | optionKey | shiftKey, tecla: "C")
        case .salvarTodas: Combo(key: kVK_ANSI_T, mods: cmdKey | optionKey, tecla: "T")
        case .reabrir: Combo(key: kVK_ANSI_T, mods: cmdKey | optionKey | shiftKey, tecla: "T")
        case .memoria: Combo(key: kVK_ANSI_R, mods: controlKey | optionKey, tecla: "R")
        case .suspender: Combo(key: kVK_ANSI_S, mods: controlKey | optionKey, tecla: "S")
        }
    }
    var nome: String {
        switch self {
        case .barra: T("Mostrar ou recolher a barra")
        case .busca: T("Buscar abas e sites")
        case .salvar: T("Salvar a aba atual")
        case .copiar: T("Copiar o link atual")
        case .salvarTodas: T("Salvar todas as abas")
        case .reabrir: T("Reabrir aba fechada")
        case .memoria: T("Painel Memória Leve")
        case .suspender: T("Suspender a aba agora")
        }
    }
    var icone: String {
        switch self {
        case .barra: "sidebar.left"
        case .busca: "command"
        case .salvar: "bookmark"
        case .copiar: "link"
        case .salvarTodas: "square.stack"
        case .reabrir: "clock.arrow.circlepath"
        case .memoria: "memorychip"
        case .suspender: "moon.zzz"
        }
    }

    private var chave: String { "atalho." + rawValue }
    var combo: Combo {
        UserDefaults.standard.string(forKey: chave).flatMap(Combo.init(texto:)) ?? padrao
    }
    func gravar(_ c: Combo?) {
        if let c, c != padrao { UserDefaults.standard.set(c.texto, forKey: chave) } else { UserDefaults.standard.removeObject(forKey: chave) }
    }
}

/// Atalhos globais via Carbon `RegisterEventHotKey`: não exigem permissão de Acessibilidade.
@MainActor
final class HotKeys {
    static let shared = HotKeys()
    private var handlers: [UInt32: () -> Void] = [:]
    private var refs: [Atalho: EventHotKeyRef] = [:]
    private var acoes: [Atalho: () -> Void] = [:]
    private var installed = false

    nonisolated static var toggleSidebar: Combo { Atalho.barra.combo }
    nonisolated static var smartSave: Combo { Atalho.salvar.combo }
    nonisolated static var smartCopy: Combo { Atalho.copiar.combo }
    nonisolated static var memoriaPainel: Combo { Atalho.memoria.combo }
    nonisolated static var reabrir: Combo { Atalho.reabrir.combo }

    /// Falso quando outro app já usa a combinação.
    @discardableResult
    func register(_ a: Atalho, _ action: @escaping () -> Void) -> Bool {
        acoes[a] = action
        return ligar(a)
    }

    @discardableResult
    private func ligar(_ a: Atalho) -> Bool {
        guard let acao = acoes[a] else { return true }   // antes da configuração guiada: vale quando a barra ligar
        installIfNeeded()
        if let r = refs.removeValue(forKey: a) { UnregisterEventHotKey(r) }
        let id = UInt32(Atalho.allCases.firstIndex(of: a)! + 1), combo = a.combo
        handlers[id] = acao
        var ref: EventHotKeyRef?
        let hkID = EventHotKeyID(signature: OSType(0x42454952), id: id) // 'BEIR'
        guard RegisterEventHotKey(UInt32(combo.key), UInt32(combo.mods), hkID, GetApplicationEventTarget(), 0, &ref) == noErr, let ref else {
            NSLog("Beira: atalho \(combo.label) já está em uso por outro app")
            return false
        }
        refs[a] = ref
        return true
    }

    /// Enquanto a pessoa escolhe as teclas novas, as de agora não podem agir.
    func soltarTudo() { refs.values.forEach { UnregisterEventHotKey($0) }; refs = [:] }
    func religar() { Atalho.allCases.forEach { ligar($0) } }

    enum Troca: Equatable { case ok, repetido(Atalho), ocupado }

    /// Troca a combinação. Se não der, fica a de antes.
    func trocar(_ a: Atalho, por c: Combo?) -> Troca {
        let nova = c ?? a.padrao
        if let outro = Atalho.allCases.first(where: { $0 != a && $0.combo.key == nova.key && $0.combo.mods == nova.mods }) { return .repetido(outro) }
        let antes = a.combo
        a.gravar(nova)
        guard ligar(a) else { a.gravar(antes); ligar(a); return .ocupado }
        return .ok
    }

    private var dosEspacos: [EventHotKeyRef] = []

    /// ⌃1, ⌃2… para os espaços; 0 solta as teclas.
    func espacos(_ n: Int, _ ir: @escaping (Int) -> Void) {
        guard n != dosEspacos.count else { return }
        installIfNeeded()
        dosEspacos.forEach { UnregisterEventHotKey($0) }; dosEspacos = []
        let teclas = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
        for i in 0..<n {
            let id = UInt32(100 + i)
            handlers[id] = { ir(i) }
            var ref: EventHotKeyRef?
            if RegisterEventHotKey(UInt32(teclas[i]), UInt32(controlKey), EventHotKeyID(signature: OSType(0x42454952), id: id), GetApplicationEventTarget(), 0, &ref) == noErr, let ref { dosEspacos.append(ref) }
        }
    }

    private func installIfNeeded() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let id = hk.id
            DispatchQueue.main.async { MainActor.assumeIsolated { HotKeys.shared.handlers[id]?() } }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
