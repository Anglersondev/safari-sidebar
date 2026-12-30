import AppKit
import SwiftUI

/// Avisa quando sai uma versão nova. Uma vez por dia pergunta ao GitHub qual é a última, sem mandar nada sobre a pessoa
/// nem sobre o Mac. Não baixa nem instala nada: o botão abre a página de download.
@MainActor
final class Novidade: ObservableObject {
    static let shared = Novidade()
    static let pergunta = URL(string: "https://api.github.com/repos/Anglersondev/safari-sidebar/releases/latest")!
    static let pagina = URL(string: "https://github.com/Anglersondev/safari-sidebar/releases/latest")!

    enum Estado: Equatable { case parado, procurando, emDia, falhou }
    @Published private(set) var versao: String?
    @Published private(set) var estado = Estado.parado
    private var timer: Timer?

    /// "v1.2" é mais nova que "1.1.9"? Compara número por número.
    nonisolated static func maisNova(_ a: String, que b: String) -> Bool {
        func partes(_ s: String) -> [Int] {
            s.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")).split(separator: "-")[...].first.map { $0.split(separator: ".").map { Int($0) ?? 0 } } ?? []
        }
        let x = partes(a), y = partes(b)
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }

    nonisolated static func ler(_ d: Data) -> String? {
        struct R: Decodable { let tag_name: String; let draft: Bool?; let prerelease: Bool? }
        guard let r = try? JSONDecoder().decode(R.self, from: d), r.draft != true, r.prerelease != true, r.tag_name.contains(where: \.isNumber) else { return nil }
        return r.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
    }

    func comecar() {
        guard timer == nil else { return }
        mostrar(UserDefaults.standard.string(forKey: "versaoVista"))
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in MainActor.assumeIsolated { Novidade.shared.talvez() } }
        timer?.tolerance = 600
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { MainActor.assumeIsolated { Novidade.shared.talvez() } }
    }

    private func talvez() {
        let d = UserDefaults.standard
        guard Prefs.avisarVersao, Date().timeIntervalSince(d.object(forKey: "procurouVersao") as? Date ?? .distantPast) > 86_400 else { return }
        Task { await procurar() }
    }

    func procurar() async {
        guard estado != .procurando else { return }
        estado = .procurando
        var p = URLRequest(url: Self.pergunta, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        p.setValue("Safari-Sidebar", forHTTPHeaderField: "User-Agent")
        p.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let s = URLSession(configuration: .ephemeral)
        defer { s.finishTasksAndInvalidate() }
        UserDefaults.standard.set(Date(), forKey: "procurouVersao")
        guard let (d, r) = try? await s.data(for: p), (r as? HTTPURLResponse)?.statusCode == 200, let v = Self.ler(d) else { estado = .falhou; return }
        UserDefaults.standard.set(v, forKey: "versaoVista")
        mostrar(v)
        estado = .emDia
    }

    private func mostrar(_ v: String?) { versao = v.flatMap { Self.maisNova($0, que: Sobre.versao) ? $0 : nil } }

    var dispensada: Bool { versao != nil && UserDefaults.standard.string(forKey: "versaoDispensada") == versao }
    func dispensar() { UserDefaults.standard.set(versao, forKey: "versaoDispensada"); objectWillChange.send() }
    func baixar() { NSWorkspace.shared.open(Self.pagina) }
}

/// Embaixo da barra, só quando há versão nova.
struct AvisoDeVersao: View {
    @ObservedObject private var n = Novidade.shared
    @AppStorage("avisarVersao") private var avisar = true
    @Environment(\.colorScheme) private var cs
    var body: some View {
        if avisar, let v = n.versao, !n.dispensada {
            HStack(spacing: 6) {
                Image(systemName: "arrow.down.circle.fill").font(.system(size: 14)).foregroundStyle(Color.accentColor)
                Text(T("Versão nova: %1", v)).font(.barra(12.5, .medium)).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 2)
                Button(T("Baixar")) { n.baixar() }
                    .buttonStyle(.plain).font(.barra(12, .semibold)).padding(.horizontal, 10).frame(height: 24).background(Theme.fill(.selected, cs), in: Capsule())
                IconButton("xmark", size: 9, help: T("Agora não")) { n.dispensar() }
            }
            .padding(.leading, 10).padding(.trailing, 4).frame(height: 36)
            .background(Theme.fill(.tile, cs), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .padding(.horizontal, 8).padding(.top, 4)
        }
    }
}

/// Na aba Sobre.
struct LinhaDaVersao: View {
    @ObservedObject private var n = Novidade.shared
    @AppStorage("avisarVersao") private var avisar = true
    var body: some View {
        Linha("bell", T("Avisar quando sair versão nova"), T("Pergunta ao GitHub uma vez por dia. Não envia nada sobre você."), direita: {
            Pilula(nome: T("Avisar quando sair versão nova"), ligado: $avisar)
        })
        Separador()
        Linha("arrow.down.circle", n.versao.map { T("Versão nova: %1", $0) } ?? T("Procurar versão nova"), situacao, ancora: T("Procurar versão nova"), direita: {
            if n.versao != nil { Button(T("Baixar")) { n.baixar() } } else { Button(T("Procurar")) { Task { await n.procurar() } }.disabled(n.estado == .procurando) }
        })
    }
    private var situacao: String? {
        if n.versao != nil { return nil }
        switch n.estado {
        case .parado: return nil
        case .procurando: return T("Procurando…")
        case .emDia: return T("Você já tem a versão mais nova.")
        case .falhou: return T("Não consegui conferir agora. Tente mais tarde.")
        }
    }
}
