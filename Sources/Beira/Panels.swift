import AppKit
import SwiftUI

/// Painel que recebe teclado sem ativar o app: o navegador continua em primeiro plano.
final class KeyablePanel: NSPanel {
    var onEscape: (() -> Void)?
    var onKey: ((NSEvent) -> Bool)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
    override func keyDown(with event: NSEvent) {
        if onKey?(event) == true { return }
        super.keyDown(with: event)
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if onKey?(event) == true { return true }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor
func makeGlassPanel<V: View>(size: NSSize, radius: CGFloat = 14, @ViewBuilder content: () -> V) -> KeyablePanel {
    let panel = KeyablePanel(contentRect: NSRect(origin: .zero, size: size),
                             styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                             backing: .buffered, defer: true)
    panel.isFloatingPanel = true
    panel.level = .floating
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.hidesOnDeactivate = false
    panel.isMovableByWindowBackground = false
    panel.animationBehavior = .none

    let glass = NSVisualEffectView()
    glass.material = .popover
    glass.blendingMode = .behindWindow
    glass.state = .active
    glass.wantsLayer = true
    glass.layer?.cornerRadius = radius
    glass.layer?.cornerCurve = .continuous
    glass.layer?.masksToBounds = true

    let host = NSHostingView(rootView: content())
    host.translatesAutoresizingMaskIntoConstraints = false
    glass.addSubview(host)
    NSLayoutConstraint.activate([
        host.leadingAnchor.constraint(equalTo: glass.leadingAnchor),
        host.trailingAnchor.constraint(equalTo: glass.trailingAnchor),
        host.topAnchor.constraint(equalTo: glass.topAnchor),
        host.bottomAnchor.constraint(equalTo: glass.bottomAnchor),
    ])
    panel.contentView = glass
    return panel
}

private func screenWithMouse() -> NSScreen {
    let p = NSEvent.mouseLocation
    return NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
}

// MARK: - Barra lateral

@MainActor
final class SidebarController {
    static let shared = SidebarController()
    private(set) var visible = false
    private var panel: KeyablePanel!
    private var monitors: [Any] = []
    private var hideWork: DispatchWorkItem?
    private let state = AppState.shared

    func setUp() {
        panel = makeGlassPanel(size: NSSize(width: Prefs.width, height: 600)) {
            SidebarView().environmentObject(AppState.shared).environmentObject(Store.shared)
        }
        panel.onEscape = { [weak self] in self?.hide() }
        panel.onKey = { [weak self] e in self?.handleKey(e) ?? false }
        let handler: (NSEvent) -> Void = { [weak self] _ in self?.mouseMoved() }
        if let g = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: handler) { monitors.append(g) }
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { handler($0); return $0 } as Any)
        // Deslize horizontal com dois dedos troca de espaço.
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel]) { [weak self] e in
            self?.handleScroll(e); return e
        } as Any)
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if self?.visible == true { self?.place(animated: false) } }
        }
        if Prefs.trigger == .always { show() }
    }

    private func targetFrame(on screen: NSScreen) -> NSRect {
        let vf = screen.visibleFrame.insetBy(dx: 8, dy: 8)
        let w = CGFloat(Prefs.width)
        let x = Prefs.side == .left ? vf.minX : vf.maxX - w
        return NSRect(x: x, y: vf.minY, width: w, height: vf.height)
    }

    private func place(animated: Bool) {
        panel.setFrame(targetFrame(on: panel.screen ?? screenWithMouse()), display: true, animate: false)
    }

    func toggle() { visible ? hide() : show(focus: true) }

    func show(focus: Bool = false) {
        hideWork?.cancel()
        let screen = screenWithMouse()
        let frame = targetFrame(on: screen)
        if !visible {
            visible = true
            let offset: CGFloat = Prefs.side == .left ? -16 : 16
            panel.setFrame(frame.offsetBy(dx: offset, dy: 0), display: false)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(frame, display: true)
                panel.animator().alphaValue = 1
            }
            state.startPolling()
        } else if panel.frame != frame {
            panel.setFrame(frame, display: true)
        }
        if focus { panel.makeKey() }
    }

    func hide() {
        guard visible, Prefs.trigger != .always else { return }
        visible = false
        state.stopPolling()
        state.editingID = nil
        let offset: CGFloat = Prefs.side == .left ? -16 : 16
        let end = panel.frame.offsetBy(dx: offset, dy: 0)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(end, display: true)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated { if self?.visible == false { self?.panel.orderOut(nil) } }
        })
    }

    func relayout() {
        if Prefs.trigger == .always { show() }
        if visible { place(animated: false) }
    }

    /// Gatilho de borda: encosta o mouse na borda para abrir; afasta para fechar.
    private func mouseMoved() {
        guard Prefs.trigger == .edge else { return }
        let p = NSEvent.mouseLocation
        let screen = screenWithMouse().frame
        if !visible {
            guard NSEvent.pressedMouseButtons == 0 else { return }
            let atEdge = Prefs.side == .left ? p.x <= screen.minX + 1 : p.x >= screen.maxX - 2
            if atEdge && p.y > screen.minY + 40 && p.y < screen.maxY - 40 { show() }
            return
        }
        let zone = panel.frame.insetBy(dx: -36, dy: -36)
        if NSMouseInRect(p, zone, false) || state.editingID != nil || NSApp.modalWindow != nil || hasOpenMenu {
            hideWork?.cancel(); hideWork = nil
        } else if hideWork == nil {
            let work = DispatchWorkItem { [weak self] in self?.hideWork = nil; self?.hide() }
            hideWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
        }
    }

    private var swipeX: CGFloat = 0
    private var swipeLocked = false

    private func handleScroll(_ e: NSEvent) {
        guard e.window === panel, e.hasPreciseScrollingDeltas else { return }
        if e.phase == .began { swipeX = 0; swipeLocked = false }
        if abs(e.scrollingDeltaX) > abs(e.scrollingDeltaY) * 1.5 { swipeX += e.scrollingDeltaX }
        if !swipeLocked && abs(swipeX) > 70 {
            swipeLocked = true
            state.switchSpace(by: swipeX < 0 ? 1 : -1)
        }
        if e.phase == .ended || e.phase == .cancelled { swipeX = 0 }
    }

    /// Edição inline precisa do painel como janela-chave.
    func focusForTyping() { panel.makeKey() }

    private var hasOpenMenu: Bool {
        NSApp.windows.contains { $0.isVisible && $0.className.contains("Menu") && $0 !== panel }
    }

    private func handleKey(_ e: NSEvent) -> Bool {
        let mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if mods == .command, let ch = e.charactersIgnoringModifiers, let n = Int(ch), (1...9).contains(n) {
            state.openPinned(number: n); return true
        }
        if mods == .command, e.charactersIgnoringModifiers == "k" { CommandPanelController.shared.show(); return true }
        return false
    }
}

