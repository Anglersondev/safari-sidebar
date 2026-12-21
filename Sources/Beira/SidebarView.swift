import SwiftUI
import UniformTypeIdentifiers

struct SidebarView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs

    var body: some View {
        VStack(spacing: 0) {
            // Colada no Safari, os botões do topo ficam na altura da barra de ferramentas dele.
            if let r = state.recorte, r != .zero {
                if state.larguraCheia - r.width >= 130 {
                    topBar.padding(.trailing, r.width).environment(\.layoutDirection, .leftToRight)
                        .frame(height: r.height).padding(.bottom, 8)
                } else {
                    Color.clear.frame(height: r.height)
                    topBar.padding(.top, 8)
                }
            } else { topBar.padding(.top, 8) }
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
        .background(SpaceBackground(hex: store.active.colorHex, borda: state.recorte == nil))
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
        HStack(spacing: 6) {
            IconButton("sidebar.left", size: 13, help: T("Esconder barra (%1)", HotKeys.toggleSidebar.label)) { SidebarController.shared.toggle() }
            Spacer(minLength: 0)
            IconButton("arrow.backward", size: 13, help: T("Voltar")) { state.navigate(.back) }
            IconButton("arrow.forward", size: 13, help: T("Avançar")) { state.navigate(.forward) }
            IconButton("arrow.clockwise", size: 13, help: T("Recarregar")) { state.navigate(.reload) }
        }
        .padding(.horizontal, 6).frame(height: 34)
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
                Button(T("Ajustes…")) { SettingsWindow.shared.show() }
                Button(T("Permissões…")) { SettingsWindow.shared.show(.permissoes) }
                Button(T("Novo espaço")) { state.newSpace() }
                Picker(T("Barra lateral"), selection: Binding(
                    get: { Prefs.modoBarra },
                    set: { Prefs.modoBarra = $0; SidebarController.shared.hide(); SidebarController.shared.relayout() })) {
                    ForEach(ModoBarra.allCases) { Text($0.nome).tag($0) }
                }
                Button(state.showTrash ? T("Fechar lixeira") : T("Lixeira") + (store.trashed.isEmpty ? "" : " (\(store.trashed.count))")) {
                    withAnimation(.easeOut(duration: 0.15)) { state.showTrash.toggle() }
                }
                Button(T("Salvar todas as abas")) { state.saveAllTabs() }
                Menu(T("Aparência")) {
                    Picker(T("Fundo"), selection: Binding(
                        get: { Prefs.fundo },
                        set: { Prefs.fundo = $0; Aparencia.aplicarTodos() })) {
                        Text(T("Vidro")).tag(Fundo.vidro)
                        Text(T("Sólido")).tag(Fundo.solido)
                    }
                    Picker(T("Cor do fundo"), selection: Binding(
                        get: { Prefs.corFundo },
                        set: { Prefs.corFundo = $0; Aparencia.aplicarTodos() })) {
                        ForEach(CoresProntas.fundo, id: \.hex) { Text(T($0.nome)).tag($0.hex) }
                    }
                    Button(T("Outra cor…")) {
                        SeletorCor.shared.abrir(Prefs.corFundo) { Prefs.corFundo = $0; Aparencia.aplicarTodos() }
                    }
                    Divider()
                    Picker(T("Destaque"), selection: Binding(
                        get: { Prefs.destaque },
                        set: { Prefs.destaque = $0 })) {
                        Text(T("Cor do espaço")).tag("")
                        ForEach(Theme.palette, id: \.hex) { Text(T($0.name)).tag($0.hex) }
                    }
                    Button(T("Outra cor…")) { SeletorCor.shared.abrir(Prefs.destaque) { Prefs.destaque = $0 } }
                    Divider()
                    Button(T("Mais opções de cor…")) { SettingsWindow.shared.show(.aparencia) }
                }
                Menu(T("Memória Leve")) {
                    Picker(T("Suspender após"), selection: Binding(
                        get: { MemoriaLeve.shared.config.padrao },
                        set: { MemoriaLeve.shared.config.padrao = $0 })) {
                        Text(T("Nunca")).tag(0)
                        ForEach(MemoriaLeve.tempos, id: \.self) { Text(MemoriaLeve.fmt($0)).tag($0) }
                    }
                    Toggle(T("Economia sem suspender"), isOn: Binding(
                        get: { MemoriaLeve.shared.config.limpeza }, set: { MemoriaLeve.shared.config.limpeza = $0 }))
                    Toggle(T("Proteger mídia tocando"), isOn: Binding(
                        get: { MemoriaLeve.shared.config.protegerMidia }, set: { MemoriaLeve.shared.config.protegerMidia = $0 }))
                    Toggle(T("Proteger formulários"), isOn: Binding(
                        get: { MemoriaLeve.shared.config.protegerEdicao }, set: { MemoriaLeve.shared.config.protegerEdicao = $0 }))
                    Divider()
                    Button(T("Opções da aba atual") + "  " + HotKeys.memoriaPainel.label) { MemoriaPanelController.shared.show() }
                    Button(T("Suspender abas salvas abertas")) { state.suspendAllSaved() }
                    Divider()
                    Button(T("Ajustes da Memória Leve…")) { SettingsWindow.shared.show(.memoria) }
                }
                Divider()
                Button(T("Importar backup…")) { state.importBackup() }
                Button(T("Exportar biblioteca…")) { state.exportLibrary() }
                Divider()
                Button(T("Sair")) { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "gearshape").font(.system(size: 14)).frame(width: 28, height: 28)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().foregroundStyle(.secondary)
            Spacer(minLength: 4)
            HStack(spacing: 2) {
                ForEach(store.library.spaces) { SpaceDot(space: $0) }
            }
            Spacer(minLength: 4)
            IconButton("square.and.arrow.down", size: 14, help: T("Abrir Downloads")) { state.openDownloads() }
        }
        .padding(.horizontal, 6).frame(height: 44)
    }

    private func saveDropped(_ urls: [URL]) -> Bool {
        var ok = false
        for u in urls where store.save(title: u.host ?? u.absoluteString, url: u.absoluteString) != nil { ok = true }
        if ok { state.show(T("Salvo em %1", store.active.name)) }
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
                Image(systemName: url?.scheme == "https" ? "lock" : "globe").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                Text(host.replacingOccurrences(of: "www.", with: "")).font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(.middle)
            } else {
                Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                Text(T("Buscar ou digitar endereço")).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if url != nil && hover {
                Button { state.copyCurrentURL() } label: {
                    Image(systemName: "link").font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 20, height: 20)
                        .background(Theme.fill(.hover, cs), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain).foregroundStyle(.secondary).help(T("Copiar link") + " (\(HotKeys.smartCopy.label))")
            }
        }
        .padding(.leading, 12).padding(.trailing, 6).frame(height: 38)
        .background(Theme.fill(.field, cs).opacity(hover ? 1.4 : 1), in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { CommandPanelController.shared.show() }
        .help(T("Buscar salvos e abas, ou digitar um endereço"))
    }
}

