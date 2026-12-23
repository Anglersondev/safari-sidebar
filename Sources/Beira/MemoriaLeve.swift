import Foundation
import AppKit

/// Memória Leve: porte nativo do userscript "Safari Memória Leve" do usuário.
/// Mesmas regras (exceções, sites intensivos, três níveis, tempos, suspender ou recarregar, por aba ou por site,
/// proteções de formulário e mídia, limitação de rede no nível Alto), mas a suspensão é um descarte de verdade:
/// a aba fecha no navegador (libera o processo e a RAM) e continua na barra, esmaecida, para reabrir com um
/// clique na mesma posição de rolagem.
enum Modo: String, Codable { case susp, rec }

struct RegraSite: Codable, Equatable {
    var tempo: Int?       // segundos; 0 = desligado; nil = herda
    var modo: Modo?
    var nivel: Int?       // 0 baixo, 1 médio, 2 alto
    var pausa = false
}

struct MemoriaConfig: Codable, Equatable {
    /// Tempo padrão em segundo plano até suspender. Igual ao script: desligado (0), só economiza.
    var padrao = 0
    /// Economia sem suspender em todo site: 0 Baixo, 1 Médio, 2 Alto. Os sites pesados usam Alto.
    var nivelPadrao = 1
    /// 2: padrão do script (sem suspender). Configurações antigas vinham com 30 min.
    /// 3: vídeo, música e chamadas saíram das exceções e ganharam regra própria (`midia`).
    /// 4: economia forte (Médio) sem suspender nada; suspender é só para quem liga.
    var revisao = 4
    /// Zoom, Teams e Discord ficam aqui porque avisam de mensagens: fechar a aba calaria os avisos.
    var excecoes = ["zoom.us", "teams.microsoft.com", "discord.com"]
    /// Sites em que nada é mexido enquanto há som, câmera ou microfone; em silêncio, a aba é suspensa.
    var midia = MemoriaConfig.sitesDeMidia
    static let sitesDeMidia = ["youtube.com", "youtu.be", "spotify.com", "meet.google.com"]
    /// Segundos em silêncio, em segundo plano, até suspender um site de `midia`. 0 = nunca.
    var tempoMidia = 0
    var intensivos = ["adsmanager.facebook.com", "chatgpt.com", "publish.mlabs.io"]
    var sites: [String: RegraSite] = [:] // por host
    var abas: [String: RegraSite] = [:]  // por URL ("Esta aba")
    var alvoAba: Set<String> = []        // URLs em que o painel aplica "Esta aba"
    // Proteções e limpeza do script, agora opcionais (todas ligadas por padrão).
    var protegerMidia = true             // não suspende/recarrega com mídia tocando
    var protegerEdicao = true            // não suspende/recarrega com formulário editado ou campo em uso
    var limpeza = true                   // economia sem suspender (níveis Baixo/Médio/Alto)

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let p = MemoriaConfig()
        padrao = try c.decodeIfPresent(Int.self, forKey: .padrao) ?? p.padrao
        nivelPadrao = min(2, max(0, try c.decodeIfPresent(Int.self, forKey: .nivelPadrao) ?? p.nivelPadrao))
        revisao = try c.decodeIfPresent(Int.self, forKey: .revisao) ?? 1
        if revisao < 2 {
            // Pedido do usuário: economia em todo site, sem suspender, como no script.
            if padrao == 1800 { padrao = 0 }
        }
        excecoes = try c.decodeIfPresent([String].self, forKey: .excecoes) ?? p.excecoes
        midia = try c.decodeIfPresent([String].self, forKey: .midia) ?? p.midia
        tempoMidia = max(0, try c.decodeIfPresent(Int.self, forKey: .tempoMidia) ?? p.tempoMidia)
        if revisao < 3 {
            // Só muda de lista o que ainda estava nas exceções: quem tirou um site de lá quis a regra normal.
            midia = Self.sitesDeMidia.filter(excecoes.contains)
            excecoes.removeAll(where: Self.sitesDeMidia.contains)
        }
        if revisao < 4 {
            if revisao == 3 && tempoMidia == 900 { tempoMidia = 0 }   // era o padrão da 3, não uma escolha
            if nivelPadrao == 0 { nivelPadrao = 1 }
            revisao = 4
        }
        intensivos = try c.decodeIfPresent([String].self, forKey: .intensivos) ?? p.intensivos
        sites = try c.decodeIfPresent([String: RegraSite].self, forKey: .sites) ?? [:]
        abas = try c.decodeIfPresent([String: RegraSite].self, forKey: .abas) ?? [:]
        alvoAba = try c.decodeIfPresent(Set<String>.self, forKey: .alvoAba) ?? []
        protegerMidia = try c.decodeIfPresent(Bool.self, forKey: .protegerMidia) ?? true
        protegerEdicao = try c.decodeIfPresent(Bool.self, forKey: .protegerEdicao) ?? true
        limpeza = try c.decodeIfPresent(Bool.self, forKey: .limpeza) ?? true
    }
}

@MainActor
final class MemoriaLeve: ObservableObject {
    static let shared = MemoriaLeve()

    static let atrasos = [45, 10, 5]                                  // segundos até a limpeza por nível
    static let tempos = [30, 60, 120, 180, 300, 600, 1200, 1800, 3600]
    static let maximo = 2_147_483                                     // mesmo teto do script (35.791 min)
    static let ajudaNivel = ["Depois de 45 segundos, solta algumas imagens que não estão à vista.", "Depois de 10 segundos, solta mais imagens e os vídeos sem som.",
                             "Depois de 5 segundos, pausa também a internet da aba. Pode interromper algo que o site esteja enviando."]

