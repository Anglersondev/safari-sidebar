import SwiftUI
import UniformTypeIdentifiers

/// Reserva espaço para os títulos, Nova aba e as abas abertas mesmo em janelas baixas.
enum AlturaDasSecoes {
    static func limite(altura: CGFloat, duas: Bool, endereco: Bool) -> CGFloat {
        let livre = altura - (endereco ? 390 : 340)
        return max(44, min(330, altura * 0.33, livre / (duas ? 2 : 1)))
    }
}

struct SidebarView: View {
    @AppStorage("espacoComo") private var espacoComo = FavoritosComo.lista
    @AppStorage("espacoCompacto") private var espacoCompacto = true
    @AppStorage("favoritosCompactos") private var favoritosCompactos = true
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs
    @AppStorage("mostrarFavoritos") private var mostrarFavoritos = true
    @AppStorage("mostrarSetas") private var mostrarSetas = true
    @AppStorage("mostrarEndereco") private var mostrarEndereco = false
    @AppStorage("mostrarDownloads") private var mostrarDownloads = true
    @AppStorage("mostrarEspaco") private var mostrarEspaco = true
    @AppStorage("favoritosComo") private var favoritosComo = FavoritosComo.icones
    @Environment(\.accessibilityReduceMotion) private var reduzirMovimento
    @Local private var alturaDisponivel: CGFloat = 600
    @Local private var soltandoAqui = false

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
            if mostrarEndereco {
                AddressPill()
                    .padding(.horizontal, 8).padding(.bottom, 8)
                    .contextMenu { Button(T("Ocultar daqui")) { withAnimation(Theme.spring) { mostrarEndereco = false } } }
            }
            if favoritosFixos {
                PastaFavoritos(maximo: limite)
                    .padding(.horizontal, 8).padding(.bottom, 8)
            }
            if espacoFixo && !state.showTrash {
                conteudoDoEspaco.padding(.horizontal, 8)
            }
            ScrollView {
                Group {
                    if state.showTrash {
                        TrashView(open: $state.showTrash)
                    } else {
                        VStack(spacing: 8) {
                            if mostrarFavoritos && !favoritosFixos {
                                if favoritosComo == .espaco { FavoritosComoEspaco() }
                                else { PastaFavoritos(maximo: nil) }
                            }
                            spaceContent
                        }
                    }
                }
                .padding(.horizontal, 8).padding(.bottom, 12)
            }
            .scrollIndicators(.never)
            // Do nome do espaço até a linha, solto fica salvo; daí para baixo são as abas.
            .dropDestination(for: Solto.self) { itens, _ in state.soltarNasAbas(itens) }
            if let erro = store.erroAoSalvar {
                VStack(spacing: 6) {
                    Label(T("Não foi possível salvar"), systemImage: "exclamationmark.triangle").font(.headline)
                    HStack {
                        Button(T("Tentar de novo")) { store.saveNow() }
                        Button(T("Exportar…")) { state.exportLibrary() }
                    }.controlSize(.small)
                }
                .padding(8).background(.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                .help(erro).padding(.horizontal, 8)
            }
            AvisoDeVersao()
            bottomBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(IndicesDeSites())
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { alturaDisponivel = $0 }
        .onChange(of: favoritosComo) { FavoritosAoLado.shared.fechar() }
        .onChange(of: espacoComo) { FavoritosAoLado.shared.fechar() }
        .onChange(of: store.active.id) { FavoritosAoLado.shared.fechar() }
        .onChange(of: mostrarFavoritos) { FavoritosAoLado.shared.fechar() }
        .onChange(of: mostrarEspaco) { FavoritosAoLado.shared.fechar() }
        .background(SpaceBackground(hex: store.active.colorHex, borda: state.recorte == nil && !state.gaveta))
        .overlay { BordaDaBarra() }
        .clipped()
    }