// MARK: - Favoritos

struct FavoritesGrid: View {
    let links: [Link]
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: links.count <= 2 ? max(links.count, 1) : 3), spacing: 8) {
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
    @AppStorage("destaque") private var destaque = ""

    var body: some View {
        let active = state.activeURL?.urlKey == link.url.urlKey
        let open = !state.liveMatches(link).isEmpty
        let tint = Color(hex: destaque.isEmpty ? Store.shared.active.colorHex : destaque)
        Favicon(url: link.url, size: 17)
            .opacity(open || active ? 1 : 0.75)
            .frame(maxWidth: .infinity).frame(height: 44)
            .background {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(active ? AnyShapeStyle(tint.opacity(cs == .dark ? 0.28 : 0.22)) : AnyShapeStyle(Theme.fill(hover ? .tileHover : .tile, cs)))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(tint.opacity(0.9), lineWidth: 2).opacity(active ? 1 : 0)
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
                state.activate(link)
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
            SpaceIcon(symbol: store.active.symbol, size: 15, tint: Color(hex: store.active.colorHex), filled: true)
                .frame(width: 20)
            if state.editingID == store.active.id {
                InlineRename(initial: store.active.name) { store.renameSpace(store.active.id, to: $0) }
            } else {
                Text(store.active.name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    .onTapGesture(count: 2) { state.editingID = store.active.id }
            }
            Spacer(minLength: 0)
            if hover {
                IconButton("folder.badge.plus", size: 11, help: T("Nova pasta")) {
                    let f = store.addFolder(name: T("Nova pasta")); state.editingID = f.id
                }
            }
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 9).padding(.top, 10).padding(.bottom, 6).frame(height: 50)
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
        Button(T("Renomear")) { state.selectSpace(space.id); state.editingID = space.id }
        Menu(T("Cor")) {
            ForEach(Theme.palette, id: \.hex) { p in
                Button { store.setSpace(space.id, color: p.hex) } label: {
                    Label(T(p.name), systemImage: space.colorHex == p.hex ? "checkmark.circle.fill" : "circle.fill")
                }
            }
            Divider()
            Button(T("Outra cor…")) { SeletorCor.shared.abrir(space.colorHex) { store.setSpace(space.id, color: $0) } }
        }
        Menu(T("Ícone")) {
            ForEach(Theme.emojis, id: \.self) { e in
                Button(e) { store.setSpace(space.id, symbol: e) }
            }
            Divider()
            ForEach(Theme.symbols, id: \.self) { s in
                Button { store.setSpace(space.id, symbol: s) } label: { Label(s, systemImage: s) }
            }
        }
        Button(T("Nova pasta")) { state.selectSpace(space.id); let f = store.addFolder(name: T("Nova pasta")); state.editingID = f.id }
        if store.library.spaces.count > 1 {
            Divider()
            Button(T("Apagar espaço"), role: .destructive) { withAnimation(Theme.spring) { store.deleteSpace(space.id) } }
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
        SpaceIcon(symbol: space.symbol, size: 13, tint: active ? Color(hex: space.colorHex) : .secondary, filled: active)
            .grayscale(active || hover ? 0 : 0.6)
            .opacity(active || hover ? 1 : 0.55)
            .frame(width: 28, height: 28)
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
                if !ids.isEmpty { state.show(T("Movido para %1", space.name)) }
                return !ids.isEmpty
            }
    }
}

// MARK: - Separador "Hoje" e abas abertas

struct TodaySeparator: View {
    var body: some View {
        Rectangle().fill(.primary.opacity(0.12)).frame(height: 1)
            .padding(.horizontal, 2).padding(.vertical, 8)
    }
}

struct NewTabRow: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus").font(.system(size: 13, weight: .regular)).frame(width: 18)
            Text(T("Nova aba")).font(.system(size: 13.5))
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
                Text(T("Veja aqui as abas abertas")).font(.system(size: 12, weight: .semibold))
                Text(T("O macOS pede permissão uma vez por navegador."))
                    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button(T("Ativar")) { state.setLiveTabs(true) }
                    .buttonStyle(.plain).font(.system(size: 11.5, weight: .semibold))
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(Theme.fill(.selected, cs), in: Capsule())
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.fill(.tile, cs), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.top, 4)
        } else {
            ForEach(state.unsavedTabs) { TabRow(tab: $0) }
            ForEach(Store.shared.parked) { ParkedRow(link: $0) }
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
                    .font(.system(size: 13)).frame(width: 18).foregroundStyle(.secondary)
                if state.editingID == folder.id {
                    InlineRename(initial: folder.name) { store.renameFolder(folder.id, to: $0) }
                } else {
                    Text(folder.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.system(size: 9, weight: .semibold)).foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(folder.collapsed ? 0 : (Idioma.direcao == .rightToLeft ? -90 : 90)))
            }
            .surfaceRow(targeted: targeted)
            .onTapGesture { withAnimation(Theme.spring) { store.toggleFolder(folder.id) } }
            .dropDestination(for: String.self) { items, _ in drop(items) } isTargeted: { targeted = $0 }
            .contextMenu {
                Button(T("Renomear")) { state.editingID = folder.id }
                Button(T("Nova subpasta")) { let f = store.addFolder(name: T("Nova pasta"), parent: folder.id); state.editingID = f.id }
                Button(T("Abrir todos os links")) { store.links(in: folder.id).forEach(state.open) }
                Divider()
                Button(T("Apagar pasta (links vão para a lixeira)"), role: .destructive) { store.deleteFolder(folder.id) }
            }

            if !folder.collapsed {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(store.folders(parent: folder.id)) { FolderNode(folder: $0) }
                    ForEach(store.links(in: folder.id)) { LinkRow(link: $0) }
                }
                .padding(.leading, 14)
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