    @Published var config: MemoriaConfig { didSet { save() } }
    /// Navegadores em que o JavaScript dos Eventos Apple está liberado (nil = ainda não testado).
    @Published var jsPermitido: [Browser: Bool] = [:]
    @Published var resumo: [String: String] = [:]   // por URL: última ação, para o painel
    @Published var status: String?                  // confirmação da última mudança no painel

    private struct Estado { var ocultaDesde: Date?; var limpou = false; var agiu = false; var preparado = false
        var proxima = Date.distantPast }   // quando vale a pena perguntar de novo à página
    private var estados: [String: Estado] = [:]
    private var jsTeste: [Browser: Date] = [:]
    private var timer: Timer?
    private let url: URL

    init() {
        url = Store.shared.directory.appendingPathComponent("memoria.json")
        config = (try? JSONDecoder().decode(MemoriaConfig.self, from: Data(contentsOf: url))) ?? MemoriaConfig()
    }

    var excecoes: [String] { get { config.excecoes } set { config.excecoes = newValue } }
    var intensivos: [String] { get { config.intensivos } set { config.intensivos = newValue } }

    private func save() { try? JSONEncoder().encode(config).write(to: url, options: .atomic) }

    // MARK: Regras (mesma precedência do script: aba > site > padrão)

    static func pertence(_ h: String, _ d: String) -> Bool { h == d || h.hasSuffix("." + d) }
    static func host(_ url: String) -> String { URL(string: url)?.host?.lowercased() ?? "" }

    func excecao(_ host: String) -> Bool { config.excecoes.contains { Self.pertence(host, $0) } }
    /// Site de vídeo, música ou chamada. As exceções mandam mais: lá, nem suspender.
    func deMidia(_ host: String) -> Bool { !excecao(host) && config.midia.contains { Self.pertence(host, $0) } }
    func tempoPadrao(_ url: String) -> Int { deMidia(Self.host(url)) ? config.tempoMidia : config.padrao }
    func naAba(_ url: String) -> Bool { config.alvoAba.contains(url) }
    private func site(_ host: String) -> RegraSite { config.sites[host] ?? RegraSite() }
    private func aba(_ url: String) -> RegraSite? { naAba(url) ? config.abas[url] : nil }

    /// Do mais específico para o geral: esta aba, este site, o espaço ou a pasta onde está salvo, os Ajustes.
    func tempo(_ url: String) -> Int {
        let h = Self.host(url)
        return aba(url)?.tempo ?? site(h).tempo ?? tempoDoLugar(url) ?? tempoPadrao(url)
    }

    private func tempoDoLugar(_ url: String) -> Int? {
        let app = AppState.shared
        let espaco = app.liveTabs.first { $0.url == url }.flatMap(app.espaco(de:)) ?? Store.shared.active.id
        let biblioteca = Store.shared.library
        return Self.tempoDoLugar(url, em: biblioteca.spaces, espaco: espaco, enfeites: biblioteca.pastasDoSafari ?? [:], safari: FavoritosDoSafari.shared.itens)
    }

    /// O tempo do espaço vale só para os links soltos nele, o da pasta só para os links dela, e o dos Favoritos
    /// só para os soltos neles. Vale primeiro o espaço da aba. Em dois lugares, fica o que suspende mais tarde.
    nonisolated static func tempoDoLugar(_ url: String, em espacos: [Space], espaco: UUID?,
                                         enfeites: [String: Enfeite] = [:], safari: [ItemDoSafari] = []) -> Int? {
        let nosEspacos = espacos.contains { $0.suspender != nil || $0.folders.contains { $0.suspender != nil } }
        let nosDoSafari = enfeites.values.contains { $0.suspender != nil }
        guard nosEspacos || nosDoSafari else { return nil }
        let chave = url.urlKey
        let achados = espacos.map { s in (s, s.links.filter { !$0.isTrashed && !$0.pinned && $0.url.urlKey == chave }) }.filter { !$0.1.isEmpty }
        let daqui = achados.filter { $0.0.id == espaco }
        var tempos = (daqui.isEmpty ? achados : daqui).flatMap { s, links in
            links.compactMap { l -> Int? in
                if let pasta = l.folderID { return s.folders.first { $0.id == pasta }?.suspender }
                return s.suspender
            }
        }
        if nosDoSafari {
            let solto = enfeites[PastaRef.dosFavoritos]?.suspender
            if let solto, espacos.contains(where: { $0.links.contains { $0.pinned && !$0.isTrashed && $0.url.urlKey == chave } }) { tempos.append(solto) }
            // Como aparece na barra: sem o que foi tirado, e o conteúdo de uma pasta solta vale como o do lugar em que está.
            func procurar(_ itens: [ItemDoSafari], _ tempo: Int?) {
                for i in itens where enfeites[i.chave]?.oculto != true {
                    if let filhos = i.filhos { procurar(filhos, enfeites[i.id]?.solta == true ? tempo : enfeites[i.id]?.suspender) }
                    else if let tempo, i.url?.urlKey == chave { tempos.append(tempo) }
                }
            }
            procurar(safari, solto)
        }
        return tempos.contains(0) ? 0 : tempos.max()
    }
    func nivel(_ url: String) -> Int {
        let h = Self.host(url)
        return aba(url)?.nivel ?? site(h).nivel ?? (config.intensivos.contains { Self.pertence(h, $0) } ? 2 : config.nivelPadrao)
    }
    func modo(_ url: String) -> Modo { aba(url)?.modo ?? site(Self.host(url)).modo ?? .susp }
    func pausado(_ url: String) -> Bool { site(Self.host(url)).pausa }

