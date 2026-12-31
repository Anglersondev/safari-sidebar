import AppKit
import Testing
@testable import Beira

@MainActor
struct EspacosTests {
    init() { setenv("BEIRA_DATA_DIR", NSTemporaryDirectory() + "beira-testes", 1) }

    func tempStore() -> Store {
        Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }

    @Test func cadaEspacoComAsSuasAbas() {
        var h = Historico(); var t = Date(timeIntervalSince1970: 0)
        let a = UUID(), b = UUID()
        func ler(_ u: [String], _ ativa: Int, _ e: UUID, janela: Int = 1) -> Historico.Passo { t += 5; return h.acompanhar(u, janela: janela, ativa: ativa, espaco: e, em: t) }
        #expect(ler(["1", "2"], 0, a) == .nada)
        #expect(ler(["1", "2", "3"], 2, b) == .nada)          // aba nova: do espaço aberto
        #expect(h.abas.map(\.espaco) == [a, a, b])
        #expect(ler(["1", "2", "3b"], 2, b) == .nada)         // navegou: continua no espaço
        #expect(h.abas.map(\.espaco) == [a, a, b])
        #expect(ler(["1", "2", "3b"], 1, b) == .foi(a))       // escolheu no Safari uma aba do outro espaço
        #expect(ler(["1x", "2x", "3b"], 1, a) == .nada)       // duas navegando ao mesmo tempo
        #expect(h.abas.map(\.espaco) == [a, a, b])
        #expect(ler(["1x", "3b"], 1, a) == .fechou)           // fechou a da frente, e a vizinha é do outro espaço
        #expect(h.ultima(de: a) == 0)
        #expect(ler(["1x", "3b", "2x"], 2, b) == .nada)       // abriu de novo o mesmo endereço, agora no outro
        #expect(h.abas.map(\.espaco) == [a, b, b])
        #expect(ler(["9"], 0, b, janela: 2) == .foi(b))       // outra janela, com uma aba só
        #expect(ler(["1x", "3b", "2x"], 0, b) == .foi(a))     // e de volta
        #expect(h.abas.map(\.espaco) == [a, b, b])
        h.tirar(0); #expect(ler(["3b", "2x"], 0, a) == .fechou)   // fechada pela barra, continua neste espaço
        var novo = Historico(); novo.lembradas = h.lugares    // o app abriu de novo
        novo.acompanhar(["3b", "2x", "7"], janela: 5, ativa: 0, espaco: a)
        #expect(novo.abas.map(\.espaco) == [b, b, a])
        h.trocar(b, por: a); #expect(Set(h.abas.map(\.espaco)) == [a])
    }

    @Test func espacosFavoritosEmTodosELugares() {
        let s = tempStore(); let a = s.active.id
        s.favoritar(title: "G", url: "https://g.com"); s.save(title: "X", url: "https://x.com")
        let b = s.addSpace(name: "B"), c = s.addSpace(name: "C")
        s.selectSpace(b.id)
        #expect(s.pinned.map(\.title) == ["G"] && s.links(in: nil).isEmpty)
        s.favoritar(title: "G", url: "https://g.com"); s.favoritar(title: "H", url: "https://h.com")
        s.move(s.pinned[1].id, by: -1); #expect(s.pinned.map(\.title) == ["H", "G"])
        s.guardar(s.pinned[1].id)                             // tirado dos favoritos: fica no espaço aberto
        #expect(s.links(in: nil).map(\.title) == ["G"])
        s.moverEspaco(c.id, noLugarDe: a); #expect(s.library.spaces.map(\.name) == ["C", s.library.spaces[1].name, "B"])
        #expect(s.library.spaces.compactMap(\.ordem) == [1, 2, 3])
        s.deleteSpace(b.id); #expect(s.pinned.map(\.title) == ["H"])
    }

    @Test func importarNaoRepeteIdentificacoes() throws {
        let s = tempStore(); let f = s.addFolder(name: "P"); s.save(title: "X", url: "https://x.com", folder: f.id)
        let u = s.directory.appendingPathComponent("e.json"); try s.exportJSON(to: u)
        #expect(try s.importFile(u) == 1)
        let l = s.library.spaces.flatMap(\.links); #expect(Set(l.map(\.id)).count == 2)
        #expect(s.library.spaces[1].links[0].folderID == s.library.spaces[1].folders[0].id)
    }

