import SwiftUI

/// Memória que uma aba do Safari ocupa: a do processo que cuida dela, a mesma conta do Monitor de Atividade.
struct Peso: Identifiable, Equatable {
    let aba: LiveTab
    let bytes: Int64
    var id: String { "\(aba.window).\(aba.index).\(aba.url)" }
    var texto: String { Self.texto(bytes) }

    static func texto(_ b: Int64) -> String { b.formatted(.byteCount(style: .memory).locale(Idioma.locale)) }

    /// Abas do mesmo site às vezes dividem um processo: aí cada uma fica com a sua parte, e a soma continua certa.
    static func dividir(_ abas: [(LiveTab, Int32)], medir: (Int32) -> Int64?) -> [Peso] {
        Dictionary(grouping: abas.filter { $0.1 > 0 }, by: \.1).flatMap { pid, juntas -> [Peso] in
            guard let total = medir(pid), total > 0 else { return [] }
            return juntas.map { Peso(aba: $0.0, bytes: total / Int64(juntas.count)) }
        }
        .sorted { $0.bytes == $1.bytes ? $0.id < $1.id : $0.bytes > $1.bytes }
    }

    static func memoria(_ pid: Int32) -> Int64? {
        var r = rusage_info_v4()
        let ok = withUnsafeMutablePointer(to: &r) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return ok == 0 ? Int64(r.ri_phys_footprint) : nil
    }
}

/// "Abas mais pesadas agora", nos Ajustes › Memória Leve. Só mostra; suspender é sempre um clique da pessoa.
struct AbasPesadas: View {
    @ObservedObject private var ml = MemoriaLeve.shared
    @Binding var pesos: [Peso]
    static let quantas = 6

    var body: some View {
        if !pesos.isEmpty {
            Secao(T("Abas mais pesadas agora"), rodape: T("Somadas, usam %1. Ao suspender, perde-se o que foi escrito na página e não foi enviado.",
                                                          Peso.texto(pesos.reduce(0) { $0 + $1.bytes }))) {
                ForEach(pesos.prefix(Self.quantas)) { p in
                    if p.id != pesos.first?.id { Separador() }
                    linha(p)
                }
            }
        }
    }

    private func linha(_ p: Peso) -> some View {
        HStack(spacing: 10) {
            Favicon(url: p.aba.url, size: 16).frame(width: 20)
            Text(p.aba.title).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 8)
            Text(p.texto).monospacedDigit().foregroundStyle(.secondary)
            // A aba que está sendo vista e os sites das exceções ficam como estão.
            if p.aba.active || ml.excecao(MemoriaLeve.host(p.aba.url)) {
                Image(systemName: p.aba.active ? "eye" : "shield").font(.system(size: 12)).foregroundStyle(.tertiary).frame(width: 26, height: 22)
                    .help(p.aba.active ? "" : T("Este site está na sua lista de sites para nunca mexer."))
            } else {
                Button {
                    Task { if await ml.executar(p.aba, modo: .susp, manual: true) { pesos.removeAll { $0.id == p.id } } }
                } label: {
                    Image(systemName: "moon.zzz").font(.system(size: 12)).frame(width: 26, height: 22).contentShape(Rectangle())
                }
                .buttonStyle(.borderless).help(T("Suspender agora")).accessibilityLabel(T("Suspender agora"))
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
    }
}
