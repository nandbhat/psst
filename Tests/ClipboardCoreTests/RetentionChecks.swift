import ClipboardCore
import Foundation

extension HistoryChecks {
    static func testRetention() throws {
        let fm = FileManager.default
        let folder = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent(".build").appendingPathComponent(UUID().uuidString)
        let file = folder.appendingPathComponent("history.sqlite")
        defer { try? fm.removeItem(at: folder) }
        var clock = Date(timeIntervalSince1970: 1700000000)
        let board = MemoryClipboard()
        var policy = HistoryPolicy()
        func reopen() -> ClipboardHistory {
            let result = ClipboardHistory(board: board, file: file, keyProvider: testKey, now: { clock })
            result.configure(policy)
            precondition(!result.storageFailed)
            return result
        }

        var history = reopen()
        board.text = "private"
        history.poll(source: "Secret", bundleID: "test.secret")
        board.text = "ordinary\n🍃"
        history.poll(source: "Notes", bundleID: "test.notes")
        precondition(!fm.fileExists(atPath: file.path))
        policy.excludedApps["test.secret"] = "Secret"
        policy.persistent = true
        history.configure(policy)
        precondition(history.items == ["ordinary\n🍃"] && !history.storageFailed)
        let attrs = try fm.attributesOfItem(atPath: file.path)
        precondition((attrs[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        let id = history.clips[0].id
        history = reopen()
        precondition(history.clips.first?.id == id && history.clips.first?.bundleID == "test.notes")
        board.text = "excluded before read"
        let reads = board.readCount
        precondition(history.poll(source: "Secret", bundleID: "test.secret") == nil)
        precondition(board.readCount == reads && history.poll() == nil)
        clock.addTimeInterval(2)
        board.text = "another"
        history.poll()
        clock.addTimeInterval(1)
        board.text = "ordinary\n🍃"
        history.poll(source: "Notes", bundleID: "test.notes")
        history = reopen()
        precondition(history.items == ["ordinary\n🍃", "another"] && history.clips[0].id == id)

        var order = OrderedSelection()
        for clip in history.clips { order.toggle(clip.id) }
        var stack = PasteStack()
        stack.start(["ordinary\n🍃", "another", "ordinary\n🍃"])
        stack.skip()
        history.onRemove = { removed in
            stack.purge(removed)
            for clip in removed { order.remove(clip.id) }
        }
        history.delete(id)
        precondition(HistorySearch(history.clips, query: "ordinary").results.isEmpty)
        precondition(order.orderedTexts(in: history.clips) == ["another"])
        precondition(order.text(in: history.clips, cursor: id) == "another")
        stack.undo()
        precondition(stack.items == ["another"] && board.text == "ordinary\n🍃")
        history = reopen()
        precondition(history.items == ["another"])
        policy.excludedApps["test.notes"] = "Notes"
        board.text = "to purge"
        history.poll(source: "Notes", bundleID: "test.notes")
        clock.addTimeInterval(1)
        precondition(history.copy("to purge"))
        history.configure(policy)
        precondition(reopen().items == ["another"])

        policy.lifetime = 10
        history.configure(policy)
        clock.addTimeInterval(9)
        history.togglePause()
        history.poll()
        precondition(history.items.isEmpty && reopen().items.isEmpty)
        history.togglePause()
        board.text = "offline"
        history.poll()
        clock.addTimeInterval(10)
        history = reopen()
        precondition(history.items.isEmpty && reopen().items.isEmpty)
        policy.maxBytes = 5
        policy.maxItems = 2
        history.configure(policy)
        for value in ["a", "b", "c"] {
            board.text = value
            history.poll()
        }
        precondition(history.items == ["c", "b"])
        board.text = "🍃"
        history.poll()
        precondition(history.items == ["🍃", "c"])
        board.text = "🍃🍃"
        precondition(history.poll() == nil && reopen().items == ["🍃", "c"])
        history.clear()
        precondition(!fm.fileExists(atPath: file.path))
        board.text = "new"
        history.poll()
        precondition(reopen().items == ["new"])
        policy.persistent = false
        history.configure(policy)
        precondition(history.items == ["new"] && !fm.fileExists(atPath: file.path))
        precondition(reopen().items.isEmpty)

        let bad = ClipboardHistory(board: board, file: folder, keyProvider: testKey)
        policy.persistent = true
        bad.configure(policy)
        precondition(bad.storageFailed && !bad.policy.persistent)
        bad.clear()
        precondition(bad.storageFailed && fm.fileExists(atPath: folder.path))
    }
}
