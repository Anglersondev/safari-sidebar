import AppKit
import SwiftUI

/// Configuração inicial: todas as permissões e escolhas em uma tela, com o estado de cada uma
/// ao vivo. Abre sozinha na primeira vez (e pelo instalador); depois, pela engrenagem.
@MainActor
final class ConfiguracaoWindow {
    static let shared = ConfiguracaoWindow()
    private var window: NSWindow?

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 640),
                             styleMask: [.titled, .closable], backing: .buffered, defer: true)
            w.title = "Configurar a Beira"
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: ConfiguracaoView().environmentObject(AppState.shared))
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func close() { window?.close() }
}

/// Permissão de controlar o navegador (Automação), sem perguntar ou perguntando.
enum Automacao {
    enum Estado { case permitida, negada, naoPerguntada, navegadorFechado }

    /// Pode demorar (fica esperando a resposta do pedido): chame fora da thread principal.
    nonisolated static func estado(_ b: Browser, perguntar: Bool) -> Estado {
        let alvo = NSAppleEventDescriptor(bundleIdentifier: b.rawValue)
        guard let desc = alvo.aeDesc else { return .navegadorFechado }
        switch AEDeterminePermissionToAutomateTarget(desc, typeWildCard, typeWildCard, perguntar) {
        case noErr: return .permitida
        case OSStatus(errAEEventNotPermitted): return .negada
        case OSStatus(errAEEventWouldRequireUserConsent): return .naoPerguntada
        default: return .navegadorFechado
        }
    }
}

struct ConfiguracaoView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject private var ml = MemoriaLeve.shared
    @Local private var acesso = Acesso.permitido
    @Local private var automacao: Automacao.Estado = .naoPerguntada
    @Local private var modo = Prefs.modoBarra
    @Local private var comoJS = false
    @Local private var testandoJS = false
    private let relogio = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var navegador: Browser { BrowserBridge.preferred ?? .safari }
    private var jsOk: Bool? { ml.jsPermitido[navegador] }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Vamos deixar tudo pronto").font(.system(size: 20, weight: .semibold))
                Text("Cada item mostra se já está liberado. Tudo fica só neste Mac.")
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 14)

            Form {
                Section("Permissões") {
                    passo("Controlar o \(nome(navegador))", "Lê e espelha as abas, troca, fecha e salva.",
                          ok: automacao == .permitida, aviso: avisoAutomacao) {
                        Button(automacao == .negada ? "Abrir Ajustes" : "Permitir") { pedirAutomacao() }
                    }
                    passo("Acessibilidade", "Mede as abas do Safari para a barrinha ficar na medida certa e acompanhar a largura.",
                          ok: acesso, aviso: acesso ? nil : "Se a Beira já aparece ligada lá, desligue e ligue de novo.") {
                        Button("Permitir") { Acesso.pedir(); Acesso.abrirAjustes("Privacy_Accessibility") }
                    }
                    passo("JavaScript dos Eventos Apple", "Para a Memória Leve economizar memória dentro das páginas.",
                          ok: jsOk == true, aviso: jsOk == false ? "Ainda desligado no \(nome(navegador))." : nil) {
                        HStack {
                            Button("Como ligar") { comoJS.toggle() }
                            Button(testandoJS ? "Testando…" : "Testar") { testarJS() }.disabled(testandoJS)
                        }
                    }
                    if comoJS {
                        Text(navegador == .safari || navegador == .safariTP
                             ? "No Safari: Ajustes › Avançado › marque \"Mostrar recursos para desenvolvedores web\". Depois, no menu Desenvolvedor, marque \"Permitir JavaScript dos Eventos Apple\"."
                             : "No Chrome: menu Visualizar › Desenvolvedor › marque \"Permitir JavaScript dos Eventos Apple\".")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
                Section("Como a barra fica") {
                    Picker("Barra lateral", selection: $modo) {
                        ForEach(ModoBarra.allCases) { Text($0.nome).tag($0) }
                    }
                    .onChange(of: modo) { _, v in
                        Prefs.modoBarra = v
                        SidebarController.shared.hide(); SidebarController.shared.relayout()
                    }
                    Text("Com as abas verticais do Safari (Visualizar › Layout das abas › Vertical), a Beira recolhida fica igual à faixa dele, por cima.")
                        .font(.caption).foregroundStyle(.secondary)
                    Toggle("Abrir a Beira ao ligar o Mac", isOn: Binding(get: { state.launchAtLogin }, set: { state.launchAtLogin = $0 }))
                    Toggle("Economizar memória em todo site, sem suspender", isOn: $ml.config.limpeza)
                }
            }
            .formStyle(.grouped)

            HStack {
                Text(tudoPronto ? "Tudo pronto." : "Dá para usar já; o que faltar você libera depois pela engrenagem.")
                    .font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("Concluir") {
                    UserDefaults.standard.set(true, forKey: "configurado")
                    ConfiguracaoWindow.shared.close()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 24).padding(.vertical, 16)
        }
        .frame(width: 520, height: 640)
        .onAppear(perform: atualizar)
        .onReceive(relogio) { _ in atualizar() }
    }

    private var tudoPronto: Bool { acesso && automacao == .permitida && jsOk == true }

    private var avisoAutomacao: String? {
        switch automacao {
        case .permitida: nil
        case .negada: "Foi negada. Em Automação, ligue o \(nome(navegador)) dentro da Beira."
        case .naoPerguntada: nil
        case .navegadorFechado: "Abra o \(nome(navegador)) para liberar."
        }
    }

    private func passo<B: View>(_ titulo: String, _ texto: String, ok: Bool, aviso: String?, @ViewBuilder botao: () -> B) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 18)).foregroundStyle(ok ? Color.green : Color.secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(titulo).font(.system(size: 13, weight: .semibold))
                Text(texto).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if let aviso { Text(aviso).font(.caption).foregroundStyle(.orange) }
            }
            Spacer(minLength: 8)
            if !ok { botao() }
        }
        .padding(.vertical, 2)
    }

    private func nome(_ b: Browser) -> String {
        b.app?.localizedName ?? (b == .safari ? "Safari" : "navegador")
    }

    private func atualizar() {
        acesso = Acesso.permitido
        let b = navegador
        DispatchQueue.global(qos: .utility).async {
            let e = Automacao.estado(b, perguntar: false)
            DispatchQueue.main.async { automacao = e }
        }
    }

    private func pedirAutomacao() {
        let b = navegador
        if automacao == .negada { Acesso.abrirAjustes("Privacy_Automation"); return }
        if !b.isRunning, let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: b.rawValue) {
            let c = NSWorkspace.OpenConfiguration(); c.activates = false
            NSWorkspace.shared.openApplication(at: u, configuration: c)
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let e = Automacao.estado(b, perguntar: true)
            DispatchQueue.main.async { automacao = e }
        }
    }

    private func testarJS() {
        testandoJS = true
        let b = navegador
        Task {
            let r = await BrowserBridge.runJSFront(b, js: "1+1")
            switch r {
            case .ok: ml.jsPermitido[b] = true
            case .notAllowed: ml.jsPermitido[b] = false; comoJS = true
            case .moved: break
            }
            testandoJS = false
        }
    }
}
