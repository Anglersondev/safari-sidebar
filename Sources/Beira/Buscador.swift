import SwiftUI

/// O que a Nova aba abre e quem faz as pesquisas do painel de busca. Google, enquanto a pessoa não escolher outro.
enum Buscador: String, CaseIterable, Identifiable {
    case google, bing, duckduckgo, yahoo, brave, ecosia, startpage, outro
    var id: String { rawValue }

    var nome: String {
        switch self {
        case .google: "Google"
        case .bing: "Bing"
        case .duckduckgo: "DuckDuckGo"
        case .yahoo: "Yahoo"
        case .brave: "Brave Search"
        case .ecosia: "Ecosia"
        case .startpage: "Startpage"
        case .outro: T("Outro site…")
        }
    }

    private var partes: (inicio: String, busca: String, campo: String) {
        switch self {
        case .google, .outro: ("https://www.google.com/", "https://www.google.com/search", "q")
        case .bing: ("https://www.bing.com/", "https://www.bing.com/search", "q")
        case .duckduckgo: ("https://duckduckgo.com/", "https://duckduckgo.com/", "q")
        case .yahoo: ("https://search.yahoo.com/", "https://search.yahoo.com/search", "p")
        case .brave: ("https://search.brave.com/", "https://search.brave.com/search", "q")
        case .ecosia: ("https://www.ecosia.org/", "https://www.ecosia.org/search", "q")
        case .startpage: ("https://www.startpage.com/", "https://www.startpage.com/sp/search", "query")
        }
    }

    /// Endereço da Nova aba. Um site escolhido que não dá para entender vira o Google.
    func inicio(site: String = Prefs.novaAbaSite) -> String {
        guard self == .outro, let s = Store.normalize(site), let u = URL(string: s),
              u.scheme?.hasPrefix("http") == true, u.host?.isEmpty == false else { return partes.inicio }
        return s
    }

    /// Endereço da pesquisa. Um site qualquer não sabe pesquisar: aí quem pesquisa é o Google.
    func pesquisa(_ texto: String) -> String {
        var c = URLComponents(string: partes.busca)!
        c.queryItems = [URLQueryItem(name: partes.campo, value: texto)]
        // O "+" solto numa pesquisa vira espaço ("c++" chegaria como "c").
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url!.absoluteString
    }

    /// Onde cada um responde com as sugestões, sempre no mesmo formato.
    func sugestoes(_ texto: String, idioma: String = Idioma.preferidoDoMac,
                   regiao: String? = Locale.autoupdatingCurrent.region?.identifier) -> String {
        let local = [("hl", idioma)] + (regiao.map { [("gl", $0)] } ?? [])
        let (base, campo, mais): (String, String, [(String, String)]) = switch self {
        case .google, .outro: ("https://suggestqueries.google.com/complete/search", "q", [("client", "firefox"), ("ie", "utf-8"), ("oe", "utf-8")] + local)
        case .bing: ("https://www.bing.com/osjson.aspx", "query", [("mkt", idioma)])
        case .duckduckgo: ("https://duckduckgo.com/ac/", "q", [("type", "list")])
        case .yahoo: ("https://search.yahoo.com/sugg/os", "command", [("output", "fxjson")])
        case .brave: ("https://search.brave.com/api/suggest", "q", [])
        case .ecosia: ("https://ac.ecosia.org/autocomplete", "q", [("type", "list")])
        case .startpage: ("https://www.startpage.com/osuggestions", "q", [])
        }
        var c = URLComponents(string: base)!
        c.queryItems = (mais + [(campo, texto)]).map { URLQueryItem(name: $0.0, value: $0.1) }
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url!.absoluteString
    }

    @MainActor static func abrirNovaAba() {
        if Prefs.novaAba == .busca { CommandPanelController.shared.show(novaAba: true); return }
        BrowserBridge.open(Prefs.buscador.inicio())
        // A aba aparece na barra logo, sem esperar a próxima leitura.
        Task { try? await Task.sleep(for: .milliseconds(500)); await AppState.shared.refreshTabs() }
    }
}

/// O que o clique em Nova aba faz: a barra de busca no meio da tela, como no Arc e no Spotlight, ou a página do buscador.
enum NovaAba: String, CaseIterable, Identifiable {
    case busca, pagina
    var id: String { rawValue }
    var nome: String { self == .busca ? T("Barra de busca, como no Spotlight") : T("Página do buscador") }
}

struct EscolhaDaNovaAba: View {
    @AppStorage("novaAba") private var novaAba = NovaAba.busca
    var body: some View {
        Picker(T("Ao clicar em Nova aba"), selection: $novaAba) { ForEach(NovaAba.allCases) { Text($0.nome).tag($0) } }
    }
}

/// Escolha do buscador, usada nos Ajustes e no clique com o botão direito em Nova aba.
struct EscolhaDoBuscador: View {
    @AppStorage("buscador") private var buscador = Buscador.google
    var body: some View {
        Picker(T("Buscador"), selection: $buscador) {
            ForEach(Buscador.allCases) { b in
                if b == .outro { Divider() }
                Text(b.nome).tag(b)
            }
        }
    }
}