    private var spaceTransition: AnyTransition {
        if reduzirMovimento { return .opacity }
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
            if mostrarSetas {
                Group {
                    IconButton("arrow.backward", size: 13, help: T("Voltar")) { state.navigate(.back) }
                    IconButton("arrow.forward", size: 13, help: T("Avançar")) { state.navigate(.forward) }
                    IconButton("arrow.clockwise", size: 13, help: T("Recarregar")) { state.navigate(.reload) }
                }
                .contextMenu { Button(T("Ocultar daqui")) { withAnimation(Theme.spring) { mostrarSetas = false } } }
            }
        }
        .padding(.horizontal, 6).frame(height: 34)
    }

    // MARK: Conteúdo do espaço

    private var favoritosFixos: Bool {
        mostrarFavoritos && (favoritosComo.abreAoLado || (favoritosComo.permiteRolagem && favoritosCompactos))
    }
    private var espacoFixo: Bool {
        (!mostrarFavoritos || favoritosFixos) && (espacoComo.abreAoLado || espacoCompacto) && alturaDisponivel >= 400
    }
    private var limite: CGFloat {
        let duas = mostrarFavoritos && !store.favoritosFechados && favoritosComo.permiteRolagem
            && (mostrarEspaco || !mostrarFavoritos) && !store.espacoFechado && espacoComo.permiteRolagem
        return AlturaDasSecoes.limite(altura: alturaDisponivel, duas: duas, endereco: mostrarEndereco)
    }

    @ViewBuilder private var conteudoDoEspaco: some View {
        if !mostrarEspaco && mostrarFavoritos {
            HStack(spacing: 12) {
                Image(systemName: "eye").font(.system(size: 13)).frame(width: 18)
                Text(T("Mostrar o espaço")).font(.barra(13.5)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.secondary).miolo()
            .botao { withAnimation(Theme.spring) { mostrarEspaco = true } }
            .surfaceRow(margem: 0)
        }
        else {
            VStack(alignment: .leading, spacing: 2) {
                SpaceTitle()
                if !espacoComo.abreAoLado && !store.espacoFechado {
                    let itens = store.itensDoEspaco
                    if !itens.isEmpty {
                        Rolavel(maximo: espacoCompacto ? limite : nil, estimativa: CGFloat(itens.count) * (Theme.rowHeight - 2)) {
                            ListaDeItens(itens: itens, grade: espacoComo == .icones, altura: Theme.rowHeight - 4)
                        }
                        .padding(.leading, 19)
                        .overlay(alignment: .leading) {
                            Capsule().fill(Color(hex: store.active.colorHex).opacity(0.45)).frame(width: 1.5).padding(.leading, 15).padding(.vertical, 5)
                        }
                        .transition(.opacity.combined(with: .offset(y: -6)))
                    }
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Color(hex: store.active.colorHex), lineWidth: 2)
                    .opacity(soltandoAqui ? 1 : 0).allowsHitTesting(false).animation(.easeOut(duration: 0.12), value: soltandoAqui)
            }
            .dropDestination(for: Solto.self) { itens, _ in state.guardar(itens) } isTargeted: { soltandoAqui = $0 }
            .id(store.active.id)
            .transition(spaceTransition)
        }
    }

    private var spaceContent: some View {
        VStack(alignment: .leading, spacing: 2) {
            if !espacoFixo { conteudoDoEspaco }
            TodaySeparator()
            NewTabRow()
            AvisoDasAbas()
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
                MenuEspacoNaFaixa()
                Toggle(T("Mostrar os favoritos"), isOn: $mostrarFavoritos.animation(Theme.spring))
                Toggle(T("Mostrar o espaço"), isOn: Binding(
                    get: { mostrarEspaco || !mostrarFavoritos },
                    set: { v in withAnimation(Theme.spring) { mostrarEspaco = v; if !v { mostrarFavoritos = true } } }))
                Button(T("Espaços e pastas…")) { SettingsWindow.shared.show(.pastas) }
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
                    Toggle(T("Mostrar cor na aba atual"), isOn: Binding(get: { Prefs.corNaAba }, set: { Prefs.corNaAba = $0 }))
                    if Prefs.corNaAba {
                        Picker(T("Destaque"), selection: Binding(
                            get: { Prefs.destaque },
                            set: { Prefs.destaque = $0 })) {
                            Text(T("Cor do espaço")).tag("")
                            ForEach(Theme.palette, id: \.hex) { Text(T($0.name)).tag($0.hex) }
                        }
                        Button(T("Outra cor…")) { SeletorCor.shared.abrir(Prefs.destaque) { Prefs.destaque = $0 } }
                    }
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
                    Toggle(T("Economia sem fechar a aba"), isOn: Binding(
                        get: { MemoriaLeve.shared.config.limpeza }, set: { MemoriaLeve.shared.config.limpeza = $0 }))
                    Toggle(T("Esperar o que está tocando"), isOn: Binding(
                        get: { MemoriaLeve.shared.config.protegerMidia }, set: { MemoriaLeve.shared.config.protegerMidia = $0 }))
                    Toggle(T("Não perder o que você escreveu"), isOn: Binding(
                        get: { MemoriaLeve.shared.config.protegerEdicao }, set: { MemoriaLeve.shared.config.protegerEdicao = $0 }))
                    Divider()
                    Button(T("Opções da aba atual") + "  " + HotKeys.memoriaPainel.label) { MemoriaPanelController.shared.show() }
                    Button(T("Suspender abas salvas abertas")) { state.suspendAllSaved() }
                    Divider()
                    Button(T("Ajustes da Memória Leve…")) { SettingsWindow.shared.show(.memoria) }
                }
                Divider()
                Button(T("Importar cópia de segurança…")) { state.importBackup() }
                Button(T("Exportar biblioteca…")) { state.exportLibrary() }
                Divider()
                Button(T("Sair")) { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "gearshape").font(.system(size: 14)).frame(width: 28, height: 28)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().foregroundStyle(.secondary)
            .accessibilityLabel(T("Ajustes…"))
            Spacer(minLength: 4)
            SeletorDeEspacos()
            Spacer(minLength: 4)
            if mostrarDownloads {
                IconButton("square.and.arrow.down", size: 14, help: T("Abrir Downloads")) { state.openDownloads() }
                    .contextMenu { Button(T("Ocultar daqui")) { withAnimation(Theme.spring) { mostrarDownloads = false } } }
            } else { Color.clear.frame(width: 28, height: 28) }   // os espaços continuam no meio
        }
        .padding(.horizontal, 6).frame(height: 44)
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
                Text(host.replacingOccurrences(of: "www.", with: "")).font(.barra(14, .medium)).lineLimit(1).truncationMode(.middle)
            } else {
                Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                Text(T("Buscar ou digitar endereço")).font(.barra(13)).foregroundStyle(.secondary).lineLimit(1)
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

// MARK: - Título do espaço

/// O nome do espaço. Clicar recolhe ou mostra os sites salvos nele; o que for solto aqui fica salvo.
struct SpaceTitle: View {
    @AppStorage("espacoComo") private var como = FavoritosComo.lista
    @AppStorage("pastaAoPassar") private var aoPassar = true
    @AppStorage("titulosMaiusculos") private var maiusculas = false
    @AppStorage("fundoIcones") private var fundoIcones = false
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs
    @Local private var hover = false
    @Local private var area = CGRect.zero

    var body: some View {
        let editando = state.editingID == store.active.id, fechado = como.abreAoLado || store.espacoFechado
        let salvos = store.active.links.reduce(0) { $0 + ($1.isTrashed || $1.pinned ? 0 : 1) }, vazio = salvos == 0 && store.active.folders.isEmpty
        HStack(spacing: 10) {
            // A pasta principal: ícone num quadrado da cor do espaço e nome em negrito.
            SpaceIcon(symbol: store.active.symbol, size: 14, tint: Color(hex: store.active.colorHex))
                .frame(width: 26, height: 26)
                .background(Color(hex: store.active.colorHex).opacity(fundoIcones ? 0.2 : 0), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            if editando {
                InlineRename(initial: store.active.name) { store.renameSpace(store.active.id, to: $0) }
            } else {
                Text(store.active.name).lineLimit(1).truncationMode(.tail).font(.barra(maiusculas ? 12.5 : 15, .bold)).textCase(maiusculas ? .uppercase : nil).foregroundStyle(Color.primary)
            }
            Spacer(minLength: 4)
            if !editando {
                HStack(spacing: 6) {
                    if let t = store.active.suspender { SeloSuspender(segundos: t, curto: true) }
                    if fechado && salvos > 0 { Text("\(salvos)").font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(.secondary) }
                }
                .padding(.trailing, 47)
            }
        }
        .padding(.horizontal, 6).frame(height: 40)
        .background { if store.active.colorHex.isEmpty { FundoNeutro(mouse: hover) } else { FundoDaCor(cor: Color(hex: store.active.colorHex), mouse: hover) } }
        .botao(!editando) {
            if como.abreAoLado { FavoritosAoLado.shared.alternar(.espaco, area) }
            else if !vazio { withAnimation(Theme.spring) { store.alternarEspaco() } }
        }
        .onChange(of: state.editingID, initial: true) { _, id in
            guard como.abreAoLado, let id, state.aoLado != .espaco,
                  store.folders(parent: nil).contains(where: { $0.id == id }) else { return }
            DispatchQueue.main.async { FavoritosAoLado.shared.alternar(.espaco, area) }
        }
        .overlay(alignment: .trailing) {
            HStack(spacing: 1) {
                // Sempre montado: um menu que some junto com o mouse perderia a escolha.
                BotaoMais { SpaceMenu(space: store.active, area: area) }
                    .opacity(editando ? 0 : 1).allowsHitTesting(!editando)
                    .accessibilityHidden(editando)
                SetaDaSecao(aoLado: como.abreAoLado, fechada: fechado).frame(width: 20)
                    .opacity(vazio ? 0 : 1).allowsHitTesting(false)
            }
            .padding(.trailing, 5)
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { area = $0 }
        .animation(.easeOut(duration: 0.12), value: hover)
        .onHover {
            hover = $0
            if como.abreAoLado && (aoPassar || !$0) { FavoritosAoLado.shared.mouse($0, .espaco, area) }
        }
        .contextMenu { SpaceMenu(space: store.active, area: area) }
    }
}

struct SpaceMenu: View {
    @AppStorage("espacoComo") private var como = FavoritosComo.lista
    @AppStorage("espacoCompacto") private var compacto = true
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    let space: Space
    let area: CGRect
    var body: some View {
        MenuEspacoNaFaixa()
        MenuSitesDoEspaco()
        MenuSitesAbertos()
        Divider()
        Button(T("Salvar a aba atual")) { state.selectSpace(space.id); state.smartSave() }
        Button(T("Nova pasta")) { state.selectSpace(space.id); state.novaPasta() }
        Button(T("Renomear")) { state.selectSpace(space.id); state.editingID = space.id }
        Divider()
        Picker(T("Pastas do espaço"), selection: $como) {
            ForEach(FavoritosComo.modosDoEspaco) { Label($0.nome, systemImage: $0.simbolo).tag($0) }
        }.pickerStyle(.inline).labelsHidden()
        if como.permiteRolagem { AlturaDaLista(titulo: T("Altura do espaço"), compacta: $compacto) }
        EscolhaCorDaPasta()
        Divider()
        MenuCorEIcone(alvo: .espaco(space.id), cor: space.colorHex, area: area) { c in store.setSpace(space.id, color: c ?? Space.corPadrao) }
        MenuDoTema(space: space)
        Divider()
        MenuSuspender(atual: space.suspender) { store.setSuspender(space: space.id, $0) }
        Button(T("Suspender as abas abertas")) { state.suspender(space.links.filter { !$0.isTrashed && !$0.pinned }) }
        if Prefs.mostrarFavoritos && Prefs.espacoVisivel {
            Button(T("Mostrar só os favoritos")) { withAnimation(Theme.spring) { Prefs.mostrarEspaco = false } }
        }
        if store.library.spaces.count > 1 {
            Divider()
            Button(T("Apagar espaço"), role: .destructive) { state.apagarEspaco(space) }
        }
    }
}

/// Com muitos espaços, mantém os ícones clicáveis e oferece também a lista por nome.
private struct SeletorDeEspacos: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState

    private var icones: some View {
        HStack(spacing: 0) {
            ForEach(Array(store.library.spaces.enumerated()), id: \.element.id) { i, s in
                SpaceDot(space: s, numero: i + 1).id(s.id)
            }
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                icones.fixedSize()
                HStack(spacing: 0) {
                    ScrollViewReader { leitor in
                        ScrollView(.horizontal) { icones.background(RolagemFina()) }
                            .frame(width: max(1, floor((state.larguraCheia - 132) / 28)) * 28)
                            .scrollIndicators(.never)
                            .onChange(of: store.active.id, initial: true) { _, id in
                                leitor.scrollTo(id, anchor: .center)
                            }
                    }
                    Menu {
                        ForEach(store.library.spaces) { s in
                            Button { state.selectSpace(s.id) } label: {
                                if s.id == store.active.id { Label(s.name, systemImage: "checkmark") }
                                else { Text(s.name) }
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).frame(width: 24, height: 28)
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .help(T("Espaços")).accessibilityLabel(T("Espaços"))
                }
            }
            IconButton("plus", size: 11, help: T("Novo espaço")) { state.newSpace() }
        }
        .frame(height: 32)
    }
}

struct SpaceDot: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs
    let space: Space
    var numero = 1
    @Local private var hover = false
    @Local private var alvo = false
    @Local private var area = CGRect.zero

    var body: some View {
        let active = space.id == store.active.id
        SpaceIcon(symbol: space.symbol, size: active ? 16 : 14, tint: !active ? .secondary : space.colorHex.isEmpty ? .primary : Color(hex: space.colorHex))
            .grayscale(active || hover ? 0 : 0.55)
            .opacity(active || hover ? 1 : 0.75)
            .frame(width: 28, height: 28)
            .overlay(alignment: .bottom) {
                if active {
                    Capsule().fill(.primary).frame(width: 10, height: 2).allowsHitTesting(false)
                }
            }
            .background {
                // Sem quadrado no aberto: os outros é que ficam apagados. O fundo só aparece com o mouse.
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.fill(.hover, cs))
                    .opacity(alvo || hover && !active ? 1 : 0).padding(.horizontal, 1)
            }
            .scaleEffect(active ? 1 : hover ? 1.08 : 1)
            .animation(Theme.spring, value: active)
            .animation(.easeOut(duration: 0.12), value: hover)
            .contentShape(Rectangle())
            .onHover { hover = $0 }
            .pegavel(item: { state.arrasto(.espaco(space.id)) }) { state.selectSpace(space.id) }
            .accessibilityLabel(space.name)
            .accessibilityAddTraits(active ? .isSelected : [])
            .help(numero < 10 && store.library.spaces.count > 1 ? "\(space.name) (⌃\(numero))" : space.name)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { area = $0 }
            .contextMenu { SpaceMenu(space: space, area: area) }
            .dropDestination(for: Solto.self) { itens, _ in state.soltar(itens, em: space) } isTargeted: { alvo = $0 }
    }
}

// MARK: - Separador "Hoje" e abas abertas

struct TodaySeparator: View {
    var body: some View {
        Rectangle().fill(.primary.opacity(0.12)).frame(height: 1)
            .padding(.horizontal, 2).padding(.vertical, 8)
    }
}

/// Nova aba. Enquanto a pessoa arrasta algo salvo ou favorito, mostra que soltar ali o tira do lugar.
struct NewTabRow: View {
    @AppStorage("mostrarFechadas") private var mostrarFechadas = true
    @EnvironmentObject var state: AppState
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: state.arrastando ? "arrow.down.to.line" : "plus").font(.system(size: 13, weight: .regular)).frame(width: 18)
            Text(state.arrastando ? T("Solte aqui para tirar") : T("Nova aba")).font(.barra(13.5)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .foregroundStyle(state.arrastando ? .primary : .secondary)
        .miolo()
        .pegavel { Buscador.abrirNovaAba() }
        .overlay(alignment: .trailing) {
            if state.exibeFechadas(mostrarFechadas) && !state.arrastando {
                Menu { MenuDasFechadas() } label: {
                    Image(systemName: "clock.arrow.circlepath").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).frame(width: 26, height: 26)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().foregroundStyle(.secondary)
                .accessibilityLabel(T("Reabrir aba fechada"))
                .help(T("Reabrir aba fechada") + " (\(HotKeys.reabrir.label))").padding(.trailing, 5)
            }
        }
        .surfaceRow(margem: 0)
        .overlay {
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(.primary.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .opacity(state.arrastando ? 1 : 0).allowsHitTesting(false)
        }
        .contextMenu { MenuNovaAba() }
    }
}

struct MenuNovaAba: View {
    @AppStorage("mostrarFechadas") private var mostrarFechadas = true
    @AppStorage("historicoNovaAba") private var historico = true
    @EnvironmentObject var state: AppState
    var body: some View {
        if state.exibeFechadas(mostrarFechadas) { Menu(T("Reabrir aba fechada")) { MenuDasFechadas() }; Divider() }
        MenuEspacoNaFaixa()
        Divider()
        EscolhaDaNovaAba().pickerStyle(.inline)
        Toggle(T("Mostrar histórico na Nova aba"), isOn: $historico)
        Toggle(T("Mostrar abas fechadas"), isOn: $mostrarFechadas)
        Divider()
        EscolhaDoBuscador().pickerStyle(.inline)
        Button(T("Ajustes…")) { SettingsWindow.shared.show(.geral) }
    }
}

struct LiveTabsList: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var store: Store
    @AppStorage("abrirSiteEspaco") private var abrirSite = AbrirFavorito.aberta
    @AppStorage("mostrarEspaco") private var mostrarEspaco = true
    @AppStorage("mostrarFavoritos") private var mostrarFavoritos = true  // mudam quais abas aparecem aqui
    @AppStorage("abasPorEspaco") private var abasPorEspaco = true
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
            ForEach(state.comNumero(state.unsavedTabs)) { TabRow(tab: $0.aba, numero: $0.id).transition(.deslizando) }
            ForEach(store.parked) { ParkedRow(link: $0).transition(.deslizando) }
        }
    }
}

