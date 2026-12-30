import SwiftUI

/// Texto no idioma escolhido. A chave é o próprio texto em português; %1, %2… são os valores.
/// As traduções ficam em idiomas/*.txt e viram <idioma>.lproj no build.
func T(_ chave: String, _ valores: Any...) -> String {
    var s = Idioma.pacote.localizedString(forKey: chave, value: chave, table: nil)
    // Em árabe e hebraico, isola cada nome e valor para a frase não sair com a ordem trocada.
    let (abre, fecha) = Idioma.direcao == .rightToLeft ? ("\u{2068}", "\u{2069}") : ("", "")
    if s.contains("{") {
        s = s.replacingOccurrences(of: "{app}", with: abre + Idioma.app + fecha)
        // Itens do Safari e dos Ajustes do Mac: com o nome que aparece neste Mac, seja qual for o idioma do app.
        for n in ["eventos", "recursos", "avancado", "desenvolvedor", "automacao", "acessibilidade", "sempre", "perguntar", "escolherApps", "acessoDisco", "escolherPastas"] where s.contains("{\(n)}") {
            s = s.replacingOccurrences(of: "{\(n)}", with: abre + Idioma.doMac(n) + fecha)
        }
    }
    for (i, v) in valores.enumerated() { s = s.replacingOccurrences(of: "%\(i + 1)", with: "\(abre)\(v)\(fecha)") }
    return s
}

enum Idioma {
    /// O nome do app aparece nos textos só por aqui (vem do Info.plist).
    static let app = Bundle.main.infoDictionary?["CFBundleDisplayName"] as? String ?? "Safari Sidebar"

    /// Idiomas que vieram no app, pelo nome que cada um dá a si mesmo.
    static let disponiveis: [(codigo: String, nome: String)] = Bundle.main.localizations
        .filter { $0 != "Base" }
        .map { c in (c, (Locale(identifier: c).localizedString(forIdentifier: c) ?? c).capitalizedPrimeira) }
        .sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending }

    /// Primeira opção da lista de idiomas.
    static let principal = "en"
    /// Escolha que segue o idioma do Mac.
    static let automatico = "auto"
    static var escolhido: String { UserDefaults.standard.string(forKey: "idioma") ?? automatico }

    private(set) nonisolated(unsafe) static var codigo = resolver()
    private(set) nonisolated(unsafe) static var pacote = abrir(codigo)
    private static let pacoteDoMac = abrir(idiomaDoMac())
    /// Como o macOS chama um botão ou item, no idioma do Mac (idiomas/apple.json).
    static func doMac(_ n: String) -> String {
        pacoteDoMac.localizedString(forKey: n == "acessibilidade" ? Acesso.nomeNoMac : n, value: n, table: "Apple")
    }

    static var locale: Locale { Locale(identifier: codigo) }
    static var direcao: LayoutDirection {
        Locale.Language(identifier: codigo).characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
    }

    @MainActor static func escolher(_ c: String) {
        let d = UserDefaults.standard
        d.set(c, forKey: "idioma")
        alinharSistema()
        codigo = resolver(); pacote = abrir(codigo)
        AppState.shared.idioma = codigo
    }

    /// Faz as janelas do próprio macOS (abrir, salvar, cores) usarem o mesmo idioma. Vale a partir da abertura.
    static func alinharSistema() {
        let d = UserDefaults.standard
        if escolhido == automatico { d.removeObject(forKey: "AppleLanguages") } else { d.set([escolhido], forKey: "AppleLanguages") }
    }

    private static func resolver() -> String {
        Bundle.main.localizations.contains(escolhido) ? escolhido : idiomaDoMac()
    }

    static var preferidoDoMac: String {
        let idiomas = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleLanguages"] as? [String]
        return idiomas?.first ?? Locale.preferredLanguages.first ?? "en"
    }

    private static func idiomaDoMac() -> String {
        // Inglês primeiro: é o que vale quando o idioma do Mac não está na lista.
        let tem = Bundle.main.localizations.filter { $0 != "Base" }.sorted { a, b in a == "en" && b != "en" }
        // Lê a preferência global: a do app pode ter ficado de uma escolha anterior.
        let doMac = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleLanguages"] as? [String]
        return Bundle.preferredLocalizations(from: tem, forPreferences: doMac ?? Locale.preferredLanguages).first ?? "pt-BR"
    }

    private static func abrir(_ c: String) -> Bundle {
        Bundle.main.path(forResource: c, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
    }
}

private extension String {
    var capitalizedPrimeira: String { prefix(1).localizedUppercase + dropFirst() }
}

extension View {
    /// Direção e formatos do idioma escolhido; troca na hora quando a pessoa muda nos Ajustes.
    func noIdioma() -> some View { modifier(NoIdioma()) }
}

private struct NoIdioma: ViewModifier {
    @ObservedObject private var state = AppState.shared
    func body(content: Content) -> some View {
        content.id(state.idioma)
            .environment(\.layoutDirection, Idioma.direcao)
            .environment(\.locale, Idioma.locale)
    }
}
