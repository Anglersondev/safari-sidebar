import AppKit
import Carbon.HIToolbox

/// Atalhos globais via Carbon `RegisterEventHotKey`: não exigem permissão de Acessibilidade.
@MainActor
final class HotKeys {
    static let shared = HotKeys()
    private var handlers: [UInt32: () -> Void] = [:]
    private var refs: [EventHotKeyRef] = []
    private var installed = false

    struct Combo { let key: Int; let mods: Int; let label: String }

    static let toggleSidebar = Combo(key: kVK_ANSI_B, mods: cmdKey | optionKey, label: "⌥⌘B")
    static let commandPanel = Combo(key: kVK_ANSI_K, mods: cmdKey | optionKey, label: "⌥⌘K")
    static let smartSave = Combo(key: kVK_ANSI_S, mods: cmdKey | optionKey, label: "⌥⌘S")
    static let smartCopy = Combo(key: kVK_ANSI_C, mods: cmdKey | optionKey | shiftKey, label: "⇧⌥⌘C")
    static let memoriaPainel = Combo(key: kVK_ANSI_R, mods: controlKey | optionKey, label: "⌃⌥R")
    static let suspenderAgora = Combo(key: kVK_ANSI_S, mods: controlKey | optionKey, label: "⌃⌥S")
    static let saveAllTabs = Combo(key: kVK_ANSI_T, mods: cmdKey | optionKey, label: "⌥⌘T")

    func register(_ combo: Combo, _ action: @escaping () -> Void) {
        installIfNeeded()
        let id = UInt32(handlers.count + 1)
        handlers[id] = action
        var ref: EventHotKeyRef?
        let hkID = EventHotKeyID(signature: OSType(0x42454952), id: id) // 'BEIR'
        if RegisterEventHotKey(UInt32(combo.key), UInt32(combo.mods), hkID, GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
            refs.append(ref)
        } else {
            NSLog("Beira: atalho \(combo.label) já está em uso por outro app")
        }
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
