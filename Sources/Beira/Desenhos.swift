import SwiftUI

/// Escolhas lado a lado, cada uma com um desenho de como fica.
struct Cartoes<V: Hashable, D: View>: View {
    let opcoes: [(valor: V, nome: String)]
    @Binding var escolha: V
    @ViewBuilder var desenho: (V) -> D
    var body: some View {
        HStack(spacing: 8) {
            ForEach(opcoes, id: \.valor) { o in
                Button { withAnimation(Theme.spring) { escolha = o.valor } } label: {
                    VStack(spacing: 6) {
                        desenho(o.valor).frame(width: 74, height: 54)
                        Text(o.nome).font(.system(size: 11.5, weight: .medium)).lineLimit(2).multilineTextAlignment(.center)
                    }
                    .padding(8).frame(maxWidth: 120)
                    .background(Color.primary.opacity(escolha == o.valor ? 0.09 : 0.03), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(escolha == o.valor ? Color.accentColor : .primary.opacity(0.1), lineWidth: escolha == o.valor ? 2 : 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(escolha == o.valor ? .isSelected : [])
            }
        }
    }
}

/// Uma barra em miniatura com os Favoritos de cada jeito.
struct DesenhoDosFavoritos: View {
    let como: FavoritosComo
    private func traco(_ l: CGFloat, _ forte: Bool = false) -> some View { Capsule().fill(.primary.opacity(forte ? 0.55 : 0.25)).frame(width: l, height: forte ? 5 : 4) }
    private func linha(_ l: CGFloat, recuo: CGFloat = 0, pasta: Bool = false) -> some View {
        HStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 1.5).fill(pasta ? Color.accentColor : .primary.opacity(0.3)).frame(width: 6, height: 5)
            traco(l)
        }.padding(.leading, recuo)
    }
    var body: some View {
        HStack(alignment: .top, spacing: 3) {
            VStack(alignment: .leading, spacing: 4) {
                switch como {
                case .icones:
                    ForEach(0..<2, id: \.self) { _ in HStack(spacing: 3) { ForEach(0..<3, id: \.self) { _ in RoundedRectangle(cornerRadius: 3).fill(Color.accentColor.opacity(0.75)).frame(width: 12, height: 10) } } }
                    linha(22); linha(18)
                case .lista:
                    linha(24, pasta: true); linha(18, recuo: 8); linha(20, recuo: 8); linha(22, pasta: true)
                case .lado:
                    linha(14, pasta: true); linha(18); linha(12); linha(16)
                case .espaco:
                    traco(30, true); linha(20, recuo: 6); traco(24, true); linha(18, recuo: 6)
                }
            }
            .padding(5).frame(width: como == .lado ? 40 : 56, height: 54, alignment: .topLeading)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6))
            if como == .lado {
                VStack(alignment: .leading, spacing: 4) { linha(12); linha(14); linha(10) }
                    .padding(4).frame(width: 30, height: 38, alignment: .topLeading)
                    .background(Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 5))
            }
        }
        .accessibilityHidden(true)
    }
}

struct DesenhoDoIcone: View {
    let estilo: EstiloIcone
    var body: some View {
        Group {
            switch estilo {
            case .pasta: DesenhoDePasta(cor: Color(hex: Theme.azulDasPastas), aberta: false, altura: 36, simbolo: "house")
            case .sozinho: Image(systemName: "house").font(.system(size: 30, weight: .regular)).foregroundStyle(Color(hex: Theme.azulDasPastas))
            }
        }
        .accessibilityHidden(true)
    }
}
