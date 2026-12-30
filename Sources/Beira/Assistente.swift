import AppKit
import SwiftUI

/// Instalação e configuração guiadas: um passo por tela, um botão grande, um desenho de onde clicar.
/// Cada passo se confere sozinho e avança quando a permissão aparece liberada.
@MainActor
final class AssistenteModelo: ObservableObject {
    enum Passo: Int { case instalar, navegador, acesso, javascript, barra, pronto }
    static let shared = AssistenteModelo()
    @Published var passo: Passo = .instalar
    /// Já clicou em Permitir neste passo.
    @Published var pedindo = false
    /// Acabou de liberar: mostra o selo por um instante e avança.
    @Published var liberou = false
    @Published var instalando = false
    @Published var etapas: [Instalador.Etapa] = []
    @Published var erro: String?
    /// Aberto pelos Ajustes para uma permissão só: fecha quando ela é liberada.
    var so = false
}

@MainActor
final class Assistente: NSObject, NSWindowDelegate {
    static let shared = Assistente()
    static let tamanho = NSSize(width: 640, height: 600)
    /// Liga a barra depois do primeiro passo (ou se a pessoa fechar a janela antes).
    var aoLiberarNavegador: (() -> Void)?
    private var window: NSWindow?
    private let m = AssistenteModelo.shared
    private let p = Permissoes.shared

