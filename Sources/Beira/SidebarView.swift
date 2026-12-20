import SwiftUI
import UniformTypeIdentifiers

struct SidebarView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs

    var body: some View {
        VStack(spacing: 0) {
            topBar
            AddressPill()
                .padding(.horizontal, 8).padding(.bottom, 8)
            if !store.pinned.isEmpty {
                FavoritesGrid(links: store.pinned)
                    .padding(.horizontal, 8).padding(.bottom, 8)
                    .id("fav-" + store.active.id.uuidString)
                    .transition(spaceTransition)
            }
            ScrollView {
                Group {
                    if state.showTrash {
                        TrashView(open: $state.showTrash)
                    } else {
                        spaceContent
                    }
                }
                .padding(.horizontal, 8).padding(.bottom, 12)
            }
            .scrollIndicators(.never)
            .dropDestination(for: URL.self) { urls, _ in saveDropped(urls) }
            bottomBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SpaceBackground(hex: store.active.colorHex))
        .clipped()
    }

    private var spaceTransition: AnyTransition {
        let d = state.spaceDirection
        return .asymmetric(
            insertion: .offset(x: CGFloat(d) * 60).combined(with: .opacity),
            removal: .offset(x: CGFloat(-d) * 60).combined(with: .opacity)
        )
    }

    // MARK: Topo

    private var topBar: some View {
        HStack(spacing: 0) {
            IconButton("sidebar.left", size: 12, help: "Esconder barra (\(HotKeys.toggleSidebar.label))") { SidebarController.shared.toggle() }
            IconButton("chevron.left", size: 12, help: "Voltar") { state.navigate(.back) }
            IconButton("chevron.right", size: 12, help: "Avançar") { state.navigate(.forward) }
            IconButton("arrow.clockwise", size: 12, help: "Recarregar") { state.navigate(.reload) }
            Spacer()
            IconButton("plus", size: 12, help: "Salvar a aba atual (\(HotKeys.smartSave.label))") { state.smartSave() }
        }
        .padding(.horizontal, 6).padding(.top, 6).frame(height: 38)
    }

    // MARK: Conteúdo do espaço

    private var spaceContent: some View {
        VStack(alignment: .leading, spacing: 2) {
            SpaceTitle()
            ForEach(store.folders(parent: nil)) { FolderNode(folder: $0) }
            ForEach(store.links(in: nil)) { LinkRow(link: $0) }
            if store.active.links.filter({ !$0.isTrashed && !$0.pinned }).isEmpty && store.active.folders.isEmpty {
                EmptyHint()
            }
            TodaySeparator()
            NewTabRow()
            LiveTabsList()
        }
        .id(store.active.id)
        .transition(spaceTransition)
    }

    // MARK: Rodapé com espaços

    private var bottomBar: some View {
        HStack(spacing: 0) {
            Menu {
                Button("Ajustes…") { SettingsWindow.shared.show() }
                Button(state.showTrash ? "Fechar lixeira" : "Lixeira\(store.trashed.isEmpty ? "" : " (\(store.trashed.count))")") {
                    withAnimation(.easeOut(duration: 0.15)) { state.showTrash.toggle() }
                }
                Button("Salvar todas as abas numa pasta") { state.saveAllTabs() }
                Divider()
                Button("Importar backup…") { state.importBackup() }
                Button("Exportar biblioteca…") { state.exportLibrary() }
                Divider()
                Button("Sair da Beira") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "gearshape").font(.system(size: 12.5)).frame(width: 26, height: 26)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().foregroundStyle(.secondary)
            Spacer(minLength: 4)
            HStack(spacing: 0) {
                ForEach(store.library.spaces) { SpaceDot(space: $0) }
                IconButton("plus", size: 10, help: "Novo espaço") { state.newSpace() }.opacity(0.7)
            }
            Spacer(minLength: 4)
            IconButton("arrow.down.circle", size: 12.5, help: "Abrir Downloads") { state.openDownloads() }
        }
        .padding(.horizontal, 6).frame(height: 40)
    }

    private func saveDropped(_ urls: [URL]) -> Bool {
        var ok = false
        for u in urls where store.save(title: u.host ?? u.absoluteString, url: u.absoluteString) != nil { ok = true }
        if ok { state.show("Salvo em \(store.active.name)") }
        return ok
    }
}

