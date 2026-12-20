import AppKit
import SwiftUI
import ServiceManagement
import UniformTypeIdentifiers

enum SidebarSide: String, CaseIterable { case left, right }
enum TriggerMode: String, CaseIterable { case edge, shortcut, always }

enum Prefs {
    @AppStorage("side") static var side: SidebarSide = .left
    @AppStorage("trigger") static var trigger: TriggerMode = .edge
    @AppStorage("width") static var width: Double = 272
    @AppStorage("liveTabs") static var liveTabs = false
}

/// Estado compartilhado e ações de alto nível (Smart Save, Smart Copy...).
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var liveTabs: [LiveTab] = []
    @Published var toast: String?
    @Published var editingID: UUID?
    @Published var filter = ""

    private var pollTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    let store = Store.shared

    // MARK: Abas ao vivo

    func startPolling() {
        guard Prefs.liveTabs, pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshTabs()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    func stopPolling() { pollTask?.cancel(); pollTask = nil }

    func refreshTabs() async {
        let tabs = await BrowserBridge.liveTabs(Browser.running)
        if tabs != liveTabs { liveTabs = tabs }
    }

    func setLiveTabs(_ on: Bool) {
        Prefs.liveTabs = on
        objectWillChange.send()
        if on { startPolling() } else { stopPolling(); liveTabs = [] }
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
