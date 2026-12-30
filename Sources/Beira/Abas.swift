import AppKit
import SwiftUI

/// Uma aba que a pessoa fechou, para voltar com um clique. Fica só na memória: nada disto vai para o disco.
struct Fechada: Identifiable, Equatable {
    let id = UUID()
    let titulo: String
    let url: String
}

extension Array where Element == Fechada {
    /// A mais nova primeiro, sem repetir o endereço.
    mutating func lembrar(_ titulo: String, _ url: String, maximo: Int = 25) {
        guard url.hasPrefix("http") else { return }
        removeAll { $0.url.urlKey == url.urlKey }
        insert(Fechada(titulo: titulo.isEmpty ? url : titulo, url: url), at: 0)
        if count > maximo { removeLast(count - maximo) }
    }
}

/// Abas com o mesmo endereço.
enum Repetidas {
    /// As cópias que podem fechar: de cada endereço fica a aba em uso ou, sem ela, a primeira.
    static func copias(_ abas: [LiveTab]) -> [LiveTab] {
        var ficam: [String: LiveTab] = [:]
        for t in abas where t.url.hasPrefix("http") {
            let k = t.url.urlKey
            if ficam[k] == nil || (t.active && ficam[k]?.active == false) { ficam[k] = t }
        }
        return abas.filter { t in t.url.hasPrefix("http") && ficam[t.url.urlKey]?.id != t.id }
    }
}

@MainActor
extension AppState {
    // MARK: Fechadas

    /// Guarda as abas que sumiram desta janela desde a última leitura. As suspensas continuam na barra, então não entram.
    func lembrarFechadas(_ urls: [String], titulos: [LiveTab]) {
        let suspensas = Set(store.library.spaces.flatMap { $0.parked ?? [] }.map(\.url.urlKey))
        for u in urls where !suspensas.contains(u.urlKey) { fechadas.lembrar(titulos.first { $0.url == u }?.title ?? "", u) }
    }

    func reabrirFechada(_ f: Fechada? = nil) {
        guard let f = f ?? fechadas.first else { return show(T("Nenhuma aba fechada ainda")) }
        fechadas.removeAll { $0.id == f.id }
        BrowserBridge.open(f.url)
        Task { try? await Task.sleep(for: .milliseconds(500)); await refreshTabs() }
    }

    // MARK: Repetidas

    var repetidas: [LiveTab] {
        let c = Repetidas.copias(abasDaqui)
        return Set(c.map(\.url.urlKey)).isSubset(of: repetidasIgnoradas) ? [] : c
    }

    /// De trás para a frente, para fechar uma não mudar o lugar das outras. Todas ficam na lista das fechadas.
    func fechar(varias l: [LiveTab]) {
        Task {
            for t in l.sorted(by: { ($0.window, $0.index) > ($1.window, $1.index) }) {
                if await BrowserBridge.close(t) { fechadas.lembrar(t.title, t.url) }
                else { show(T("Não consegui conferir agora. Tente mais tarde.")) }
            }
            await refreshTabs()
        }
    }

    // MARK: Escolher várias

    var abasEscolhidas: [LiveTab] { escolhidas.isEmpty ? [] : comNumero(unsavedTabs).filter { escolhidas.contains($0.id) }.map(\.aba) }

    /// Clique numa aba. Com ⌘ entra ou sai da escolha; com ⇧, vai até ela; com a escolha já começada, qualquer clique escolhe.
    func clicar(_ t: LiveTab, numero n: Int) {
        let m = NSEvent.modifierFlags
        if m.contains(.shift), let de = ultimaEscolhida {
            let ids = comNumero(unsavedTabs).map(\.id)
            if let a = ids.firstIndex(of: de), let b = ids.firstIndex(of: n) { escolhidas.formUnion(ids[min(a, b)...max(a, b)]); ultimaEscolhida = n; return }
        }
        guard !escolhidas.isEmpty || !m.isDisjoint(with: [.command, .shift]) else { return BrowserBridge.focus(t) }
        escolher(n)
    }