// MARK: - Command Panel

@MainActor
final class CommandPanelController {
    static let shared = CommandPanelController()
    private var panel: KeyablePanel?
    let model = CommandModel()

    func toggle() { panel?.isVisible == true ? hide() : show() }

    func show() {
        if panel == nil {
            panel = makeGlassPanel(size: NSSize(width: 640, height: 420), radius: 16) {
                CommandView(model: CommandPanelController.shared.model).environmentObject(Store.shared)
            }
            panel?.onEscape = { [weak self] in self?.hide() }
            NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.hide() }
            }
        }
        guard let panel else { return }
        let vf = screenWithMouse().visibleFrame
        panel.setFrameOrigin(NSPoint(x: vf.midX - 320, y: vf.minY + vf.height * 0.62 - 210))
        model.reset()
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.makeKey()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.12; panel.animator().alphaValue = 1 }
        Task { await model.loadTabs() }
    }

    func hide() { panel?.orderOut(nil) }
}

// MARK: - Toast

@MainActor
final class Toast {
    static let shared = Toast()
    private var panel: NSPanel?
    private var work: DispatchWorkItem?
    private let label = NSTextField(labelWithString: "")

    func show(_ text: String) {
        if panel == nil {
            let p = makeGlassPanel(size: NSSize(width: 300, height: 44), radius: 22) { EmptyView() }
            p.ignoresMouseEvents = true
            p.level = .statusBar
            label.font = .systemFont(ofSize: 13, weight: .medium)
            label.alignment = .center
            label.translatesAutoresizingMaskIntoConstraints = false
            p.contentView?.addSubview(label)
            NSLayoutConstraint.activate([
                label.centerXAnchor.constraint(equalTo: p.contentView!.centerXAnchor),
                label.centerYAnchor.constraint(equalTo: p.contentView!.centerYAnchor),
                label.widthAnchor.constraint(lessThanOrEqualTo: p.contentView!.widthAnchor, constant: -24),
            ])
            panel = p
        }
        guard let panel else { return }
        label.stringValue = text
        let w = min(max(label.intrinsicContentSize.width + 48, 180), 420)
        let vf = screenWithMouse().visibleFrame
        panel.setFrame(NSRect(x: vf.midX - w / 2, y: vf.minY + 72, width: w, height: 44), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.15; panel.animator().alphaValue = 1 }
        work?.cancel()
        let w2 = DispatchWorkItem { [weak self] in
            guard let panel = self?.panel else { return }
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.25; panel.animator().alphaValue = 0 }, completionHandler: { panel.orderOut(nil) })
        }
        work = w2
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: w2)
    }
}
