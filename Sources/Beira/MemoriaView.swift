import SwiftUI
import AppKit

/// Painel "Memória Leve" da aba em foco: os mesmos controles do painel do script, em SwiftUI.
struct MemoriaView: View {
    @ObservedObject var ml = MemoriaLeve.shared
    @EnvironmentObject var state: AppState
    @Local private var minutos = ""
    @Local private var segundos = ""
    @Environment(\.colorScheme) private var cs

    private var tab: LiveTab? { ml.abaAtual }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Memória Leve").font(.system(size: 15, weight: .semibold))
                    Text(tab.map { MemoriaLeve.host($0.url) } ?? "Nenhuma aba em foco")
                        .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button { MemoriaPanelController.shared.hide() } label: {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).frame(width: 24, height: 24)
                }.buttonStyle(.plain).foregroundStyle(.secondary)
            }
            if let t = tab { controles(t.url) } else {
                Text("Abra uma página no navegador para ajustar a economia dela.")
                    .font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 12)
            }
        }
        .padding(14)
        .frame(width: 332)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func controles(_ url: String) -> some View {
        let host = MemoriaLeve.host(url)
        let naAba = ml.naAba(url)
        if ml.excecao(host) {
            nota("Este site está nas exceções: nunca é limpo nem suspenso. Mude nos Ajustes.", aviso: false)
        }
        rotulo("Aplicar a")
        grade(2) {
            botao("Esta aba", on: naAba) { ml.escolher(url, aba: true); preencher(url) }
            botao("Este site", on: !naAba) { ml.escolher(url, aba: false); preencher(url) }
        }
        rotulo("Economia sem suspender")
        grade(3) {
            ForEach(0..<3) { i in botao(["Baixo", "Médio", "Alto"][i], on: ml.nivel(url) == i) { ml.ajustar(url) { $0.nivel = i } } }
        }
        Text(MemoriaLeve.ajudaNivel[ml.nivel(url)]).font(.system(size: 11.5)).foregroundStyle(.secondary).padding(.top, 4)

        rotulo("Suspender ou recarregar após")
        let explicito = ml.tempoExplicito(url)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 6), spacing: 5) {
            botao(naAba ? "Do site" : "Padrão", on: explicito == nil) { ml.ajustar(url) { $0.tempo = nil; $0.modo = nil } }
            botao("Desl.", on: explicito == 0) { ml.ajustar(url) { $0.tempo = 0 } }
            ForEach(MemoriaLeve.tempos, id: \.self) { n in
                botao(fmt(n), on: explicito == n) { ml.ajustar(url) { $0.tempo = n } }
            }
        }
        HStack(spacing: 5) {
            campo($minutos, "0"); Text("min").font(.system(size: 12)).foregroundStyle(.secondary)
            campo($segundos, "0"); Text("seg").font(.system(size: 12)).foregroundStyle(.secondary)
            botao("Aplicar", on: false) {
                let n = (Int(minutos) ?? 0) * 60 + (Int(segundos) ?? 0)
                if n >= 10 && n <= MemoriaLeve.maximo { ml.ajustar(url) { $0.tempo = n }; preencher(url) }
                else { ml.status = "Escolha entre 10 segundos e 35.791 minutos. Para desativar, use Desl." }
            }
        }
        .padding(.top, 6)
        .onAppear { preencher(url) }
        .onChange(of: "\(url)|\(ml.tempo(url))") { preencher(url) }

        rotulo("Ação programada")
        grade(2) {
            botao("💤 Suspender", on: ml.modo(url) == .susp) { ml.ajustar(url) { $0.modo = .susp } }
            botao("↻ Recarregar", on: ml.modo(url) == .rec) { ml.ajustar(url) { $0.modo = .rec } }
        }

        let tp = ml.tempo(url)
        let origem = naAba && ml.config.abas[url]?.tempo != nil ? "desta aba" : ml.config.sites[host]?.tempo != nil ? "do site" : "padrão"
        VStack(alignment: .leading, spacing: 3) {
            Text(ml.pausado(url) ? "Automação pausada neste site." :
                 tp > 0 ? "\(ml.modo(url) == .susp ? "Suspende" : "Recarrega") após \(fmt(tp)) em segundo plano. Tempo \(origem)." :
                 "Suspensão e recarga automáticas desligadas.")
            if let r = ml.resumo[url] { Text(r).foregroundStyle(.secondary) }
            if let st = ml.status { Text(st).foregroundStyle(st.hasPrefix("Escolha") ? Color.orange : Color.accentColor) }
            if ml.jsPermitido[BrowserBridge.preferred ?? .safari] == false {
                Text("Para limpar mídia e proteger formulários, ligue “Permitir JavaScript dos Eventos Apple” no menu Desenvolvedor do navegador. Sem isso, a suspensão continua funcionando.")
                    .foregroundStyle(.orange)
            }
        }
        .font(.system(size: 12)).padding(.vertical, 10)

        grade(2) {
            botao("Liberar agora", on: false) { ml.liberarAgora() }
            botao("Restaurar", on: false) { ml.restaurarAgora() }
            botao("Suspender agora", on: false) { ml.suspenderAgora() }
            botao("Recarregar agora", on: false) { ml.recarregarAgora() }
            botao(ml.pausado(url) ? "Ativar neste site" : "Pausar neste site", on: ml.pausado(url)) { ml.alternarPausa(url) }
            botao("Nunca suspender", on: false) { ml.adicionarExcecao(url); state.show("\(host) adicionado às exceções") }
        }
    }

    // MARK: Peças

    private func preencher(_ url: String) {
        let t = ml.tempo(url)
        minutos = String(t / 60); segundos = String(t % 60)
    }

    private func fmt(_ s: Int) -> String { s < 60 ? "\(s)s" : s % 60 == 0 ? "\(s / 60)m" : "\(s / 60)m \(s % 60)s" }

    private func rotulo(_ t: String) -> some View {
        Text(t).font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 12).padding(.bottom, 5)
    }

    private func nota(_ t: String, aviso: Bool) -> some View {
        Text(t).font(.system(size: 11.5)).foregroundStyle(aviso ? .orange : .secondary).padding(.top, 8)
    }

    private func grade<C: View>(_ n: Int, @ViewBuilder _ c: () -> C) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: n), spacing: 5, content: c)
    }

    private func campo(_ b: Binding<String>, _ p: String) -> some View {
        TextField(p, text: b).textFieldStyle(.plain).font(.system(size: 12)).multilineTextAlignment(.center)
            .frame(width: 44, height: 28)
            .background(Theme.fill(.tile, cs), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private func botao(_ t: String, on: Bool, _ acao: @escaping () -> Void) -> some View {
        Button(action: acao) {
            Text(t).font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity).frame(height: 29)
                .background(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Theme.fill(.tile, cs)),
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .foregroundStyle(on ? .white : .primary)
        }.buttonStyle(.plain)
    }
}

@MainActor
final class MemoriaPanelController {
    static let shared = MemoriaPanelController()
    private var panel: KeyablePanel?

    func toggle() { panel?.isVisible == true ? hide() : show() }

    func show() {
        if panel == nil {
            panel = makeGlassPanel(size: NSSize(width: 332, height: 560), radius: 15) {
                MemoriaView().environmentObject(AppState.shared)
            }
            panel?.onEscape = { [weak self] in self?.hide() }
        }
        guard let panel else { return }
        if let size = panel.contentView?.fittingSize, size.height > 100 { panel.setContentSize(size) }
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
