import AppKit
import SwiftUI

/// O que a busca dos Ajustes encontrou: cada resultado leva à aba dele.
struct ResultadosDaBusca: View {
    @ObservedObject private var modelo = AjustesModelo.shared

    static var indice: [(aba: AbaAjustes, titulos: [String])] { [
        (.geral, [T("Abrir ao ligar o Mac"), T("Mostrar as abas abertas do navegador"), T("Ao clicar em Nova aba"), T("Buscador"), T("Sugestões de pesquisa"), T("Mostrar histórico na Nova aba"), T("Mostrar abas fechadas"), T("Histórico do Safari"), T("Mostrar na barra de menus"), T("Idioma"), T("Sincronizar com o iCloud"), T("Cópia de segurança"), T("Abas salvas e ajustes"), T("Biblioteca"), T("Voltar tudo ao padrão"), T("Desinstalar o {app}")]),
        (.barra, [T("Como a barra fica"), T("Tempo para recolher"), T("Espaço na barra recolhida"), T("Favoritos"), T("Barra de endereço"), T("Voltar, avançar e recarregar"), T("Botão de Downloads"), T("Quando mostrar"), T("Posição"), T("Lado"), T("Tamanho da barra aberta"), T("Tampar as abas verticais do Safari"), T("Abrir espaço empurrando a janela"), T("Sumir enquanto a janela anda"), T("Aparecer em tela cheia")]),
        (.pastas, [T("Sites abertos no espaço"), T("Cor da marca"), T("O que aparece na barra"), T("Mostrar os favoritos"), T("Jeito dos favoritos"), T("Favoritos do Safari"), T("Altura dos favoritos"), T("Pastas do espaço"), T("Altura do espaço"), T("Onde aplicar a cor"), T("Ao clicar num favorito"), T("Ao clicar em um site do espaço"), T("Ícone das pastas"), T("Cada espaço com as suas abas"), T("Cor, ícone e suspensão")]),
        (.aparencia, [T("Temas prontos"), T("Cor do espaço"), T("Mostrar cor na aba atual"), T("Destaque"), T("Cor das pastas"), T("Fonte"), T("Tamanho do texto"), T("Altura das linhas"), T("Cor do texto"), T("Tipo de fundo"), T("Cor do fundo"), T("Segunda cor (degradê)"), T("Intensidade da cor"), T("Estilo"), T("Cor na linha das pastas"), T("Fundo colorido nos ícones"), T("Linhas dentro das pastas"), T("Títulos em maiúsculas"), T("Item selecionado"), T("Cantos"), T("Espessura da borda"), T("Cor da borda"), T("Largura da barra recolhida"), T("Favoritos por linha"), T("Listas dos favoritos"), T("Barra recolhida"), T("Tamanho dos ícones"), T("Nomes embaixo dos ícones")]),
        (.memoria, [T("Economizar memória sem fechar nada"), T("Força da economia"), T("Suspender abas sem uso depois de"), T("Suspender quando ficar em silêncio por"), T("Esperar o que está tocando"), T("Não perder o que você escreveu")]),
        (.atalhos, [T("Atalhos do teclado")]),
        (.permissoes, [T("Permissões")]),
        (.sobre, [T("Avisar quando sair versão nova"), T("Procurar versão nova")]),
    ] }

    static func achar(_ busca: String, espacos: [String] = []) -> [(aba: AbaAjustes, titulo: String)] {
        let q = busca.trimmingCharacters(in: .whitespaces)
        let faixa = T("Espaço na barra recolhida")
        let termos = ["Work", "maleta", "malinha", "pastas", "pastinhas", "ocultar", "esconder", "ícones", "briefcase", "hide", "folders", "icons", "💼", faixa]
            + espacos + EspacoNaFaixa.allCases.flatMap { [$0.nome, $0.explicacao] }
        let palavras = q.split(whereSeparator: \.isWhitespace)
        let buscaFaixa = !palavras.isEmpty && palavras.allSatisfy { palavra in
            termos.contains { $0.localizedStandardContains(String(palavra)) }
        }
        let buscaMarca = (MarcaDeSite.allCases.map { $0.nome } + ["indicador", "risquinho", "pontinho", "dot", "line", "open sites", "marker", T("Aberto")])
            .contains { $0.localizedStandardContains(q) }
        return indice.flatMap { g in
            g.titulos.filter { $0.localizedStandardContains(q) || g.aba.nome.localizedStandardContains(q)
                || ($0 == faixa && buscaFaixa) || ($0 == T("Sites abertos no espaço") && buscaMarca) }.map { (g.aba, $0) }
        }
    }