    /// Valor explícito no alvo atual (para o botão "Padrão"/"Do site" do painel).
    func tempoExplicito(_ url: String) -> Int? { naAba(url) ? config.abas[url]?.tempo : config.sites[Self.host(url)]?.tempo }

    func ajustar(_ url: String, _ mudar: (inout RegraSite) -> Void) {
        let nivelAntes = nivel(url)
        if naAba(url) {
            var r = config.abas[url] ?? RegraSite(); mudar(&r); config.abas[url] = r
            status = T("Vale só para esta aba.")
        } else {
            let h = Self.host(url)
            let antes = config.sites[h] ?? RegraSite()
            var r = antes; mudar(&r); config.sites[h] = r
            // Como no script: o que muda no site deixa de ser sobrescrito pela aba.
            if var a = config.abas[url] {
                if r.tempo != antes.tempo || r.tempo == nil { a.tempo = nil }
                if r.modo != antes.modo || r.modo == nil { a.modo = nil }
                if r.nivel != antes.nivel { a.nivel = nil }
                config.abas[url] = a
            }
            status = T("Vale para todo este site.")
        }
        estados[url]?.agiu = false
        estados[url]?.ocultaDesde = nil
        reaplicar(url, restaurar: nivelAntes != nivel(url))
    }

    func escolher(_ url: String, aba: Bool) {
        guard aba != naAba(url) else { return }
        let nivelAntes = nivel(url)
        if aba { config.alvoAba.insert(url) } else { config.alvoAba.remove(url) }
        status = nil
        reaplicar(url, restaurar: nivelAntes != nivel(url))
    }

    func alternarPausa(_ url: String) {
        let h = Self.host(url)
        var r = config.sites[h] ?? RegraSite(); r.pausa.toggle(); config.sites[h] = r
        status = r.pausa ? T("Automático pausado neste site") : T("Automático ativado neste site")
        reaplicar(url, restaurar: r.pausa)
    }

