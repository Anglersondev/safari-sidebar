import SwiftUI
import AppKit

// MARK: - Regras de uma URL (tudo fica salvo em memoria.json assim que muda)

@MainActor
struct MemoriaRegras {
    let url: String
    static let padrao = -2, personalizado = -1
    private var ml: MemoriaLeve { .shared }

    var nivel: Binding<Int> {
        Binding(get: { ml.nivel(url) }, set: { n in ml.ajustar(url) { $0.nivel = n } })
    }
    var modo: Binding<Modo> {
        Binding(get: { ml.modo(url) }, set: { m in ml.ajustar(url) { $0.modo = m } })
    }
    var naAba: Binding<Bool> {
        Binding(get: { ml.naAba(url) }, set: { ml.escolher(url, aba: $0) })
    }
    var automatico: Binding<Bool> {
        Binding(get: { !ml.pausado(url) }, set: { if $0 == ml.pausado(url) { ml.alternarPausa(url) } })
    }
    /// -2 = padrão, 0 = desligado, >0 = segundos. "Padrão" também volta a ação ao padrão, como no script.
    var tempo: Binding<Int> {
        Binding(get: { ml.tempoExplicito(url) ?? Self.padrao }, set: { n in
            guard n != Self.personalizado else { return }
            ml.ajustar(url) { r in
                if n == Self.padrao { r.tempo = nil; r.modo = nil } else { r.tempo = n }
            }
        })
    }
}

extension MemoriaLeve {
    static func fmt(_ s: Int) -> String {
        Duration.seconds(s).formatted(.units(allowed: [.minutes, .seconds], width: .abbreviated).locale(Idioma.locale))
    }
}

// MARK: - Opções compactas de uma aba (botão da folha na linha da aba e painel ⌃⌥R)

struct MemoriaCompacta: View {
    @ObservedObject var ml = MemoriaLeve.shared
    @EnvironmentObject var state: AppState
    let url: String
    var alvo: LiveTab?
    var fechar: (() -> Void)?
    @Local private var custom = false
    @Local private var minutos = ""
    @Local private var segundos = ""
    @Local private var peso: Peso?
    @Environment(\.colorScheme) private var cs

