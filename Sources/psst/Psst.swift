import AppKit
import ClipboardCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let history = ClipboardHistory(file: FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask
    )[0].appendingPathComponent("psst/history.sqlite"))
    private var settingsWindow: NSWindow?
    private let policyKey = "historyPolicy"
    private var removalRevision = 0
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private lazy var panel = HistoryPanel()
    private var notice: PasteNotice?
    private lazy var shortcuts = Shortcuts()
    private lazy var stackPanel = StackPanel()
    private var stack = PasteStack()
    private var manualOnly = false
    private var timer: Timer?
    private var schedule = CaptureSchedule()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let data = UserDefaults.standard.data(forKey: policyKey),
           let settings = try? JSONDecoder().decode(HistoryPolicy.self, from: data) {
            history.configure(settings)
        }
        history.onRemove = { [weak self] removed in
            guard let self else { return }
            self.removalRevision += 1
            self.stack.purge(removed)
            self.panel.purge(removed)
            self.status.menu?.cancelTracking()
            self.status.menu?.removeAllItems()
            self.refreshStack()
        }
        panel.history = history
        panel.onEdit = { [weak self] original in
            self?.stack.purge([original])
            self?.refreshStack()
        }
        panel.onDelete = { [weak self] id in self?.history.delete(id) }
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        status.menu = menu
        shortcuts.register(.history) { [weak self] in self?.togglePanel() }
        shortcuts.register(.stack) { [weak self] in self?.toggleStack() }
        panel.onDismiss = { [weak self] in self?.refreshStack() }
        updateIcon()
        scheduleCapture()
    }

    private func scheduleCapture() {
        let interval = schedule.interval(at: ProcessInfo.processInfo.systemUptime, collecting: stack.collecting)
        guard timer?.timeInterval != interval else { return }
        timer?.invalidate()
        let timer = Timer(fire: Date(timeIntervalSinceNow: interval), interval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.capture() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func capture() {
        // Resolve both source fields from one snapshot only when the clipboard changes.
        lazy var front = NSWorkspace.shared.frontmostApplication
        if let value = history.poll(source: front?.localizedName, bundleID: front?.bundleIdentifier) {
            schedule.didCapture(at: ProcessInfo.processInfo.systemUptime)
            if stack.collecting {
                stack.collect(value)
                refreshStack()
                return
            }
        }
        scheduleCapture()
    }

    @objc private func toggleStack() {
        guard !panel.isEditing else { NSSound.beep(); return }
        if stack.active {
            cancelStack()
            return
        }
        capture() // Prune expired selections and exclude copies made before collection started.
        guard let items = panel.isVisible ? panel.stackContents : [] else { NSSound.beep(); return }
        guard !items.isEmpty || !history.isPaused else {
            notice = PasteNotice(message: "Resume capture to collect copies", anchor: panel.frame)
            return
        }
        let separator = items.count > 1 ? panel.stackSeparator : "\n"
        if panel.isVisible { panel.dismiss() }
        notice?.orderOut(nil)
        manualOnly = false
        stack.start(contents: items, separator: separator)
        refreshStack()
    }

    private func cancelStack() {
        notice?.orderOut(nil)
        stack.cancel()
        refreshStack()
    }

    private func refreshStack() {
        scheduleCapture()
        if panel.isVisible {
            shortcuts.unregister(.paste)
            panel.stackActive = stack.active
            stackPanel.orderOut(nil)
            if stack.active { return }
        }
        let automatic = stack.next != nil && !manualOnly && DirectPaste.allowed
        if automatic {
            shortcuts.register(.paste) { [weak self] in self?.advanceStack() }
        } else {
            shortcuts.unregister(.paste)
        }
        stackPanel.update(stack, automatic: shortcuts.registered(.paste)) { [weak self] action in
            guard let self else { return }
            switch action {
            case .deliver(let delivery): self.advanceStack(delivery)
            case .move(let id, let gap):
                self.stack.move(id, toGap: gap)
                self.refreshStack()
            case .skip:
                self.stack.skip()
                self.refreshStack()
            case .undo: self.undoStack()
            case .cancel: self.cancelStack()
            }
        }
    }

    @objc private func undoStack() {
        stack.undo()
        refreshStack()
    }

    private func advanceStack(_ delivery: PasteStack.Delivery = .next) {
        guard !panel.isVisible else { NSSound.beep(); return }
        capture() // Include a final copy made between polls.
        let automatic = shortcuts.registered(.paste)
        let target = NSWorkspace.shared.frontmostApplication
        let pid = target?.processIdentifier
        let clipboard = history
        var copied = false
        let delivered = stack.advance(delivery) { text in
            guard let pending = clipboard.preparePaste(text, target: pid) else { return false }
            let permitted = automatic && target != NSRunningApplication.current && DirectPaste.allowed
            let frontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier
            switch pending.finish(frontmost: frontmost, allowed: permitted, send: DirectPaste.send) {
            case .sent: return true
            case .clipboardChanged: return false
            case .copied: copied = true; return true
            }
        }
        if copied {
            notice?.orderOut(nil)
            manualOnly = true
            notice = PasteNotice(message: "Copied · Press ⌘V to paste", anchor: stackPanel.frame.offsetBy(dx: 0, dy: -74))
        }
        if !delivered {
            NSSound.beep()
            notice?.orderOut(nil)
            notice = PasteNotice(message: "Couldn’t paste · Item kept in stack",
                                 anchor: stackPanel.frame.offsetBy(dx: 0, dy: -74))
        }
        refreshStack()
    }

    @objc private func togglePanel() {
        if panel.isVisible {
            panel.dismiss()
            return
        }
        capture()
        notice?.orderOut(nil)
        let front = NSWorkspace.shared.frontmostApplication
        let target = front == NSRunningApplication.current ? nil : front
        panel.show(history.clips, paused: history.isPaused,
                   canPaste: target != nil && DirectPaste.allowed,
                   startStack: { [weak self] in self?.toggleStack() }) { [weak self] text in
            guard let self, let pending = self.history.preparePaste(text, target: target?.processIdentifier)
            else { return false }
            if self.stack.active && !DirectPaste.allowed { self.manualOnly = true }
            let revision = self.removalRevision
            let anchor = self.panel.frame
            // Allow AppKit to return keyboard focus before sending the shortcut.
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(75)) { [weak self] in
                guard let self, !self.panel.isVisible, self.removalRevision == revision else { return }
                let allowed = DirectPaste.allowed && target?.isTerminated == false && NSApp.keyWindow == nil
                let frontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier
                switch pending.finish(frontmost: frontmost, allowed: allowed, send: DirectPaste.send) {
                case .sent: break
                case .copied:
                    if self.stack.active {
                        self.manualOnly = true
                        self.refreshStack()
                    }
                    self.notice = PasteNotice(message: "Copied · Press ⌘V to paste", anchor: anchor)
                case .clipboardChanged:
                    self.notice = PasteNotice(message: "Clipboard changed · Paste cancelled", anchor: anchor)
                }
            }
            return true
        }
        refreshStack()
    }

    private func updateIcon() {
        let name = history.isPaused ? "pause.circle" : "clipboard"
        status.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: "psst")
        status.button?.toolTip = history.isPaused ? "psst — Capture paused" : "psst"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        capture()
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector? = nil, key: String = "") -> NSMenuItem {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = self
            item.isEnabled = action != nil
            return item
        }

        _ = add(!shortcuts.registered(.history) ? "Open History" : "Open History     ⇧⌘V", #selector(togglePanel))
        if !shortcuts.registered(.history) { _ = add("⇧⌘V unavailable") }
        let stackTitle = stack.active ? "Cancel Paste Stack" : "Collect Paste Stack"
        add(stackTitle + (shortcuts.registered(.stack) ? "     ⇧⌘C" : ""), #selector(toggleStack))
            .isEnabled = stack.active || !history.isPaused
        if stack.canUndo {
            _ = add("Undo Last Stack Change", #selector(undoStack))
        }
        if !DirectPaste.allowed {
            _ = add("Open Accessibility Settings for Direct Paste…", #selector(openAccessibility))
        }
        _ = add("Privacy & Retention…", #selector(openSettings), key: ",")
        if history.storageFailed { _ = add("Storage error · Check Privacy & Retention") }
        _ = add(history.isPaused ? "Resume Capture" : "Pause Capture", #selector(togglePause))
        menu.addItem(.separator())
        if history.clips.isEmpty {
            _ = add(history.isPaused ? "No history" : "Copy text to get started")
        } else {
            _ = add("Recent clips · Click to copy")
            for clip in history.clips.prefix(10) {
                let text = clip.details.title ?? clip.text
                let prefix = text.prefix(72)
                let line = prefix.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
                let preview = line.isEmpty ? "(Whitespace)" : line
                let item = add(preview + (prefix.endIndex == text.endIndex ? "" : "…"), #selector(copyClip(_:)))
                item.representedObject = clip.id
            }
        }
        menu.addItem(.separator())
        let hasSaved = history.clips.contains(where: \.pinned) || !history.boards.isEmpty
        add(hasSaved ? "Clear Unpinned History" : "Clear History", #selector(clear))
            .isEnabled = history.clips.contains { !$0.pinned } || stack.active || stack.canUndo || history.storageFailed
        if hasSaved {
            _ = add("Clear History Including Pins…", #selector(clearAll))
        }
        _ = add("Quit psst", #selector(quit), key: "q")
    }

    @objc private func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        if let window = settingsWindow, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let view = PrivacySettings(draft: SettingsDraft(history.policy), apply: { [weak self] settings in
            guard let self else { return }
            let required = self.history.clips.reduce(0) { bytes, clip in
                guard clip.pinned, clip.bundleID.flatMap({ settings.excludedApps[$0] }) == nil else { return bytes }
                return bytes + clip.content.byteCount
            }
            guard settings.maxBytes >= required else {
                let alert = NSAlert()
                alert.messageText = "Pinned clips exceed this size limit"
                alert.informativeText = "Choose a higher limit or remove pins before applying."
                alert.runModal()
                return
            }
            self.history.configure(settings)
            if let data = try? JSONEncoder().encode(settings) {
                UserDefaults.standard.set(data, forKey: self.policyKey)
            }
            if self.history.storageFailed {
                let alert = NSAlert()
                alert.messageText = "Could not update local history"
                alert.informativeText = "The database may still contain old clips. Check access to ~/Library/Application Support/psst and try again."
                alert.runModal()
            } else {
                self.settingsWindow?.close()
            }
        }, cancel: { [weak self] in self?.settingsWindow?.close() })
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = [.titled, .closable]
        window.title = "psst — Privacy & Retention"
        window.isReleasedWhenClosed = false
        window.center()
        settingsWindow = window
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func openAccessibility() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func copyClip(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let clip = history.clips.first(where: { $0.id == id }),
              history.copy(clip.content) else {
            NSSound.beep()
            return
        }
        if stack.active { manualOnly = true; refreshStack() }
    }

    @objc private func togglePause() {
        if stack.collecting { cancelStack() }
        history.togglePause()
        schedule = CaptureSchedule()
        scheduleCapture()
        updateIcon()
    }

    @objc private func clearAll() {
        let alert = NSAlert()
        alert.messageText = "Delete all history, favorites, pinboards and snippets?"
        alert.informativeText = "This also clears the stack and the saved database. Original files and the system clipboard are unchanged."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Delete Everything").hasDestructiveAction = true
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        panel.dismiss()
        cancelStack()
        history.clear(includingPins: true)
        status.menu?.removeAllItems()
    }

    @objc private func clear() {
        panel.dismiss()
        cancelStack()
        history.clear()
        status.menu?.removeAllItems()
    }

    @objc private func quit() { NSApp.terminate(nil) }
}

@main
enum Psst {
    @MainActor static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.setActivationPolicy(.accessory)
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}