    var body: some View {
        let achados = Self.achar(modelo.busca, espacos: Store.shared.library.spaces.map(\.name))
        VStack(alignment: .leading, spacing: 6) {
            if achados.isEmpty { Text(T("Nada encontrado")).foregroundStyle(.secondary) }
            ForEach(Array(achados.enumerated()), id: \.offset) { _, a in
                Button { modelo.abrirResultado(a.aba, titulo: a.titulo) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: a.aba.icone).frame(width: 22)
                        Text(a.titulo).font(.system(size: 13.5, weight: .medium))
                        Spacer()
                        Text(a.aba.nome).font(.system(size: 12)).foregroundStyle(.secondary)
                        Image(systemName: "chevron.forward").font(.system(size: 10)).foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 12).frame(height: 36)
                    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Aparência e jeito da barra como de fábrica. A biblioteca (sites, pastas, cores e ícones) não é tocada.
@MainActor
enum Padrao {
    static let chaves = ["marcaSiteAberto", "corSiteAberto", "espacoNaFaixa", "abrirSiteEspaco", "mostrarFechadas", "espacoComo", "espacoCompacto", "favoritosCompactos", "corDoConteudo",
        "abasPorEspaco", "abrirFavorito", "autoEsconder", "buscador", "cantos", "cobrirAbas", "corFaixa", "corFundo", "corFundo2", "corLista", "corNaAba", "corNasPastas",
        "corPastas", "corTexto", "corTextoFaixa", "corTextoLista", "destaque", "diaENoite", "estiloIcone", "favoritosAbrem", "favoritosComo", "favoritosPorLinha", "fixaOculta", "larguraFaixa", "corBorda", "espessuraBorda", "fonte", "fonteFaixa",
        "fonteLista", "fundo", "fundoIcones", "iconeMenu", "intensidade", "larguraAbas", "linhas", "linhasNasPastas", "liveTabs", "makeRoom", "mostrarDownloads", "mostrarEmTelaCheia",
        "mostrarEndereco", "mostrarEspaco", "mostrarFavoritos", "mostrarSetas", "nomesNaFaixa", "novaAba", "novaAbaSite", "opacidadeLista", "pastaAoClicar", "pastaAoPassar", "placement",
        "selecao", "side", "historicoNovaAba", "tempoRecolher", "sugestoes", "sumirAoMover", "tamanhoIcones", "tamanhoTexto", "tamanhoTextoFaixa", "tamanhoTextoLista", "titulosMaiusculos", "trigger", "visualDono", "width"]

    static func confirmar() {
        let a = NSAlert()
        a.messageText = T("Voltar tudo ao padrão?")
        a.informativeText = T("A aparência e o jeito da barra voltam ao começo. Sites, pastas, ícones e cores que você escolheu ficam.")
        a.addButton(withTitle: T("Cancelar"))
        a.addButton(withTitle: T("Voltar ao padrão"))
        if a.runModal() == .alertSecondButtonReturn { voltar() }
    }

    static func limpar(_ d: UserDefaults) {
        for k in d.dictionaryRepresentation().keys where k.hasPrefix("visual.") { d.removeObject(forKey: k) }
        chaves.forEach { d.removeObject(forKey: $0) }
    }

    static func voltar(_ d: UserDefaults = .standard) {
        // Os temas guardados por espaço, dia e noite também voltam.
        for e in Store.shared.library.spaces where e.visual != nil { Store.shared.setVisual(e.id, nil) }
        limpar(d)
        Rascunho.shared.salvar()
        Aparencia.aplicarTodos()
        SidebarController.shared.hide(); SidebarController.shared.relayout(); SidebarController.shared.pintarFaixa()
        (NSApp.delegate as? AppDelegate)?.mostrarIcone()
        AppState.shared.objectWillChange.send()
    }
}
