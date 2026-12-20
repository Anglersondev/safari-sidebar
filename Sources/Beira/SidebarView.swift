import SwiftUI
import UniformTypeIdentifiers

struct SidebarView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Local private var showTrash = false
    @Local private var tabsCollapsed = false

    var body: some View {
        VStack(spacing: 0) {
            header
            SearchField(text: $state.filter)
                .padding(.horizontal, 10).padding(.bottom, 8)
            Divider().opacity(0.5)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if showTrash {
                        TrashView(open: $showTrash)
                    } else if state.filter.isEmpty {
                        if !store.pinned.isEmpty { PinnedGrid(links: store.pinned) }
                        library
                        liveTabsSection
                    } else {
                        let results = store.search(state.filter)
                        SectionLabel(results.isEmpty ? "Nada encontrado" : "Resultados")
                        ForEach(results) { LinkRow(link: $0) }
                    }
                }
                .padding(10)
            }
            .scrollIndicators(.never)
            .dropDestination(for: URL.self) { urls, _ in saveDropped(urls, folder: nil) }
            Divider().opacity(0.5)
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Cabeçalho com espaços

    private var header: some View {
        HStack(spacing: 6) {
            Circle().fill(Color(hex: store.active.colorHex)).frame(width: 9, height: 9)
            Menu {
                ForEach(store.library.spaces) { s in
                    Button { store.selectSpace(s.id) } label: {
                        Label(s.name, systemImage: s.id == store.active.id ? "checkmark" : s.symbol)
                    }
                }
                Divider()
                Button("Novo espaço") { store.addSpace(name: "Espaço \(store.library.spaces.count + 1)") }
                Button("Renomear espaço") { state.editingID = store.active.id }
                if store.library.spaces.count > 1 {
                    Button("Apagar espaço", role: .destructive) { store.deleteSpace(store.active.id) }
                }
            } label: {
                HStack(spacing: 6) {
                    if state.editingID == store.active.id {
                        InlineRename(initial: store.active.name) { store.renameSpace(store.active.id, to: $0) }
                    } else {
                        Text(store.active.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    }
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                }
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            Spacer()
            IconButton("plus", help: "Salvar a aba atual (\(HotKeys.smartSave.label))") { state.smartSave() }
            IconButton("command", help: "Command Panel (\(HotKeys.commandPanel.label))") { CommandPanelController.shared.show() }
        }
        .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 8)
        .contentShape(Rectangle())
        .gesture(spaceSwipe)
    }

    /// Deslize horizontal no cabeçalho troca de espaço.
    private var spaceSwipe: some Gesture {
        DragGesture(minimumDistance: 30).onEnded { v in
            let spaces = store.library.spaces
            guard let i = spaces.firstIndex(where: { $0.id == store.active.id }) else { return }
            let next = v.translation.width < 0 ? i + 1 : i - 1
            if spaces.indices.contains(next) { store.selectSpace(spaces[next].id) }
        }
    }

    // MARK: Biblioteca

    private var library: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                SectionLabel("Biblioteca")
                Spacer()
                IconButton("folder.badge.plus", size: 11, help: "Nova pasta") {
                    let f = store.addFolder(name: "Nova pasta"); state.editingID = f.id
                }
            }
            ForEach(store.folders(parent: nil)) { FolderNode(folder: $0, depth: 0) }
            ForEach(store.links(in: nil)) { LinkRow(link: $0) }
            if store.active.links.filter({ !$0.isTrashed }).isEmpty && store.active.folders.isEmpty {
                EmptyHint()
            }
        }
    }

    // MARK: Abas abertas

    @ViewBuilder private var liveTabsSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Button { withAnimation(.easeOut(duration: 0.15)) { tabsCollapsed.toggle() } } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold))
                            .rotationEffect(.degrees(tabsCollapsed ? 0 : 90))
                        SectionLabel("Abas abertas\(state.liveTabs.isEmpty ? "" : " · \(state.liveTabs.count)")")
                    }
                }.buttonStyle(.plain)
                Spacer()
                if Prefs.liveTabs && !state.liveTabs.isEmpty {
                    IconButton("tray.and.arrow.down", size: 11, help: "Salvar todas numa pasta (\(HotKeys.saveAllTabs.label))") { state.saveAllTabs() }
                }
            }
            if !tabsCollapsed {
                if !Prefs.liveTabs {
                    Button { state.setLiveTabs(true) } label: {
                        Label("Mostrar abas do Safari e Chrome", systemImage: "rectangle.stack")
                            .font(.system(size: 12)).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8).background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }.buttonStyle(.plain)
                    Text("O macOS vai pedir permissão de Automação uma vez por navegador.")
                        .font(.system(size: 10)).foregroundStyle(.tertiary).padding(.horizontal, 2)
                } else if state.liveTabs.isEmpty {
                    Text("Nenhuma aba aberta nos navegadores suportados").font(.system(size: 11)).foregroundStyle(.tertiary).padding(.leading, 4)
                } else {
                    ForEach(state.liveTabs) { TabRow(tab: $0) }
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button { showTrash.toggle() } label: {
                Label("Lixeira\(store.trashed.isEmpty ? "" : " (\(store.trashed.count))")", systemImage: "trash")
                    .font(.system(size: 11))
            }.buttonStyle(.plain).foregroundStyle(.secondary)
            Spacer()
            Menu {
                Button("Ajustes…") { SettingsWindow.shared.show() }
                Button("Importar backup…") { state.importBackup() }
                Button("Exportar biblioteca…") { state.exportLibrary() }
                Divider()
                Button("Sair da Beira") { NSApp.terminate(nil) }
            } label: { Image(systemName: "gearshape").foregroundStyle(.secondary) }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }
        .padding(.horizontal, 12).frame(height: 34)
    }

    private func saveDropped(_ urls: [URL], folder: UUID?) -> Bool {
        var ok = false
        for u in urls where store.save(title: u.host ?? u.absoluteString, url: u.absoluteString, folder: folder) != nil { ok = true }
        if ok { state.show("Salvo em \(store.active.name)") }
        return ok
    }
}

