import AppKit
import Combine
import SwiftUI

/// Borderless, non-activating panel: it can take key status (so typing, Esc,
/// Enter, and ⌘1–9 work) without activating Copu, so the app you were in keeps
/// focus and pasting lands right where you left off.
final class SnippetPanel: NSPanel {
    var onCancel: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

final class PanelController: NSObject, NSWindowDelegate {
    var onEdit: (() -> Void)?

    private let store: SnippetStore
    private let state: PanelState
    private let panel: SnippetPanel
    private var keyMonitor: Any?
    private var queryCancellable: AnyCancellable?
    private var closing = false
    private var anchorTopY: CGFloat = 0

    init(store: SnippetStore) {
        self.store = store
        self.state = PanelState(store: store)
        panel = SnippetPanel(
            contentRect: NSRect(x: 0, y: 0, width: PanelLayout.width, height: 200),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        super.init()

        panel.delegate = self
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .utilityWindow
        panel.isMovableByWindowBackground = false

        let effect = NSVisualEffectView()
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 14
        effect.layer?.cornerCurve = .continuous
        effect.layer?.masksToBounds = true

        let view = PanelView(
            store: store,
            state: state,
            onCopy: { [weak self] snippet in self?.copy(snippet) },
            onEdit: { [weak self] in
                self?.hide()
                self?.onEdit?()
            }
        )
        let hosting = NSHostingView(rootView: view)
        hosting.translatesAutoresizingMaskIntoConstraints = false
        effect.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: effect.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: effect.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: effect.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: effect.bottomAnchor),
        ])
        panel.contentView = effect
        panel.onCancel = { [weak self] in self?.hide() }

        // The panel shrinks/grows as the query filters, keeping its top edge
        // anchored where it opened.
        queryCancellable = state.$query
            .removeDuplicates()
            .sink { [weak self] q in self?.resize(forQuery: q) }
    }

    var isVisible: Bool { panel.isVisible }

    func toggle() {
        if isVisible { hide() } else { show() }
    }

    func show() {
        state.prepareForShow()
        let height = PanelLayout.height(storeEmpty: store.snippets.isEmpty, resultCount: state.results.count)
        let size = NSSize(width: PanelLayout.width, height: height)
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main

        // Drop the panel just below the cursor, flipping above if there's no room.
        var origin = NSPoint(x: mouse.x - 24, y: mouse.y - size.height - 10)
        if let vf = screen?.visibleFrame {
            if origin.y < vf.minY + 8 { origin.y = mouse.y + 10 }
            origin.x = max(vf.minX + 8, min(origin.x, vf.maxX - size.width - 8))
            origin.y = max(vf.minY + 8, min(origin.y, vf.maxY - size.height - 8))
        }
        let frame = NSRect(origin: origin, size: size)
        anchorTopY = frame.maxY
        panel.setFrame(frame, display: true)
        panel.makeKeyAndOrderFront(nil)
        installKeyMonitor()
    }

    func hide() {
        guard panel.isVisible, !closing else { return }
        closing = true
        removeKeyMonitor()
        panel.orderOut(nil)
        closing = false
    }

    private func resize(forQuery query: String) {
        guard panel.isVisible else { return }
        let count = state.results(for: query).count
        let height = PanelLayout.height(storeEmpty: store.snippets.isEmpty, resultCount: count)
        var frame = panel.frame
        guard abs(frame.height - height) > 0.5 else { return }
        frame.origin.y = anchorTopY - height
        frame.size.height = height
        panel.setFrame(frame, display: true)
    }

    // MARK: NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) { hide() }

    // MARK: Copying

    private func copy(_ snippet: Snippet) {
        state.copiedID = snippet.id
        writePasteboard(snippet.text)
        let shouldPaste = Paster.autoPasteEnabled
        // Leave a beat for the "copied" checkmark, close, then paste once
        // keyboard focus is back in the target app.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.hide()
            guard shouldPaste else { return }
            if Paster.isTrusted {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { Paster.sendCommandV() }
            } else {
                Paster.requestAccessibility()
            }
        }
    }

    private func copySelected() {
        let results = state.results
        guard results.indices.contains(state.selectedIndex) else { return }
        copy(results[state.selectedIndex])
    }

    private func copyResult(at index: Int) {
        let results = state.results
        guard results.indices.contains(index) else { return }
        copy(results[index])
    }

    private func writePasteboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    // MARK: Keyboard
    // Esc clears the search (closes when empty), Enter copies the selection,
    // ↑/↓ move it, ⌘1–9 copy by visible position; everything else types into
    // the search field.

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel.isKeyWindow else { return event }
            switch event.keyCode {
            case 53:  // Escape
                if self.state.query.isEmpty {
                    self.hide()
                } else {
                    self.state.query = ""
                }
                return nil
            case 36, 76:  // Return / keypad Enter
                self.copySelected()
                return nil
            case 125:  // ↓
                self.state.moveSelection(1)
                return nil
            case 126:  // ↑
                self.state.moveSelection(-1)
                return nil
            default:
                break
            }
            if event.modifierFlags.contains(.command),
               let chars = event.charactersIgnoringModifiers {
                if let digit = Int(chars), (1...9).contains(digit) {
                    self.copyResult(at: digit - 1)
                    return nil
                }
                // Swallow ⌘Q/⌘W here — they'd hit Copu's own menu, and quitting
                // Copu from a popup keystroke would be surprising.
                if ["q", "w"].contains(chars.lowercased()) { return nil }
            }
            return event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }
}
