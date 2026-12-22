import CoreAudio
import Foundation

/// O que o Mac diz sobre som e microfone, por programa. Não pede permissão e não toca no áudio: só pergunta.
/// O Safari junta o som de todas as abas num processo só, então isto serve de trava, não para saber qual aba toca.
enum Som {
    static func usando(_ b: Browser) -> (som: Bool, microfone: Bool) {
        var r = (som: false, microfone: false)
        for p in processos() where pertence(nome(p), b) {
            if ligado(p, kAudioProcessPropertyIsRunningOutput) { r.som = true }
            if ligado(p, kAudioProcessPropertyIsRunningInput) { r.microfone = true }
        }
        return r
    }

    static func pertence(_ nome: String, _ b: Browser) -> Bool {
        nome.hasPrefix(b.rawValue) || (b.isSafari && nome.hasPrefix("com.apple.WebKit"))
    }

    private static func endereco(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        .init(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private static func processos() -> [AudioObjectID] {
        let sistema = AudioObjectID(kAudioObjectSystemObject)
        var a = endereco(kAudioHardwarePropertyProcessObjectList), n: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(sistema, &a, 0, nil, &n) == noErr, n > 0 else { return [] }
        var l = [AudioObjectID](repeating: 0, count: Int(n) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(sistema, &a, 0, nil, &n, &l) == noErr else { return [] }
        return Array(l.prefix(Int(n) / MemoryLayout<AudioObjectID>.size))
    }

    private static func nome(_ p: AudioObjectID) -> String {
        var a = endereco(kAudioProcessPropertyBundleID), s: Unmanaged<CFString>?, n = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(p, &a, 0, nil, &n, &s) == noErr else { return "" }
        return s?.takeRetainedValue() as String? ?? ""
    }

    private static func ligado(_ p: AudioObjectID, _ s: AudioObjectPropertySelector) -> Bool {
        var a = endereco(s), v: UInt32 = 0, n = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(p, &a, 0, nil, &n, &v) == noErr && v != 0
    }
}