    func escolher(_ n: Int) {
        withAnimation(.easeOut(duration: 0.15)) {
            if escolhidas.remove(n) == nil { escolhidas.insert(n); ultimaEscolhida = n }
            if escolhidas.isEmpty { ultimaEscolhida = nil }
        }
    }

    func largarEscolha() { withAnimation(.easeOut(duration: 0.15)) { escolhidas = []; ultimaEscolhida = nil } }

    func salvarEscolhidas(emPasta: Bool) {
        let l = abasEscolhidas
        var pasta: Folder?
        mostrarEspaco()
        withAnimation(Theme.spring) {
            if store.espacoFechado { store.alternarEspaco() }
            if emPasta { pasta = store.addFolder(name: T("Nova pasta")) }
            for t in l { if let s = store.save(title: t.title, url: t.url, folder: pasta?.id), s.pinned || emPasta { store.guardar(s.id, pasta: pasta?.id) } }
        }
        largarEscolha()
        if let pasta { editingID = pasta.id }   // já pronta para receber um nome
        show(T("Salvo em %1", store.active.name))
    }
}

/// Em cima das abas: o que fazer com as escolhidas ou, sem escolha, o aviso de abas repetidas.
struct AvisoDasAbas: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs

    var body: some View {
        let l = state.abasEscolhidas
        if !l.isEmpty {
            HStack(spacing: 2) {
                Text(T("Escolhidas: %1", l.count)).font(.barra(12.5, .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 2)
                IconButton("pin", size: 12, help: T("Salvar no espaço")) { state.salvarEscolhidas(emPasta: false) }
                IconButton("folder.badge.plus", size: 12, help: T("Salvar numa pasta nova")) { state.salvarEscolhidas(emPasta: true) }
                if state.separa {
                    Menu {
                        ForEach(store.library.spaces.filter { $0.id != store.active.id }) { s in
                            Button(s.name) { withAnimation(Theme.spring) { l.forEach { state.levar($0, para: s.id) } }; state.largarEscolha(); state.show(T("Movido para %1", s.name)) }
                        }
                    } label: { Image(systemName: "arrow.right.square").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).frame(width: 26, height: 26) }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().foregroundStyle(.secondary).help(T("Mover para"))
                }
                IconButton("trash", size: 12, help: T("Fechar as escolhidas")) { state.largarEscolha(); state.fechar(varias: l) }
                IconButton("xmark", size: 10, help: T("Cancelar")) { state.largarEscolha() }
            }
            .modifier(Cartao())
        } else {
            let r = state.repetidas
            if !r.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "square.on.square").font(.system(size: 12)).foregroundStyle(.secondary)
                    Text(T("Repetidas: %1", r.count)).font(.barra(12.5)).lineLimit(1).minimumScaleFactor(0.75)
                    Spacer(minLength: 2)
                    Button(T("Fechar cópias")) { state.fechar(varias: r) }
                        .buttonStyle(.plain).font(.barra(12, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, 8).frame(height: 24).background(Theme.fill(.selected, cs), in: Capsule())
                        .help(r.map(\.title).joined(separator: "\n"))
                    IconButton("xmark", size: 9, help: T("Agora não")) { withAnimation(.easeOut(duration: 0.15)) { state.repetidasIgnoradas.formUnion(r.map(\.url.urlKey)) } }
                }
                .modifier(Cartao())
            }
        }
    }

    private struct Cartao: ViewModifier {
        @Environment(\.colorScheme) private var cs
        func body(content: Content) -> some View {
            content.padding(.leading, 10).padding(.trailing, 4).frame(height: 36)
                .background(Theme.fill(.tile, cs), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(.primary.opacity(0.1)))
                .transition(.opacity)
        }
    }
}

/// As últimas fechadas, num menu.
struct MenuDasFechadas: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        ForEach(state.fechadas.prefix(15)) { f in Button(f.titulo.count > 60 ? f.titulo.prefix(60) + "…" : f.titulo) { state.reabrirFechada(f) } }
        Divider()
        Button(T("Limpar a lista")) { state.fechadas = [] }
    }
}