    private var regras: MemoriaRegras { MemoriaRegras(url: url) }
    private var hostPuro: String { MemoriaLeve.host(url) }
    private var host: String { hostPuro.replacingOccurrences(of: "www.", with: "") }
    private var tab: LiveTab? { alvo.flatMap { state.liveTabs.first(where: $0.mesmaPosicao) } }
    private var navegador: Browser { tab?.browser ?? BrowserBridge.preferred ?? .safari }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            cabecalho
            if ml.excecao(hostPuro) {
                Text(T("Este site está na sua lista de sites para nunca mexer."))
                    .font(.system(size: 11.5)).foregroundStyle(.secondary).padding(.top, 12)
                Button(T("Tirar da lista")) { ml.removerExcecao(url) }
                    .controlSize(.small).padding(.top, 8)
            } else {
                controles
            }
        }
        .padding(14)
        .frame(width: 276, alignment: .leading)
        .onAppear {
            custom = ml.tempoExplicito(url).map { $0 > 0 && !MemoriaLeve.tempos.contains($0) } ?? false
            preencher()
        }
        .task(id: url) { peso = await BrowserBridge.pesos().first { $0.aba.url == url } }
    }

    private var cabecalho: some View {
        HStack(spacing: 10) {
            Favicon(url: url, size: 16).frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(host.isEmpty ? T("Esta página") : host).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(peso.map { resumoLinha + " · " + $0.texto } ?? resumoLinha).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            if let fechar {
                Button(action: fechar) {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).frame(width: 22, height: 22)
                        .background(Theme.fill(.tile, cs), in: Circle())
                }.buttonStyle(.plain).foregroundStyle(.secondary)
            }
        }
    }

    private var resumoLinha: String {
        if ml.excecao(hostPuro) { return T("Nunca suspender") }
        if ml.pausado(url) { return T("Automático pausado neste site") }
        let t = ml.tempo(url, aba: tab)
        guard t > 0 else { return ml.deMidia(hostPuro) ? T("Nunca suspender") : T("Economiza sem fechar a aba") }
        if ml.deMidia(hostPuro) && ml.modo(url) == .susp { return T("Suspende após %1 em silêncio", MemoriaLeve.fmt(t)) }
        return T(ml.modo(url) == .susp ? "Suspende depois de %1 sem uso" : "Recarrega depois de %1 sem uso", MemoriaLeve.fmt(t))
    }

    @ViewBuilder private var controles: some View {
        Divider().padding(.vertical, 12)
        VStack(alignment: .leading, spacing: 12) {
            if ml.deMidia(hostPuro) {
                Label(T("Sem mexer no áudio: nada muda enquanto houver som ou chamada."), systemImage: "speaker.wave.2")
                    .font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else { linha(T("Economia sem fechar a aba")) {
                Picker("", selection: regras.nivel) {
                    Text(T("Baixo")).tag(0); Text(T("Médio")).tag(1); Text(T("Alto")).tag(2)
                }.pickerStyle(.segmented).labelsHidden().disabled(!ml.config.limpeza)
                Text(ml.config.limpeza ? T(MemoriaLeve.ajudaNivel[ml.nivel(url)]) : T("Desligada nos Ajustes › Memória Leve."))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            } }
            linha(T("Suspender ou recarregar após")) {
                Picker("", selection: Binding(
                    get: { custom ? MemoriaRegras.personalizado : regras.tempo.wrappedValue },
                    set: { n in
                        if n == MemoriaRegras.personalizado { custom = true; preencher() }
                        else { custom = false; regras.tempo.wrappedValue = n }
                    })) {
                    Text(T("Padrão") + " (" + (ml.tempoPadrao(url) > 0 ? MemoriaLeve.fmt(ml.tempoPadrao(url)) : T("Desligado")) + ")").tag(MemoriaRegras.padrao)
                    Text(T("Desligado")).tag(0)
                    Divider()
                    ForEach(MemoriaLeve.tempos, id: \.self) { Text(MemoriaLeve.fmt($0)).tag($0) }
                    if let e = ml.tempoExplicito(url), e > 0, !MemoriaLeve.tempos.contains(e), !custom {
                        Text(MemoriaLeve.fmt(e)).tag(e)
                    }
                    Divider()
                    Text(T("Personalizado…")).tag(MemoriaRegras.personalizado)
                }.pickerStyle(.menu).labelsHidden()
                if custom {
                    HStack(spacing: 6) {
                        campo($minutos); Text("min").foregroundStyle(.secondary)
                        campo($segundos); Text("s").foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        Button(T("Aplicar")) {
                            let n = (Int(minutos) ?? 0) * 60 + (Int(segundos) ?? 0)
                            if n >= 10 && n <= MemoriaLeve.maximo { regras.tempo.wrappedValue = n }
                            else { ml.status = T("Escolha entre 10 segundos e 35.791 minutos. Para desativar, use Desligado.") }
                        }.controlSize(.small)
                    }.font(.system(size: 12))
                }
            }
            linha(T("Quando chegar a hora")) {
                Picker("", selection: regras.modo) {
                    Text(T("Suspender")).tag(Modo.susp); Text(T("Recarregar")).tag(Modo.rec)
                }.pickerStyle(.segmented).labelsHidden()
            }
            linha(T("Vale para")) {
                Picker("", selection: regras.naAba) {
                    Text(T("Este site")).tag(false); Text(T("Só esta aba")).tag(true)
                }.pickerStyle(.segmented).labelsHidden()
            }
            HStack {
                Text(T("Automático neste site")).font(.system(size: 12))
                Spacer(minLength: 0)
                Toggle("", isOn: regras.automatico).toggleStyle(.switch).controlSize(.mini).labelsHidden()
            }

            let avisos = [ml.status, ml.resumo[url]].compactMap { $0 }
            let semJS = ml.jsPermitido[navegador] == false
            if !avisos.isEmpty || semJS {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(avisos, id: \.self) { Text($0) }
                    if semJS {
                        Text(T("Para economizar dentro das páginas, ligue “{eventos}” nos ajustes do navegador."))
                            .foregroundStyle(.orange)
                    }
                }.font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
        Divider().padding(.vertical, 12)
        HStack(spacing: 8) {
            if let tab {
                Button { ml.suspender(tab) } label: { Label(T("Suspender agora"), systemImage: "moon.zzz") }
                    .buttonStyle(.borderedProminent).controlSize(.small)
            } else {
                Text(T("Fechada · abre com um clique na barra")).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Menu {
                if let tab {
                    Button(T("Recarregar agora")) { ml.recarregar(tab) }
                    if !ml.deMidia(hostPuro) {
                        Button(T("Liberar memória agora")) { ml.liberarAba(tab) }
                        Button(T("Trazer tudo de volta")) { ml.restaurarAba(tab) }
                    }
                    Divider()
                }
                Button(T("Nunca suspender este site")) { ml.adicionarExcecao(url) }
                Button(T("Ajustes da Memória Leve…")) { SettingsWindow.shared.show(.memoria) }
            } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().foregroundStyle(.secondary)
        }
    }

    private func linha<C: View>(_ titulo: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(titulo).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
            c()
        }
    }

    private func preencher() {
        let t = ml.tempo(url, aba: tab)
        minutos = String(t / 60); segundos = String(t % 60)
    }

    private func campo(_ b: Binding<String>) -> some View {
        TextField("0", text: b).textFieldStyle(.plain).multilineTextAlignment(.center)
            .frame(width: 42, height: 24)
            .background(Theme.fill(.tile, cs), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

// MARK: - As mesmas opções em menu (clique com o botão direito numa aba)

struct MemoriaMenu: View {
    @ObservedObject var ml = MemoriaLeve.shared
    let url: String
    var tab: LiveTab?

    var body: some View {
        let r = MemoriaRegras(url: url)
        Menu(T("Memória Leve")) {
            if ml.excecao(MemoriaLeve.host(url)) {
                Button(T("Tirar da lista")) { ml.removerExcecao(url) }
            } else {
                if !ml.deMidia(MemoriaLeve.host(url)) {
                    Picker(T("Economia de memória"), selection: r.nivel) {
                        Text(T("Baixo")).tag(0); Text(T("Médio")).tag(1); Text(T("Alto")).tag(2)
                    }
                }
                Picker(T("Suspender após"), selection: r.tempo) {
                    Text(T("Padrão")).tag(MemoriaRegras.padrao)
                    Text(T("Desligado")).tag(0)
                    ForEach(MemoriaLeve.tempos, id: \.self) { Text(MemoriaLeve.fmt($0)).tag($0) }
                }
                Picker(T("Quando chegar a hora"), selection: r.modo) {
                    Text(T("Suspender")).tag(Modo.susp); Text(T("Recarregar")).tag(Modo.rec)
                }
                Picker(T("Vale para"), selection: r.naAba) {
                    Text(T("Este site")).tag(false); Text(T("Só esta aba")).tag(true)
                }
                Toggle(T("Automático neste site"), isOn: r.automatico)
                Divider()
                if let tab { Button(T("Suspender agora")) { ml.suspender(tab) } }
                Button(T("Nunca suspender este site")) { ml.adicionarExcecao(url) }
            }
        }
    }
}

/// Botão da folha que aparece na linha da aba e abre as opções compactas.
struct MemoriaBotao: View {
    @EnvironmentObject var state: AppState
    let url: String
    var alvo: LiveTab?
    @Binding var aberto: Bool
    @Environment(\.colorScheme) private var cs

    var body: some View {
        Button { aberto.toggle() } label: {
            Image(systemName: "leaf").font(.system(size: 10, weight: .medium))
                .frame(width: 20, height: 20)
                .background(Theme.fill(.hover, cs).opacity(aberto ? 1 : 0.0001), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .buttonStyle(.plain).foregroundStyle(aberto ? .primary : .secondary).help(T("Memória Leve desta aba"))
        .popover(isPresented: $aberto, arrowEdge: Prefs.side == .left ? .trailing : .leading) {
            MemoriaCompacta(url: url, alvo: alvo).environmentObject(state)
        }
    }
}

// MARK: - Painel flutuante da aba em foco (⌃⌥R)

struct MemoriaView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var ml = MemoriaLeve.shared
    var tamanho: (CGSize) -> Void = { _ in }

    var body: some View {
        Group {
            if let t = ml.abaAtual {
                MemoriaCompacta(url: t.url, alvo: t, fechar: { MemoriaPanelController.shared.hide() }).id(t.url)
            } else {
                Text(T("Abra uma página no navegador para ajustar a economia dela."))
                    .font(.system(size: 12)).foregroundStyle(.secondary).padding(16).frame(width: 276)
            }
        }
        .fixedSize()
        .background(GeometryReader { g in
            Color.clear.onAppear { tamanho(g.size) }.onChange(of: g.size) { _, n in tamanho(n) }
        })
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

@MainActor
final class MemoriaPanelController {
    static let shared = MemoriaPanelController()
    private var panel: KeyablePanel?

    func toggle() { panel?.isVisible == true ? hide() : show() }

    fileprivate func ajustar(_ s: CGSize) {
        guard let panel, s.height > 40 else { return }
        var f = panel.frame
        let topo = f.maxY
        f.size = NSSize(width: ceil(s.width), height: ceil(s.height))
        f.origin.y = topo - f.height
        panel.setFrame(f, display: true)
    }

    func show() {
        if panel == nil {
            panel = makeGlassPanel(size: NSSize(width: 304, height: 420), radius: 15) {
                MemoriaView(tamanho: { s in MemoriaPanelController.shared.ajustar(s) })
                    .environmentObject(AppState.shared)
            }
            panel?.onEscape = { [weak self] in self?.hide() }
        }
        guard let panel else { return }
        let anchor = SidebarController.shared.frame
        let screen = NSScreen.screens.first { $0.frame.intersects(anchor) }?.visibleFrame ?? NSScreen.main!.visibleFrame
        var x = Prefs.side == .left ? anchor.maxX + 8 : anchor.minX - panel.frame.width - 8
        x = min(max(x, screen.minX + 8), screen.maxX - panel.frame.width - 8)
        let y = max(screen.minY + 8, anchor.maxY - 52 - panel.frame.height)
        panel.setFrameOrigin(NSPoint(x: x, y: y))
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.makeKey()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.14; panel.animator().alphaValue = 1 }
        Task { await AppState.shared.refreshTabs() }
    }

    func hide() { panel?.orderOut(nil); AppState.shared.showMemoria = false; MemoriaLeve.shared.status = nil }
}
