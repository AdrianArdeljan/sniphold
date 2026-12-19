import AppKit
import ScreenCaptureKit

@main
@MainActor final class App: NSObject, NSApplicationDelegate, NSMenuDelegate, @preconcurrency NSSharingServicePickerDelegate {
    private var status: NSStatusItem!
    private var hotKey: HotKey!
    private var welcome: NSWindow?
    private var windows: [EditorWindow] = []
    private var pins: [PinnedImage] = []
    private var captureTask: Task<Void, Never>?
    private var oldApp: NSRunningApplication?
    private var modal = false
    private var sharing: NSSharingServicePicker?
    private var toast: NSPanel?
    private var inSample = false
    private let defaults = UserDefaults.standard

    static func main() {
        let app = NSApplication.shared
        let delegate = App()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMainMenu()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = .glyph("viewfinder", size: 17, bold: true)
        status.button?.image?.isTemplate = true
        status.button?.setAccessibilityLabel("SnipHold")
        hotKey = HotKey()
        hotKey.action = { [weak self] in self?.capture() }
        let choice = defaults.integer(forKey: "shortcut")
        if choice >= 0 && !hotKey.register(choice) {
            for next in Shortcut.choices.indices where hotKey.register(next) { break }
        }
        status.menu = NSMenu()
        status.menu?.delegate = self
        updateStatus()
        if !defaults.bool(forKey: "didLaunch") {
            showWelcome()
            defaults.set(true, forKey: "didLaunch")
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if windows.isEmpty && captureTask == nil && !modal { showWelcome() }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        if !windows.isEmpty && !modal { closeEditors() }
    }

    private func installMainMenu() {
        let main = NSMenu()
        let appMenu = NSMenu()
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = appMenu
        appMenu.addItem(withTitle: "About SnipHold", action: #selector(showAbout), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit SnipHold", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: "Edit")
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
        for (title, action, key) in [("Undo", "undo:", "z"), ("Redo", "redo:", "Z"), ("Cut", "cut:", "x"),
                                     ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] {
            edit.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
        }
        NSApp.mainMenu = main
    }

    private var shortcut: String? { hotKey.index.map { Shortcut.choices[$0].label } }
    private func updateStatus() {
        status.button?.toolTip = "SnipHold" + (shortcut.map { "   " + $0 } ?? "")
        status.button?.image = .glyph(captureTask == nil ? "viewfinder" : "timer", size: 17, bold: true)
        status.button?.image?.isTemplate = true
    }

    private var busy: Bool { captureTask != nil || !windows.isEmpty || modal }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.autoenablesItems = false
        @discardableResult func entry(_ label: String, _ icon: String, _ action: Selector, enabled: Bool = true) -> NSMenuItem {
            let item = menu.addItem(withTitle: label, action: action, keyEquivalent: "")
            item.target = self
            item.image = .glyph(icon)
            item.isEnabled = enabled
            return item
        }
        if busy {
            entry("Cancel Capture", "xmark", #selector(cancel), enabled: !modal)
        } else {
            entry("Capture Area" + (shortcut.map { "       " + $0 } ?? ""), "viewfinder", #selector(capture))
            entry("Capture Full Display", "display", #selector(captureFull))
            entry("Capture in 3 Seconds", "timer", #selector(captureLater))
            menu.addItem(.separator())
            entry("Open Image…", "photo", #selector(openImage))
            entry("Edit Clipboard Image", "clipboard", #selector(pasteImage))
        }
        if !pins.isEmpty { entry("Close All Pins", "pin.slash", #selector(closePins)) }
        menu.addItem(.separator())
        let shortcuts = NSMenu(title: "Capture Shortcut")
        let parent = entry("Capture Shortcut", "keyboard", #selector(noAction), enabled: !busy)
        parent.submenu = shortcuts
        for i in [-1] + Array(Shortcut.choices.indices) {
            let title = i == -1 ? "Off" : Shortcut.choices[i].label
            let item = shortcuts.addItem(withTitle: title, action: #selector(setKey(_:)), keyEquivalent: "")
            item.target = self
            item.tag = i
            item.state = (hotKey.index ?? -1) == i ? .on : .off
        }
        entry("Welcome to SnipHold", "hand.wave", #selector(showWelcome), enabled: !busy)
        entry("About SnipHold", "info.circle", #selector(showAbout), enabled: !busy)
        menu.addItem(.separator())
        entry("Quit SnipHold", "power", #selector(quit))
    }

    @objc private func noAction() {}
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func setKey(_ sender: NSMenuItem) {
        if sender.tag < 0 { hotKey.disable() }
        else if !hotKey.register(sender.tag) {
            alert("That shortcut is in use.", "Choose another shortcut in the SnipHold menu.")
            return
        }
        defaults.set(sender.tag, forKey: "shortcut")
        updateStatus()
        if welcome?.isVisible == true { showWelcome() }
    }

    static var aboutCredits: NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakStrategy = .standard
        style.paragraphSpacing = 6
        let credits = NSMutableAttributedString(string: "🍺 Buy me a beer", attributes: [
            .link: URL(string: "https://ko-fi.com/adrianardeljan")!,
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .paragraphStyle: style
        ])
        credits.append(NSAttributedString(
            string: "\nSnipHold is free and always will be.\nIf it saves you time, you can support its development.",
            attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.labelColor, .paragraphStyle: style]
        ))
        return credits
    }

    @objc private func showAbout() {
        guard !busy else { return }
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [.credits: Self.aboutCredits])
    }

    @objc private func showWelcome() {
        guard windows.isEmpty && captureTask == nil && !modal else { return }
        welcome?.close()
        let content = Welcome(shortcut: shortcut)
        content.capture = { [weak self] in self?.capture() }
        content.practice = { [weak self] in self?.practice() }
        let panel = WelcomeWindow(contentRect: content.bounds, styleMask: [.titled, .closable, .fullSizeContentView],
                             backing: .buffered, defer: false)
        panel.captureShortcut = hotKey.index.map { Shortcut.choices[$0] }
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.title = "SnipHold"
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.backgroundColor = .graphite
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.contentView = content
        panel.center()
        welcome = panel
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    @objc private func capture() { begin(full: false) }
    @objc private func captureFull() { begin(full: true) }
    @objc private func captureLater() { begin(full: false, delay: 3) }

    @objc private func cancel() {
        captureTask?.cancel()
        if !windows.isEmpty { closeEditors() }
    }

    private func begin(full: Bool, delay: Int = 0) {
        guard windows.isEmpty && !modal && captureTask == nil else { return }
        let front = NSWorkspace.shared.frontmostApplication
        oldApp = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
        welcome?.orderOut(nil)
        toast?.orderOut(nil)
        captureTask = Task { [weak self] in
            guard let self else { return }
            defer { self.captureTask = nil; self.updateStatus() }
            do {
                try await Task.sleep(for: .milliseconds(delay * 1000 + 160))
                let active = NSScreen.underPointer
                let screens = full ? [active].compactMap { $0 } : NSScreen.screens
                guard !screens.isEmpty else { throw CaptureError.screenChanged }
                let frames = try await ScreenCapture.take(screens)
                try Task.checkCancellation()
                for (screen, frame) in zip(screens, frames) {
                    guard NSScreen.screens.contains(where: { $0.displayID == frame.display && $0.frame == screen.frame })
                    else { throw CaptureError.screenChanged }
                }
                for (screen, frame) in zip(screens, frames) {
                    let canvas = CGRect(origin: .zero, size: screen.frame.size)
                    let snap = Snapshot(image: frame.image, canvas: canvas)
                    addEditor(on: screen, frame: screen.frame, snapshot: snap, initial: full ? canvas : nil)
                }
                present(on: active)
            } catch is CancellationError {
                oldApp = nil
            } catch {
                oldApp = nil
                if Task.isCancelled { return }
                if error as? CaptureError == .permission || !CGPreflightScreenCaptureAccess() {
                    permissionHelp()
                } else {
                    alert("Couldn’t capture the screen.", error.localizedDescription)
                }
            }
        }
        updateStatus()
    }

    private func permissionHelp() {
        let dialog = NSAlert()
        dialog.messageText = "Allow SnipHold to capture the screen"
        dialog.informativeText = "In System Settings → Privacy & Security → Screen & System Audio Recording, turn on SnipHold. If macOS asks, quit and reopen SnipHold. You can also try the sample without granting access."
        dialog.addButton(withTitle: "Open System Settings")
        dialog.addButton(withTitle: "Try Sample")
        dialog.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        switch dialog.runModal() {
        case .alertFirstButtonReturn:
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
        case .alertSecondButtonReturn: practice()
        default: break
        }
    }

    private func practice() {
        welcome?.orderOut(nil)
        inSample = true
        edit(Coast.image(), sample: true)
    }

    @objc private func openImage() {
        modal = true
        defer { modal = false }
        NSApp.activate(ignoringOtherApps: true)
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.png, .jpeg, .heic, .tiff, .webP]
        guard picker.runModal() == .OK, let url = picker.url else { return }
        guard let image = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            alert("Couldn’t open the image.", "Choose a PNG, JPEG, HEIC, TIFF, or WebP file.")
            return
        }
        edit(image)
    }

    @objc private func pasteImage() {
        guard let image = NSImage(pasteboard: .general)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            alert("No image on the clipboard.", "Copy an image, then choose Edit Clipboard Image.")
            return
        }
        edit(image)
    }

    private func edit(_ image: CGImage, sample: Bool = false) {
        guard let screen = NSScreen.underPointer else { return }
        welcome?.orderOut(nil)
        let visible = screen.visibleFrame
        let maxWidth = min(1120, visible.width - 40), maxHeight = min(820, visible.height - 40)
        let scale = min((maxWidth - 64) / CGFloat(image.width), (maxHeight - 128) / CGFloat(image.height), 1)
        let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        let w = min(maxWidth, max(760, ceil(size.width) + 64))
        let h = min(maxHeight, max(420, ceil(size.height) + 128))
        let frame = CGRect(x: floor(visible.midX - w/2), y: floor(visible.midY - h/2), width: w, height: h)
        let canvas = CGRect(x: (w-size.width)/2, y: (h-size.height)/2-16, width: size.width, height: size.height)
        let crop = sample ? canvas.insetBy(dx: size.width * 0.155, dy: size.height * 0.145) : canvas
        addEditor(on: screen, frame: frame, snapshot: Snapshot(image: image, canvas: canvas), initial: crop, windowed: true)
        present(on: screen)
    }

    private func addEditor(on screen: NSScreen, frame: CGRect, snapshot: Snapshot, initial: CGRect?, windowed: Bool = false) {
        let window = EditorWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.hasShadow = windowed
        window.level = windowed ? .normal : NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.acceptsMouseMovedEvents = true
        window.backgroundColor = windowed ? .clear : .graphite
        window.isOpaque = !windowed
        let safe = windowed ? CGRect(origin: .zero, size: frame.size) : screen.editorSafeArea
        let editor = Editor(size: frame.size, snapshot: snapshot, safe: safe, initial: initial)
        if windowed { editor.layer?.cornerRadius = 18; editor.layer?.masksToBounds = true }
        editor.didSelect = { [weak self, weak editor] in
            for case let other as Editor in self?.windows.compactMap(\.contentView) ?? [] where other !== editor {
                other.deselect()
            }
        }
        editor.finish = { [weak self, weak editor] action, image in
            guard let editor else { return }
            self?.output(action, image, from: editor)
        }
        window.contentView = editor
        window.setFrame(frame, display: false)
        window.makeFirstResponder(editor)
        windows.append(window)
    }

    private func present(on screen: NSScreen?) {
        NSApp.activate(ignoringOtherApps: true)
        windows.forEach { $0.orderFrontRegardless() }
        let active = windows.first { $0.screen?.displayID == screen?.displayID } ?? windows.first
        active?.makeKeyAndOrderFront(nil)
        if let view = active?.contentView { active?.makeFirstResponder(view) }
    }

    private func closeEditors() {
        sharing = nil
        for window in windows {
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()
        NSCursor.arrow.set()
        if inSample {
            inSample = false
            showWelcome()
        } else if let oldApp, NSApp.isActive {
            oldApp.activate(options: [])
        }
        oldApp = nil
    }

    private func output(_ action: Output, _ image: CGImage?, from editor: Editor) {
        guard !modal else { return }
        if action == .cancel { closeEditors(); return }
        let screen = editor.window?.screen ?? NSScreen.underPointer
        guard let image else { showToast("Couldn’t render this selection", on: screen); return }
        var done = false
        do {
            switch action {
            case .copy:
                try Export.copy(image)
                done = true
            case .png, .jpeg, .print:
                modal = true
                windows.forEach { $0.orderOut(nil) }
                defer { modal = false }
                done = action == .print ? Export.printImage(image) : try Export.save(image, jpeg: action == .jpeg)
                if !done { present(on: screen) }
            case .share:
                let picker = NSSharingServicePicker(items: [NSImage(cgImage: image, size: .zero)])
                picker.delegate = self
                sharing = picker
                let button = editor.toolbar.share!
                picker.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            case .pin:
                if let screen {
                    let pin = PinnedImage(image: image, screen: screen)
                    pins.append(pin)
                    pin.onClose = { [weak self, weak pin] in self?.pins.removeAll { $0 === pin } }
                    done = true
                }
            case .cancel: break
            }
        } catch {
            windows.forEach { $0.orderOut(nil) }
            alert("Couldn’t export the screenshot.", error.localizedDescription)
            present(on: screen)
            return
        }
        if done {
            closeEditors()
            if action == .copy { showToast("Copied to clipboard", on: screen) }
            if action == .pin { showToast("Pinned  ·  Double-click to close", on: screen) }
        }
    }

    func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        sharing = nil
        if service != nil { closeEditors() }
    }

    @objc private func closePins() { for pin in pins { pin.dismiss() } }

    private func alert(_ title: String, _ detail: String) {
        let previous = modal
        modal = true
        defer { modal = previous }
        let dialog = NSAlert()
        dialog.messageText = title
        dialog.informativeText = detail
        dialog.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        dialog.runModal()
    }

    private func showToast(_ message: String, on screen: NSScreen?) {
        guard let area = screen?.visibleFrame else { return }
        toast?.orderOut(nil)
        let label = NSTextField(labelWithString: message)
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.textColor = .seafoam
        label.sizeToFit()
        let width = label.frame.width + 36
        let frame = CGRect(x: area.midX-width/2, y: area.minY+48, width: width, height: 42)
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.backgroundColor = .clear
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView?.wantsLayer = true
        panel.contentView?.layer?.backgroundColor = NSColor.graphite.cgColor
        panel.contentView?.layer?.cornerRadius = 12
        label.setFrameOrigin(CGPoint(x: 18, y: (42 - label.frame.height)/2))
        panel.contentView?.addSubview(label)
        panel.orderFrontRegardless()
        toast = panel
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.45) { [weak panel] in panel?.orderOut(nil) }
    }
}
