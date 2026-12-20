import Foundation
import AppKit

/// Memória Leve: porte nativo do userscript "Safari Memória Leve" do usuário.
/// Mesmas regras (exceções, sites intensivos, três níveis, tempos, suspender ou recarregar, por aba ou por site),
/// mas a suspensão é um descarte de verdade: a aba fecha no navegador (libera o processo e a RAM)
/// e continua na barra, esmaecida, para reabrir com um clique na mesma posição de rolagem.
enum Modo: String, Codable { case susp, rec }

struct RegraSite: Codable, Equatable {
    var tempo: Int?       // segundos; 0 = desligado; nil = herda
    var modo: Modo?
    var nivel: Int?       // 0 baixo, 1 médio, 2 alto
    var pausa = false
}

struct MemoriaConfig: Codable, Equatable {
    var padrao = 1800                    // tempo padrão em segundo plano até suspender (30 min)
    var excecoes = ["youtube.com", "youtu.be", "spotify.com", "meet.google.com", "zoom.us", "teams.microsoft.com", "discord.com"]
    var intensivos = ["adsmanager.facebook.com", "chatgpt.com", "publish.mlabs.io"]
    var sites: [String: RegraSite] = [:] // por host
    var abas: [String: RegraSite] = [:]  // por URL ("Esta aba")
    var alvoAba: Set<String> = []        // URLs em que o painel aplica "Esta aba"
}

@MainActor
final class MemoriaLeve: ObservableObject {
    static let shared = MemoriaLeve()

    static let atrasos = [45, 10, 5]                                  // segundos até a limpeza por nível
    static let tempos = [30, 60, 120, 180, 300, 600, 1200, 1800, 3600]
    static let ajudaNivel = ["Limpa mídia após 45s.", "Após 10s, inclui imagens responsivas e vídeos mudos.",
                             "Após 5s, inclui todos os quadros externos e mais vídeos."]

    @Published var config: MemoriaConfig { didSet { save() } }
    /// Navegadores em que o JavaScript dos Eventos Apple está liberado (nil = ainda não testado).
    @Published var jsPermitido: [Browser: Bool] = [:]
    @Published var resumo: [String: String] = [:]   // por URL: última ação, para o painel

    private struct Estado { var ocultaDesde: Date?; var limpou = false; var agiu = false }
    private var estados: [String: Estado] = [:]
    private var timer: Timer?
    private let url: URL

    init() {
        url = Store.shared.directory.appendingPathComponent("memoria.json")
        config = (try? JSONDecoder().decode(MemoriaConfig.self, from: Data(contentsOf: url))) ?? MemoriaConfig()
    }

    var excecoes: [String] { get { config.excecoes } set { config.excecoes = newValue } }
    var intensivos: [String] { get { config.intensivos } set { config.intensivos = newValue } }

    private func save() { try? JSONEncoder().encode(config).write(to: url, options: .atomic) }

    // MARK: Regras

    static func pertence(_ h: String, _ d: String) -> Bool { h == d || h.hasSuffix("." + d) }
    static func host(_ url: String) -> String { URL(string: url)?.host?.lowercased() ?? "" }

    func excecao(_ host: String) -> Bool { config.excecoes.contains { Self.pertence(host, $0) } }
    func naAba(_ url: String) -> Bool { config.alvoAba.contains(url) }
    private func site(_ host: String) -> RegraSite { config.sites[host] ?? RegraSite() }
    private func aba(_ url: String) -> RegraSite? { naAba(url) ? config.abas[url] : nil }

    func tempo(_ url: String) -> Int {
        let h = Self.host(url)
        return aba(url)?.tempo ?? site(h).tempo ?? config.padrao
    }
    func nivel(_ url: String) -> Int {
        let h = Self.host(url)
        return aba(url)?.nivel ?? site(h).nivel ?? (config.intensivos.contains { Self.pertence(h, $0) } ? 2 : 0)
    }
    func modo(_ url: String) -> Modo { aba(url)?.modo ?? site(Self.host(url)).modo ?? .susp }
    func pausado(_ url: String) -> Bool { site(Self.host(url)).pausa }

    /// Valor explícito no alvo atual (para o botão "Padrão"/"Do site" do painel).
    func tempoExplicito(_ url: String) -> Int? { naAba(url) ? config.abas[url]?.tempo : config.sites[Self.host(url)]?.tempo }