// MARK: - Pastas e links

extension View {
    /// Botões à direita da linha, por cima do clique dela. `largura`: o espaço que o texto deve deixar livre.
    func botoesDaLinha<B: View>(_ largura: Binding<CGFloat>, @ViewBuilder _ botoes: () -> B) -> some View {
        overlay(alignment: .trailing) {
            HStack(spacing: 10, content: botoes).padding(.trailing, 9)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { largura.wrappedValue = max(0, $0 - 9) }
        }
    }
}

/// A marca de aberto é independente da seleção da aba atual.
struct LinkRow: View {
    @Environment(\.sitesAbertos) private var sites
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs
    @Environment(\.daLista) private var daLista
    @AppStorage("destaque") private var destaque = ""
    @AppStorage("corNaAba") private var corNaAba = false
    @AppStorage("abrirSiteEspaco") private var abrirSite = AbrirFavorito.aberta
    let link: Link
    var altura = Theme.rowHeight
    var aoAbrir: () -> Void = {}
    @Local private var hover = false
    @Local private var folha = false
    @Local private var alvo = false
    @Local private var botoes: CGFloat = 0

    var body: some View {
        let atalho = !link.pinned && abrirSite == .nova
        let encontrada = sites[link]
        let aba = sites.abaVinculada(encontrada, favorito: link.pinned, modo: abrirSite)
        let open = aba != nil
        let front = aba?.active == true
        let marca: MarcaDeSite = encontrada == nil ? .nenhuma : (link.pinned ? .ponto : sites.marca)
        let cor = link.pinned ? Theme.marcaDaAba(destaque, store.active.colorHex, comCor: corNaAba) : sites.cor
        HStack(spacing: 12) {
            Favicon(url: link.url, size: 16)
                .modifier(SinalDeSite(marca: marca, cor: cor))
                .accessibilityValue(encontrada != nil && !link.pinned ? T("Aberto") : "")
                .frame(width: 18)
                .modifier(FundoDoIcone(url: link.url))
            if state.editingID == link.id {
                InlineRename(initial: link.title) { new in store.update(link.id) { $0.title = new } }
            } else {
                Text(link.title).lineLimit(1).truncationMode(.tail)
                    .font(daLista ? .lista(13.5, .medium) : .barra(13.5, .medium))
            }
            Spacer(minLength: botoes)
        }
        .miolo(altura)
        .pegavel(state.editingID != link.id, item: { state.arrasto(link) }) { state.activate(link); aoAbrir() }
        .botoesDaLinha($botoes) {
            if hover || folha {
                MemoriaBotao(url: aba?.url ?? link.url, alvo: aba, aberto: $folha)
            }
            // O mesmo X das abas: fecha a aba no navegador, e o site continua salvo aqui, suspenso.
            if open && (hover || front) {
                Button { state.fechar(link) } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .semibold))
                        .frame(width: 18, height: 18)
                        .background(Theme.fill(.hover, cs).opacity(hover ? 1 : 0), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(.secondary).help(T("Fechar aba")).accessibilityLabel(T("Fechar aba"))
            }
        }
        .surfaceRow(selected: front, targeted: alvo, height: altura, margem: 0)
        .onHover { hover = $0 }
        .help(link.title + "\n" + (encontrada != nil && !link.pinned ? T("Aberto") + " · " + link.url :
                                      atalho || open ? link.url : T("Suspensa") + " · " + link.url))
        // Soltar em cima: fica no lugar deste. Os favoritos cuidam disso na própria linha.
        .dropDestination(for: Solto.self) { itens, _ in state.guardar(itens, noLugarDe: link.id) } isTargeted: { alvo = $0 && !link.pinned }
        .contextMenu { LinkMenu(link: link) }
    }
}

