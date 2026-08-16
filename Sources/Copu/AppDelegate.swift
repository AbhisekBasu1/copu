import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let store = SnippetStore()
    lazy var panelController = PanelController(store: store)
    lazy var editorController = EditorWindowController(store: store)
    let monitor = MultitouchMonitor.shared

    private var statusItem: NSStatusItem!
    private var trackpadStatusItem: NSMenuItem!
    private var inputMonitoringItem: NSMenuItem!
    private var autoPasteItem: NSMenuItem!
    private var accessibilityItem: NSMenuItem!
    private var loginItem: NSMenuItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: [Paster.autoPasteDefaultsKey: true])
        buildMainMenu()
        setupStatusItem()

        panelController.onEdit = { [weak self] in self?.editorController.show() }
        monitor.onTap = { [weak self] in self?.panelController.toggle() }
        monitor.start()
        monitor.installResilience()

        if let backupURL = store.recoveryBackupURL {
            showRecoveryNotice(backupURL: backupURL)
        }

        // Ask for the auto-paste permission up front rather than mid-copy.
        if Paster.autoPasteEnabled && !Paster.isTrusted {
            Paster.requestAccessibility()
        }

        // First launch: pop the panel once so the gesture's result is visible.
        if store.wasFirstRun {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
                self?.panelController.show()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.saveNow()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        editorController.show()
        return true
    }

    // MARK: Status item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let image = NSImage(systemSymbolName: "list.clipboard", accessibilityDescription: "Copu") {
            statusItem.button?.image = image
        } else {
            statusItem.button?.title = "C"
        }
        statusItem.button?.toolTip = "Copu — three-finger tap for snippets"

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self

        menu.addItem(makeItem("Show Snippet Panel", #selector(showPanel)))
        menu.addItem(makeItem("Edit Snippets…", #selector(showEditor)))
        menu.addItem(.separator())

        trackpadStatusItem = NSMenuItem(title: "Trackpad: starting…", action: nil, keyEquivalent: "")
        trackpadStatusItem.isEnabled = false
        menu.addItem(trackpadStatusItem)

        menu.addItem(makeItem("Restart Gesture Listener", #selector(restartGesture)))

        inputMonitoringItem = makeItem("Open Input Monitoring Settings…", #selector(openInputMonitoringSettings))
        inputMonitoringItem.isHidden = true
        menu.addItem(inputMonitoringItem)
        menu.addItem(.separator())

        autoPasteItem = makeItem("Auto-Paste on Copy", #selector(toggleAutoPaste))
        menu.addItem(autoPasteItem)

        accessibilityItem = makeItem("Open Accessibility Settings…", #selector(openAccessibilitySettings))
        accessibilityItem.isHidden = true
        menu.addItem(accessibilityItem)

        loginItem = makeItem("Start at Login", #selector(toggleLogin))
        menu.addItem(loginItem)
        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit Copu", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)

        statusItem.menu = menu
    }

    private func makeItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    func menuWillOpen(_ menu: NSMenu) {
        trackpadStatusItem.title = trackpadStatusText()
        inputMonitoringItem.isHidden = !(monitor.deviceCount > 0 && monitor.framesSeen == 0)
        autoPasteItem.state = Paster.autoPasteEnabled ? .on : .off
        accessibilityItem.isHidden = !(Paster.autoPasteEnabled && !Paster.isTrusted)
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    private func trackpadStatusText() -> String {
        let n = monitor.deviceCount
        if n == 0 { return "Trackpad: not detected" }
        if monitor.framesSeen == 0 { return "Trackpad: found, waiting for first touch…" }
        return "Trackpad: listening (\(n) device\(n == 1 ? "" : "s"))"
    }

    private func showRecoveryNotice(backupURL: URL) {
        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Copu recovered an unreadable snippets file"
        alert.informativeText = "Your original file was preserved as \(backupURL.lastPathComponent), and starter snippets were restored."
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Show Backup")
        if alert.runModal() == .alertSecondButtonReturn {
            NSWorkspace.shared.activateFileViewerSelecting([backupURL])
        }
    }

    // MARK: Actions

    @objc private func showPanel() { panelController.show() }

    @objc private func showEditor() { editorController.show() }

    @objc private func restartGesture() { monitor.restart() }

    @objc private func openInputMonitoringSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!
        NSWorkspace.shared.open(url)
    }

    @objc private func toggleAutoPaste() {
        let newValue = !Paster.autoPasteEnabled
        UserDefaults.standard.set(newValue, forKey: Paster.autoPasteDefaultsKey)
        if newValue && !Paster.isTrusted {
            Paster.requestAccessibility()
        }
    }

    @objc private func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            NSLog("Copu: login item toggle failed: \(error)")
        }
    }

    // MARK: Main menu (needed so ⌘C/⌘V/⌘Z work inside the snippet editor)

    private func buildMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(
            withTitle: "About Copu",
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Copu", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let fileItem = NSMenuItem()
        main.addItem(fileItem)
        let fileMenu = NSMenu(title: "File")
        fileMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileItem.submenu = fileMenu

        let editItem = NSMenuItem()
        main.addItem(editItem)
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu

        NSApp.mainMenu = main
    }
}
