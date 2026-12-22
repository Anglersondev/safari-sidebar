import SwiftUI

@MainActor
final class CommandModel: ObservableObject {
    enum Item: Identifiable {
        case link(Link), tab(LiveTab), openURL(String), web(String), action(String, String, () -> Void)
        var id: String {
            switch self {
            case .link(let l): return "l" + l.id.uuidString
            case .tab(let t): return "t" + t.id
            case .openURL(let u): return "u" + u
            case .web(let q): return "w" + q
            case .action(let t, _, _): return "a" + t
            }
        }
    }

    @Published var query = "" { didSet { selection = 0 } }
    @Published var selection = 0
    @Published var tabs: [LiveTab] = []
    /// Aberto pela Nova aba: só a barra, e o que for digitado abre numa aba nova, com a pesquisa primeiro.
    @Published var novaAba = false

    /// Como o Spotlight: só a barra, e a lista cresce com o que aparece.
    var altura: CGFloat {
        let n = items.count
        return n == 0 ? 56 : min(CGFloat(n) * 44 + 14, 330) + 57 + (novaAba ? 0 : 31)
    }

    func reset() { query = ""; selection = 0 }

    func loadTabs() async {
        tabs = Prefs.liveTabs ? await BrowserBridge.liveTabs(Browser.running) : []
    }

    var items: [Item] {
        let store = Store.shared
        let q = query.trimmingCharacters(in: .whitespaces)
        if novaAba {
            guard !q.isEmpty else { return [] }
            let lq = q.lowercased()
            let endereco: [Item] = Store.normalize(q).map { [.openURL($0)] } ?? []
            return endereco + [.web(q)] + store.search(q).prefix(5).map(Item.link)
                + tabs.filter { $0.title.lowercased().contains(lq) || $0.url.lowercased().contains(lq) }.prefix(4).map(Item.tab)
        }
        var out: [Item] = store.search(q).map(Item.link)
        let lq = q.lowercased()
        out += tabs.filter { lq.isEmpty || $0.title.lowercased().contains(lq) || $0.url.lowercased().contains(lq) }.prefix(12).map(Item.tab)
        if !q.isEmpty {
            if let u = Store.normalize(q) { out.insert(.openURL(u), at: 0) }
            out.append(.web(q))
        } else {
            let s = AppState.shared
            out.insert(contentsOf: [
                .action(T("Salvar a aba atual"), "plus.circle") { s.smartSave() },
                .action(T("Copiar o link atual"), "link") { s.smartCopy() },
                .action(T("Salvar todas as abas"), "tray.and.arrow.down") { s.saveAllTabs() },
                .action(T("Mostrar ou recolher a barra"), "sidebar.left") { SidebarController.shared.toggle() },
            ], at: 0)
        }
        return out
    }

    func run(_ item: Item) {
        CommandPanelController.shared.hide()
        let s = AppState.shared
        switch item {
        case .link(let l): if novaAba { s.open(l) } else { s.activate(l) }   // já aberto: vai até a aba
        case .tab(let t): BrowserBridge.focus(t)
        case .openURL(let u): BrowserBridge.open(u)
        case .web(let q): BrowserBridge.open(Prefs.buscador.pesquisa(q))
        case .action(_, _, let f): f()
        }
    }
}

struct CommandView: View {
    @ObservedObject var model: CommandModel
    @EnvironmentObject var store: Store
    @FocusState private var focused: Bool

    var body: some View {
        let items = model.items
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").font(.system(size: 20, weight: .regular)).foregroundStyle(.secondary)
                TextField(model.novaAba ? T("Pesquisar ou digitar um endereço") : T("Buscar salvos e abas, ou digitar um endereço"), text: $model.query)
                    .textFieldStyle(.plain).font(.system(size: 21, weight: .regular))
                    .focused($focused)
                    .onSubmit { if items.indices.contains(model.selection) { model.run(items[model.selection]) } }
            }
            .padding(.horizontal, 20).frame(height: 56)
            if !items.isEmpty {
            Divider().opacity(0.5)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                            CommandRow(item: item, selected: i == model.selection)
                                .id(item.id)
                                .onTapGesture { model.run(item) }
                                .onHover { if $0 { model.selection = i } }
                        }
                    }
                    .padding(8)
                }
                .scrollIndicators(.never)
                .onChange(of: model.selection) { _, v in if items.indices.contains(v) { proxy.scrollTo(items[v].id) } }
            }
            if !model.novaAba {
            Divider().opacity(0.5)
            HStack(spacing: 14) {
                Hint("↩", T("abrir")); Hint("↑↓", T("navegar")); Hint("esc", T("fechar"))
                Spacer()
                Text(store.active.name).font(.system(size: 11)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16).frame(height: 30)
            }
            }
        }
        .onChange(of: model.altura, initial: true) { CommandPanelController.shared.altura($1) }
        .onAppear { focused = true }
        .onKeyPress(.downArrow) { model.selection = min(model.selection + 1, max(items.count - 1, 0)); return .handled }
        .onKeyPress(.upArrow) { model.selection = max(model.selection - 1, 0); return .handled }
    }
}

private struct Hint: View {
    let key: String, label: String
    init(_ k: String, _ l: String) { key = k; label = l }
    var body: some View {
        HStack(spacing: 4) {
            Text(key).font(.system(size: 10, weight: .semibold)).padding(.horizontal, 4).padding(.vertical, 1)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
            Text(label).font(.system(size: 11))
        }.foregroundStyle(.secondary)
    }
}

private struct CommandRow: View {
    let item: CommandModel.Item
    let selected: Bool

    var body: some View {
        HStack(spacing: 10) {
            icon.frame(width: 18, height: 18).frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13.5)).lineLimit(1)
                if let subtitle { Text(subtitle).font(.system(size: 11)).foregroundStyle(apagado).lineLimit(1) }
            }
            Spacer()
            Text(kind).font(.system(size: 11)).foregroundStyle(apagado)
        }
        // Como no Spotlight: a escolhida na cor de destaque do Mac, com o texto em branco.
        .foregroundStyle(selected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .padding(.horizontal, 10).frame(height: 42)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(selected ? Color.accentColor : .clear))
        .contentShape(Rectangle())
    }

    @ViewBuilder private var icon: some View {
        switch item {
        case .link(let l): Favicon(url: l.url, size: 18)
        case .tab(let t): Favicon(url: t.url, size: 18)
        case .openURL: Image(systemName: "globe").font(.system(size: 14)).foregroundStyle(apagado)
        case .web: Image(systemName: "magnifyingglass").font(.system(size: 14)).foregroundStyle(apagado)
        case .action(_, let s, _): Image(systemName: s).font(.system(size: 14)).foregroundStyle(apagado)
        }
    }
    private var apagado: AnyShapeStyle { selected ? AnyShapeStyle(.white.opacity(0.78)) : AnyShapeStyle(.secondary) }
    private var title: String {
        switch item {
        case .link(let l): return l.title
        case .tab(let t): return t.title
        case .openURL(let u): return T("Abrir %1", u)
        case .web(let q): return T("Pesquisar “%1” na web", q)
        case .action(let t, _, _): return t
        }
    }
    private var subtitle: String? {
        switch item {
        case .link(let l): return l.host
        case .tab(let t): return URL(string: t.url)?.host
        default: return nil
        }
    }
    private var kind: String {
        switch item {
        case .link(let l): return l.pinned ? T("Fixado") : T("Salvo")
        case .tab(let t): return t.browser.name
        case .openURL: return "Web"
        case .web: return (Prefs.buscador == .outro ? .google : Prefs.buscador).nome
        case .action: return T("Ação")
        }
    }
}