/// O favorito continua onde está; o espaço ganha uma cópia separada.
struct CopiarParaOEspaco: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    let link: Link
    var body: some View {
        Button(T("Copiar para o espaço")) { if store.copiar(title: link.title, url: link.url) != nil { state.show(T("Copiado para %1", store.active.name)) } }
    }
}

struct LinkMenu: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @AppStorage("mostrarFavoritos") private var mostrarFavoritos = true
    @AppStorage("favoritosComo") private var favoritosComo = FavoritosComo.icones
    let link: Link
    var body: some View {
        Button(T("Abrir")) { state.activate(link) }
        Button(T("Nova aba")) { state.open(link) }
        let aba = state.abaParaSuspender(link)
        if let aba { Button(T("Suspender")) { MemoriaLeve.shared.suspender(aba) } }
        MemoriaMenu(url: aba?.url ?? link.url, tab: aba)
        if !link.pinned && !link.isTrashed { MenuSitesAbertos() }
        Button(T("Copiar link")) { state.copy(link) }
        if store.tem(link.id) {
            if mostrarFavoritos {
                Button(link.pinned ? T("Remover dos favoritos") : T("Adicionar aos favoritos")) {
                    if link.pinned { state.mostrarEspaco() }
                    withAnimation(Theme.spring) { if link.pinned { store.guardar(link.id) } else { store.favoritar(link.id) } }
                }
            }
            if link.pinned && Prefs.espacoVisivel { CopiarParaOEspaco(link: link) }
            Menu(T("Mover para")) {
                Button(T("Sem pasta")) { state.mostrarEspaco(); store.guardar(link.id) }
                ForEach(store.active.folders) { f in
                    Button(f.name) { state.mostrarEspaco(); store.guardar(link.id, pasta: f.id) }
                }
            }
            // Em ícones o nome não aparece, então não há onde digitar.
            if !link.pinned || favoritosComo != .icones { Button(T("Renomear")) { state.editingID = link.id } }
            Button(T("Subir")) { withAnimation(Theme.spring) { store.move(link.id, by: -1) } }
            Button(T("Descer")) { withAnimation(Theme.spring) { store.move(link.id, by: 1) } }
            Divider()
            if !link.pinned { Button(T("Tirar do espaço")) { _ = state.soltarNasAbas([.salvo(link.id)]) } }
            Button(T("Mover para a lixeira"), role: .destructive) { withAnimation(Theme.spring) { store.trash(link.id) } }
        } else {
            // Um favorito do Safari: dá para guardar aqui ou tirar da barra. No Safari ele continua.
            if Prefs.espacoVisivel {
                CopiarParaOEspaco(link: link)
            }
            Divider()
            Button(T("Remover dos favoritos")) { withAnimation(Theme.spring) { store.ocultar(link.id.uuidString) } }
        }
    }
}

