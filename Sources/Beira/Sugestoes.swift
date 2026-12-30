import Foundation

/// Sugestões do buscador enquanto se digita na Nova aba. A rede do macOS não devolve a memória que ocupa, então
/// quem pergunta é o próprio app aberto de novo sem janela: vive só enquanto a busca está na tela.
/// Vai só o texto digitado, sem cookies nem conta.
@MainActor
final class Sugestoes {
    static let shared = Sugestoes()
    nonisolated static let comando = "--sugestoes"

    /// Pergunta ao buscador, uma por linha; a resposta volta com a mesma pergunta, para descartar as atrasadas.
    struct Pedido: Codable { var q: String, url: String }
    struct Resposta: Codable, Sendable { var q: String, lista: [String] }

    private var sessao = UUID()
    private var processo: Process?
    private var entrada: FileHandle?

    func ligar() {
        guard Prefs.sugestoes, processo == nil, let exe = Bundle.main.executableURL else { return }
        let p = Process(), dentro = Pipe(), fora = Pipe()
        p.executableURL = exe; p.arguments = [Self.comando]
        p.standardInput = dentro; p.standardOutput = fora; p.standardError = FileHandle.nullDevice
        sessao = UUID()
        let linhas = Linhas(), id = sessao
        fora.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; return }
            for l in linhas.juntar(d) {
                guard let r = try? JSONDecoder().decode(Resposta.self, from: l) else { continue }
                DispatchQueue.main.async { MainActor.assumeIsolated {
                    guard Self.shared.processo != nil, Self.shared.sessao == id else { return }
                    CommandPanelController.shared.model.receber(r)
                } }
            }
        }
        p.terminationHandler = { morto in
            DispatchQueue.main.async { MainActor.assumeIsolated { if Self.shared.processo === morto { Self.shared.processo = nil; Self.shared.entrada = nil } } }
        }
        // Se o outro lado morrer, escrever vira erro em vez de derrubar o app.
        _ = fcntl(dentro.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        guard (try? p.run()) != nil else { return }
        processo = p; entrada = dentro.fileHandleForWriting
    }

    /// Fechar a entrada é o sinal para o outro lado terminar.
    func desligar() {
        try? entrada?.close()
        entrada = nil; processo = nil
    }

    func pedir(_ q: String, com buscador: Buscador) {
        guard Self.pode(q) else { return }
        ligar()
        guard let d = try? JSONEncoder().encode(Pedido(q: q, url: buscador.sugestoes(q))) else { return }
        try? entrada?.write(contentsOf: d + Data([10]))
    }

    /// Endereços colados (que podem levar códigos de acesso) e textos longos não saem do Mac.
    nonisolated static func pode(_ q: String) -> Bool {
        !q.isEmpty && q.count <= 100 && !q.contains("://") && !q.contains(where: \.isNewline)
            && Store.normalize(q) == nil
    }

    /// O formato que todos usam: ["o que foi digitado", ["sugestão", …], …].
    nonisolated static func decifrar(_ d: Data, sem q: String) -> [String] {
        guard let a = try? JSONSerialization.jsonObject(with: d) as? [Any], a.count > 1, let l = a[1] as? [Any] else { return [] }
        var ja: Set<String> = [q.lowercased()]
        return Array(l.compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && ja.insert($0.lowercased()).inserted }.prefix(8))
    }

    /// O que falta para a sugestão, quando ela continua o que está digitado: "clima t" + "empo".
    nonisolated static func resto(_ digitado: String, _ sugestao: String) -> String? {
        guard !digitado.isEmpty, sugestao.count > digitado.count,
              sugestao.prefix(digitado.count).compare(digitado, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame else { return nil }
        return String(sugestao.dropFirst(digitado.count))
    }

    // MARK: O outro lado

    nonisolated static func sozinho() {
        signal(SIGPIPE, SIG_DFL)
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 4; c.urlCache = nil; c.httpCookieStorage = nil; c.httpShouldSetCookies = false; c.httpCookieAcceptPolicy = .never
        let sessao = URLSession(configuration: c)
        var atual: Task<Void, Never>?
        while let l = readLine() {
            guard let p = try? JSONDecoder().decode(Pedido.self, from: Data(l.utf8)), let u = URL(string: p.url) else { continue }
            atual?.cancel()   // só interessa a última letra
            atual = Task.detached {
                try? await Task.sleep(for: .milliseconds(70))
                guard !Task.isCancelled else { return }
                let d = try? await sessao.data(from: u).0
                guard !Task.isCancelled, let r = try? JSONEncoder().encode(Resposta(q: p.q, lista: d.map { decifrar($0, sem: p.q) } ?? [])) else { return }
                FileHandle.standardOutput.write(r + Data([10]))
            }
        }
    }
}

/// Junta os pedaços que chegam até completar cada linha.
private final class Linhas: @unchecked Sendable {
    private var resto = Data()
    func juntar(_ d: Data) -> [Data] {
        resto += d
        var prontas: [Data] = []
        while let i = resto.firstIndex(of: 10) { prontas.append(Data(resto[resto.startIndex..<i])); resto = Data(resto[(i + 1)...]) }
        return prontas
    }
}
