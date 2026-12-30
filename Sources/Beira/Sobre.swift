import AppKit
import SwiftUI

/// Quem fez o app, o site e a doação. Os links só abrem no navegador; o app não faz nenhum pagamento.
enum Sobre {
    static let autor = "Anglerson"
    static let site = URL(string: "https://anglerson.com.br")!
    static let doacao = URL(string: "https://pixgg.com/Anglerson")!
    static var versao: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1.2" }
}

struct AbaSobre: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96).accessibilityHidden(true)
            Text(Idioma.app).font(.system(size: 24, weight: .bold))
            Text(T("Versão %1", Sobre.versao)).font(.system(size: 12.5)).foregroundStyle(.secondary)
            Text(T("Criado por %1", Sobre.autor)).font(.system(size: 13.5, weight: .medium)).padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        VStack(spacing: 0) {
            LinhaDaVersao()
            Separador()
            Linha("cup.and.saucer", T("Doe um café"), T("Sua doação ajuda a manter o projeto ativo."), direita: {
                Button { NSWorkspace.shared.open(Sobre.doacao) } label: {
                    Label(T("Doar"), systemImage: "gift.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 16).frame(height: 32)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: "#C2410C")))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).help(Sobre.doacao.absoluteString)
            })
            Separador()
            Linha("globe", T("Visite o site"), "anglerson.com.br", direita: {
                Button(T("Abrir")) { NSWorkspace.shared.open(Sobre.site) }.help(Sobre.site.absoluteString)
            })
        }
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.primary.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
    }
}