struct TabRow: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var cs
    let tab: LiveTab
    /// A mesma aba tem sempre o mesmo número, mesmo mudando de lugar.
    var numero = -1
    @Local private var hover = false
    @Local private var folha = false
    @Local private var botoes: CGFloat = 0
    @AppStorage("mostrarFavoritos") private var mostrarFavoritos = true
    private var escolhida: Bool { state.escolhidas.contains(numero) }
    private var isFront: Bool { tab.active && tab.window == 1 && tab.browser == BrowserBridge.preferred }

    var body: some View {
        HStack(spacing: 12) {
            if state.escolhidas.isEmpty { Favicon(url: tab.url, size: 16).frame(width: 18).modifier(FundoDoIcone(url: tab.url)) } else {
                Image(systemName: escolhida ? "checkmark.circle.fill" : "circle").font(.system(size: 15))
                    .foregroundStyle(escolhida ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary)).frame(width: 18)
            }
            Nome(tab.title).font(.barra(13.5))
            Spacer(minLength: botoes)
        }
        .miolo()
        .pegavel(item: { state.arrasto(.site(tab.url), url: tab.url) }) { state.clicar(tab, numero: numero) }
        .botoesDaLinha($botoes) {
            if (hover || folha) && tab.url.hasPrefix("http") {
                MemoriaBotao(url: tab.url, alvo: tab, aberto: $folha)
            }
            if hover || isFront {
                Button {
                    if salvar() { state.show(T("Salvo em %1", store.active.name)) }
                } label: { Image(systemName: "pin").font(.system(size: 10.5, weight: .medium)).frame(width: 18, height: 18).contentShape(Rectangle()) }
                .buttonStyle(.plain).foregroundStyle(.secondary).help(T("Salvar no espaço")).accessibilityLabel(T("Salvar no espaço")).opacity(hover ? 1 : 0)
                Button {
                    state.fechar(tab)
                } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .semibold))
                        .frame(width: 18, height: 18).background(Theme.fill(.hover, cs).opacity(hover ? 1 : 0), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(.secondary).help(T("Fechar aba")).accessibilityLabel(T("Fechar aba"))
            }
        }
        .surfaceRow(selected: isFront && !escolhida, targeted: escolhida, margem: 0)
        .accessibilityAddTraits(escolhida ? .isSelected : [])
        .onHover { hover = $0 }
        .help(tab.title + "\n" + tab.url)
        .contextMenu {
            Button(escolhida ? T("Tirar da escolha") : T("Escolher várias")) { state.escolher(numero) }
            Button(T("Salvar no espaço")) { _ = salvar() }
            Button(T("Salvar e suspender")) {
                if salvar() {
                    MemoriaLeve.shared.suspender(tab)
                }
            }
            if mostrarFavoritos {
                Button(T("Adicionar aos favoritos")) { withAnimation(Theme.spring) { _ = store.favoritar(title: tab.title, url: tab.url) } }
            }
            if state.separa {
                Menu(T("Mover para")) {
                    ForEach(store.library.spaces.filter { $0.id != store.active.id }) { s in
                        Button(s.name) { withAnimation(Theme.spring) { state.levar(tab, para: s.id) } }
                    }
                }
            }
            if tab.url.hasPrefix("http") { MemoriaMenu(url: tab.url, tab: tab) }
            Divider()
            Button(T("Fechar aba")) { state.fechar(tab) }
        }
    }

    /// Uma aba só aparece aqui sendo favorita quando os favoritos estão ocultos: salvar a traz para a lista.
    private func salvar() -> Bool {
        // Só com os favoritos na barra, é neles que a aba fica.
        if !Prefs.espacoVisivel { return store.favoritar(title: tab.title, url: tab.url) != nil }
        guard let l = store.save(title: tab.title, url: tab.url) else { return false }
        if l.pinned { store.guardar(l.id) }
        return true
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
            Favicon(url: link.url, size: 16).frame(width: 18).modifier(FundoDoIcone(url: link.url)).saturation(0.3).opacity(0.65)
            Nome(link.title).font(.barra(13)).foregroundStyle(Color.secondary)
            Spacer(minLength: 25)
        }
        .miolo()
        .pegavel(item: { state.arrasto(.site(link.url), url: link.url) }) { state.reopen(link) }
        .botoesDaLinha(.constant(0)) {
            if hover {
                IconButton("xmark", size: 9, help: T("Descartar")) { withAnimation(Theme.spring) { store.unpark(link.id) } }
            } else {
                Image(systemName: "moon.zzz").font(.system(size: 12)).foregroundStyle(.secondary)
                    .accessibilityLabel(T("Suspensa")).allowsHitTesting(false)
            }
        }
        .surfaceRow(margem: 0)
        .onHover { hover = $0 }
        .help(T("Suspensa") + " · \(link.url)")
        .contextMenu {
            Button(T("Reabrir")) { state.reopen(link) }
            Button(T("Salvar no espaço")) { state.mostrarEspaco(); store.unpark(link.id); _ = store.save(title: link.title, url: link.url) }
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
                Button(T("Esvaziar")) { AppState.shared.esvaziarLixeira() }.disabled(store.trashed.isEmpty)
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

// MARK: - Peças pequenas

/// O único botão das linhas: tudo o que dá para fazer ali fica dentro dele.
struct BotaoMais<Opcoes: View>: View {
    @ViewBuilder let opcoes: () -> Opcoes

    var body: some View {
        Menu { opcoes() } label: {
            Image(systemName: "ellipsis").font(.system(size: 11, weight: .medium)).frame(width: 25, height: 25)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().foregroundStyle(.secondary)
        .help(T("Mais opções")).accessibilityLabel(T("Mais opções"))
    }
}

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
                .contentShape(Rectangle())   // o quadrado todo aceita o clique, não só o desenho
        }
        .buttonStyle(.plain).foregroundStyle(.secondary).onHover { hover = $0 }.help(help).accessibilityLabel(help)
    }
}