/// Aba salva no espaço. Aberta no navegador = normal; suspensa (fechada, sem gastar RAM) = esmaecida.
struct LinkRow: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs
    let link: Link
    @Local private var hover = false
    @Local private var folha = false

    var body: some View {
        let matches = state.liveMatches(link)
        let open = !matches.isEmpty
        let front = state.activeURL?.urlKey == link.url.urlKey
        HStack(spacing: 12) {
            // Suspensa: quase igual a uma aba aberta, como no Zen, só um pouco mais apagada.
            Favicon(url: link.url, size: 16).frame(width: 18)
                .opacity(open ? 1 : 0.8)
            if state.editingID == link.id {
                InlineRename(initial: link.title) { new in store.update(link.id) { $0.title = new } }
            } else {
                Text(link.title).font(.system(size: 13.5)).lineLimit(1).truncationMode(.tail)
                    .foregroundStyle(.primary.opacity(open ? 1 : 0.78))
            }
            Spacer(minLength: 0)
            if hover || folha {
                MemoriaBotao(url: matches.first?.url ?? link.url, aberto: $folha)
            }
            if hover && open {
                Button { state.suspend(link) } label: {
                    Image(systemName: "moon.zzz").font(.system(size: 10.5, weight: .medium))
                        .frame(width: 20, height: 20)
                        .background(Theme.fill(.hover, cs), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain).foregroundStyle(.secondary).help(T("Suspender"))
            }
        }
        .surfaceRow(selected: front)
        .onHover { hover = $0 }
        .help(open ? link.url : T("Suspensa") + " · \(link.url)")
        .onTapGesture { state.activate(link) }
        .draggable(link.id.uuidString)
        .contextMenu { LinkMenu(link: link) }
    }
}