// MARK: - Barra de endereço

struct AddressPill: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs
    @Local private var hover = false

    var body: some View {
        let url = state.activeURL.flatMap(URL.init(string:))
        HStack(spacing: 8) {
            if let host = url?.host {
                Text(host).font(.system(size: 12, weight: .medium)).lineLimit(1).truncationMode(.middle)
            } else {
                Image(systemName: "magnifyingglass").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.secondary)
                Text("Buscar ou digitar endereço").font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if url != nil {
                Button { state.copyCurrentURL() } label: {
                    Image(systemName: "link").font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 20, height: 20)
                        .background(Theme.fill(.hover, cs), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain).foregroundStyle(.secondary).help("Copiar link (\(HotKeys.smartCopy.label))")
            }
        }
        .padding(.leading, 10).padding(.trailing, 6).frame(height: 32)
        .background(Theme.fill(.field, cs).opacity(hover ? 1.4 : 1), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { CommandPanelController.shared.show() }
        .help("Buscar salvos e abas, ou abrir um endereço")
    }
}

// MARK: - Favoritos

struct FavoritesGrid: View {
    let links: [Link]
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
            ForEach(Array(links.enumerated()), id: \.element.id) { i, link in
                FavoriteTile(link: link, number: i + 1)
            }
        }
    }
}

struct FavoriteTile: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs
    let link: Link
    let number: Int
    @Local private var hover = false
    @Local private var pressed = false

    var body: some View {
        let active = state.activeURL?.urlKey == link.url.urlKey
        Favicon(url: link.url, size: 16)
            .frame(maxWidth: .infinity).frame(height: 38)
            .background {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Theme.fill(active ? .selected : hover ? .tileHover : .tile, cs))
                    .shadow(color: .black.opacity(active ? 0.12 : 0), radius: 3, y: 1)
            }
            .overlay(alignment: .topTrailing) {
                if hover && number <= 9 {
                    Text("⌘\(number)").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(.secondary).padding(4)
                }
            }
            .scaleEffect(pressed ? 0.94 : 1)
            .animation(.easeOut(duration: 0.12), value: hover)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: pressed)
            .onHover { hover = $0 }
            .help("\(link.title)\n\(link.host)")
            .onTapGesture {
                pressed = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { pressed = false }
                state.open(link)
            }
            .draggable(link.id.uuidString)
            .contextMenu { LinkMenu(link: link) }
    }
}

// MARK: - Título do espaço

struct SpaceTitle: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Local private var hover = false

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: store.active.symbol + ".fill").font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color(hex: store.active.colorHex))
                .frame(width: 16)
            if state.editingID == store.active.id {
                InlineRename(initial: store.active.name) { store.renameSpace(store.active.id, to: $0) }
            } else {
                Text(store.active.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    .onTapGesture(count: 2) { state.editingID = store.active.id }
            }
            Spacer(minLength: 0)
            if hover {
                IconButton("folder.badge.plus", size: 11, help: "Nova pasta") {
                    let f = store.addFolder(name: "Nova pasta"); state.editingID = f.id
                }
            }
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 9).frame(height: 28)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .contextMenu { SpaceMenu(space: store.active) }
    }
}

struct SpaceMenu: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    let space: Space
    var body: some View {
        Button("Renomear") { state.selectSpace(space.id); state.editingID = space.id }
        Menu("Cor") {
            ForEach(Theme.palette, id: \.hex) { p in
                Button { store.setSpace(space.id, color: p.hex) } label: {
                    Label(p.name, systemImage: space.colorHex == p.hex ? "checkmark.circle.fill" : "circle.fill")
                }
            }
        }
        Menu("Ícone") {
            ForEach(Theme.symbols, id: \.self) { s in
                Button { store.setSpace(space.id, symbol: s) } label: { Label(s, systemImage: s) }
            }
        }
        Button("Nova pasta") { state.selectSpace(space.id); let f = store.addFolder(name: "Nova pasta"); state.editingID = f.id }
        if store.library.spaces.count > 1 {
            Divider()
            Button("Apagar espaço", role: .destructive) { withAnimation(Theme.spring) { store.deleteSpace(space.id) } }
        }
    }
}

