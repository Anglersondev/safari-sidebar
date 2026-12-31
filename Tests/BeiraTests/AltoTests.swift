import AppKit
import Testing
import WebKit
@testable import Beira

/// Páginas locais, inclusive os testes de streaming. Nunca carrega uma conversa ou conta de verdade.
@MainActor
struct AltoTests {
    private func pagina(_ host: String = "chatgpt.com") async throws -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let v = WKWebView(frame: NSRect(x: 0, y: 0, width: 600, height: 400), configuration: config)
        let html = """
            <nav style="height:40px">Menu</nav>
            <main style="height:300px;overflow:auto"><article style="height:4000px">A</article></main>
            <div id="prompt-textarea" contenteditable="true"></div>
            <script>
            window.oculta=true;
            Object.defineProperty(document,'hidden',{get:()=>window.oculta,configurable:true});
            window.main=document.querySelector('main');main.scrollTop=700;
            window.campo=document.getElementById('prompt-textarea');
            window.antes=[fetch,WebSocket,EventSource,XMLHttpRequest.prototype.send,setInterval,setTimeout];
            window.parou=0;window.stop=function(){parou++};
            window.voltar=function(){oculta=false;document.dispatchEvent(new Event('visibilitychange'))};
            </script>
            """
        v.loadHTMLString(html, baseURL: URL(string: "https://\(host)/"))
        for _ in 0..<100 {
            if try await v.evaluateJavaScript("!!window.voltar&&document.readyState==='complete'") as? Bool == true { return v }
            try await Task.sleep(for: .milliseconds(30))
        }
        throw CocoaError(.fileReadUnknown)
    }

    private func executar(_ v: WKWebView, _ js: String) async throws -> String {
        try await v.evaluateJavaScript(js) as? String ?? "erro"
    }

    private var alto: String { MemoriaLeve.jsLiberar(nivel: 2, automatica: true) }

    @Test func conversaAbertaSemRecarregar() async throws {
        let v = try await pagina()
        #expect(try await executar(v, MemoriaLeve.jsPreparar(rede: true)) == "ok")
        #expect(try await executar(v, alto).hasPrefix("limpou|"))
        #expect(try await executar(v, "String(fetch===antes[0] && WebSocket===antes[1] && EventSource===antes[2] && XMLHttpRequest.prototype.send===antes[3] && !parou)") == "true")
        if try await v.evaluateJavaScript("CSS.supports('content-visibility:hidden') && CSS.supports('contain-intrinsic-height:1px')") as? Bool == true {
            #expect(try await executar(v, "main.style.contentVisibility") == "hidden")
        }
        #expect(try await executar(v, "voltar(); [main.style.contentVisibility,main.style.containIntrinsicHeight,main.scrollTop,main.textContent,setTimeout===antes[5]].join('|')") == "||700|A|true")
        #expect(try await executar(v, alto).hasPrefix("adiada|"))
        #expect(try await executar(v, "String(__beiraML.ctl.ativo())") == "0")
        #expect(try await executar(v, MemoriaLeve.jsPreparar(rede: false, restaurar: true)) == "ok")
        #expect(try await executar(v, "String(setInterval===antes[4] && !__beiraML.ctl)") == "true")
    }

    @Test func chatEmUso() async throws {
        let v = try await pagina()
        for mudanca in ["campo.textContent='rascunho'",
                        "campo.textContent='';main.dataset.testid='stop-button'",
                        "main.dataset.testid='composer-attachment'",
                        "delete main.dataset.testid;main.setAttribute('aria-busy','true')"] {
            _ = try await v.evaluateJavaScript(mudanca + ";0")
            #expect(try await executar(v, alto).hasPrefix("adiada|"))
            #expect(try await executar(v, "String(!__beiraML.ctl&&!parou&&!main.style.contentVisibility)") == "true")
        }
        _ = try await v.evaluateJavaScript("main.removeAttribute('aria-busy');0")
        #expect(try await executar(v, alto).hasPrefix("limpou|"))
    }

    @Test func limitaTemporizadoresSomenteEnquantoOculta() async throws {
        let v = try await pagina()
        _ = try await v.evaluateJavaScript("window.setTimeout=(fn,ms,x)=>[ms,x].join(':');0")
        #expect(try await executar(v, alto).hasPrefix("limpou|"))
        #expect(try await executar(v, "setTimeout(()=>{},10,'x')") == "1000:x")
        #expect(try await executar(v, "setTimeout(()=>{},8000,'x')") == "8000:x")
        #expect(try await executar(v, "voltar();setTimeout(()=>{},10,'x')") == "10:x")
    }

    @Test func migracaoRestauraSemPrenderElementos() async throws {
        let v = try await pagina("test.example")
        _ = try await v.evaluateJavaScript("""
            var img=document.createElement('img');main.append(img);
            var antigo=new Map([[img,{fixoW:'15'}]]);img.setAttribute('width','15');
            window.__beiraML={v:3,mapa:antigo,alt:new Set(),campos:new WeakSet(),ctl:{remover(){window.removeu=true;__beiraML.ctl=null}}};0
            """)
        #expect(try await executar(v, MemoriaLeve.jsPreparar(rede: true)) == "ok")
        #expect(try await executar(v, "String(removeu&&antigo.size===0&&__beiraML.mapa.has(img))") == "true")
        #expect(try await executar(v, "voltar();String(!img.hasAttribute('width')&&__beiraML.mapa.size===0)") == "true")
    }

    @Test func outrosSitesENiveis() async throws {
        let v = try await pagina("chatgpt.com.example")
        for n in 0...1 {
            #expect(try await executar(v, MemoriaLeve.jsLiberar(nivel: n)).hasPrefix("limpou|"))
            #expect(try await executar(v, "String(!__beiraML.ctl&&!main.style.contentVisibility&&!parou)") == "true")
        }
        #expect(try await executar(v, alto).hasPrefix("limpou|"))
        #expect(try await executar(v, "String(!__beiraML.chat&&fetch!==antes[0]&&parou===1)") == "true")
        #expect(try await executar(v, "voltar();String(fetch===antes[0]&&XMLHttpRequest.prototype.send===antes[3])") == "true")
    }
}
