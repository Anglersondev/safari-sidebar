import AppKit
import SwiftUI

/// Espaços, pastas e sites iguais em todos os Macs da pessoa, por uma pasta comum no iCloud Drive dela:
/// `Safari Sidebar/Macs` tem um arquivo por Mac e `Safari Sidebar/Backups`, uma cópia por dia.
/// Sem servidor nosso, sem conta, e a pessoa vê e apaga os arquivos no Finder.
@MainActor
final class Nuvem: ObservableObject {
    static let shared = Nuvem()
    enum Estado: Equatable { case desligada, salvo, enviando, semDrive, negado, falhou }

    @Published private(set) var estado = Estado.desligada
    private let store: Store
    private let raiz: URL
    private let simulada: Bool
    private var copiaVerificada: URL?
    private var pasta: URL { raiz.appendingPathComponent("Safari Sidebar", isDirectory: true) }
    private var macs: URL { pasta.appendingPathComponent("Macs", isDirectory: true) }
    var pastaDeBackups: URL { pasta.appendingPathComponent("Backups", isDirectory: true) }
    private var local: URL { store.directory.appendingPathComponent("nuvem.json") }
    private var ronda: Task<Void, Never>?
    private var espera: Task<Void, Never>?
    private var vistos: [String: Date] = [:]
    private var ocupada = false, denovo = false
    /// O que este Mac já pôs na nuvem, e a identificação dele.
    private var guarda: Guarda?

    private struct Guarda: Codable { var mac: String; var copia: Copia; var enviada = false }

    init(store: Store? = nil, raiz: URL? = nil) {
        self.store = store ?? .shared
        simulada = raiz != nil || ProcessInfo.processInfo.environment["BEIRA_ICLOUD_DIR"] != nil
        self.raiz = raiz ?? ProcessInfo.processInfo.environment["BEIRA_ICLOUD_DIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
    }

    // MARK: Ligar e desligar

    /// Ao abrir o app, se a pessoa já tinha ligado.
    func comecar() { if Prefs.nuvem { ligar() } }

    func ligar() {
        Prefs.nuvem = true
        estado = .enviando
        ronda?.cancel()
        ronda = Task { [weak self] in
            while !Task.isCancelled {
                await self?.sincronizar()
                try? await Task.sleep(for: .seconds(self?.estado == .enviando ? 8 : 45))
            }
        }
    }

    /// O que já está no iCloud continua lá, e nada sai deste Mac.
    func desligar() {
        Prefs.nuvem = false
        ronda?.cancel(); espera?.cancel(); ronda = nil
        vistos = [:]; copiaVerificada = nil
        estado = .desligada
    }

    /// A biblioteca foi gravada: espera a pessoa terminar e envia.
    func mudou() {
        guard Prefs.nuvem, ronda != nil else { return }
        if estado == .salvo { estado = .enviando }
        espera?.cancel()
        espera = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { await self?.sincronizar() }
        }
    }

    // MARK: Sincronizar