    /// Aceita o que a pessoa colar: endereço completo, "www.site.com", vários separados por vírgula,
    /// espaço ou linha. Devolve só os domínios válidos, sem "www." e sem repetir.
    nonisolated static func dominios(_ texto: String) -> [String] {
        var saida: [String] = []
        for parte in texto.lowercased().split(whereSeparator: { ",; \n\t".contains($0) }) {
            var s = String(parte).trimmingCharacters(in: .whitespaces)
            if s.contains("://"), let h = URL(string: s)?.host { s = h }
            if let barra = s.firstIndex(where: { "/?#:".contains($0) }) { s = String(s[..<barra]) }
            if s.hasPrefix("www.") { s.removeFirst(4) }
            while s.hasPrefix(".") { s.removeFirst() }
            while s.hasSuffix(".") { s.removeLast() }
            let ok = s.contains(".") && s.allSatisfy { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" }
            if ok && !saida.contains(s) { saida.append(s) }
        }
        return saida
    }

    func adicionarExcecao(_ url: String) {
        let h = Self.host(url).replacingOccurrences(of: "www.", with: "")
        if !h.isEmpty && !excecao(h) { config.excecoes.append(h) }
        reaplicar(url, restaurar: true)
    }

    func removerExcecao(_ url: String) {
        let h = Self.host(url)
        config.excecoes.removeAll { Self.pertence(h, $0) }
    }

    /// Mesma ideia do `reprogramar()` do script: ao mudar o nível ou pausar, devolve o que foi limpo
    /// e liga ou desliga a limitação de rede na aba aberta.
    private func reaplicar(_ url: String, restaurar: Bool) {
        estados[url]?.limpou = false
        guard let t = AppState.shared.liveTabs.first(where: { $0.url == url }), jsLiberado(t.browser) else { return }
        let ativo = config.limpeza && nivel(url) == 2 && !pausado(url) && !excecao(Self.host(url)) && !deMidia(Self.host(url))
        Task {
            if restaurar { _ = await js(t, Self.jsRestaurar) }
            _ = await js(t, Self.jsPreparar(rede: ativo))
        }
    }

    // MARK: Motor (o script usa um temporizador por aba; aqui uma passada cobre todas, no ritmo de `Ritmo.memoria`)

    func start() {
        marcar()
        guard olho == nil else { return }
        // O navegador voltou para a frente: não espera o fim da pausa longa.
        olho = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if Self.navegadorNaFrente { self?.marcar() } }
        }
    }

    private var olho: NSObjectProtocol?
    private static var navegadorNaFrente: Bool { NSWorkspace.shared.frontmostApplication?.bundleIdentifier.flatMap(Browser.init(rawValue:)) != nil }

    private func marcar() {
        timer?.invalidate()
        let t = Ritmo.memoria(navegadorNaFrente: Self.navegadorNaFrente, poupando: Ritmo.poupando)
        timer = Timer.scheduledTimer(withTimeInterval: t, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { _ = Task { await self?.tick(); self?.marcar() } }
        }
        timer?.tolerance = t / 10
    }

    private var rodando = false

    private func jsLiberado(_ b: Browser) -> Bool {
        jsPermitido[b] != false || Date().timeIntervalSince(jsTeste[b] ?? .distantPast) > 60
    }

    func tick() async {
        guard Prefs.liveTabs, !rodando, !Browser.running.isEmpty else { return }
        rodando = true; defer { rodando = false }
        let abas = await BrowserBridge.liveTabs(Browser.running)
        let agora = Date()
        var vistas = Set<String>()
        for t in abas {
            let k = t.url
            vistas.insert(k)
            var e = estados[k] ?? Estado()
            let host = Self.host(t.url)
            let ativa = t.url.hasPrefix("http") && !excecao(host) && !pausado(t.url)
            let midia = deMidia(host)
            // Prepara a página assim que aparece: anota campos editados e, no Alto, a limitação de rede.
            if !e.preparado && t.url.hasPrefix("http") && !excecao(host) && jsLiberado(t.browser) {
                if await js(t, Self.jsPreparar(rede: ativa && !midia && config.limpeza && nivel(t.url) == 2)) != nil { e.preparado = true }
            }
            if t.active {
                if e.limpou { await restaurar(t) }
                estados[k] = Estado(preparado: e.preparado)
                continue
            }
            if e.ocultaDesde == nil { e.ocultaDesde = agora }
            estados[k] = e
            guard ativa else { continue }
            // Vídeo, música e chamada: o tempo só conta em silêncio. Sem poder conferir, conta como som.
            if midia && tempo(t.url) > 0 && !e.agiu && agora >= e.proxima {
                estados[k]?.proxima = agora.addingTimeInterval(Self.intervalo)
                if jsLiberado(t.browser), await calada(t) {} else { e.ocultaDesde = agora; estados[k]?.ocultaDesde = agora }
            }
            let decorrido = Int(agora.timeIntervalSince(e.ocultaDesde!))
            let nv = nivel(t.url)
            let tp = tempo(t.url)
            if tp > 0 && decorrido >= tp && !e.agiu && (midia || agora >= e.proxima) {
                if await executar(t, modo: modo(t.url), manual: false) { estados[k]?.agiu = true; continue }
                estados[k]?.proxima = agora.addingTimeInterval(Self.intervalo)
            }
            if !midia && config.limpeza && !e.limpou && decorrido >= Self.atrasos[nv] && jsLiberado(t.browser) {
                // Adiada (som tocando, campo em uso): tenta de novo depois, em vez de desistir até a próxima visita.
                if await liberar(t, nivel: nv) { estados[k]?.limpou = true }
                else { estados[k]?.ocultaDesde = agora.addingTimeInterval(Self.intervalo - Double(Self.atrasos[nv])) }
            }
        }
        estados = estados.filter { vistas.contains($0.key) }
    }

    // MARK: JavaScript nas abas

    /// Executa e registra se o navegador permite JavaScript dos Eventos Apple. nil = não rodou.
    private func js(_ t: LiveTab, _ code: String) async -> String? {
        switch await BrowserBridge.runJS(t.browser, window: t.window, index: t.index, url: t.url, js: code) {
        case .ok(let r): if jsPermitido[t.browser] != true { jsPermitido[t.browser] = true }; return r
        case .notAllowed: jsPermitido[t.browser] = false; jsTeste[t.browser] = Date(); return nil
        case .moved: return nil
        }
    }

    static let intervalo: TimeInterval = 30

    /// Resposta de `jsImpedimento`: motivo|rolagem|posição|duração|quantos elementos de mídia.
    struct Pagina: Equatable {
        var motivo = "", rolagem: Int?, posicao: Int?, elementos = 0
        init(_ r: String) {
            let p = r.components(separatedBy: "|")
            motivo = p.first ?? ""
            rolagem = p.count > 1 ? Int(p[1]) : nil
            if p.count > 4, let t = Int(p[2]), let d = Int(p[3]), t > 5, d - t > 10 { posicao = t }
            elementos = p.count > 4 ? Int(p[4]) ?? 0 : 0
        }
    }

    /// Trava dos sites de vídeo, música e chamada. Microfone ligado no navegador segura todos eles. Se a página
    /// não mostra nenhum elemento de mídia, o som que o navegador toca pode ser dela: também segura.
    nonisolated static func segura(elementos: Int, som: Bool, microfone: Bool) -> Bool { microfone || (som && elementos == 0) }

    private func ocupada(_ p: Pagina, _ b: Browser) -> Bool {
        let u = Som.usando(b)
        return Self.segura(elementos: p.elementos, som: u.som, microfone: u.microfone)
    }

    private func calada(_ t: LiveTab) async -> Bool {
        guard let r = await js(t, Self.jsImpedimento(midia: true, edicao: false)) else { return false }
        let p = Pagina(r)
        return p.motivo.isEmpty && !ocupada(p, t.browser)
    }

    // MARK: Ações

    /// Suspender (fecha e guarda na barra) ou recarregar. Respeita as proteções do script;
    /// numa ação manual com impedimento, pergunta antes, como o `confirm()` do script.
    @discardableResult
    func executar(_ t: LiveTab, modo: Modo, manual: Bool) async -> Bool {
        var pagina = Pagina("")
        let midia = deMidia(Self.host(t.url))
        switch await BrowserBridge.runJS(t.browser, window: t.window, index: t.index, url: t.url, js: Self.jsImpedimento(midia: config.protegerMidia || midia, edicao: config.protegerEdicao)) {
        case .moved: return false
        case .notAllowed:
            jsPermitido[t.browser] = false; jsTeste[t.browser] = Date()
            // Sem JavaScript não dá para conferir mídia e formulários: no automático, só abas já salvas.
            let k = t.url.urlKey
            let salva = Store.shared.library.spaces.flatMap(\.links).contains { !$0.isTrashed && $0.url.urlKey == k }
            if !manual && (midia || !salva || modo == .rec) {
                resumo[t.url] = T("Ainda não: sem “{eventos}” não sei se há algo tocando ou escrito na página.")
                return false
            }
        case .ok(let r):
            if jsPermitido[t.browser] != true { jsPermitido[t.browser] = true }
            pagina = Pagina(r)
            let motivo = pagina.motivo.isEmpty && midia && ocupada(pagina, t.browser) ? "há som, vídeo ou chamada" : pagina.motivo
            if !motivo.isEmpty {
                if !manual { resumo[t.url] = T("Ainda não: %1.", T(motivo)); return false }
                if !confirmar(motivo) { return false }
            }
        }
        let hora = Date().formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: Idioma.locale))
        switch modo {
        case .susp:
            Store.shared.park(title: t.title.replacingOccurrences(of: "💤 ", with: ""), url: t.url, scrollY: pagina.rolagem, midia: pagina.posicao, espaco: AppState.shared.espaco(de: t))
            BrowserBridge.close(t)
            resumo[t.url] = T("Suspensa às %1.", hora)
        case .rec:
            _ = await js(t, "location.reload();'ok'")
            resumo[t.url] = T("Recarregada às %1.", hora)
            estados[t.url]?.limpou = false
            estados[t.url]?.preparado = false
        }
        Task { try? await Task.sleep(for: .milliseconds(400)); await AppState.shared.refreshTabs() }
        return true
    }

    private func confirmar(_ motivo: String) -> Bool {
        let a = NSAlert()
        a.messageText = T("Atenção: %1.", T(motivo))
        a.informativeText = T("Você pode perder o que escreveu ou parar o que está tocando. Continuar?")
        a.addButton(withTitle: T("Continuar"))
        a.addButton(withTitle: T("Cancelar"))
        NSApp.activate(ignoringOtherApps: true)
        return a.runModal() == .alertFirstButtonReturn
    }

    /// `false` quando a página pediu para adiar.
    @discardableResult
    func liberar(_ t: LiveTab, nivel: Int) async -> Bool {
        // Nos sites de vídeo, música e chamada a limpeza não entra: só a aba inteira, e em silêncio.
        guard !deMidia(Self.host(t.url)) else { resumo[t.url] = T("Sem mexer no áudio: nada muda enquanto houver som ou chamada."); return true }
        let js = Self.jsLiberar(nivel: nivel, midia: config.protegerMidia, edicao: config.protegerEdicao)
        guard let r = await self.js(t, js), !r.isEmpty else { return true }
        resumo[t.url] = Self.traduzir(r)
        return !r.hasPrefix("adiada")
    }

    /// O script da página devolve só a chave (e números); o texto sai no idioma do app.
    static func traduzir(_ r: String) -> String {
        let p = r.components(separatedBy: "|")
        switch p[0] {
        case "adiada" where p.count > 1: return T("Ainda não: %1.", T(p[1]))
        case "limpou" where p.count > 4:
            let s = T("Imagens: %1 · vídeos: %2 · anúncios e afins: %3", p[1], p[2], p[3])
            return p[4].isEmpty ? s : s + ". " + T(p[4])
        default: return T(r)
        }
    }

    func restaurar(_ t: LiveTab) async {
        if let r = await js(t, Self.jsRestaurar), !r.isEmpty { resumo[t.url] = Self.traduzir(r) }
    }

    /// Aba da frente do navegador ao lado (para o painel e os atalhos).
    var abaAtual: LiveTab? {
        let b = BrowserBridge.preferred
        return AppState.shared.liveTabs.first { $0.active && $0.window == 1 && $0.browser == b }
    }

    // Ações numa aba qualquer (opções da folha na linha da aba)
    func suspender(_ t: LiveTab) {
        Task { if await executar(t, modo: .susp, manual: true) { AppState.shared.show(T("Aba suspensa · memória liberada")) } }
    }
    func recarregar(_ t: LiveTab) { Task { await executar(t, modo: .rec, manual: true) } }
    func liberarAba(_ t: LiveTab) { Task { await liberar(t, nivel: nivel(t.url)) } }
    func restaurarAba(_ t: LiveTab) { Task { await restaurar(t) } }

    func suspenderAgora() {
        guard let t = abaAtual else { return AppState.shared.show(T("Nenhuma aba aberta na frente")) }
        Task { if await executar(t, modo: .susp, manual: true) { AppState.shared.show(T("Aba suspensa · memória liberada")) } }
    }

    func recarregarAgora() {
        guard let t = abaAtual else { return }
        Task { await executar(t, modo: .rec, manual: true) }
    }

    func liberarAgora() {
        guard let t = abaAtual else { return }
        Task { await liberar(t, nivel: nivel(t.url)) }
    }

    func restaurarAgora() {
        guard let t = abaAtual else { return }
        Task { await restaurar(t) }
    }

    /// Ao reabrir uma aba suspensa, volta para a mesma rolagem.
    func restaurarRolagem(_ y: Int?, url: String) {
        guard let y, y > 0, let b = BrowserBridge.preferred else { return }
        Task {
            for _ in 0..<10 {
                try? await Task.sleep(for: .milliseconds(600))
                if case .ok(let r) = await BrowserBridge.runJSFront(b, js: "(function(){if(location.href.indexOf(\(BrowserBridge.asString(String(url.prefix(60)))))!==0||document.readyState==='loading')return 'n';if(scrollY<10)scrollTo(0,\(y));return 's';})()"), r == "s" { return }
            }
        }
    }

    /// Ao reabrir um vídeo suspenso, volta ao ponto em que estava. Não dá play nem pausa: isso é com o site.
    func restaurarMidia(_ s: Int?, url: String) {
        guard let s, s > 0, let b = BrowserBridge.preferred else { return }
        Task {
            for _ in 0..<20 {
                try? await Task.sleep(for: .milliseconds(700))
                if case .ok(let r) = await BrowserBridge.runJSFront(b, js: Self.jsPosicao(s, url: url)), r == "s" { return }
            }
        }
    }

    /// Espera o anúncio acabar (é o mesmo elemento de vídeo) e não volta quem já passou do ponto.
    static func jsPosicao(_ s: Int, url: String) -> String {
        "(function(){if(location.href.indexOf(\(BrowserBridge.asString(String(url.prefix(60)))))!==0||document.querySelector('.ad-showing'))return 'n';var m=document.querySelectorAll('video,audio');for(var i=0;i<m.length;i++){var v=m[i];if(v.readyState>0&&isFinite(v.duration)&&v.duration>\(s)){if(v.currentTime<\(s))v.currentTime=\(s);return 's';}}return 'n';})()"
    }

    // MARK: JavaScript portado do script
    //
    // `jsNucleo` instala uma vez por página (em `window.__beiraML`) o mesmo estado do script:
    // anotação de campos editados por quem usa (só referências fracas, nunca o conteúdo),
    // `impedimento()`, o mapa de itens soltos e o controle de rede do nível Alto.
    // Diferente do script, roda pelo navegador e não por uma tag <script>, então a CSP do site não bloqueia.

    static let jsNucleo = """
    (function(){var W=window,d=document;
    var V=W.__beiraML;if(V&&V.v===3)return V;
    var S={v:3,mapa:(V&&V.mapa)||new Map(),alt:(V&&V.alt)||new Set(),campos:(V&&V.campos)||new WeakSet(),ctl:(V&&V.ctl)||null};
    var ed=function(e){return !!e&&(e.isContentEditable||/^(INPUT|TEXTAREA|SELECT)$/.test(e.tagName));};
    S.mudou=function(t){if(t.isContentEditable)return t.textContent.trim().length>0;
    if(/^(checkbox|radio)$/.test(t.type))return t.checked!==t.defaultChecked;
    if(t.tagName==='SELECT'){for(var j=0;j<t.options.length;j++)if(t.options[j].selected!==t.options[j].defaultSelected)return true;return false;}
    return t.value!==t.defaultValue;};
    S.anotar=function(t){if(!ed(t)||S.campos.has(t))return;S.campos.add(t);S.alt.add(new WeakRef(t));
    if(S.alt.size>32)S.alt.forEach(function(r){if(!r.deref())S.alt.delete(r);});};
    d.addEventListener('input',function(e){if(e.isTrusted)S.anotar(e.composedPath()[0]);},true);
    if(performance.now()>15000){var f=d.querySelectorAll('input,textarea,select,[contenteditable=true],[contenteditable=plaintext-only]');
    for(var i=0;i<f.length&&i<500;i++){var t=f[i];if(/^(hidden|submit|button|reset|image|file)$/.test(t.type))continue;try{if(S.mudou(t))S.anotar(t);}catch(x){}}}
    S.impedimento=function(midia,edicao){var a=d.activeElement;
    if(edicao!==false){
    if(a&&a.tagName==='IFRAME')return 'uma parte da página está em uso';
    if(ed(a)&&(!d.hidden||S.mudou(a)))return 'uma parte da página está em uso';
    var r='';S.alt.forEach(function(ref){if(r)return;var t=ref.deref();
    if(!t||!t.isConnected){if(t)S.campos.delete(t);S.alt.delete(ref);return;}
    try{if(S.mudou(t))r='há algo escrito e não enviado';}catch(x){}});
    if(r)return r;}
    if(midia===false)return '';
    if(d.pictureInPictureElement||(navigator.mediaSession&&navigator.mediaSession.playbackState==='playing'))return 'há som, vídeo ou chamada';
    var m=d.querySelectorAll('audio,video');
    for(var n=0;n<m.length;n++){var v=m[n];if((v.srcObject&&v.srcObject.active)||v.webkitPresentationMode==='picture-in-picture'||(!v.paused&&!v.ended&&!v.muted&&v.volume>0))return 'há som, vídeo ou chamada';}
    return '';};
    S.rede=function(){if(S.ctl)return S.ctl;
    var conexoes=new Set(),permanentes=[],temporarios=[],dormindo=false,encerrar=null;
    function trocar(obj,chave,criar,pilha){try{var original=obj[chave];if(typeof original!=='function')return;
    var novo=criar(original);var antes=Object.getOwnPropertyDescriptor(obj,chave);obj[chave]=novo;if(obj[chave]!==novo)return;
    pilha.push(function(){if(obj[chave]!==novo)return;if(antes)Object.defineProperty(obj,chave,antes);else delete obj[chave];});}catch(x){}}
    function desfazer(p){while(p.length)try{p.pop()();}catch(x){}}
    var cancelada=function(){return new DOMException('Memória Leve · aba oculta','AbortError');};
    ['WebSocket','EventSource'].forEach(function(nome){trocar(W,nome,function(Original){return new Proxy(Original,{construct:function(alvo,args,construtor){
    if(dormindo)throw cancelada();var c=Reflect.construct(alvo,args,construtor);
    if(conexoes.size>=64)conexoes.forEach(function(r){var x=r.deref();if(!x||x.readyState===x.CLOSED)conexoes.delete(r);});
    if(conexoes.size<64)conexoes.add(new WeakRef(c));return c;}});},permanentes);});
    trocar(W,'setInterval',function(original){return function(fn,ms){
    if(typeof fn!=='function')return original.apply(W,arguments);
    var args=Array.prototype.slice.call(arguments,2);
    return original.apply(W,[function(){if(!dormindo)return fn.apply(this,arguments);},ms].concat(args));};},permanentes);
    function dormir(){if(!d.hidden||dormindo)return;dormindo=true;var espera;
    trocar(W,'fetch',function(original){return function(){if(!dormindo)return original.apply(this,arguments);
    if(!espera){espera=new Promise(function(_,rej){encerrar=rej;});espera.catch(function(){});}return espera;};},temporarios);
    trocar(XMLHttpRequest.prototype,'send',function(original){return function(){if(dormindo)throw cancelada();return original.apply(this,arguments);};},temporarios);
    trocar(navigator,'sendBeacon',function(original){return function(){return dormindo?false:original.apply(this,arguments);};},temporarios);
    conexoes.forEach(function(r){try{var x=r.deref();if(x)x.close();}catch(e){}});conexoes.clear();}
    function acordar(){if(!dormindo)return;dormindo=false;desfazer(temporarios);if(encerrar){encerrar(cancelada());encerrar=null;}}
    var verificar=function(){if(!d.hidden)acordar();};
    function remover(){acordar();desfazer(permanentes);conexoes.clear();
    d.removeEventListener('visibilitychange',verificar,true);W.removeEventListener('pagehide',acordar,true);S.ctl=null;}
    d.addEventListener('visibilitychange',verificar,true);W.addEventListener('pagehide',acordar,true);
    S.ctl={dormir:dormir,acordar:acordar,remover:remover,pronto:permanentes.length,ativo:function(){return temporarios.length;}};
    return S.ctl;};
    Object.defineProperty(W,'__beiraML',{value:S,configurable:true,writable:true});
    return S;})()
    """

    /// Ao ver a página pela primeira vez: instala o núcleo e liga ou desliga a limitação de rede (nível Alto).
    static func jsPreparar(rede: Bool) -> String {
        "(function(){var S=\(jsNucleo);" + (rede ? "S.rede();" : "if(S.ctl)S.ctl.remover();") + "return 'ok';})()"
    }

    /// Mesmo critério de `impedimento()` do script, mais o ponto do vídeo principal (o mais longo). Ver `Pagina`.
    static func jsImpedimento(midia: Bool, edicao: Bool) -> String {
        // Sala do Meet: conta como chamada mesmo com tudo mudo e a câmera desligada. Ao sair, o endereço muda.
        "(function(){var S=\(jsNucleo);var r=S.impedimento(\(midia),\(edicao))||(\(midia)&&location.hostname==='meet.google.com'&&/^\\/[a-z]{3}-[a-z]{4}-[a-z]{3}/.test(location.pathname)?'há som, vídeo ou chamada':''),m=document.querySelectorAll('audio,video'),t=0,l=0,n=0;" +
        "for(var i=0;i<m.length;i++){var v=m[i];if(v.readyState>0||v.currentSrc)n++;if(isFinite(v.duration)&&v.duration>l){l=v.duration;t=v.currentTime;}}" +
        "if(document.querySelector('.ad-showing'))t=0;return r+'|'+Math.round(scrollY)+'|'+Math.floor(t)+'|'+Math.floor(l)+'|'+n;})()"
    }

    /// Porte de `liberar()`: troca imagens fora da tela por um GIF vazio, descarrega vídeos parados ou mudos,
    /// esvazia quadros de anúncios (e de redes sociais no Médio, todos os externos no Alto) e, no Alto com a aba
    /// oculta, limita rede e intervalos. Tudo é reversível com `jsRestaurar`.
    static func jsLiberar(nivel: Int, midia: Bool = true, edicao: Bool = true) -> String {
        """
        (function(){var S=\(jsNucleo),W=window,d=document;
        var VAZIO='data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7';
        var per=function(h,s){return h===s||h.slice(-(s.length+1))==='.'+s;};
        var grau=\(nivel),forte=grau>=1,max=grau===2&&d.hidden,extra='';
        // Som tocando ou texto por enviar seguram todos os níveis, inclusive o Alto.
        var imp=S.impedimento(\(midia),\(edicao));if(imp)return 'adiada|'+imp;
        if(max){var c=S.rede();c.dormir();
        extra=(c.pronto===3&&c.ativo()===3)?'':'Neste site não deu para pausar toda a internet da aba.';
        if(d.readyState==='complete')try{W.stop();}catch(x){}}
        if(S.mapa.size&&!max)return 'Esta aba já foi aliviada. Use “Trazer tudo de volta” para ver tudo.';
        var total=forte?200:40,lista=[],imgs=d.images,min=forte?4096:25600;
        for(var i=Math.min(imgs.length,forte?1600:600)-1;i>=0&&lista.length<total;i--){var img=imgs[i];
        if(S.mapa.has(img)||!img.complete||img.naturalWidth*img.naturalHeight<min||!/^https?:/.test(img.currentSrc||img.src)||img.isContentEditable)continue;
        var pic=!!img.parentElement&&img.parentElement.tagName==='PICTURE';
        if(!forte&&(pic||img.hasAttribute('srcset')||!img.hasAttribute('src')))continue;
        if(!forte||!d.hidden){var r=img.getBoundingClientRect();if(r.bottom>0&&r.top<innerHeight&&r.right>0&&r.left<innerWidth)continue;}
        lista.push([img,max?0:img.offsetWidth,max?0:img.offsetHeight,pic]);}
        lista.forEach(function(x){var img=x[0],w=x[1],h=x[2],dd={src:img.getAttribute('src'),conjunto:img.getAttribute('srcset')};
        if(w&&h){if(!img.hasAttribute('width'))img.setAttribute('width',dd.fixoW=String(w));if(!img.hasAttribute('height'))img.setAttribute('height',dd.fixoH=String(h));}
        S.mapa.set(img,dd);
        if(x[3]){dd.fontes=[];img.parentElement.querySelectorAll('source[srcset]').forEach(function(s){dd.fontes.push([s,s.getAttribute('srcset')]);s.setAttribute('srcset',VAZIO);});}
        img.src=VAZIO;if(dd.conjunto!=null)img.removeAttribute('srcset');});
        var videos=0,quadros=0,vs=d.querySelectorAll('video');
        for(var j=0;j<vs.length;j++){if(videos>=(max?16:forte?8:3))break;var v=vs[j];
        if(S.mapa.has(v)||v.srcObject||v.webkitDisplayingFullscreen||v.isContentEditable||v===d.pictureInPictureElement||v.webkitPresentationMode==='picture-in-picture')continue;
        var toc=!v.paused&&!v.ended;
        if(toc&&!(d.hidden&&forte&&(max||v.muted||v.volume===0)))continue;
        if(v.autoplay&&!(forte&&d.hidden))continue;
        var dv={tocava:toc,t:v.currentTime,src:v.getAttribute('src'),atual:v.currentSrc};
        var fs=v.querySelectorAll('source[src]');
        var soltar=/^https?:/.test(v.currentSrc)&&v.readyState&&(dv.src!=null||fs.length)&&(!fs.length||(forte&&Array.prototype.every.call(fs,function(s){return /^https?:/.test(s.src);})));
        if(!soltar&&!toc)continue;
        if(toc)v.pause();
        S.mapa.set(v,dv);
        if(soltar){dv.fontes=[];dv.auto=v.getAttribute('autoplay');v.removeAttribute('autoplay');
        fs.forEach(function(s){dv.fontes.push([s,s.getAttribute('src')]);s.removeAttribute('src');});v.removeAttribute('src');v.load();}
        videos++;}
        var ADS=['doubleclick.net','googlesyndication.com','googleadservices.com','adnxs.com','amazon-adsystem.com','taboola.com','outbrain.com','criteo.com','criteo.net','moatads.com','adsrvr.org','rubiconproject.com','pubmatic.com'];
        var SOC=['instagram.com','tiktok.com','platform.twitter.com','disqus.com'];
        var fr=d.querySelectorAll('iframe[src]:not([srcdoc])');
        for(var k=0;k<fr.length;k++){if(quadros>=(max?16:forte?10:4))break;var f=fr[k],u;
        if(S.mapa.has(f)||f.isContentEditable||f===d.activeElement||(!max&&f.hasAttribute('allowfullscreen')))continue;
        try{u=new URL(f.src);}catch(x){continue;}
        if(!/^https?:$/.test(u.protocol)||u.origin===location.origin)continue;
        if(!max&&!ADS.some(function(s){return per(u.hostname,s);})&&!(forte&&SOC.some(function(s){return per(u.hostname,s);})))continue;
        S.mapa.set(f,{src:f.getAttribute('src')});f.src='about:blank';quadros++;}
        return 'limpou|'+lista.length+'|'+videos+'|'+quadros+'|'+extra;})()
        """
    }

    /// Porte de `restaurar()`.
    static let jsRestaurar = """
    (function(){var S=\(jsNucleo);if(S.ctl)S.ctl.acordar();if(!S.mapa.size)return '';
    var VAZIO='data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7';
    S.mapa.forEach(function(dd,e){try{
    if(e.tagName==='IMG'){(dd.fontes||[]).forEach(function(p){if(p[0].getAttribute('srcset')===VAZIO)p[0].setAttribute('srcset',p[1]);});
    if(e.getAttribute('src')===VAZIO){if(dd.conjunto!=null&&!e.hasAttribute('srcset'))e.setAttribute('srcset',dd.conjunto);if(dd.src==null)e.removeAttribute('src');else e.setAttribute('src',dd.src);}
    if(dd.fixoW&&e.getAttribute('width')===dd.fixoW)e.removeAttribute('width');if(dd.fixoH&&e.getAttribute('height')===dd.fixoH)e.removeAttribute('height');}
    else if(e.tagName==='VIDEO'){if(e.srcObject)return;
    if(dd.fontes){if(e.hasAttribute('src')||e.querySelector('source[src]'))return;if(dd.src!=null)e.setAttribute('src',dd.src);
    dd.fontes.forEach(function(p){if(e.contains(p[0]))p[0].setAttribute('src',p[1]);});if(dd.auto!=null)e.setAttribute('autoplay',dd.auto);
    e.load();if(!dd.tocava)e.pause();if(dd.t>0)e.currentTime=dd.t;}
    else if(dd.atual!==e.currentSrc)return;
    if(dd.tocava&&e.isConnected){var p=e.play();if(p&&p.catch)p.catch(function(){});}}
    else if(e.getAttribute('src')==='about:blank')e.setAttribute('src',dd.src);
    }catch(x){}});
    S.mapa.clear();return 'Tudo voltou.';})()
    """
}
