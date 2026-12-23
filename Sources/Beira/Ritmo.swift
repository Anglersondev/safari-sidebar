import Foundation
import IOKit.ps

/// De quanto em quanto tempo o app confere as coisas. Parado, ou com pouca energia, confere menos.
enum Ritmo {
    /// Modo de pouca energia do Mac ligado, ou na bateria com 20% ou menos.
    @MainActor static var poupando: Bool {
        if ProcessInfo.processInfo.isLowPowerModeEnabled { return true }
        if Date().timeIntervalSince(lidaEm) > 60 { lidaEm = Date(); acabando = bateriaAcabando() }
        return acabando
    }
    @MainActor private static var lidaEm = Date.distantPast
    @MainActor private static var acabando = false

    private static func bateriaAcabando() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? == kIOPSBatteryPowerValue,
              let fontes = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return false }
        return fontes.contains { f in
            guard let d = IOPSGetPowerSourceDescription(info, f)?.takeUnretainedValue() as? [String: Any],
                  let tem = d[kIOPSCurrentCapacityKey] as? Int, let cabe = d[kIOPSMaxCapacityKey] as? Int, cabe > 0 else { return false }
            return tem * 100 / cabe <= 20
        }
    }

    /// Memória Leve: com o navegador atrás de outro app, nenhuma aba muda de lugar e dá para esperar mais.
    static func memoria(navegadorNaFrente: Bool, poupando: Bool) -> TimeInterval { (navegadorNaFrente ? 5 : 30) * (poupando ? 2 : 1) }

    /// Lista de abas. `calma`: segundos desde a última mudança ou desde que a pessoa mexeu no mouse.
    static func abas(grudada: Bool, calma: TimeInterval, poupando: Bool) -> TimeInterval {
        let normal: TimeInterval = grudada ? 1.2 : 3
        return max(normal, calma < 6 ? normal : 3) * (poupando ? 2 : 1)
    }

    /// Posição da janela do navegador. Mover com o mouse não depende disto: liga na hora.
    static func posicao(calma: TimeInterval, poupando: Bool) -> TimeInterval { calma < 3 ? 0.05 : poupando ? 1 : 0.5 }
}
