import AppKit
import SwiftUI

/// Espaços como no Arc: cada um com as suas abas, a sua cor e o seu ícone, e os favoritos em todos.
/// As abas continuam todas no Safari; o app lembra de qual espaço é cada uma e mostra só as do espaço aberto.
@MainActor
extension AppState {
    /// Só faz diferença com mais de um espaço.
    var separa: Bool { Prefs.abasPorEspaco && store.library.spaces.count > 1 }

    /// O espaço de uma aba lida agora há pouco.
    func espaco(de t: LiveTab) -> UUID? {
        liveTabs.firstIndex { $0.id == t.id && $0.url == t.url }.flatMap { historico.abas.indices.contains($0) ? historico.abas[$0].espaco : nil }
    }

    /// As abas do espaço aberto (todas, se a pessoa não quer separar).
    var abasDaqui: [LiveTab] {
        guard separa, historico.abas.count == liveTabs.count else { return liveTabs }
        let aqui = store.active.id, existem = Set(store.library.spaces.map(\.id))
        return zip(liveTabs, historico.abas).filter { $1.espaco == aqui || !existem.contains($1.espaco ?? aqui) }.map(\.0)
    }

    func levar(_ t: LiveTab, para e: UUID) {
        guard let i = liveTabs.firstIndex(where: { $0.id == t.id }) else { return }
        historico.levar(aba: i, para: e)
        objectWillChange.send()
    }

    /// Some da barra na hora; a próxima leitura confirma.
    func fechar(_ t: LiveTab) {
        BrowserBridge.close(t)
        fechadas.lembrar(t.title, t.url)
        if let i = liveTabs.firstIndex(where: { $0.id == t.id }) {
            withAnimation(.easeOut(duration: 0.18)) { historico.tirar(i); _ = liveTabs.remove(at: i) }
        }
        Task { try? await Task.sleep(for: .milliseconds(300)); await refreshTabs() }
    }

    /// Não tem volta: confirma antes.
    func esvaziarLixeira() {
        let a = NSAlert()
        a.messageText = T("Esvaziar") + ": " + T("Lixeira") + " (\(store.trashed.count))"
        a.informativeText = store.trashed.prefix(5).map(\.title).joined(separator: "\n") + (store.trashed.count > 5 ? "\n…" : "")
        a.addButton(withTitle: T("Esvaziar")).hasDestructiveAction = true
        a.addButton(withTitle: T("Cancelar"))
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn { withAnimation(Theme.spring) { store.emptyTrash() } }
    }

    /// A pessoa escolheu no próprio Safari uma aba de outro espaço, ou fechou a que estava usando.
    func seguir(_ passo: Historico.Passo) {
        guard separa, Date().timeIntervalSince(trocouEm) > 2, editingID == nil else { return }
        switch passo {
        case .nada: break
        case .foi(let e):
            if let e, e != store.active.id, store.library.spaces.contains(where: { $0.id == e }) { selectSpace(e, comAba: false) }
        case .fechou:
            // O Safari mostrou a aba vizinha, que pode ser de outro espaço: continua neste, se ele ainda tem abas.
            guard let i = historico.abas.indices.first(where: { liveTabs.indices.contains($0) && liveTabs[$0].active && liveTabs[$0].window == 1 }),
                  historico.abas[i].espaco != store.active.id else { return }
            mostrarAbaDaqui()
        }
    }

    /// Vai para a última aba usada neste espaço, se a da frente é de outro.
    func mostrarAbaDaqui() {
        guard separa, let i = historico.ultima(de: store.active.id), liveTabs.indices.contains(i), !liveTabs[i].active else { return }
        BrowserBridge.focus(liveTabs[i])
        Task { try? await Task.sleep(for: .milliseconds(300)); await refreshTabs() }
    }

    func apagarEspaco(_ s: Space) {
        if s.links.contains(where: { !$0.isTrashed && !$0.pinned }) {
            let a = NSAlert()
            a.messageText = T("Apagar o espaço “%1”?", s.name)
            a.informativeText = T("Os sites salvos nele também serão apagados.")
            a.addButton(withTitle: T("Apagar espaço")).hasDestructiveAction = true
            a.addButton(withTitle: T("Cancelar"))
            NSApp.activate(ignoringOtherApps: true)
            guard a.runModal() == .alertFirstButtonReturn else { return }
        }
        withAnimation(Theme.spring) { store.deleteSpace(s.id) }
        historico.trocar(s.id, por: store.active.id)
        ajustarAtalhos()
    }

    /// Sites, abas ou outro espaço soltos no ícone de um espaço.
    func soltar(_ itens: [Solto], em e: Space) -> Bool {
        var ok = false
        for i in itens {
            switch i {
            case .espaco(let id):
                withAnimation(Theme.spring) { store.moverEspaco(id, noLugarDe: e.id) }
                return true
            case .salvo(let id):
                store.moveLink(id, toSpace: e.id); store.update(id) { $0.pinned = false }; ok = true
            case .site(let url):
                if let t = liveTabs.first(where: { $0.url.urlKey == url.urlKey }) { levar(t, para: e.id); ok = true }
            case .doSafari(let id):
                guard let s = FavoritosDoSafari.shared.item(id), let u = s.url, let l = store.save(title: s.titulo, url: u) else { continue }
                store.moveLink(l.id, toSpace: e.id); store.ocultar(id); ok = true
            case .pasta: continue
            }
        }
        if ok { mostrarEspaco(); show(T("Movido para %1", e.name)) }
        return ok
    }

    /// ⌃1 a ⌃9 só valem com o navegador na frente e mais de um espaço; fora daí, as teclas são dos outros apps.
    func ajustarAtalhos() {
        let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let n = store.library.spaces.count, vale = n > 1 && (NSApp.isActive || id.flatMap(Browser.init(rawValue:)) != nil)
        HotKeys.shared.espacos(vale ? min(n, 9) : 0) { [weak self] i in
            guard let self, self.store.library.spaces.indices.contains(i) else { return }
            self.selectSpace(self.store.library.spaces[i].id)
        }
    }

    // MARK: Lembrar ao fechar o app

    private var arquivoDasAbas: URL { store.directory.appendingPathComponent("abas.json") }

    func lembrarAbas() {
        let l = store.library.spaces.count > 1 ? historico.lugares : [:]
        guard l != abasGravadas else { return }
        abasGravadas = l
        guard let d = try? JSONEncoder().encode(l) else { return }
        try? d.write(to: arquivoDasAbas, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: arquivoDasAbas.path)
    }

    func recuperarAbas() {
        guard let d = try? Data(contentsOf: arquivoDasAbas), let l = try? JSONDecoder().decode([String: UUID].self, from: d) else { return }
        historico.lembradas = l; abasGravadas = l
    }
}
