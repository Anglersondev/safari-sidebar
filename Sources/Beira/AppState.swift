import AppKit
import SwiftUI
import ServiceManagement
import UniformTypeIdentifiers

enum SidebarSide: String, CaseIterable { case left, right }
enum TriggerMode: String, CaseIterable { case edge, shortcut, always }
enum Placement: String, CaseIterable { case attached, screenEdge }

enum Prefs {
    @AppStorage("side") static var side: SidebarSide = .left
    @AppStorage("trigger") static var trigger: TriggerMode = .edge
    @AppStorage("width") static var width: Double = 248
    @AppStorage("liveTabs") static var liveTabs = true
    @AppStorage("placement") static var placement: Placement = .attached
    @AppStorage("makeRoom") static var makeRoom = true
}

/// Estado compartilhado e ações de alto nível (Smart Save, Smart Copy...).
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var liveTabs: [LiveTab] = []
    @Published var toast: String?
    @Published var editingID: UUID?
    @Published var filter = ""
    /// +1 quando o próximo espaço entra pela direita, -1 pela esquerda (direção da transição).
    @Published var spaceDirection = 1
    @Published var showTrash = false

    private var pollTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    let store = Store.shared

    // MARK: Abas ao vivo

    func startPolling() {
        guard Prefs.liveTabs, pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshTabs()
                try? await Task.sleep(for: .seconds(Prefs.placement == .attached ? 1.2 : 3))
            }
        }
    }

    func stopPolling() { pollTask?.cancel(); pollTask = nil }

    /// Grudada: só as abas da janela da frente do navegador ao lado. Borda da tela: todos os navegadores.
    func refreshTabs() async {
        var tabs: [LiveTab]
        if Prefs.placement == .attached, let b = BrowserBridge.preferred {
            tabs = await BrowserBridge.liveTabs([b]).filter { $0.window == 1 }
        } else {
            tabs = await BrowserBridge.liveTabs(Browser.running)
        }
        if tabs != liveTabs { liveTabs = tabs }
    }

    func setLiveTabs(_ on: Bool) {
        Prefs.liveTabs = on
        objectWillChange.send()
        if on { startPolling() } else { stopPolling(); liveTabs = [] }
    }

    // MARK: Espaços

    func selectSpace(_ id: UUID) {
        let spaces = store.library.spaces
        guard let to = spaces.firstIndex(where: { $0.id == id }), id != store.active.id else { return }
        spaceDirection = to > store.activeIndex ? 1 : -1
        editingID = nil
        withAnimation(Theme.spring) { store.selectSpace(id) }
    }

    func switchSpace(by delta: Int) {
        let spaces = store.library.spaces
        let next = store.activeIndex + delta
        if spaces.indices.contains(next) { selectSpace(spaces[next].id) }
    }

    func newSpace() {
        let s = store.addSpace(name: "Espaço \(store.library.spaces.count + 1)")
        selectSpace(s.id)
        editingID = s.id
    }

    /// URL da aba em foco na janela da frente do último navegador usado.
    var activeURL: String? {
        let b = BrowserBridge.preferred
        return liveTabs.first { $0.active && $0.window == 1 && $0.browser == b }?.url
    }

    // MARK: Ações

    func show(_ message: String) {
        toast = message
        Toast.shared.show(message)
    }

    func smartSave() {
        guard let b = BrowserBridge.preferred else { return show("Abra um navegador para salvar a página") }
        Task {
            guard let tab = await BrowserBridge.currentTab(b) else { return show("Não consegui ler a aba do \(b.name)") }
            if store.save(title: tab.title, url: tab.url) != nil { show("Salvo em \(store.active.name)") }
        }
    }

    func smartCopy() {
        guard let b = BrowserBridge.preferred else { return show("Nenhum navegador aberto") }
        Task {
            guard let tab = await BrowserBridge.currentTab(b) else { return show("Não consegui ler a aba do \(b.name)") }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(tab.url, forType: .string)
            show("Link copiado")
        }
    }

    func saveAllTabs() {
        guard let b = BrowserBridge.preferred else { return show("Nenhum navegador aberto") }
        Task {
            let tabs = await BrowserBridge.liveTabs([b])
            guard !tabs.isEmpty else { return show("Nenhuma aba encontrada") }
            let f = DateFormatter(); f.dateFormat = "d MMM, HH:mm"
            let n = store.saveAll(tabs, folderName: "Abas de \(f.string(from: Date()))")
            show("\(n) abas salvas numa pasta nova")
        }
    }

    func navigate(_ nav: BrowserBridge.Nav) {
        guard let b = BrowserBridge.preferred else { return }
        Task {
            let ok = await BrowserBridge.navigate(b, nav)
            if !ok && b.isSafari && nav != .reload {
                show("No Safari: Desenvolvedor > Permitir JavaScript dos Eventos Apple")
            }
            try? await Task.sleep(for: .milliseconds(400))
            await refreshTabs()
        }
    }

    func openDownloads() {
        NSWorkspace.shared.open(FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0])
    }

    func copyCurrentURL() {
        guard let url = activeURL else { return smartCopy() }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url, forType: .string)
        show("Link copiado")
    }

    func open(_ link: Link) {
        store.markOpened(link.id)
        BrowserBridge.open(link.url)
    }

    func openPinned(number n: Int) {
        let pins = store.pinned
        guard pins.indices.contains(n - 1) else { return }
        open(pins[n - 1])
    }

    func copy(_ link: Link) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(link.url, forType: .string)
        show("Link copiado")
    }

    // MARK: Arquivos

    func importBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json, UTType(filenameExtension: "ssb") ?? .data]
        panel.message = "Escolha um backup .ssb ou um JSON exportado pela Beira"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { show("\(try store.importFile(url)) links importados") } catch { show("Arquivo não reconhecido") }
    }

    func exportLibrary() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Beira.json"
        panel.allowedContentTypes = [.json]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try store.exportJSON(to: url); show("Biblioteca exportada") } catch { show("Falha ao exportar") }
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do { newValue ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
            catch { show("Não consegui mudar o início automático") }
            objectWillChange.send()
        }
    }
}
