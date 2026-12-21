import AppKit
import SwiftUI

extension View {
    /// Linha que se clica e se arrasta. Um botão do SwiftUI engole o arrasto, e um `onTapGesture` perde cliques quando a
    /// barra se redesenha no meio deles; aqui quem cuida do mouse é uma vista só, que continua a mesma entre os redesenhos.
    /// Botões da linha vão num `.overlay` depois deste.
    @ViewBuilder func pegavel(_ ligado: Bool = true, item: (() -> URL)? = nil, _ acao: @escaping () -> Void) -> some View {
        if ligado {
            overlay { Pegador(item: item, acao: acao) }.accessibilityAddTraits(.isButton).accessibilityAction { acao() }
        } else { self }
    }
}

private struct Pegador: NSViewRepresentable {
    let item: (() -> URL)?
    let acao: () -> Void
    func makeNSView(context: Context) -> Vista { let v = Vista(); updateNSView(v, context: context); return v }
    func updateNSView(_ v: Vista, context: Context) { v.item = item; v.acao = acao }

    final class Vista: NSView, NSDraggingSource {
        var item: (() -> URL)?
        var acao: () -> Void = {}
        private var desde: NSPoint?

        // Só o clique normal é daqui; botão direito, rolagem e o que for solto em cima seguem para a barra.
        override func hitTest(_ p: NSPoint) -> NSView? {
            guard let e = NSApp.currentEvent, e.type == .leftMouseDown, !e.modifierFlags.contains(.control) else { return nil }
            return super.hitTest(p)
        }
        override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }
        override func isAccessibilityElement() -> Bool { false }

        override func mouseDown(with e: NSEvent) { desde = e.locationInWindow }
        override func mouseUp(with e: NSEvent) {
            guard desde != nil else { return }
            desde = nil
            if bounds.contains(convert(e.locationInWindow, from: nil)) { acao() }
        }
        override func mouseDragged(with e: NSEvent) {
            guard let d = desde, let item, hypot(e.locationInWindow.x - d.x, e.locationInWindow.y - d.y) > 4 else { return }
            desde = nil
            let i = NSDraggingItem(pasteboardWriter: item() as NSURL)
            i.setDraggingFrame(bounds, contents: retrato())
            beginDraggingSession(with: [i], event: e, source: self)
        }

        /// A própria linha, como está desenhada, acompanha o mouse.
        private func retrato() -> NSImage? {
            guard let raiz = window?.contentView else { return nil }
            let r = convert(bounds, to: raiz)
            guard let b = raiz.bitmapImageRepForCachingDisplay(in: r) else { return nil }
            raiz.cacheDisplay(in: r, to: b)
            let img = NSImage(size: bounds.size); img.addRepresentation(b)
            return img
        }

        func draggingSession(_ s: NSDraggingSession, sourceOperationMaskFor c: NSDraggingContext) -> NSDragOperation { [.copy, .link, .generic] }
        func draggingSession(_ s: NSDraggingSession, endedAt p: NSPoint, operation o: NSDragOperation) { AppState.shared.arrastoAcabou() }
    }
}
