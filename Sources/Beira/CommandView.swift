import SwiftUI

@MainActor
final class CommandModel: ObservableObject {
    enum Item: Identifiable {
        case link(Link), tab(LiveTab), openURL(String), web(String), sugestao(String), action(String, String, () -> Void)
        var id: String {
            switch self {
            case .link(let l): return "l" + l.id.uuidString
            case .tab(let t): return "t" + t.id
            case .openURL(let u): return "u" + u
            case .web(let q): return "w" + q
            case .sugestao(let q): return "s" + q
            case .action(let t, _, _): return "a" + t
            }
        }
    }

    @Published var query = "" {
        didSet {
            // O Enter grava de novo o mesmo texto: não pode voltar a escolha para a primeira linha.
            guard query != oldValue else { return }
            selection = 0
            guard novaAba else { return }
            // As de antes ficam até as novas chegarem, para a lista não piscar a cada letra.
            if Prefs.sugestoes && Sugestoes.pode(limpo) { Sugestoes.shared.pedir(limpo) } else { sugestoes = [] }
        }
    }
    /// O que o buscador recomenda para o que está digitado.
    @Published var sugestoes: [String] = []
    private var limpo: String { query.trimmingCharacters(in: .whitespaces) }

    func receber(_ r: Sugestoes.Resposta) { if novaAba && r.q == limpo { sugestoes = r.lista } }

    /// O fim, em cinza, do que está sendo digitado: vem da linha escolhida ou da primeira sugestão que continua o texto.
    var fantasma: String? {
        guard novaAba, !query.isEmpty else { return nil }
        let l = items
        if selection > 0, l.indices.contains(selection) {
            if case .sugestao(let s) = l[selection] { return Sugestoes.resto(query, s) }
            return nil
        }
        return sugestoes.lazy.compactMap { Sugestoes.resto(self.query, $0) }.first
    }

    /// Tab ou seta para a frente: aceita o que está em cinza, ou a sugestão escolhida. Falso quando não há o que completar.
    func completar() -> Bool {
        let l = items
        if selection > 0, l.indices.contains(selection), case .sugestao(let s) = l[selection] { query = s; return true }
        guard let f = fantasma else { return false }
        query += f
        return true
    }

    @Published var selection = 0
    @Published var tabs: [LiveTab] = []
    /// Aberto pela Nova aba: só a barra, e o que for digitado abre numa aba nova, com a pesquisa primeiro.
    @Published var novaAba = false

    /// Como o Spotlight: só a barra, e a lista cresce com o que aparece.
    var altura: CGFloat {
        let n = items.count
        return n == 0 ? 56 : min(CGFloat(n) * 44 + 14, novaAba ? 410 : 330) + 57 + (novaAba ? 0 : 31)
    }

    private var mouse = NSPoint.zero
    func mouseAndou() -> Bool {
        let p = NSEvent.mouseLocation
        defer { mouse = p }
        return hypot(p.x - mouse.x, p.y - mouse.y) > 1
    }

    func reset() { query = ""; selection = 0; sugestoes = []; mouse = NSEvent.mouseLocation }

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
            return endereco + [.web(q)] + store.search(q).prefix(3).map(Item.link)
                + tabs.filter { $0.title.lowercased().contains(lq) || $0.url.lowercased().contains(lq) }.prefix(2).map(Item.tab)
                + sugestoes.filter { $0.lowercased() != lq }.map(Item.sugestao)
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
        case .web(let q), .sugestao(let q): BrowserBridge.open(Prefs.buscador.pesquisa(q))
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
                    .overlay(alignment: .leading) { Fantasma(digitado: model.query, resto: model.fantasma) }
                    .onSubmit { if items.indices.contains(model.selection) { model.run(items[model.selection]) } }
            }
            .padding(.horizontal, 20).frame(height: 56)
            if !items.isEmpty {
            Divider().opacity(0.5)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                            CommandRow(item: item, selected: i == model.selection, digitado: model.query)
                                .botao { model.run(item) }
                                // Por cima do botão da linha: só põe no campo, para completar a pesquisa antes de abrir.
                                .overlay(alignment: .trailing) {
                                    if case .sugestao(let s) = item {
                                        Image(systemName: "arrow.up.left").font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(i == model.selection ? AnyShapeStyle(.white.opacity(0.78)) : AnyShapeStyle(.secondary))
                                            .frame(width: 42, height: 42).botao { model.query = s; aoFim() }.accessibilityHidden(true)
                                    }
                                }
                                .id(item.id)
                                // Lista que muda embaixo do mouse parado não troca a escolha: só o mouse que anda.
                                .onContinuousHover { f in if case .active = f, model.mouseAndou() { model.selection = i } }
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
        .onKeyPress(.tab) { completar() ? .handled : .ignored }
        .onKeyPress(.rightArrow) { cursorNoFim && completar() ? .handled : .ignored }
    }

    private var campo: NSTextView? { CommandPanelController.shared.campo }
    private var cursorNoFim: Bool { campo.map { $0.selectedRange().length == 0 && $0.selectedRange().location == ($0.string as NSString).length } ?? false }
    private func completar() -> Bool {
        guard model.completar() else { return false }
        aoFim(); return true
    }
    /// Texto posto pelo app: o cursor vai para o fim, para continuar digitando dali.
    private func aoFim() {
        focused = true
        DispatchQueue.main.async { if let c = campo { c.setSelectedRange(NSRange(location: (c.string as NSString).length, length: 0)) } }
    }
}

/// O fim da sugestão, em cinza, logo depois do que foi digitado. Some quando não cabe no campo.
private struct Fantasma: View {
    let digitado: String, resto: String?
    var body: some View {
        if let resto {
            ViewThatFits(in: .horizontal) {
                (Text(digitado).foregroundStyle(.clear) + Text(resto).foregroundStyle(.tertiary))
                    .font(.system(size: 21, weight: .regular)).lineLimit(1).fixedSize().offset(y: -0.5)
                Color.clear.frame(width: 0, height: 0)
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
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
    var digitado = ""

    var body: some View {
        HStack(spacing: 10) {
            icon.frame(width: 18, height: 18).frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 1) {
                nome.font(.system(size: 13.5)).lineLimit(1)
                if let subtitle { Text(subtitle).font(.system(size: 11)).foregroundStyle(apagado).lineLimit(1) }
            }
            Spacer()
            Text(kind).font(.system(size: 11)).foregroundStyle(apagado).padding(.leading, 26)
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
        case .web, .sugestao: Image(systemName: "magnifyingglass").font(.system(size: 14)).foregroundStyle(apagado)
        case .action(_, let s, _): Image(systemName: s).font(.system(size: 14)).foregroundStyle(apagado)
        }
    }
    private var apagado: AnyShapeStyle { selected ? AnyShapeStyle(.white.opacity(0.78)) : AnyShapeStyle(.secondary) }
    /// Como no Google: o que falta digitar vem mais forte.
    private var nome: Text {
        if case .sugestao(let s) = item, let r = Sugestoes.resto(digitado, s) { return Text(s.dropLast(r.count)) + Text(r).fontWeight(.semibold) }
        return Text(title)
    }
    private var title: String {
        switch item {
        case .link(let l): return l.title
        case .tab(let t): return t.title
        case .openURL(let u): return T("Abrir %1", u)
        case .web(let q): return T("Pesquisar “%1” na web", q)
        case .sugestao(let q): return q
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
        case .sugestao: return ""
        case .web: return (Prefs.buscador == .outro ? .google : Prefs.buscador).nome
        case .action: return T("Ação")
        }
    }
}
