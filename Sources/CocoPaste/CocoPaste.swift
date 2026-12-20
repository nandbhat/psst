import AppKit
import ClipboardCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    // Keep the original location so existing libraries open in place.
    private static let database = FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask
    )[0].appendingPathComponent("psst/history.sqlite")
    private let history = ClipboardHistory(file: AppDelegate.database)
    private var needsSetup = false
    private var lastIssue: (ClipboardHistory.CaptureIssue, TimeInterval)?
    private var captureNotice: PasteNotice?
    private var settingsWindow: NSWindow?
    private var welcomeWindow: NSWindow?
    private let welcomeKey = "hasSeenWelcome"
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
    private var historyChord: Shortcuts.Chord { UserDefaults.standard.bool(forKey: "alternateHistoryShortcut") ? .historyAlternate : .history }
    @objc private func toggleHistoryShortcut() {
        let useAlternate = historyChord == .history
        shortcuts.unregister(historyChord)
        UserDefaults.standard.set(useAlternate, forKey: "alternateHistoryShortcut")
        shortcuts.register(historyChord) { [weak self] in self?.togglePanel() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let data = UserDefaults.standard.data(forKey: policyKey) {
            if let settings = try? JSONDecoder().decode(HistoryPolicy.self, from: data) {
                history.configure(settings)
            } else {
                // A damaged preference could contain exclusions. Never silently capture without them.
                history.togglePause()
                report(.saveFailed)
            }
        } else if FileManager.default.fileExists(atPath: Self.database.path) ||
                    UserDefaults.standard.bool(forKey: welcomeKey) {
            // Beta 1 enabled saving by default without writing a preference.
            var oldDefaults = HistoryPolicy()
            oldDefaults.persistent = true
            history.configure(oldDefaults)
        } else {
            needsSetup = true
            history.togglePause()
        }
        history.onCaptureIssue = { [weak self] issue in self?.report(issue) }
        if history.storageFailed { report(.saveFailed) }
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
        shortcuts.register(historyChord) { [weak self] in self?.togglePanel() }
        shortcuts.register(.stack) { [weak self] in self?.toggleStack() }
        panel.onDismiss = { [weak self] in self?.refreshStack() }
        updateIcon()
        scheduleCapture()
        if !UserDefaults.standard.bool(forKey: welcomeKey) { showWelcome() }
    }

    private func report(_ issue: ClipboardHistory.CaptureIssue) {
        let now = ProcessInfo.processInfo.systemUptime
        if let (previous, time) = lastIssue, previous == issue, now - time < 10 { return }
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
                ?? NSScreen.main else { return }
        lastIssue = (issue, now)
        let message: String
        switch issue {
        case .tooLarge: message = "Skipped copy · Over the \(history.policy.maxBytes / 1_048_576) MiB history limit"
        case .pinsFull: message = "Skipped copy · Unpin items or increase the history limit"
        case .unsupported: message = "Skipped copy · Unsupported clipboard format"
        case .saveFailed: message = "Storage error · Check History & Privacy"
        }
        captureNotice?.orderOut(nil)
        captureNotice = PasteNotice(message: message, anchor: screen.visibleFrame)
    }

    private func scheduleCapture() {
        guard !needsSetup else { return }
        let interval = history.isPaused ? 1.0 : schedule.interval(at: ProcessInfo.processInfo.systemUptime, collecting: stack.collecting)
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
        guard !needsSetup else { showWelcome(); return }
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
        let focus = automatic && target != NSRunningApplication.current && DirectPaste.allowed ? pid.flatMap { PasteFocus(pid: $0) } : nil
        let clipboard = history
        var copied = false
        let delivered = stack.advance(delivery) { text in
            guard let pending = clipboard.preparePaste(text, target: pid) else { return false }
            let permitted = automatic && target != NSRunningApplication.current && DirectPaste.allowed
            switch pending.finish(frontmost: NSWorkspace.shared.frontmostApplication?.processIdentifier,
                                  allowed: permitted, focusMatches: { focus?.matches() ?? true }, send: DirectPaste.send) {
            case .sent: return true
            case .clipboardChanged, .alreadyFinished: return false
            case .copied: copied = true; return true
            }
        }
        notice?.orderOut(nil)
        if copied {
            manualOnly = true
            notice = PasteNotice(message: "Copied · Press ⌘V to paste", anchor: stackPanel.frame, besideStack: true)
        } else if !delivered {
            NSSound.beep()
            notice = PasteNotice(message: "Couldn’t paste · Item kept in stack",
                                 anchor: stackPanel.frame, besideStack: true)
        }
        refreshStack()
    }

    @objc private func togglePanel() {
        guard !needsSetup else { showWelcome(); return }
        if panel.isVisible {
            panel.dismiss()
            return
        }
        capture()
        notice?.orderOut(nil)
        let front = NSWorkspace.shared.frontmostApplication
        let target = front == NSRunningApplication.current ? nil : front
        let canPaste = target != nil && DirectPaste.allowed
        let focus = canPaste ? target.flatMap { PasteFocus(pid: $0.processIdentifier) } : nil
        panel.show(history.clips, paused: history.isPaused,
                   canPaste: canPaste,
                   startStack: { [weak self] in self?.toggleStack() }) { [weak self] text in
            guard let self, let pending = self.history.preparePaste(text, target: target?.processIdentifier)
            else { return false }
            if self.stack.active && (!canPaste || !DirectPaste.allowed) { self.manualOnly = true }
            let revision = self.removalRevision
            let anchor = self.panel.frame
            // Allow AppKit to return keyboard focus before sending the shortcut.
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(75)) { [weak self] in
                guard let self, !self.panel.isVisible else { return }
                let allowed = canPaste && DirectPaste.allowed && target?.isTerminated == false &&
                    NSApp.keyWindow == nil && self.removalRevision == revision
                switch pending.finish(frontmost: NSWorkspace.shared.frontmostApplication?.processIdentifier,
                                      allowed: allowed, focusMatches: { focus?.matches() ?? true }, send: DirectPaste.send) {
                case .sent, .alreadyFinished: break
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
        let image = history.isPaused
            ? NSImage(systemSymbolName: "pause.circle", accessibilityDescription: "CocoPaste")
            : Bundle.main.url(forResource: "CocoPaste-menu", withExtension: "png").flatMap { NSImage(contentsOf: $0) }
        image?.size = NSSize(width: 18, height: 18)
        image?.isTemplate = true
        status.button?.image = image ?? NSImage(systemSymbolName: "clipboard", accessibilityDescription: "CocoPaste")
        status.button?.toolTip = history.isPaused ? "CocoPaste — Capture paused" : "CocoPaste"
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

        if needsSetup {
            _ = add("Set Up CocoPaste…", #selector(showWelcome))
            _ = add("Quit CocoPaste", #selector(quit), key: "q")
            return
        }
        _ = add(!shortcuts.registered(historyChord) ? "Open History" : (historyChord == .historyAlternate ? "Open History (Option-Shift-Command-V)" : "Open History (Shift-Command-V)"), #selector(togglePanel))
        if !shortcuts.registered(historyChord) { _ = add("History shortcut unavailable") }
        let alternateShortcut = add("Use Alternate History Shortcut (Option-Shift-Command-V)", #selector(toggleHistoryShortcut))
        alternateShortcut.state = historyChord == .historyAlternate ? .on : .off
        let stackTitle = stack.active ? "Cancel Paste Stack" : "Collect Paste Stack"
        add(stackTitle + (shortcuts.registered(.stack) ? "     ⇧⌘C" : ""), #selector(toggleStack))
            .isEnabled = stack.active || !history.isPaused
        if stack.canUndo {
            _ = add("Undo Last Stack Change", #selector(undoStack))
        }
        if !DirectPaste.allowed {
            _ = add("Open Accessibility Settings for Direct Paste…", #selector(openAccessibility))
        }
        _ = add("History & Privacy…", #selector(openSettings), key: ",")
        _ = add("Getting Started…", #selector(showWelcome))
        if history.storageFailed { _ = add("Storage error · Check History & Privacy") }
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
        _ = add("Quit CocoPaste", #selector(quit), key: "q")
    }
    @objc private func showWelcome() {
        NSApp.activate(ignoringOtherApps: true)
        if let window = welcomeWindow, window.isVisible { window.makeKeyAndOrderFront(nil); return }
        let view = WelcomeView(shortcut: historyChord == .history ? "⇧⌘V" : "⌥⇧⌘V",
                               shortcutAvailable: shortcuts.registered(historyChord), firstRun: needsSetup,
                               openSettings: { [weak self] in self?.openSettings() },
                               finish: { [weak self] in self?.finishWelcome(save: $0) })
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = [.titled, .closable]
        window.title = "Welcome to CocoPaste"
        window.isReleasedWhenClosed = false
        window.center()
        welcomeWindow = window
        window.makeKeyAndOrderFront(nil)
    }
    private func finishWelcome(save: Bool) {
        if needsSetup {
            var settings = HistoryPolicy()
            settings.persistent = save
            if save { history.configure(settings) } else { history.configure(HistoryPolicy()) }
            if history.storageFailed && save {
                showStorageError()
                return
            }
            if let data = try? JSONEncoder().encode(settings) {
                UserDefaults.standard.set(data, forKey: policyKey)
            }
            needsSetup = false
            history.togglePause() // Ignore everything copied before Get Started.
            updateIcon()
            scheduleCapture()
        }
        UserDefaults.standard.set(true, forKey: welcomeKey)
        welcomeWindow?.close()
    }

    private func showStorageError() {
        let alert = NSAlert()
        alert.messageText = "Couldn’t update saved history"
        alert.informativeText = "Check Keychain access and ~/Library/Application Support/psst. Existing data may still be on disk. Retry with encrypted saving enabled."
        alert.runModal()
    }

    @objc private func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        if let window = settingsWindow, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            return
        }
        var draft = history.policy
        if history.storageFailed { draft.persistent = true }
        let view = PrivacySettings(draft: SettingsDraft(draft), apply: { [weak self] settings in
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
            if self.history.storageFailed {
                self.showStorageError()
                return
            }
            if let data = try? JSONEncoder().encode(settings) {
                UserDefaults.standard.set(data, forKey: self.policyKey)
            }
            self.settingsWindow?.close()
        }, cancel: { [weak self] in self?.settingsWindow?.close() })
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = [.titled, .closable]
        window.title = "CocoPaste — History & Privacy"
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
            if let screen = NSScreen.main {
                notice?.orderOut(nil)
                notice = PasteNotice(message: "Couldn’t copy this clip. Check the original file or try again.",
                                     anchor: screen.visibleFrame)
            }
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
enum CocoPaste {
    @MainActor static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.setActivationPolicy(.accessory)
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}