struct InlineRename: View {
    @EnvironmentObject var state: AppState
    let initial: String
    let commit: (String) -> Void
    @Local private var text = ""
    @Local private var id: UUID?
    @Local private var janela: ObjectIdentifier?
    @FocusState private var focused: Bool
    var body: some View {
        TextField("", text: $text).textFieldStyle(.plain).font(.barra(13))
            .focused($focused)
            .onAppear { text = initial; id = state.editingID; focused = true; janela = SidebarController.shared.focusForTyping().map(ObjectIdentifier.init) }
            .onSubmit { terminar(true) }
            .onExitCommand { terminar(false) }
            // Clicou em outro lugar: vale o que foi digitado, como no Finder. Sem isto a barra ficava presa aberta.
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { n in
                if let j = n.object as? NSWindow, ObjectIdentifier(j) == janela { terminar(true) }
            }
            .onChange(of: focused) { antes, agora in if antes && !agora { terminar(true) } }
            .onDisappear { if let id, state.editingID == id { state.editingID = nil } }
    }

    private func terminar(_ guardar: Bool) {
        guard let id else { return }
        self.id = nil
        let novo = text.trimmingCharacters(in: .whitespaces)
        if guardar && !novo.isEmpty && novo != initial { commit(novo) }
        if state.editingID == id { state.editingID = nil }
    }
}

extension Color {
    init(hex: String) {
        // Sem cor escolhida é cinza, nunca preto.
        if hex.isEmpty { self = .gray; return }
        var v: UInt64 = 0
        Scanner(string: hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