struct LinkMenu: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    let link: Link
    var body: some View {
        Button(T("Abrir")) { state.activate(link) }
        if !state.liveMatches(link).isEmpty {
            Button(T("Suspender")) { state.suspend(link) }
        }
        MemoriaMenu(url: state.liveMatches(link).first?.url ?? link.url, tab: state.liveMatches(link).first)
        Button(T("Copiar link")) { state.copy(link) }
        Button(link.pinned ? T("Remover dos favoritos") : T("Adicionar aos favoritos")) {
            withAnimation(Theme.spring) { store.update(link.id) { $0.pinned.toggle() } }
        }
        Menu(T("Mover para")) {
            Button(T("Sem pasta")) { store.update(link.id) { $0.folderID = nil; $0.pinned = false } }
            ForEach(store.active.folders) { f in
                Button(f.name) { store.update(link.id) { $0.folderID = f.id; $0.pinned = false } }
            }
        }
        Button(T("Renomear")) { state.editingID = link.id }
        Button(T("Subir")) { withAnimation(Theme.spring) { store.move(link.id, by: -1) } }
        Button(T("Descer")) { withAnimation(Theme.spring) { store.move(link.id, by: 1) } }
        Divider()
        Button(T("Mover para a lixeira"), role: .destructive) { withAnimation(Theme.spring) { store.trash(link.id) } }
    }
}