    @Test func restaurarEDesfazer() throws {
        let s = tempStore(); s.save(title: "X", url: "https://x.com"); s.dailyBackup()
        s.save(title: "Y", url: "https://y.com")
        try s.restaurar(try #require(Store.backups(em: s.directory.appendingPathComponent("Backups")).first))
        #expect(s.active.links.map(\.title) == ["X"] && s.podeDesfazer)
        try s.desfazerRestauracao(); #expect(s.active.links.map(\.title) == ["X", "Y"] && !s.podeDesfazer)
    }

    /// Três Macs mexendo ao mesmo tempo, com trocas em ordem qualquer: no fim, todos iguais e nada novo perdido.
    @Test func macsTerminamIguais() {
        struct G: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s ^ (s >> 29) } }
        for semente in 1...60 {
            var g = G(s: UInt64(semente)), hora = 1000.0
            let base = tempStore(); base.save(title: "0", url: "https://0.com")
            let macs = (0..<3).map { _ in tempStore() }
            macs.forEach { $0.library = base.library }
            var copias = macs.map { Copia(biblioteca: $0.library) }
            func trocar(_ i: Int, _ de: [Int]) {
                copias[i].carimbar(macs[i].library, em: Date(timeIntervalSince1970: hora + Double(i) * 3))   // relógios diferentes
                copias[i] = copias[i].juntar(de.map { copias[$0] }); macs[i].library = copias[i].biblioteca
            }
            for passo in 0..<40 {
                hora += 1
                let i = Int.random(in: 0..<3, using: &g), m = macs[i], links = m.library.spaces.flatMap(\.links)
                switch Int.random(in: 0..<9, using: &g) {
                case 0, 1: m.save(title: "n\(passo)", url: "https://\(passo).com", folder: m.active.folders.randomElement(using: &g)?.id)
                case 2: if let l = links.randomElement(using: &g) { m.update(l.id) { $0.title = "r\(passo)" } }
                case 3: if let l = links.randomElement(using: &g) { m.trash(l.id); if passo % 2 == 0 { m.emptyTrash() } }
                case 4: m.selectSpace(m.addSpace(name: "e\(passo)").id)
                case 5: m.deleteSpace(m.library.spaces.randomElement(using: &g)!.id)
                case 6: if let l = links.randomElement(using: &g) { m.moveLink(l.id, toSpace: m.library.spaces.randomElement(using: &g)!.id) }
                case 7: let f = m.addFolder(name: "p\(passo)"); if passo % 3 == 0 { m.deleteFolder(f.id) }
                default: if m.library.spaces.count > 1 { m.moverEspaco(m.library.spaces[0].id, noLugarDe: m.library.spaces[1].id) }
                }
                if passo % 3 == 0 { let k = Int.random(in: 0..<3, using: &g); if k != i { trocar(k, [i]) } }
            }
            hora += 10
            for i in 0..<3 { trocar(i, []) }
            for _ in 0..<3 { for i in 0..<3 { trocar(i, [0, 1, 2].filter { $0 != i }) } }
            func limpa(_ b: Library) -> Library { var b = b; b.activeSpaceID = nil; for i in b.spaces.indices { b.spaces[i].favoritosFechados = nil; b.spaces[i].parked = nil }; return b }
            #expect(limpa(macs[0].library) == limpa(macs[1].library) && limpa(macs[1].library) == limpa(macs[2].library), "semente \(semente)")
            #expect(copias[0].mesmo(que: copias[1]) && copias[0].juntar([copias[1]]).mesmo(que: copias[0]), "estável \(semente)")
            #expect(!macs[0].library.spaces.isEmpty)
        }
    }

    @Test func juntarSemPerderNada() {
        let a = tempStore(); a.save(title: "X", url: "https://x.com")
        let b = tempStore(); b.library = a.library
        var ca = Copia(biblioteca: a.library), cb = ca
        let esp = b.addSpace(name: "Viagem"); b.selectSpace(esp.id); b.save(title: "Y", url: "https://y.com")
        a.update(a.active.links[0].id) { $0.title = "X2" }
        ca.carimbar(a.library); cb.carimbar(b.library)
        ca = ca.juntar([cb]); #expect(Set(ca.biblioteca.spaces.flatMap(\.links).map(\.title)) == ["X2", "Y"])
        #expect(ca.biblioteca.activeSpaceID == a.library.activeSpaceID)   // cada Mac continua no espaço dele
        // Um apaga o espaço enquanto o outro guarda algo nele: o espaço volta com o que foi guardado.
        cb = cb.juntar([ca]); b.library = cb.biblioteca; b.selectSpace(esp.id); b.save(title: "Z", url: "https://z.com"); cb.carimbar(b.library)
        a.library = ca.biblioteca; a.deleteSpace(esp.id); ca.carimbar(a.library)
        let ja = ca.juntar([cb]), jb = cb.juntar([ca])
        #expect(ja.mesmo(que: jb) && ja.biblioteca.spaces.first { $0.id == esp.id }?.links.map(\.title) == ["Z"])
        // Apagado de verdade não volta com a cópia velha do outro.
        a.library = ja.biblioteca; let z = a.library.spaces.flatMap(\.links).first { $0.title == "X2" }!
        var cc = ja; a.trash(z.id); a.selectSpace(a.library.spaces.first { $0.links.contains { $0.id == z.id } }!.id); a.emptyTrash(); cc.carimbar(a.library)
        #expect(!cc.juntar([jb]).biblioteca.spaces.flatMap(\.links).contains { $0.id == z.id })
    }

}

