import AppKit
import Security

/// Instala e desinstala o próprio app, com um clique e sem janela do Terminal.
/// O trabalho pesado (assinatura local, cópia) é do `instalar.sh`, que vai dentro do app.
@MainActor
enum Instalador {
    enum Etapa: String { case assinatura = "#assinatura", assinado = "#assinado", instalado = "#instalado", configurar = "#configurar" }
    enum Falha: Error { case assinar, gravar, abrir }

    private static let ambiente = ProcessInfo.processInfo.environment
    private static var teste: Bool { ambiente["BEIRA_TESTE"] != nil }

    /// Aplicativos; sem permissão de administrador, a pasta Aplicativos da própria pessoa.
    static var destino: String {
        ambiente["BEIRA_DESTINO"] ?? (FileManager.default.isWritableFile(atPath: "/Applications") ? "/Applications" : NSHomeDirectory() + "/Applications")
    }

    /// Verdadeiro quando o app foi aberto do instalador (.dmg), de Downloads, ou só arrastado
    /// para Aplicativos: ainda falta a assinatura local, que faz o Mac lembrar das permissões.
    static var precisa: Bool {
        if ambiente["BEIRA_SEM_INSTALAR"] != nil { return false }
        let pasta = Bundle.main.bundleURL.deletingLastPathComponent().standardizedFileURL.path
        return !["/Applications", NSHomeDirectory() + "/Applications"].contains(pasta) || !assinaturaLocal
    }

    private static var assinaturaLocal: Bool {
        var codigo: SecStaticCode?, info: CFDictionary?
        guard SecStaticCodeCreateWithPath(Bundle.main.bundleURL as CFURL, [], &codigo) == errSecSuccess, let codigo,
              SecCodeCopySigningInformation(codigo, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let certs = (info as? [String: Any])?[kSecCodeInfoCertificates as String] as? [SecCertificate], let c = certs.first
        else { return false }
        return SecCertificateCopySubjectSummary(c) as String? == "Safari Sidebar local"
    }

    /// Fecha o app aberto, assina, copia para Aplicativos e abre a nova. Avisa cada etapa.
    static func instalar(_ aviso: (Etapa) -> Void) async throws {
        if !teste, !(await fecharOutras()) { throw Falha.gravar }
        guard let script = Bundle.main.path(forResource: "instalar", ofType: "sh") else { throw Falha.assinar }
        let p = Process(), saida = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = [script, Bundle.main.bundlePath, destino]
        p.standardOutput = saida
        p.standardError = FileHandle.nullDevice
        try p.run()
        var configurar = false
        for try await linha in saida.fileHandleForReading.bytes.lines {
            guard let e = Etapa(rawValue: linha) else { continue }
            if e == .configurar { configurar = true } else { aviso(e) }
        }
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw p.terminationStatus == 3 ? Falha.gravar : Falha.assinar }
        guard !teste else { return }
        let c = NSWorkspace.OpenConfiguration()
        c.createsNewApplicationInstance = true
        c.arguments = [configurar ? "--configurar" : "--atualizado"]
        let novo = URL(fileURLWithPath: destino + "/Safari Sidebar.app")
        do { _ = try await NSWorkspace.shared.openApplication(at: novo, configuration: c) }
        catch { NSWorkspace.shared.activateFileViewerSelecting([novo]); throw Falha.abrir }
        NSApp.terminate(nil)
    }

    private static func fecharOutras() async -> Bool {
        let outras = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        outras.forEach { $0.terminate() }
        for _ in 0..<20 where outras.contains(where: { !$0.isTerminated }) { try? await Task.sleep(for: .milliseconds(200)) }
        // Se a biblioteca não pôde ser salva, a janela de recuperação precisa continuar aberta.
        return outras.allSatisfy { $0.isTerminated }
    }

    // MARK: Desinstalar

    /// Pergunta, manda o app para a Lixeira e apaga as permissões. As abas salvas só vão se a pessoa marcar.
    static func desinstalar() {
        let a = NSAlert()
        a.messageText = T("Desinstalar o {app}")
        a.informativeText = T("O app vai para a Lixeira e as permissões são apagadas.")
        a.showsSuppressionButton = true
        a.suppressionButton?.title = T("Apagar também as abas salvas e os ajustes")
        a.addButton(withTitle: T("Desinstalar")).hasDestructiveAction = true
        a.addButton(withTitle: T("Cancelar"))
        guard a.runModal() == .alertFirstButtonReturn else { return }
        do { try remover(app: Bundle.main.bundleURL, dados: a.suppressionButton?.state == .on ? Store.shared.directory : nil) }
        catch { NSAlert(error: error).runModal(); return }
        exit(0)   // sem salvar de novo o que acabou de ir para a Lixeira
    }

    static func remover(app: URL, dados: URL?) throws {
        let fm = FileManager.default
        Store.shared.saveNow()
        try fm.trashItem(at: app, resultingItemURL: nil)
        if let dados, fm.fileExists(atPath: dados.path) { try fm.trashItem(at: dados, resultingItemURL: nil) }
        // Sem esta marca, instalar de novo mostra a configuração guiada: as permissões foram embora.
        let marca = ambiente["BEIRA_ASSINATURA"].map { URL(fileURLWithPath: $0) } ?? Store.shared.directory.appendingPathComponent("assinatura")
        try? fm.removeItem(at: marca.appendingPathComponent("instalado"))
        guard !teste, let id = Bundle.main.bundleIdentifier else { return }
        AppState.shared.launchAtLogin = false
        for servico in ["Accessibility", "AppleEvents"] {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil"); p.arguments = ["reset", servico, id]
            p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
            try? p.run(); p.waitUntilExit()
        }
        if dados != nil { UserDefaults.standard.removePersistentDomain(forName: id) }
    }
}