struct TabRow: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs
    let tab: LiveTab
    @Local private var hover = false
    @Local private var folha = false
    private var isFront: Bool { tab.active && tab.window == 1 && tab.browser == BrowserBridge.preferred }

    var body: some View {
        HStack(spacing: 10) {
            Favicon(url: tab.url, size: 16).frame(width: 18)
            Text(tab.title).font(.system(size: 13.5)).lineLimit(1)
            Spacer(minLength: 0)
            if (hover || folha) && tab.url.hasPrefix("http") {
                MemoriaBotao(url: tab.url, aberto: $folha)
            }
            if hover || isFront {
                Button {
                    if store.save(title: tab.title, url: tab.url) != nil { state.show(T("Salvo em %1", store.active.name)) }
                } label: { Image(systemName: "pin").font(.system(size: 10.5, weight: .medium)) }
                .buttonStyle(.plain).foregroundStyle(.secondary).help(T("Salvar no espaço")).opacity(hover ? 1 : 0)
                Button {
                    BrowserBridge.close(tab)
                    state.liveTabs.removeAll { $0.id == tab.id }
                    Task { try? await Task.sleep(for: .milliseconds(300)); await state.refreshTabs() }
                } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .semibold))
                        .frame(width: 18, height: 18).background(Theme.fill(.hover, cs).opacity(hover ? 1 : 0), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain).foregroundStyle(.secondary).help(T("Fechar aba"))
            }
        }
        .surfaceRow(selected: isFront)
        .onHover { hover = $0 }
        .help(tab.url)
        .onTapGesture { BrowserBridge.focus(tab) }
        .contextMenu {
            Button(T("Salvar no espaço")) { _ = store.save(title: tab.title, url: tab.url) }
            Button(T("Salvar e suspender")) {
                if store.save(title: tab.title, url: tab.url) != nil {
                    BrowserBridge.closeTabs(tab.browser, urls: [tab.url])
                    state.show(T("Salva e suspensa"))
                }
            }
            Button(T("Adicionar aos favoritos")) { _ = store.save(title: tab.title, url: tab.url, pinned: true) }
            if tab.url.hasPrefix("http") { MemoriaMenu(url: tab.url, tab: tab) }
            Divider()
            Button(T("Fechar aba")) { BrowserBridge.close(tab) }
        }
        .draggable(URL(string: tab.url) ?? URL(string: "about:blank")!)
    }
}

/// Aba suspensa (não salva): fechada no navegador, guardada aqui. Clique reabre na mesma rolagem.
struct ParkedRow: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    let link: Link
    @Local private var hover = false

    var body: some View {
        HStack(spacing: 12) {
            Favicon(url: link.url, size: 16).frame(width: 18).saturation(0.3).opacity(0.65)
            Text(link.title).font(.system(size: 13)).lineLimit(1).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            if hover {
                IconButton("xmark", size: 9, help: T("Descartar")) { withAnimation(Theme.spring) { store.unpark(link.id) } }
            } else {
                Text("💤").font(.system(size: 10)).opacity(0.7)
            }
        }
        .surfaceRow()
        .onHover { hover = $0 }
        .help(T("Suspensa") + " · \(link.url)")
        .onTapGesture { state.reopen(link) }
        .contextMenu {
            Button(T("Reabrir")) { state.reopen(link) }
            Button(T("Salvar no espaço")) { store.unpark(link.id); _ = store.save(title: link.title, url: link.url) }
            MemoriaMenu(url: link.url)
            Button(T("Descartar"), role: .destructive) { store.unpark(link.id) }
        }
    }
}

struct TrashView: View {
    @EnvironmentObject var store: Store
    @Binding var open: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(T("Lixeira")).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Button(T("Esvaziar")) { store.emptyTrash() }.disabled(store.trashed.isEmpty)
                    .buttonStyle(.plain).font(.system(size: 11, weight: .medium)).foregroundStyle(.red)
            }
            .padding(.horizontal, 10).frame(height: 30)
            Text(T("Itens apagados ficam aqui por 30 dias.")).font(.system(size: 11)).foregroundStyle(.tertiary).padding(.horizontal, 10)
            ForEach(store.trashed) { l in
                HStack(spacing: 10) {
                    Favicon(url: l.url, size: 16)
                    Text(l.title).font(.system(size: 13)).lineLimit(1).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    IconButton("arrow.uturn.backward", size: 10, help: T("Restaurar")) { store.restore(l.id) }
                }.surfaceRow()
            }
        }
    }
}

struct EmptyHint: View {
    @Environment(\.colorScheme) private var cs
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(T("Espaço vazio")).font(.system(size: 12, weight: .semibold))
            Text(T("Arraste um link para cá ou pressione %1 com uma página aberta.", HotKeys.smartSave.label))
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