// Os dois testes alternam Prefs.nuvem e suspendem durante a sincronização.
@MainActor @Suite(.serialized)
struct SincronizacaoTests {
    private func tempStore() -> Store {
        Store(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }

    @Test func copiaImpossivelNaoConfirmaSucesso() async throws {
        let antes = Prefs.nuvem; Prefs.nuvem = true; defer { Prefs.nuvem = antes }
        let s = tempStore(), fm = FileManager.default
        defer { try? fm.removeItem(at: s.directory) }
        s.save(title: "Local", url: "https://local.example")
        let n = Nuvem(store: s, raiz: s.directory)
        let pasta = n.pastaDeBackups
        try fm.createDirectory(at: pasta.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("bloqueio".utf8).write(to: pasta)
        await n.sincronizar()
        #expect(n.estado == .falhou)
        try fm.removeItem(at: pasta)
        await n.sincronizar()
        #expect(n.estado == .salvo)
        let u = try #require(Store.backups(em: pasta).first)
        try fm.removeItem(at: u)
        await n.sincronizar()
        #expect(fm.fileExists(atPath: u.path))
    }

    @Test func nuvemEntreDoisMacs() async throws {
        let raiz = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let antes = Prefs.nuvem; Prefs.nuvem = true; defer { Prefs.nuvem = antes }
        let a = tempStore(), b = tempStore()
        defer { for u in [a.directory, b.directory, raiz] { try? FileManager.default.removeItem(at: u) } }
        let na = Nuvem(store: a, raiz: raiz), nb = Nuvem(store: b, raiz: raiz)
        await na.sincronizar(); #expect(na.estado == .semDrive)          // iCloud Drive desligado
        try FileManager.default.createDirectory(at: raiz, withIntermediateDirectories: true)
        a.save(title: "X", url: "https://x.com"); a.addSpace(name: "Viagem")
        await na.sincronizar(); #expect(na.estado == .salvo)
        await nb.sincronizar()                                            // Mac novo: recebe tudo, sem espaço a mais
        #expect(b.library.spaces.map(\.name) == a.library.spaces.map(\.name) && b.library.spaces.count == 2)
        b.save(title: "Y", url: "https://y.com"); await nb.sincronizar()
        try await Task.sleep(for: .milliseconds(20)); await na.sincronizar()
        #expect(Set(a.library.spaces.flatMap(\.links).map(\.title)) == ["X", "Y"])
        let macs = raiz.appendingPathComponent("Safari Sidebar/Macs")
        func datas() throws -> [Date] { try FileManager.default.contentsOfDirectory(at: macs, includingPropertiesForKeys: nil).sorted { $0.path < $1.path }.map { try FileManager.default.attributesOfItem(atPath: $0.path)[.modificationDate] as! Date } }
        await nb.sincronizar(); await na.sincronizar()
        let d = try datas(); for _ in 0..<4 { await na.sincronizar(); await nb.sincronizar() }
        #expect(try datas() == d && d.count == 2)                         // parado, ninguém fica regravando
        #expect(Store.backups(em: na.pastaDeBackups).count == 1)
        // O app abriu de novo e alguém apagou o arquivo deste Mac no Finder.
        let na2 = Nuvem(store: Store(directory: a.directory), raiz: raiz)
        a.saveNow(); for u in try FileManager.default.contentsOfDirectory(at: macs, includingPropertiesForKeys: nil) { try FileManager.default.removeItem(at: u) }
        await na2.sincronizar(); #expect(try datas().count == 1)
    }
}
