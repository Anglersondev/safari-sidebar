import AppKit

/// O app fica ligado o dia todo, então o que não está na tela não fica na memória: janela fechada é
/// solta inteira (é refeita na hora se a pessoa abrir de novo) e a sobra volta para o macOS.
@MainActor
enum Faxina {
    private static var espera: DispatchWorkItem?

    static func soltar(_ janela: NSWindow?) {
        guard let janela else { return }
        // Só depois do clique que a fechou terminar.
        DispatchQueue.main.async {
            janela.delegate = nil
            janela.contentView = nil
            devolver()
        }
    }

    /// Devolve ao sistema as páginas de memória que sobraram vazias. Uma vez só para vários pedidos juntos.
    static func devolver() {
        espera?.cancel()
        let w = DispatchWorkItem { malloc_zone_pressure_relief(nil, 0) }
        espera = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: w)
    }
}