struct SpaceDot: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs
    let space: Space
    @Local private var hover = false

    var body: some View {
        let active = space.id == store.active.id
        Image(systemName: active ? space.symbol + ".fill" : space.symbol)
            .symbolRenderingMode(.hierarchical)
            .font(.system(size: 11, weight: active ? .semibold : .regular))
            .foregroundStyle(active ? AnyShapeStyle(Color(hex: space.colorHex)) : AnyShapeStyle(.secondary))
            .opacity(active || hover ? 1 : 0.6)
            .frame(width: 24, height: 24)
            .background {
                Circle().fill(Theme.fill(.hover, cs)).opacity(hover ? 1 : 0)
            }
            .scaleEffect(active ? 1 : hover ? 1.08 : 1)
            .animation(Theme.spring, value: active)
            .animation(.easeOut(duration: 0.12), value: hover)
            .contentShape(Circle())
            .onHover { hover = $0 }
            .onTapGesture { state.selectSpace(space.id) }
            .help(space.name)
            .contextMenu { SpaceMenu(space: space) }
            .dropDestination(for: String.self) { items, _ in
                let ids = items.compactMap(UUID.init(uuidString:))
                ids.forEach { store.moveLink($0, toSpace: space.id) }
                if !ids.isEmpty { state.show("Movido para \(space.name)") }
                return !ids.isEmpty
            }
    }
}

// MARK: - Separador "Hoje" e abas abertas

struct TodaySeparator: View {
    var body: some View { Color.clear.frame(height: 16) }
}

struct NewTabRow: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus").font(.system(size: 11, weight: .medium)).frame(width: 16)
            Text("Nova aba").font(.system(size: 12))
            Spacer(minLength: 0)
        }
        .foregroundStyle(.secondary)
        .surfaceRow()
        .onTapGesture { CommandPanelController.shared.show() }
    }
}

struct LiveTabsList: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs

    var body: some View {
        if !Prefs.liveTabs {
            VStack(alignment: .leading, spacing: 6) {
                Text("Veja aqui as abas abertas").font(.system(size: 12, weight: .semibold))
                Text("Safari, Chrome, Brave, Edge, Vivaldi e Arc. O macOS pede permissão uma vez por navegador.")
                    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("Ativar") { state.setLiveTabs(true) }
                    .buttonStyle(.plain).font(.system(size: 11.5, weight: .semibold))
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(Theme.fill(.selected, cs), in: Capsule())
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.fill(.tile, cs), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.top, 4)
        } else {
            ForEach(state.liveTabs) { TabRow(tab: $0) }
        }
    }
}

// MARK: - Pastas e links

struct FolderNode: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    let folder: Folder
    @Local private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                Image(systemName: folder.collapsed ? "folder" : "folder.fill")
                    .font(.system(size: 11.5)).frame(width: 16).foregroundStyle(.secondary)
                if state.editingID == folder.id {
                    InlineRename(initial: folder.name) { store.renameFolder(folder.id, to: $0) }
                } else {
                    Text(folder.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(folder.collapsed ? 0 : 90))
            }
            .surfaceRow(targeted: targeted)
            .onTapGesture { withAnimation(Theme.spring) { store.toggleFolder(folder.id) } }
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
                    ForEach(store.folders(parent: folder.id)) { FolderNode(folder: $0) }
                    ForEach(store.links(in: folder.id)) { LinkRow(link: $0) }
                }
                .padding(.leading, 16)
                .overlay(alignment: .leading) {
                    Rectangle().fill(.primary.opacity(0.08)).frame(width: 1).padding(.leading, 17).padding(.vertical, 4)
                }
                .transition(.opacity.combined(with: .offset(y: -6)))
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
        HStack(spacing: 10) {
            Favicon(url: link.url, size: 14).frame(width: 16)
            if state.editingID == link.id {
                InlineRename(initial: link.title) { new in store.update(link.id) { $0.title = new } }
            } else {
                Text(link.title).font(.system(size: 12)).lineLimit(1).truncationMode(.tail)
            }
            Spacer(minLength: 0)
        }
        .surfaceRow(selected: state.activeURL?.urlKey == link.url.urlKey)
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
        Button(link.pinned ? "Remover dos favoritos" : "Adicionar aos favoritos") {
            withAnimation(Theme.spring) { store.update(link.id) { $0.pinned.toggle() } }
        }
        Menu("Mover para") {
            Button("Sem pasta") { store.update(link.id) { $0.folderID = nil; $0.pinned = false } }
            ForEach(store.active.folders) { f in
                Button(f.name) { store.update(link.id) { $0.folderID = f.id; $0.pinned = false } }
            }
        }
        Button("Renomear") { state.editingID = link.id }
        Button("Subir") { withAnimation(Theme.spring) { store.move(link.id, by: -1) } }
        Button("Descer") { withAnimation(Theme.spring) { store.move(link.id, by: 1) } }
        Divider()
        Button("Mover para a lixeira", role: .destructive) { withAnimation(Theme.spring) { store.trash(link.id) } }
    }
}