    func mostrar(_ passo: AssistenteModelo.Passo, so: Bool = false) {
        m.passo = passo; m.so = so; m.pedindo = false; m.liberou = false
        if window == nil {
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: Self.tamanho),
                             styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: true)
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.delegate = self
            let vidro = NSVisualEffectView(frame: NSRect(origin: .zero, size: Self.tamanho))
            vidro.material = .hudWindow
            vidro.blendingMode = .behindWindow
            vidro.state = .active
            let host = NSHostingView(rootView: AssistenteView().noIdioma().ignoresSafeArea())
            host.sizingOptions = []
            host.frame = vidro.bounds
            host.autoresizingMask = [.width, .height]
            vidro.addSubview(host)
            w.contentView = vidro
            window = w
        }
        window?.title = passo == .instalar ? T("Instalar") : T("Configuração guiada")
        // Com ícone no Dock enquanto a janela está aberta, para ninguém perder ela de vista.
        NSApp.setActivationPolicy(.regular)
        if passo == .pronto { Task { await p.atualizar() } }
        voltar()
    }

    var aberto: Bool { window?.isVisible == true }
    func trazer() { NSApp.activate(ignoringOtherApps: true); window?.makeKeyAndOrderFront(nil) }

    /// Volta para o centro e para a frente.
    private func voltar() {
        window?.level = .normal
        window?.center()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Fica ao lado, por cima das outras, enquanto a pessoa mexe nos Ajustes do Mac ou do Safari.
    private func deLado() {
        guard let w = window, let tela = (w.screen ?? NSScreen.main)?.visibleFrame else { return }
        w.level = .floating
        w.setFrameOrigin(NSPoint(x: tela.maxX - w.frame.width - 12, y: tela.midY - w.frame.height / 2))
    }

    func windowWillClose(_ note: Notification) {
        if m.passo == .instalar { NSApp.terminate(nil); return }
        UserDefaults.standard.set(true, forKey: "configurado")
        ligarBarra()
        if !SettingsWindow.shared.aberta { NSApp.setActivationPolicy(.accessory) }
        Faxina.soltar(window); window = nil
    }

    private func ligarBarra() { aoLiberarNavegador?(); aoLiberarNavegador = nil }

    func avancar() {
        if m.passo == .navegador { ligarBarra() }
        guard !m.so, let proximo = AssistenteModelo.Passo(rawValue: m.passo.rawValue + 1) else { window?.close(); return }
        m.pedindo = false; m.liberou = false
        m.passo = proximo
    }

    /// Roda enquanto o passo está na tela.
    func acompanhar() async {
        guard !BrowserBridge.snapshotMode else { return }
        while !Task.isCancelled, [.navegador, .acesso, .javascript].contains(m.passo) {
            await p.atualizar()
            if m.passo == .javascript, p.automacao == .permitida, !p.jsOk { await p.testarJS() }
            let ok = m.passo == .navegador ? p.automacao == .permitida : m.passo == .acesso ? p.acesso : p.jsOk
            if ok && !m.liberou {
                m.liberou = true
                if m.pedindo { voltar() }
                try? await Task.sleep(for: .milliseconds(900))
                if !Task.isCancelled { avancar() }
                return
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    // MARK: Botão principal de cada passo

    func agir() {
        switch m.passo {
        case .instalar: instalar()
        case .navegador:
            m.pedindo = true
            if p.automacao == .negada { deLado(); Acesso.abrirAjustes("Privacy_Automation") } else { Task { await p.pedirAutomacao() } }
        case .acesso:
            m.pedindo = true
            deLado()
            Acesso.pedir(p.navegador)
        case .javascript:
            m.pedindo = true
            Task { await abrirAjustesDoNavegador() }
        case .barra: avancar()
        case .pronto: window?.close(); p.navegador.app?.activate()
        }
    }

    /// Precisa só da permissão de controlar o navegador. Se ela faltar ou o navegador estiver fechado, resolve isso antes.
    private func abrirAjustesDoNavegador() async {
        await p.atualizar()
        if p.automacao == .negada { deLado(); Acesso.abrirAjustes("Privacy_Automation"); return }
        if p.automacao != .permitida { await p.pedirAutomacao() }
        guard p.automacao == .permitida, m.passo == .javascript, let app = p.navegador.app else { return }
        deLado()
        if p.navegador.isSafari, !(await BrowserBridge.abrirAjustesDoSafari()), p.acesso { Acesso.abrirPreferencias(pid: app.processIdentifier) }
        app.activate()
    }

    private func instalar() {
        m.instalando = true; m.erro = nil; m.etapas = []
        Task {
            do { try await Instalador.instalar { m.etapas.append($0) } }
            catch Instalador.Falha.gravar { m.erro = T("Sem permissão para escrever em %1.", Instalador.destino) }
            catch Instalador.Falha.abrir {}   // já instalou; o Finder mostra onde está
            catch { m.erro = T("Não consegui registrar o app neste Mac.") }
            m.instalando = false
        }
    }
}

// MARK: - Tela

struct AssistenteView: View {
    @ObservedObject private var m = AssistenteModelo.shared
    @ObservedObject private var p = Permissoes.shared

    var body: some View {
        VStack(spacing: 0) {
            if (1...4).contains(m.passo.rawValue) && !m.so { passos }
            Spacer(minLength: 0)
            Group {
                switch m.passo {
                case .instalar: TelaInstalar()
                case .navegador: navegador
                case .acesso: acesso
                case .javascript: javascript
                case .barra: TelaBarra()
                case .pronto: pronto
                }
            }
            .transition(.opacity)
            Spacer(minLength: 0)
            rodape
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 44).padding(.top, 34).padding(.bottom, 26)
        .frame(width: Assistente.tamanho.width, height: Assistente.tamanho.height)
        .animation(.easeOut(duration: 0.2), value: m.passo)
        .task(id: m.passo) { await Assistente.shared.acompanhar() }
    }

    private var passos: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(1..<5) { i in
                    Capsule().fill(i <= m.passo.rawValue ? Color.accentColor : Color.primary.opacity(0.14)).frame(width: 34, height: 5)
                }
            }
            Text(T("Passo %1 de %2", m.passo.rawValue, 4)).font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Permissões

    private var navegador: some View {
        Explicacao(titulo: T("Controlar o %1", p.nome), texto: T("Para mostrar, trocar, fechar e salvar as suas abas.")) {
            if p.automacao == .negada {
                Cartao(texto: T("Em {automacao}, ligue o %1 dentro do {app}.", p.nome)) { ItemDeLista(nome: p.nome) { Chave() } }
            } else {
                AvisoDoMac(botao: Idioma.doMac("permitir"))
                Text(T("O Mac vai mostrar um aviso. Clique em “%1”.", Idioma.doMac("permitir")))
            }
        }
    }

    private var acesso: some View {
        Explicacao(titulo: T("Largura das abas do Safari"), texto: T("Mede as abas do Safari para a barrinha ficar na medida certa."), opcional: true) {
            if Acesso.porApp {
                HStack(alignment: .top, spacing: 10) {
                    Cartao(numero: 1, texto: T("Clique em + e escolha o {app}."), esticar: true) {
                        Image(systemName: "plus").font(.system(size: 14, weight: .semibold)).frame(width: 30, height: 26)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(nsColor: .windowBackgroundColor))).toque()
                    }
                    Cartao(numero: 2, texto: T("Clique em “{escolherApps}” e escolha o %1.", p.nome), esticar: true) {
                        BotaoDoMac(texto: Idioma.doMac("escolherApps")).toque()
                    }
                    Cartao(numero: 3, texto: T("No %1, troque “{perguntar}” por “{sempre}”.", p.nome), esticar: true) {
                        HStack(spacing: 5) {
                            Text(Idioma.doMac("sempre")).font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.6)
                            Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                        }
                        .padding(.horizontal, 10).frame(height: 26)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(nsColor: .windowBackgroundColor))).toque()
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Text(T("Vale sempre. O Mac pode pedir sua senha.") + "\n" + T("Vale só para o %1, não para os outros apps.", p.nome))
            } else {
                HStack(spacing: 14) {
                    Cartao(numero: 1) { AvisoDoMac(botao: Idioma.doMac("abrirAjustes")) }
                    Cartao(numero: 2) { ItemDeLista(nome: Idioma.app) { Chave() } }
                }
                Text(T("O Mac vai mostrar um aviso. Clique em “%1”.", Idioma.doMac("abrirAjustes")) + " " + T("Depois, ligue o {app} em {acessibilidade}."))
            }
        }
    }

    private var javascript: some View {
        Explicacao(titulo: T("Memória Leve"), texto: T("Para a Memória Leve economizar dentro das páginas."), opcional: true) {
            if p.navegador.isSafari {
                HStack(alignment: .top, spacing: 14) {
                    Cartao(numero: 1, texto: T("Nos ajustes do Safari, em {avancado}, marque “{recursos}”."), esticar: true) { Marcar(texto: Idioma.doMac("recursos")) }
                    Cartao(numero: 2, texto: T("Depois, em {desenvolvedor}, marque “{eventos}”."), esticar: true) { Marcar(texto: Idioma.doMac("eventos")) }
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                Cartao(texto: T("No menu Visualizar › Desenvolvedor, marque “{eventos}”.")) { Marcar(texto: Idioma.doMac("eventos")) }
            }
            Text(recado).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Só o que ajuda agora: o que falta para conferir ou, depois do clique, o outro caminho.
    private var recado: String {
        if p.automacao != .permitida && !BrowserBridge.snapshotMode { return T("Libere primeiro o controle do %1.", p.nome) }
        if p.js == .semSite { return T("Abra um site no %1 para eu conferir.", p.nome) }
        return m.pedindo && p.navegador.isSafari ? T("Se não abrir, use o menu %1.", "\(p.nome) › \(T("Ajustes…").trimmingCharacters(in: CharacterSet(charactersIn: "… ")))") : " "
    }

    private var pronto: some View {
        let liberado = p.automacao == .permitida
        return VStack(spacing: 18) {
            Image(systemName: liberado ? "checkmark.circle.fill" : "lock.circle.fill")
                .symbolRenderingMode(.palette).foregroundStyle(.white, liberado ? Color.green : .orange)
                .font(.system(size: 64)).accessibilityHidden(true)
            Text(liberado ? T("Tudo pronto") : T("Permissões")).font(.system(size: 28, weight: .bold))
            Text(liberado ? T("O {app} aparece ao lado do seu navegador. %1 mostra e esconde.", HotKeys.toggleSidebar.label)
                          : T("Libere primeiro o controle do %1.", p.nome))
                .font(.system(size: 14)).foregroundStyle(.secondary)
            VStack(spacing: 0) {
                resumo("safari", T("Controlar o %1", p.nome), p.automacao == .permitida); Separador()
                resumo("ruler", T("Largura das abas do Safari"), p.acesso); Separador()
                resumo("curlybraces", T("Memória Leve"), p.jsOk)
            }
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.primary.opacity(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
            .multilineTextAlignment(.leading).frame(width: 430)
            if p.liberadas < 3 {
                Text(T("Para liberar o que faltou, abra Ajustes › Permissões.")).font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
    }

    private func resumo(_ icone: String, _ nome: String, _ ok: Bool) -> some View {
        Linha(icone, nome, direita: {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle").symbolRenderingMode(.palette)
                .foregroundStyle(ok ? Color.white : .secondary, .green).font(.system(size: 18))
                .accessibilityLabel(ok ? T("Liberada") : T("Desligado"))
        })
    }

    // MARK: Botões

    private var rodape: some View {
        VStack(spacing: 10) {
            if m.liberou {
                Selo(ok: true, texto: T("Liberada")).frame(height: 40)
            } else {
                Button {
                    if m.passo == .pronto && p.automacao != .permitida {
                        Assistente.shared.mostrar(.navegador, so: true)
                    } else { Assistente.shared.agir() }
                } label: {
                    Text(rotulo).font(.system(size: 15, weight: .semibold)).frame(minWidth: 190).frame(height: 30)
                }
                .buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
                .disabled(m.instalando || p.ocupado && m.passo == .navegador)
            }
            ZStack {
                if m.passo == .pronto && p.automacao != .permitida {
                    Button(T("Agora não")) { Assistente.shared.agir() }.buttonStyle(.bordered)
                } else if [.navegador, .acesso, .javascript].contains(m.passo) && !m.liberou {
                    HStack(spacing: 14) {
                        if m.pedindo { ProgressView().controlSize(.small); Text(T("Esperando você permitir…")).foregroundStyle(.secondary) }
                        Button(T("Agora não")) { Assistente.shared.avancar() }.buttonStyle(.bordered)
                    }
                }
            }
            .font(.system(size: 13)).frame(height: 24)
        }
    }

    private var rotulo: String {
        switch m.passo {
        case .instalar: m.instalando ? T("Instalando…") : m.erro != nil ? T("Tentar de novo") : T("Instalar")
        case .navegador: p.automacao == .negada ? T("Abrir Ajustes") : T("Permitir")
        case .acesso: Acesso.porApp ? T("Abrir Ajustes") : T("Permitir")
        case .javascript: p.navegador.isSafari ? T("Abrir os ajustes do %1", p.nome) : T("Abrir %1", p.nome)
        case .barra: T("Continuar")
        case .pronto: p.automacao == .permitida ? T("Começar a usar") : T("Controlar o %1", p.nome)
        }
    }
}

struct TelaInstalar: View {
    @ObservedObject private var m = AssistenteModelo.shared

    var body: some View {
        VStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 104, height: 104)
            Text(T("Bem-vindo ao {app}")).font(.system(size: 30, weight: .bold))
            Text(T("Suas abas organizadas numa barra leve, ao lado do navegador.")).font(.system(size: 15)).foregroundStyle(.secondary)
            if m.instalando || !m.etapas.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    etapa(.assinatura, T("Registro neste Mac pronto"))
                    etapa(.assinado, T("App registrado"))
                    etapa(.instalado, T("{app} instalado em %1", Instalador.destino))
                }
                .font(.system(size: 13.5)).frame(height: 96)
            } else {
                VStack(spacing: 14) {
                    Picker(T("Idioma"), selection: Binding(get: { Idioma.escolhido }, set: { Idioma.escolher($0) })) { OpcoesDeIdioma() }
                        .fixedSize()
                    Text(T("Vou colocar o {app} em Aplicativos e registrá-lo neste Mac, para ele não esquecer as permissões."))
                        .font(.system(size: 12)).foregroundStyle(.secondary).frame(maxWidth: 420)
                }
                .frame(height: 96)
            }
            if let e = m.erro { Text(e).font(.system(size: 13)).foregroundStyle(.orange) }
        }
    }

    private func etapa(_ e: Instalador.Etapa, _ texto: String) -> some View {
        let ok = m.etapas.contains(e)
        return HStack(spacing: 10) {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle").symbolRenderingMode(.palette).foregroundStyle(ok ? Color.white : .secondary, .green)
            Text(texto).foregroundStyle(ok ? .primary : .secondary)
        }
    }
}

/// Opções do menu de idioma, iguais na instalação e nos Ajustes.
struct OpcoesDeIdioma: View {
    var body: some View {
        Text("English").tag(Idioma.principal)
        Text(T("Automático (idioma do Mac)")).tag(Idioma.automatico)
        Divider()
        ForEach(Idioma.disponiveis.filter { $0.codigo != Idioma.principal }, id: \.codigo) { Text($0.nome).tag($0.codigo) }
    }
}

struct TelaBarra: View {
    @Local private var modo = Prefs.modoBarra
    @Local private var inicio = AppState.shared.launchAtLogin

    var body: some View {
        VStack(spacing: 18) {
            Text(T("Como a barra fica")).font(.system(size: 26, weight: .bold))
            CartoesDeModo(modo: $modo)
            Linha("power", T("Abrir ao ligar o Mac"), direita: {
                Pilula(nome: T("Abrir ao ligar o Mac"), ligado: Binding(get: { inicio }, set: {
                    AppState.shared.launchAtLogin = $0; inicio = AppState.shared.launchAtLogin
                }))
            })
            .multilineTextAlignment(.leading)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.primary.opacity(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
            Text(T("Dá para mudar tudo depois nos Ajustes.")).font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }
}

/// Os três modos da barra em cartões com desenho. Usado na instalação e nos Ajustes.
struct CartoesDeModo: View {
    @Binding var modo: ModoBarra

    var body: some View {
        HStack(spacing: 12) { ForEach(ModoBarra.allCases) { cartao($0) } }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }

    private func texto(_ x: ModoBarra) -> String {
        switch x {
        case .aberta: T("Fica ao lado da janela o tempo todo.")
        case .mouse: T("Uma faixa fina com os ícones. Abre quando o mouse passa por cima.")
        case .recolhida: T("Só a faixa fina. Abre pelo botão ou por %1.", HotKeys.toggleSidebar.label)
        }
    }

    private func cartao(_ x: ModoBarra) -> some View {
        let sim = modo == x
        return Button {
            modo = x; Prefs.modoBarra = x
            SidebarController.shared.hide(); SidebarController.shared.relayout()
        } label: {
            VStack(spacing: 9) {
                Janelinha(modo: x)
                Text(x.nome).font(.system(size: 13, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                Text(texto(x)).font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: sim ? "checkmark.circle.fill" : "circle").symbolRenderingMode(.palette)
                    .foregroundStyle(sim ? Color.white : .secondary, .green).font(.system(size: 20))
            }
            .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(sim ? Color.green.opacity(0.14) : Color.primary.opacity(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(sim ? Color.green.opacity(0.5) : Color.primary.opacity(0.1)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(sim ? .isSelected : [])
    }
}

// MARK: - Desenhos

/// Título, uma frase do porquê e o desenho com a instrução.
struct Explicacao<C: View>: View {
    let titulo: String, texto: String, opcional: Bool
    let conteudo: C
    init(titulo: String, texto: String, opcional: Bool = false, @ViewBuilder conteudo: () -> C) {
        self.titulo = titulo; self.texto = texto; self.opcional = opcional; self.conteudo = conteudo()
    }
    var body: some View {
        VStack(spacing: 22) {
            VStack(spacing: 8) {
                Text(titulo).font(.system(size: 26, weight: .bold))
                Text(texto).font(.system(size: 14)).foregroundStyle(.secondary)
                if opcional {
                    Text(T("Opcional")).font(.system(size: 11.5, weight: .medium)).padding(.horizontal, 9).padding(.vertical, 3)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                }
            }
            VStack(spacing: 16) { conteudo }.font(.system(size: 14))
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct Cartao<C: View>: View {
    let numero: Int?, texto: String?
    /// Cartões lado a lado com a mesma altura.
    let esticar: Bool
    let conteudo: C
    init(numero: Int? = nil, texto: String? = nil, esticar: Bool = false, @ViewBuilder conteudo: () -> C) {
        self.numero = numero; self.texto = texto; self.esticar = esticar; self.conteudo = conteudo()
    }
    var body: some View {
        VStack(spacing: 12) {
            if let numero {
                Text("\(numero)").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 24, height: 24).background(Circle().fill(Color.accentColor))
            }
            conteudo
            if let texto { Text(texto).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(14).frame(maxWidth: .infinity, maxHeight: esticar ? .infinity : nil, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.primary.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
    }
}

/// Linha de texto de mentira, para o desenho não precisar de tradução.
private struct Traco: View {
    let largura: CGFloat
    var body: some View { Capsule().fill(Color.primary.opacity(0.18)).frame(width: largura, height: 6) }
}

struct BotaoDoMac: View {
    let texto: String
    var body: some View {
        Text(texto).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(.white)
            .padding(.horizontal, 12).frame(height: 26).background(Capsule().fill(Color.accentColor))
    }
}

/// O aviso do Mac, com o botão certo em destaque.
struct AvisoDoMac: View {
    let botao: String
    var body: some View {
        VStack(spacing: 11) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 38, height: 38)
            Traco(largura: 150); Traco(largura: 110)
            HStack(spacing: 8) {
                Capsule().fill(Color.primary.opacity(0.12)).frame(width: 74, height: 26)
                BotaoDoMac(texto: botao).toque()
            }
            .padding(.top, 3)
        }
        .padding(16).frame(minWidth: 230)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(nsColor: .windowBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.22), radius: 12, y: 5)
        .accessibilityHidden(true)
    }
}

/// Uma linha das listas dos Ajustes do Sistema: ícone, nome e o controle em destaque.
struct ItemDeLista<C: View>: View {
    let nome: String
    @ViewBuilder let controle: C
    var body: some View {
        HStack(spacing: 9) {
            if nome == Idioma.app { Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 24, height: 24) }
            else { Image(systemName: "safari").font(.system(size: 19)).frame(width: 24, height: 24) }
            Text(nome).font(.system(size: 13, weight: .medium))
            Spacer(minLength: 8)
            controle
        }
        .padding(.horizontal, 12).frame(height: 46).frame(maxWidth: 250)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(nsColor: .windowBackgroundColor)))
        .accessibilityHidden(true)
    }
}

/// Chave que liga sozinha, em repetição.
struct Chave: View {
    @Local private var ligada = false
    @Environment(\.accessibilityReduceMotion) private var semMovimento
    var body: some View {
        ZStack {
            Capsule().fill(Color.primary.opacity(0.2))
            Capsule().fill(Color.accentColor).opacity(ligada ? 1 : 0)
            Circle().fill(.white).padding(2).offset(x: ligada ? 8 : -8)
        }
        .frame(width: 38, height: 22)
        .environment(\.layoutDirection, .leftToRight)
        .onAppear {
            guard !semMovimento, !BrowserBridge.snapshotMode else { ligada = true; return }
            withAnimation(.easeInOut(duration: 0.5).delay(0.7).repeatForever(autoreverses: true)) { ligada = true }
        }
    }
}

/// Uma caixinha dos ajustes do Safari, marcada.
struct Marcar: View {
    let texto: String
    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "checkmark.square.fill").symbolRenderingMode(.palette).foregroundStyle(.white, Color.accentColor).font(.system(size: 15)).toque()
            Text(texto).font(.system(size: 11.5)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .padding(11).frame(maxWidth: .infinity, minHeight: 54)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(nsColor: .windowBackgroundColor)))
        .accessibilityHidden(true)
    }
}

/// Miniatura da janela do navegador com a barra em cada modo.
private struct Janelinha: View {
    let modo: ModoBarra
    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 5) {
                ForEach(0..<3) { _ in
                    HStack(spacing: 4) {
                        Circle().fill(Color.accentColor).frame(width: 7, height: 7)
                        if modo == .aberta { Capsule().fill(Color.primary.opacity(0.25)).frame(width: 26, height: 4) }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 9).frame(width: modo == .aberta ? 48 : 17).frame(maxHeight: .infinity)
            .background(Color.primary.opacity(0.13))
            .overlay(alignment: .bottomTrailing) {
                if modo == .mouse { Image(systemName: "cursorarrow").font(.system(size: 15)).offset(x: 9, y: -14) }
            }
            .zIndex(1)
            Color(nsColor: .windowBackgroundColor)
        }
        .frame(width: 116, height: 70)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.primary.opacity(0.18)))
        .accessibilityHidden(true)
    }
}

/// "Clique aqui": um anel que pulsa em volta, só com escala e opacidade.
private struct Toque: ViewModifier {
    @Local private var vai = false
    @Environment(\.accessibilityReduceMotion) private var semMovimento
    func body(content: Content) -> some View {
        content
            .background {
                Capsule().strokeBorder(Color.accentColor, lineWidth: 2).padding(-4)
                    .scaleEffect(vai ? 1.14 : 1).opacity(vai ? 0 : 0.9)
            }
            .onAppear {
                guard !semMovimento, !BrowserBridge.snapshotMode else { return }
                withAnimation(.easeOut(duration: 1.3).repeatForever(autoreverses: false)) { vai = true }
            }
    }
}

private extension View {
    func toque() -> some View { modifier(Toque()) }
}