    func sincronizar() async {
        guard !ocupada else { denovo = true; return }
        // Com um nome sendo digitado, a tela não pode mudar por baixo.
        guard Prefs.nuvem, AppState.shared.editingID == nil else { return }
        guard store.erroAoSalvar == nil else { estado = .falhou; return }
        ocupada = true
        defer { ocupada = false; if denovo { denovo = false; mudou() } }

        var g = guarda ?? (try? Data(contentsOf: local)).flatMap { try? Store.decoder.decode(Guarda.self, from: $0) }
            ?? Guarda(mac: String(UUID().uuidString.prefix(8)), copia: Copia(biblioteca: store.library))
        let meu = g.mac + ".json", (raiz, macs, ja) = (raiz, macs, vistos)
        let lido = await Task.detached(priority: .utility) { Self.ler(raiz: raiz, macs: macs, menos: meu, vistos: ja) }.value
        guard Prefs.nuvem, !Task.isCancelled, AppState.shared.editingID == nil else { return }
        let novas: [Lida]
        switch lido {
        case .failure(let e): estado = e.estado; return
        case .success(let l): novas = l.novas; if !l.tenhoArquivo { g.enviada = false }
        }

        var mudou = g.copia.carimbar(store.library)
        // Mac novo, ainda sem nada: fica com o que já existe nos outros, sem somar um espaço vazio.
        if store.library.virgem, let e = store.library.spaces.first?.id.uuidString, g.copia.marcas[e] == nil,
           novas.contains(where: { !$0.copia.biblioteca.virgem || $0.copia.biblioteca.spaces[0].id.uuidString < e }) {
            mudou = g.copia.carimbar(Library(spaces: [], activeSpaceID: nil))
        }
        let junta = g.copia.juntar(novas.map(\.copia))
        for n in novas { vistos[n.nome] = n.data }
        if mudou || !junta.mesmo(que: g.copia) { g.enviada = false }
        g.copia = junta
        if junta.biblioteca != store.library {
            // O que outro Mac apagou some daqui também: antes, fica uma cópia.
            if junta.biblioteca.guardados < store.library.guardados { store.copiaAntesDeApagar() }
            store.library = junta.biblioteca
        }

        let arquivo = macs.appendingPathComponent(meu), backups = pastaDeBackups
        if !g.enviada {
            guard guardar(g) else { estado = .falhou; return }
            let fora = junta.paraFora
            let erro = await Task.detached(priority: .utility) { Self.gravar(fora, em: arquivo) }.value
            guard Prefs.nuvem, !Task.isCancelled else { return }
            if let erro { estado = erro; return }
            g.enviada = true
        }
        guard guardar(g) else { estado = .falhou; return }
        // A cópia diária também precisa existir em dias sem mudanças e ser tentada de novo em caso de falha.
        let ultima = copiaVerificada
        let copia = await Task.detached(priority: .utility) { () -> URL? in
            let dia = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullDate])
            if let ultima, ultima.lastPathComponent == "library-\(dia).json",
               FileManager.default.fileExists(atPath: ultima.path) { return ultima }
            return Store.backup(junta.paraFora.biblioteca, em: backups)
        }.value
        guard Prefs.nuvem, !Task.isCancelled else { return }
        guard let copia else { estado = .falhou; return }
        copiaVerificada = copia
        let resultado = await enviado([arquivo, copia])
        guard Prefs.nuvem, !Task.isCancelled else { return }
        estado = store.erroAoSalvar != nil ? .falhou : (store.library != junta.biblioteca ? .enviando : resultado)
    }

    private func guardar(_ g: Guarda) -> Bool {
        guarda = g
        do { try Store.encoder.encode(g).write(to: local, options: .atomic); return true }
        catch { return false }
    }

    private func enviado(_ arquivos: [URL]) async -> Estado {
        if simulada { return .salvo }
        return await Task.detached(priority: .utility) { () -> Estado in
            for var u in arquivos {
                u.removeAllCachedResourceValues()
                guard let v = try? u.resourceValues(forKeys: [.ubiquitousItemIsUploadedKey, .ubiquitousItemUploadingErrorKey]),
                      v.ubiquitousItemUploadingError == nil else { return .falhou }
                guard v.ubiquitousItemIsUploaded == true else { return .enviando }
            }
            return .salvo
        }.value
    }

    // MARK: Arquivos (fora da tela: o iCloud pode ter de baixar)

    private struct Lida: Sendable { let nome: String; let data: Date; let copia: Copia }
    private struct Leitura: Sendable { let novas: [Lida]; let tenhoArquivo: Bool }
    private struct Falha: Error { let estado: Estado }

    nonisolated private static func falha(_ e: Error) -> Estado {
        let n = e as NSError, posix = (n.userInfo[NSUnderlyingErrorKey] as? NSError)?.code
        return n.code == NSFileReadNoPermissionError || n.code == NSFileWriteNoPermissionError || posix == Int(EPERM) || posix == Int(EACCES) ? .negado : .semDrive
    }

    nonisolated private static func ler(raiz: URL, macs: URL, menos meu: String, vistos: [String: Date]) -> Result<Leitura, Falha> {
        let fm = FileManager.default
        guard fm.fileExists(atPath: raiz.path) else { return .failure(Falha(estado: .semDrive)) }
        do {
            try fm.createDirectory(at: macs, withIntermediateDirectories: true)
            var r: [Lida] = []
            for u in try fm.contentsOfDirectory(at: macs, includingPropertiesForKeys: [.contentModificationDateKey]) where u.pathExtension == "json" && u.lastPathComponent != meu {
                guard let d = try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, vistos[u.lastPathComponent] != d else { continue }
                var dados: Data?
                NSFileCoordinator().coordinate(readingItemAt: u, options: .withoutChanges, error: nil) { dados = try? Data(contentsOf: $0) }
                // Ainda chegando, ou de uma versão mais nova do app: fica para a próxima.
                guard let dados, let c = try? Store.decoder.decode(Copia.self, from: dados), c.formato == 1 else { continue }
                r.append(Lida(nome: u.lastPathComponent, data: d, copia: c))
            }
            return .success(Leitura(novas: r, tenhoArquivo: fm.fileExists(atPath: macs.appendingPathComponent(meu).path)))
        } catch { return .failure(Falha(estado: falha(error))) }
    }

    nonisolated private static func gravar(_ c: Copia, em u: URL) -> Estado? {
        var erro: Error?, coordenacao: NSError?
        NSFileCoordinator().coordinate(writingItemAt: u, options: .forReplacing, error: &coordenacao) { u in
            do { try Store.encoder.encode(c).write(to: u, options: .atomic) } catch let e { erro = e }
        }
        return (erro ?? coordenacao).map(falha)
    }
}
