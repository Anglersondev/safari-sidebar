import AppKit
import Foundation
import Testing
@testable import Beira

/// Tirar, trazer e reordenar pela barra, e os ícones.
@MainActor @Suite(.serialized) struct OrganizarTests {
    private func tempStore() -> Store {
        Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent("beira-\(UUID().uuidString)"))
    }

    @Test func tirarDoEspacoSemPerder() throws {
        let s = tempStore()
        let a = try #require(s.save(title: "A", url: "https://a.com")), b = try #require(s.save(title: "B", url: "https://b.com"))
        s.soltar(a.id, aberta: true)
        #expect(s.links(in: nil).map(\.id) == [b.id] && s.parked.isEmpty)   // aberta: volta a ser só uma aba
        s.soltar(b.id, aberta: false)
        #expect(s.links(in: nil).isEmpty && s.parked.map(\.url) == ["https://b.com"])   // fechada: fica entre as suspensas
        // Um favorito guardado em outro espaço também sai.
        let f = try #require(s.favoritar(title: "F", url: "https://f.com")); s.selectSpace(s.addSpace(name: "2").id)
        s.soltar(f.id, aberta: false)
        #expect(s.pinned.isEmpty && s.parked.map(\.title) == ["F"])
    }

    @Test func reordenarSitesEPastas() throws {
        let s = tempStore()
        let l = ["a", "b", "c"].compactMap { s.save(title: $0, url: "https://\($0).com") }
        s.guardar(l[0].id, noLugarDe: l[2].id); #expect(s.links(in: nil).map(\.title) == ["b", "c", "a"])
        s.guardar(l[0].id, noLugarDe: l[1].id); #expect(s.links(in: nil).map(\.title) == ["a", "b", "c"])
        let p = ["1", "2", "3"].map { s.addFolder(name: $0) }
        s.moverPasta(p[2].id, noLugarDe: p[0].id); #expect(s.folders(parent: nil).map(\.name) == ["3", "1", "2"])
        let dentro = s.addFolder(name: "d", parent: p[0].id)
        s.moverPasta(p[0].id, noLugarDe: dentro.id)   // dentro de si mesma: nada muda
        #expect(s.folders(parent: nil).count == 3 && s.folders(parent: p[0].id).map(\.name) == ["d"])
        s.moverPasta(dentro.id, noLugarDe: nil); #expect(s.folders(parent: nil).map(\.name) == ["3", "1", "2", "d"])
        // De um site solto para dentro da pasta, no lugar de outro.
        s.guardar(l[2].id, pasta: p[1].id); s.guardar(l[0].id, noLugarDe: l[2].id)
        #expect(s.links(in: p[1].id).map(\.title) == ["a", "c"] && s.links(in: nil).map(\.title) == ["b"])
    }

    @Test func tirarOQueVeioDoSafari() throws {
        let s = Store.shared, antes = s.library, st = AppState.shared
        defer { s.library = antes; FavoritosDoSafari.shared.exemplo([]); Prefs.favoritosDoSafari = false }
        s.library = Library(); s.library.activeSpaceID = s.library.spaces[0].id
        let x = UUID().uuidString, y = UUID().uuidString
        FavoritosDoSafari.shared.exemplo([
            ItemDoSafari(id: x, titulo: "Solto", url: "https://solto.com"),
            ItemDoSafari(id: "dia", titulo: "Dia a dia", filhos: [ItemDoSafari(id: y, titulo: "Banco", url: "https://banco.com"), ItemDoSafari(id: "sub", titulo: "Sub", filhos: [])]),
        ])
        Prefs.favoritosDoSafari = true
        #expect(s.favoritos.count == 2)
        #expect(st.soltarNasAbas([.doSafari(x)]) && s.favoritos.count == 1)           // arrastado para baixo
        #expect(st.soltarNasAbas([.pasta(.safari("dia"))]) && s.favoritos.isEmpty)
        #expect(FavoritosDoSafari.shared.itens.count == 2)                            // no Safari, tudo igual
        s.mostrarOcultos(); #expect(s.favoritos.count == 2)
        // Arrastado para o espaço: é uma cópia, e os Favoritos continuam iguais.
        s.library.spaces[0].fechado = true
        #expect(st.guardar([.pasta(.safari("dia")), .doSafari(x)]))
        #expect(s.folders(parent: nil).map(\.name) == ["Dia a dia"] && s.favoritos.count == 2 && !s.espacoFechado)
        let f = try #require(s.folders(parent: nil).first)
        #expect(s.links(in: f.id).map(\.title) == ["Banco"] && s.folders(parent: f.id).map(\.name) == ["Sub"] && s.links(in: nil).map(\.title) == ["Solto"])
        // Copiar de novo não repete nada.
        #expect(st.guardar([.pasta(.safari("dia")), .doSafari(x)]))
        #expect(s.folders(parent: nil).count == 1 && s.folders(parent: f.id).count == 1 && s.links(in: f.id).count == 1 && s.links(in: nil).count == 1)
        // Um favorito daqui também é copiado, e apagar a cópia não mexe nele.
        let fav = try #require(s.favoritar(title: "Meu", url: "https://meu.com"))
        #expect(st.guardar([.salvo(fav.id)]))
        let copia = try #require(s.links(in: nil).first { $0.title == "Meu" })
        #expect(copia.id != fav.id && s.pinned.map(\.id) == [fav.id])
        s.trash(copia.id); #expect(s.pinned.map(\.id) == [fav.id])
        s.ocultar("dia")
        // Os outros Macs também escondem o que foi tirado aqui; o acordeão é de cada um.
        var eu = Copia(biblioteca: Library()); eu.carimbar(s.library)
        let outro = Copia(biblioteca: antes).juntar([eu.paraFora])
        #expect(outro.biblioteca.pastasDoSafari?["dia"]?.oculto == true)
        s.library.spaces[0].fechado = true
        let mudou = eu.carimbar(s.library); #expect(!mudou)
    }

    /// Os favoritos de um perfil do Safari vêm numa pasta só ("Work"): dá para mostrar o que tem nela direto.
    @Test func pastaDoSafariSolta() throws {
        let s = Store.shared, antes = s.library
        defer { s.library = antes; FavoritosDoSafari.shared.exemplo([]); Prefs.favoritosDoSafari = false }
        s.library = Library(); s.library.activeSpaceID = s.library.spaces[0].id
        func site(_ n: String) -> ItemDoSafari { ItemDoSafari(id: UUID().uuidString, titulo: n, url: "https://\(n).com") }
        FavoritosDoSafari.shared.exemplo([site("google"), ItemDoSafari(id: "work", titulo: "Work", filhos: [site("google"), site("chat"),
            ItemDoSafari(id: "dia", titulo: "DIA A DIA", filhos: [site("banco")]), ItemDoSafari(id: "ias", titulo: "IAS", filhos: [site("ia")])])])
        Prefs.favoritosDoSafari = true
        func nomes() -> [String] { s.favoritos.map { i in switch i { case .link(let l): l.title; case .pasta(let p): s.pasta(p)?.nome ?? "?" } } }
        #expect(nomes() == ["google", "Work"] && s.pastasSoltas.isEmpty)
        s.soltar(pastaDoSafari: "work")
        #expect(nomes() == ["google", "chat", "DIA A DIA", "IAS"] && s.pastasSoltas.map(\.titulo) == ["Work"])   // sem repetir o google
        #expect(AppState.shared.soltarNasAbas([.pasta(.safari("ias"))]) && nomes() == ["google", "chat", "DIA A DIA"])
        s.soltar(pastaDoSafari: "dia"); #expect(nomes() == ["google", "chat", "banco"])                          // uma dentro da outra
        s.soltar(pastaDoSafari: "dia", false)
        // Vai para os outros Macs, e juntar de novo também.
        var eu = Copia(biblioteca: Library()); eu.carimbar(s.library)
        #expect(Copia(biblioteca: antes).juntar([eu.paraFora]).biblioteca.pastasDoSafari?["work"]?.solta == true)
        s.soltar(pastaDoSafari: "work", false); s.mostrarOcultos()
        #expect(nomes() == ["google", "Work"] && s.itens(.safari("work")).count == 4 && s.pastasSoltas.isEmpty)
    }

    @Test func todosOsEmojis() throws {
        let u = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Resources/emojis.txt")
        let g = try String(contentsOf: u, encoding: .utf8).split(separator: "\n").map { $0.split(separator: " ").map(String.init) }
        let todos = g.flatMap { $0 }
        #expect(g.count == 8 && todos.count > 1800 && Set(todos).count == todos.count)
        #expect(todos.allSatisfy(SpaceIcon.isEmoji))   // senão a barra tentaria desenhar como símbolo do sistema
        #expect(todos.filter(Icones.existe).count > 1800)
        #expect(Icones.comTom("👋", 3) == "👋🏽" && Icones.comTom("😀", 3) == "😀" && Icones.comTom("👋", 0) == "👋")
        #expect(Icones.desenhos.allSatisfy { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil })
        for (idioma, busca, certo) in [("pt-BR", "coracao", "❤️"), ("en", "pizza", "🍕"), ("pt-BR", "cachorro", "🐶"), ("pt-BR", "amor", "❤️"), ("pt-BR", "carro", "🚗"), ("en", "love", "❤️"), ("ja", "犬", "🐶"), ("zh-Hans", "猫", "🐱"), ("nb", "hund", "🐶")] {
            let n = Icones.nomes(idioma)
            #expect(Icones.achar(busca, em: todos, nomes: n, palavras: Icones.palavras(idioma, nomes: n), idioma: Locale(identifier: idioma)).contains(certo), "\(idioma)")
        }
        let comIndice = ["ar", "de", "en", "es", "fr", "hi", "it", "ja", "ko", "nb", "nl", "pt-BR", "pt-PT", "ru", "sv", "th", "tr", "vi", "zh-Hans", "zh-Hant"]
            .map { ($0, Icones.palavras($0, nomes: Icones.nomes($0)).count) }
        #expect(comIndice.allSatisfy { $0.1 > 1500 }, "\(comIndice)")
        let n = Icones.nomes("pt-BR"), relogio = ContinuousClock()
        var p: [String: [String]] = [:]
        #expect(relogio.measure { p = Icones.palavras("pt-BR", nomes: n) } < .milliseconds(400))
        #expect(relogio.measure { _ = Icones.achar("cor", em: todos, nomes: n, palavras: p, idioma: .init(identifier: "pt-BR")) } < .milliseconds(100))
        #expect(Icones.achar("pizza", em: todos, nomes: [:], idioma: .init(identifier: "pt-BR")) == ["🍕"])   // sem os nomes do Mac
    }

    @Test func temasDeixamMarcado() {
        let d = (Prefs.fundo, Prefs.corFundo, Prefs.destaque, Prefs.corPastas, Prefs.intensidade)
        defer { (Prefs.fundo, Prefs.corFundo, Prefs.destaque, Prefs.corPastas, Prefs.intensidade) = d }
        for t in Tema.prontos { t.usar(); #expect(Tema.prontos.filter(\.emUso) == [t]) }
    }
}