// MARK: - Componentes

struct FolderNode: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    let folder: Folder
    let depth: Int
    @Local private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)).foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(folder.collapsed ? 0 : 90)).frame(width: 10)
                Image(systemName: folder.collapsed ? "folder" : "folder.fill").font(.system(size: 12)).foregroundStyle(Color(hex: store.active.colorHex))
                if state.editingID == folder.id {
                    InlineRename(initial: folder.name) { store.renameFolder(folder.id, to: $0) }
                } else {
                    Text(folder.name).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                }
                Spacer(minLength: 0)
                let count = store.links(in: folder.id).count
                if count > 0 { Text("\(count)").font(.system(size: 10)).foregroundStyle(.tertiary) }
            }
            .rowStyle(highlight: targeted)
            .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { store.toggleFolder(folder.id) } }
            .dropDestination(for: String.self) { items, _ in drop(items) } isTargeted: { targeted = $0 }
            .contextMenu {
                Button("Renomear") { state.editingID = folder.id }
                Button("Nova subpasta") { let f = store.addFolder(name: "Nova pasta", parent: folder.id); state.editingID = f.id }
                Button("Abrir todos os links") { store.links(in: folder.id).forEach(state.open) }
                Divider()
                Button("Apagar pasta (links vão para a lixeira)", role: .destructive) { store.deleteFolder(folder.id) }
            }

            if !folder.collapsed {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(store.folders(parent: folder.id)) { FolderNode(folder: $0, depth: depth + 1) }
                    ForEach(store.links(in: folder.id)) { LinkRow(link: $0) }
                }
                .padding(.leading, 14)
            }
        }
    }

    /// Aceita links arrastados de outras linhas (UUID) ou URLs de fora.
    private func drop(_ items: [String]) -> Bool {
        var ok = false
        for s in items {
            if let id = UUID(uuidString: s) { store.update(id) { $0.folderID = folder.id; $0.pinned = false }; ok = true }
            else if store.save(title: s, url: s, folder: folder.id) != nil { ok = true }
        }
        return ok
    }
}

struct LinkRow: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    let link: Link

    var body: some View {
        HStack(spacing: 8) {
            Favicon(url: link.url, size: 16)
            if state.editingID == link.id {
                InlineRename(initial: link.title) { new in store.update(link.id) { $0.title = new } }
            } else {
                Text(link.title).font(.system(size: 12.5)).lineLimit(1).truncationMode(.tail)
            }
            Spacer(minLength: 0)
        }
        .rowStyle()
        .help(link.url)
        .onTapGesture { state.open(link) }
        .draggable(link.id.uuidString)
        .contextMenu { LinkMenu(link: link) }
    }
}

struct LinkMenu: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    let link: Link
    var body: some View {
        Button("Abrir") { state.open(link) }
        Button("Copiar link") { state.copy(link) }
        Button(link.pinned ? "Desafixar" : "Fixar no topo") { store.update(link.id) { $0.pinned.toggle() } }
        Menu("Mover para") {
            Button("Sem pasta") { store.update(link.id) { $0.folderID = nil; $0.pinned = false } }
            ForEach(store.active.folders) { f in
                Button(f.name) { store.update(link.id) { $0.folderID = f.id; $0.pinned = false } }
            }
        }
        Button("Renomear") { state.editingID = link.id }
        Button("Subir") { store.move(link.id, by: -1) }
        Button("Descer") { store.move(link.id, by: 1) }
        Divider()
        Button("Mover para a lixeira", role: .destructive) { store.trash(link.id) }
    }
}

struct PinnedGrid: View {
    @EnvironmentObject var state: AppState
    let links: [Link]
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 6)], spacing: 6) {
            ForEach(Array(links.enumerated()), id: \.element.id) { i, link in
                PinnedTile(link: link, number: i + 1)
            }
        }
    }
}