struct TabRow: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs
    let tab: LiveTab
    @Local private var hover = false
    private var isFront: Bool { tab.active && tab.window == 1 && tab.browser == BrowserBridge.preferred }

    var body: some View {
        HStack(spacing: 10) {
            Favicon(url: tab.url, size: 14).frame(width: 16)
            Text(tab.title).font(.system(size: 12)).lineLimit(1)
            Spacer(minLength: 0)
            if hover || isFront {
                Button {
                    if store.save(title: tab.title, url: tab.url) != nil { state.show("Salvo em \(store.active.name)") }
                } label: { Image(systemName: "pin").font(.system(size: 10.5, weight: .medium)) }
                .buttonStyle(.plain).foregroundStyle(.secondary).help("Salvar no espaço").opacity(hover ? 1 : 0)
                Button {
                    BrowserBridge.close(tab)
                    Task { try? await Task.sleep(for: .milliseconds(300)); await state.refreshTabs() }
                } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .semibold))
                        .frame(width: 18, height: 18).background(Theme.fill(.hover, cs).opacity(hover ? 1 : 0), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain).foregroundStyle(.secondary).help("Fechar aba")
            }
        }
        .surfaceRow(selected: isFront)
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
                Text("Lixeira").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Button("Esvaziar") { store.emptyTrash() }.disabled(store.trashed.isEmpty)
                    .buttonStyle(.plain).font(.system(size: 11, weight: .medium)).foregroundStyle(.red)
            }
            .padding(.horizontal, 10).frame(height: 30)
            Text("Itens apagados ficam aqui por 30 dias.").font(.system(size: 11)).foregroundStyle(.tertiary).padding(.horizontal, 10)
            ForEach(store.trashed) { l in
                HStack(spacing: 10) {
                    Favicon(url: l.url, size: 16)
                    Text(l.title).font(.system(size: 13)).lineLimit(1).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    IconButton("arrow.uturn.backward", size: 10, help: "Restaurar") { store.restore(l.id) }
                }.surfaceRow()
            }
        }
    }
}

struct EmptyHint: View {
    @Environment(\.colorScheme) private var cs
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Espaço vazio").font(.system(size: 12, weight: .semibold))
            Text("Arraste um link para cá ou pressione \(HotKeys.smartSave.label) com uma página aberta.")
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.fill(.tile, cs), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Peças pequenas

struct IconButton: View {
    let symbol: String; let size: CGFloat; let help: String; let action: () -> Void
    @Local private var hover = false
    @Environment(\.colorScheme) private var cs
    init(_ symbol: String, size: CGFloat = 12, help: String, action: @escaping () -> Void) {
        self.symbol = symbol; self.size = size; self.help = help; self.action = action
    }
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .medium))
                .frame(width: size + 14, height: size + 14)
                .background(Theme.fill(.hover, cs).opacity(hover ? 1 : 0), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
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
        TextField("", text: $text).textFieldStyle(.plain).font(.system(size: 13))
            .focused($focused)
            .onAppear { text = initial; focused = true; SidebarController.shared.focusForTyping() }
            .onSubmit { commit(text.trimmingCharacters(in: .whitespaces)); state.editingID = nil }
            .onExitCommand { state.editingID = nil }
    }
}

extension Color {
    init(hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