    func ajustar(_ url: String, _ mudar: (inout RegraSite) -> Void) {
        if naAba(url) {
            var r = config.abas[url] ?? RegraSite(); mudar(&r); config.abas[url] = r
        } else {
            let h = Self.host(url)
            var r = config.sites[h] ?? RegraSite(); mudar(&r); config.sites[h] = r
        }
        estados[url] = nil
    }

    func escolher(_ url: String, aba: Bool) {
        if aba { config.alvoAba.insert(url) } else { config.alvoAba.remove(url) }
    }

    func alternarPausa(_ url: String) {
        let h = Self.host(url)
        var r = config.sites[h] ?? RegraSite(); r.pausa.toggle(); config.sites[h] = r
    }

    func adicionarExcecao(_ url: String) {
        let h = Self.host(url).replacingOccurrences(of: "www.", with: "")
        if !h.isEmpty && !excecao(h) { config.excecoes.append(h) }
    }

    // MARK: Motor

    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { Task { await self?.tick() } }
        }
    }

    private var rodando = false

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
            if t.active {
                if e.limpou { await restaurar(t) }
                estados[k] = Estado()
                continue
            }
            if e.ocultaDesde == nil { e.ocultaDesde = agora }
            estados[k] = e
            let host = Self.host(t.url)
            guard t.url.hasPrefix("http"), !excecao(host), !pausado(t.url) else { continue }
            let decorrido = Int(agora.timeIntervalSince(e.ocultaDesde!))
            let nv = nivel(t.url)
            if !e.limpou && decorrido >= Self.atrasos[nv] && jsPermitido[t.browser] != false {
                estados[k]?.limpou = true
                await liberar(t, nivel: nv)
            }
            let tp = tempo(t.url)
            if tp > 0 && decorrido >= tp && !e.agiu {
                if await executar(t, modo: modo(t.url), manual: false) { estados[k]?.agiu = true }
            }
        }
        estados = estados.filter { vistas.contains($0.key) }
    }

    // MARK: Ações

    /// Suspender (fecha e guarda na barra) ou recarregar. Respeita as proteções do script, salvo se manual.
    @discardableResult
    func executar(_ t: LiveTab, modo: Modo, manual: Bool) async -> Bool {
        var rolagem: Int?
        switch await BrowserBridge.runJS(t.browser, window: t.window, index: t.index, url: t.url, js: Self.jsImpedimento) {
        case .moved: return false
        case .notAllowed:
            jsPermitido[t.browser] = false
            // Sem JavaScript não dá para conferir mídia e formulários: no automático, só abas já salvas.
            let k = t.url.urlKey
            let salva = Store.shared.library.spaces.flatMap(\.links).contains { !$0.isTrashed && $0.url.urlKey == k }
            if !manual && !salva && modo == .susp {
                resumo[t.url] = "Adiada: sem JavaScript dos Eventos Apple não consigo conferir mídia e formulários."
                return false
            }
        case .ok(let r):
            jsPermitido[t.browser] = true
            let partes = r.components(separatedBy: "|")
            let motivo = partes.first ?? ""
            rolagem = partes.count > 1 ? Int(partes[1]) : nil
            if !motivo.isEmpty && !manual {
                resumo[t.url] = "Ação adiada por \(motivo)."
                return false
            }
        }
        let hora = Date().formatted(date: .omitted, time: .shortened)
        switch modo {
        case .susp:
            Store.shared.park(title: t.title.replacingOccurrences(of: "💤 ", with: ""), url: t.url, scrollY: rolagem)
            BrowserBridge.closeTabs(t.browser, urls: [t.url])
            resumo[t.url] = "Suspensa às \(hora)."
        case .rec:
            _ = await BrowserBridge.runJS(t.browser, window: t.window, index: t.index, url: t.url, js: "location.reload();'ok'")
            resumo[t.url] = "Recarregada às \(hora)."
        }
        Task { try? await Task.sleep(for: .milliseconds(400)); await AppState.shared.refreshTabs() }
        return true
    }

    func liberar(_ t: LiveTab, nivel: Int) async {
        switch await BrowserBridge.runJS(t.browser, window: t.window, index: t.index, url: t.url, js: Self.jsLiberar(nivel: nivel, oculta: !t.active)) {
        case .ok(let r): jsPermitido[t.browser] = true; if !r.isEmpty { resumo[t.url] = r }
        case .notAllowed: jsPermitido[t.browser] = false
        case .moved: break
        }
    }

    func restaurar(_ t: LiveTab) async {
        if case .ok(let r) = await BrowserBridge.runJS(t.browser, window: t.window, index: t.index, url: t.url, js: Self.jsRestaurar), !r.isEmpty {
            resumo[t.url] = r
        }
    }

    /// Aba da frente do navegador ao lado (para o painel e os atalhos).
    var abaAtual: LiveTab? {
        let b = BrowserBridge.preferred
        return AppState.shared.liveTabs.first { $0.active && $0.window == 1 && $0.browser == b }
    }

    func suspenderAgora() {
        guard let t = abaAtual else { return AppState.shared.show("Nenhuma aba em foco") }
        Task { await executar(t, modo: .susp, manual: true); AppState.shared.show("Aba suspensa · memória liberada") }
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

    // MARK: JavaScript (portado do script; sem aspas duplas para caber no AppleScript com segurança)

    /// Mesmo critério de `impedimento()` do script: campo em uso, edição não salva, mídia tocando.
    /// Retorna "motivo|rolagem".
    static let jsImpedimento = """
    (function(){var d=document,a=d.activeElement,y=Math.round(scrollY);
    var ed=function(e){return e&&(e.isContentEditable||/^(INPUT|TEXTAREA|SELECT)$/.test(e.tagName));};
    if(ed(a)&&!d.hidden)return 'campo em uso|'+y;
    var f=d.querySelectorAll('input,textarea,select');
    for(var i=0;i<f.length&&i<500;i++){var t=f[i];
    if(/^(hidden|submit|button|reset|image|file|password|search)$/.test(t.type))continue;
    if(t.tagName==='SELECT'){for(var j=0;j<t.options.length;j++)if(t.options[j].selected!==t.options[j].defaultSelected)return 'possível edição não salva|'+y;}
    else if(/^(checkbox|radio)$/.test(t.type)){if(t.checked!==t.defaultChecked)return 'possível edição não salva|'+y;}
    else if(t.value!==t.defaultValue)return 'possível edição não salva|'+y;}
    var ce=d.querySelectorAll('[contenteditable=true],[contenteditable=plaintext-only]');
    for(var k=0;k<ce.length&&k<20;k++)if(ce[k].textContent.trim().length>0&&ce[k]===a)return 'campo em uso|'+y;
    if(d.pictureInPictureElement||(navigator.mediaSession&&navigator.mediaSession.playbackState==='playing'))return 'mídia em reprodução|'+y;
    var m=d.querySelectorAll('audio,video');
    for(var n=0;n<m.length;n++){var v=m[n];if((v.srcObject&&v.srcObject.active)||v.webkitPresentationMode==='picture-in-picture'||(!v.paused&&!v.ended&&!v.muted&&v.volume>0))return 'mídia em reprodução|'+y;}
    return '|'+y;})()
    """

    /// Porte de `liberar()`: troca imagens fora da tela por um GIF vazio, descarrega vídeos parados ou mudos
    /// e esvazia quadros de anúncios (e de redes sociais no Médio, todos os externos no Alto). Tudo é reversível.
    static func jsLiberar(nivel: Int, oculta: Bool) -> String {
        """
        (function(){var d=document,W=window;if(!W.__beiraML)W.__beiraML={itens:[]};var S=W.__beiraML;
        if(S.itens.length)return '';
        var grau=\(nivel),forte=grau>=1,max=grau===2&&\(oculta ? "true" : "false");
        var vazio='data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7';
        var per=function(h,s){return h===s||h.slice(-(s.length+1))==='.'+s;};
        var ads=['doubleclick.net','googlesyndication.com','googleadservices.com','adnxs.com','amazon-adsystem.com','taboola.com','outbrain.com','criteo.com','criteo.net','moatads.com','adsrvr.org','rubiconproject.com','pubmatic.com'];
        var soc=['instagram.com','tiktok.com','platform.twitter.com','disqus.com'];
        var total=max?120:forte?80:40,min=forte?4096:25600,imgs=d.images,n=0;
        for(var i=Math.min(imgs.length,forte?1600:600)-1;i>=0&&n<total;i--){var g=imgs[i];
        if(!g.complete||g.naturalWidth*g.naturalHeight<min||!/^https?:/.test(g.currentSrc||g.src))continue;
        var pic=g.parentElement&&g.parentElement.tagName==='PICTURE';
        if(!forte&&(pic||g.hasAttribute('srcset')||!g.hasAttribute('src')))continue;
        if(!max){var r=g.getBoundingClientRect();if(r.bottom>0&&r.top<innerHeight&&r.right>0&&r.left<innerWidth)continue;}
        var it={e:g,src:g.getAttribute('src'),set:g.getAttribute('srcset'),fontes:[]};
        if(!max&&g.offsetWidth&&g.offsetHeight){if(!g.hasAttribute('width')){g.setAttribute('width',it.w=String(g.offsetWidth));}if(!g.hasAttribute('height')){g.setAttribute('height',it.h=String(g.offsetHeight));}}
        if(pic){var ss=g.parentElement.querySelectorAll('source[srcset]');for(var s=0;s<ss.length;s++){it.fontes.push([ss[s],ss[s].getAttribute('srcset')]);ss[s].setAttribute('srcset',vazio);}}
        g.src=vazio;if(it.set!=null)g.removeAttribute('srcset');S.itens.push(it);n++;}
        var vids=0,vs=d.querySelectorAll('video');
        for(var j=0;j<vs.length&&vids<(max?16:forte?8:3);j++){var v=vs[j];
        if(v.srcObject||v.webkitDisplayingFullscreen||v===d.pictureInPictureElement)continue;
        var toc=!v.paused&&!v.ended;if(toc&&!(forte&&(max||v.muted||v.volume===0)))continue;
        if(v.autoplay&&!forte)continue;
        var it2={e:v,video:true,toc:toc,t:v.currentTime,src:v.getAttribute('src'),fontes:[]};
        var fs=v.querySelectorAll('source[src]');var soltar=/^https?:/.test(v.currentSrc)&&v.readyState&&(it2.src!=null||fs.length);
        if(!soltar&&!toc)continue;if(toc)v.pause();
        if(soltar){it2.solto=true;it2.auto=v.getAttribute('autoplay');v.removeAttribute('autoplay');for(var q=0;q<fs.length;q++){it2.fontes.push([fs[q],fs[q].getAttribute('src')]);fs[q].removeAttribute('src');}v.removeAttribute('src');v.load();}
        S.itens.push(it2);vids++;}
        var qd=0,fr=d.querySelectorAll('iframe[src]:not([srcdoc])');
        for(var k=0;k<fr.length&&qd<(max?16:forte?10:4);k++){var f=fr[k],u;try{u=new URL(f.src);}catch(e){continue;}
        if(!/^https?:$/.test(u.protocol)||u.origin===location.origin||f===d.activeElement)continue;
        var ok=max||ads.some(function(a){return per(u.hostname,a);})||(forte&&soc.some(function(a){return per(u.hostname,a);}));
        if(!ok)continue;S.itens.push({e:f,quadro:true,src:f.getAttribute('src')});f.src='about:blank';qd++;}
        var h=new Date().toTimeString().slice(0,5);
        return S.itens.length?('Às '+h+' · '+n+' imagens, '+vids+' vídeos e '+qd+' quadros externos.'):'';})()
        """
    }

    /// Porte de `restaurar()`.
    static let jsRestaurar = """
    (function(){var S=window.__beiraML;if(!S||!S.itens.length)return '';
    var vazio='data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7';
    S.itens.forEach(function(it){try{var e=it.e;
    if(it.quadro){if(e.getAttribute('src')==='about:blank')e.setAttribute('src',it.src);return;}
    if(it.video){if(it.solto){if(it.src!=null)e.setAttribute('src',it.src);it.fontes.forEach(function(p){if(e.contains(p[0]))p[0].setAttribute('src',p[1]);});if(it.auto!=null)e.setAttribute('autoplay',it.auto);e.load();if(it.t>0)e.currentTime=it.t;}
    if(it.toc&&e.isConnected){var p=e.play();if(p&&p.catch)p.catch(function(){});}return;}
    it.fontes.forEach(function(p){if(p[0].getAttribute('srcset')===vazio)p[0].setAttribute('srcset',p[1]);});
    if(e.getAttribute('src')===vazio){if(it.set!=null&&!e.hasAttribute('srcset'))e.setAttribute('srcset',it.set);if(it.src==null)e.removeAttribute('src');else e.setAttribute('src',it.src);}
    if(it.w&&e.getAttribute('width')===it.w)e.removeAttribute('width');if(it.h&&e.getAttribute('height')===it.h)e.removeAttribute('height');
    }catch(x){}});S.itens=[];return 'Itens restaurados.';})()
    """
}