struct PinnedTile: View {
    @EnvironmentObject var state: AppState
    let link: Link
    let number: Int
    @Local private var hover = false
    var body: some View {
        Favicon(url: link.url, size: 20)
            .frame(maxWidth: .infinity).frame(height: 40)
            .background(.quaternary.opacity(hover ? 0.9 : 0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                if number <= 9 && hover {
                    Text("⌘\(number)").font(.system(size: 8, weight: .semibold)).foregroundStyle(.secondary).padding(3)
                }
            }
            .scaleEffect(hover ? 1.04 : 1)
            .animation(.easeOut(duration: 0.12), value: hover)
            .onHover { hover = $0 }
            .help("\(link.title)\n\(link.host)")
            .onTapGesture { state.open(link) }
            .draggable(link.id.uuidString)
            .contextMenu { LinkMenu(link: link) }
    }
}

struct TabRow: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    let tab: LiveTab
    @Local private var hover = false
    var body: some View {
        HStack(spacing: 8) {
            Favicon(url: tab.url, size: 14)
            Text(tab.title).font(.system(size: 12)).lineLimit(1).foregroundStyle(tab.active ? .primary : .secondary)
            Spacer(minLength: 0)
            if hover {
                IconButton("plus", size: 10, help: "Salvar") {
                    if store.save(title: tab.title, url: tab.url) != nil { state.show("Salvo em \(store.active.name)") }
                }
                IconButton("xmark", size: 10, help: "Fechar aba") {
                    BrowserBridge.close(tab)
                    Task { try? await Task.sleep(for: .milliseconds(300)); await state.refreshTabs() }
                }
            }
        }
        .rowStyle()
        .onHover { hover = $0 }
        .help(tab.url)
        .onTapGesture { BrowserBridge.focus(tab) }
        .draggable(URL(string: tab.url) ?? URL(string: "about:blank")!)
    }
}

struct TrashView: View {
    @EnvironmentObject var store: Store
    @Binding var open: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                SectionLabel("Lixeira · 30 dias")
                Spacer()
                Button("Esvaziar") { store.emptyTrash() }.disabled(store.trashed.isEmpty)
                    .buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(.red)
                IconButton("xmark", size: 10, help: "Fechar lixeira") { open = false }
            }
            if store.trashed.isEmpty {
                Text("A lixeira está vazia").font(.system(size: 11)).foregroundStyle(.tertiary).padding(4)
            }
            ForEach(store.trashed) { l in
                HStack(spacing: 8) {
                    Favicon(url: l.url, size: 14)
                    Text(l.title).font(.system(size: 12)).lineLimit(1).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    IconButton("arrow.uturn.backward", size: 10, help: "Restaurar") { store.restore(l.id) }
                }.rowStyle()
            }
        }
    }
}

struct EmptyHint: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Sua biblioteca está vazia").font(.system(size: 12, weight: .medium))
            Text("Arraste um link para cá, ou pressione \(HotKeys.smartSave.label) com uma página aberta no navegador.")
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct SectionLabel: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text.uppercased()).font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary)
            .tracking(0.4).padding(.horizontal, 4).padding(.top, 4)
    }
}

struct SearchField: View {
    @Binding var text: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(.secondary)
            TextField("Buscar", text: $text).textFieldStyle(.plain).font(.system(size: 12.5))
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8).frame(height: 26)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

struct IconButton: View {
    let symbol: String; let size: CGFloat; let help: String; let action: () -> Void
    @Local private var hover = false
    init(_ symbol: String, size: CGFloat = 12, help: String, action: @escaping () -> Void) {
        self.symbol = symbol; self.size = size; self.help = help; self.action = action
    }
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .medium))
                .frame(width: size + 12, height: size + 12)
                .background(hover ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain).foregroundStyle(.secondary).onHover { hover = $0 }.help(help)
    }
}

struct InlineRename: View {
    @EnvironmentObject var state: AppState
    let initial: String
    let commit: (String) -> Void
    @Local private var text = ""
    @FocusState private var focused: Bool
    var body: some View {
        TextField("", text: $text).textFieldStyle(.plain).font(.system(size: 12.5))
            .focused($focused)
            .onAppear { text = initial; focused = true }
            .onSubmit { commit(text.trimmingCharacters(in: .whitespaces)); state.editingID = nil }
            .onExitCommand { state.editingID = nil }
    }
}

struct RowStyle: ViewModifier {
    var highlight = false
    @Local private var hover = false
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 6).frame(height: 26)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(highlight ? AnyShapeStyle(Color.accentColor.opacity(0.25)) : AnyShapeStyle(.quaternary))
                    .opacity(hover || highlight ? 1 : 0)
            )
            .contentShape(Rectangle())
            .onHover { hover = $0 }
    }
}

extension View {
    func rowStyle(highlight: Bool = false) -> some View { modifier(RowStyle(highlight: highlight)) }
}

extension Color {
    init(hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
