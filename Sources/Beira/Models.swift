import Foundation

struct Library: Codable, Equatable {
    var version = 1
    var spaces: [Space] = [Space(name: T("Pessoal"), colorHex: Space.corPadrao, symbol: "😴")]
    var activeSpaceID: UUID?
    /// Cor, ícone, aberta/fechada e o que a pessoa tirou dos favoritos que vêm do Safari.
    var pastasDoSafari: [String: Enfeite]?
}

struct Enfeite: Codable, Equatable {
    var cor: String?
    /// nil segue o ajuste geral, vazio deixa o fundo neutro, hex escolhe uma cor independente.
    var fundo: String?
    var simbolo: String?
    var aberta: Bool?
    /// Tirado dos favoritos daqui; no Safari continua como está.
    var oculto: Bool?
    /// Sem a pasta: o que tem nela aparece direto na lista em que ela estaria.
    var solta: Bool?
    /// "Suspender após" dos links desta pasta do Safari (ou dos soltos nos Favoritos).
    var suspender: Int?
}

struct Space: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    /// Vazio = sem cor: a linha e a aba atual ficam neutras, como nos Favoritos.
    var colorHex: String = Space.corPadrao
    /// De fábrica não há cor: é para onde "Voltar ao padrão" leva um espaço.
    static let corPadrao = ""
    var symbol: String = "square.stack"
    var folders: [Folder] = []
    var links: [Link] = []
    /// Abas suspensas que não estavam salvas: ficam na barra, esmaecidas, até serem reabertas.
    var parked: [Link]?
    /// Pasta de favoritos recolhida (nil = aberta).
    var favoritosFechados: Bool?
    /// Sites salvos do espaço recolhidos sob o nome dele (nil = abertos).
    var fechado: Bool?
    /// Lugar entre os espaços, igual em todos os Macs.
    var ordem: Int?
    /// Tema só deste espaço (nil = igual aos outros).
    var visual: Visual?
    /// "Suspender após" dos links soltos no espaço, em segundos (0 = nunca; nil = igual ao geral). Não passa para as pastas.
    var suspender: Int?
}

extension Space {
    /// Uma cópia com identificações novas, para importar sem se confundir com o que já existe.
    var renovado: Space {
        var s = self, novas: [UUID: UUID] = [:]
        s.id = UUID(); s.ordem = nil
        for f in s.folders { novas[f.id] = UUID() }
        for i in s.folders.indices { s.folders[i].id = novas[s.folders[i].id]!; s.folders[i].parentID = s.folders[i].parentID.flatMap { novas[$0] } }
        for i in s.links.indices { s.links[i].id = UUID(); s.links[i].folderID = s.links[i].folderID.flatMap { novas[$0] } }
        if var abas = s.parked {
            for i in abas.indices { abas[i].id = UUID() }
            s.parked = abas
        }
        return s
    }
}

struct Folder: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var parentID: UUID?
    var order: Int = 0
    var collapsed = false
    var colorHex: String?
    /// Mesmo formato de Enfeite.fundo. Bibliotecas antigas herdam o ajuste geral.
    var backgroundHex: String?
    var symbol: String?
    /// "Suspender após" dos links desta pasta (0 = nunca; nil = igual ao geral). Não passa para as subpastas.
    var suspender: Int?
}

struct Link: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var url: String
    var folderID: UUID?
    var pinned = false
    var order: Int = 0
    var createdAt = Date()
    var lastOpenedAt: Date?
    var deletedAt: Date?
    /// Posição de rolagem guardada na suspensão, restaurada ao reabrir.
    var scrollY: Int?
    /// Segundo em que o vídeo ou a música estava na suspensão.
    var midia: Int?

    var host: String { URL(string: url)?.host?.replacingOccurrences(of: "www.", with: "") ?? url }
    var isTrashed: Bool { deletedAt != nil }
}

/// Uma aba aberta num navegador, lida por AppleScript.
struct LiveTab: Identifiable, Hashable {
    var id: String { "\(browser.rawValue)-\(window)-\(index)" }
    let browser: Browser
    let window: Int
    let index: Int
    let title: String
    let url: String
    let active: Bool
    var janelaID: Int? = nil
    var abaID: Int? = nil

    func mesmaPosicao(_ outra: LiveTab) -> Bool {
        id == outra.id && url == outra.url && (janelaID == nil || janelaID == outra.janelaID)
            && (abaID == nil || abaID == outra.abaID)
    }
}

import SwiftUI
/// O SDK atual expõe `@State` como macro, cujo plugin só vem com o Xcode completo.
/// Este alias aponta direto para o property wrapper, permitindo compilar só com as Command Line Tools.
typealias Local<Value> = SwiftUI.State<Value>
