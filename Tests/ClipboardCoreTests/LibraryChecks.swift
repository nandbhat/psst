import ClipboardCore
import Foundation

extension HistoryChecks {
    static func testLibrary() throws {
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent(".build").appendingPathComponent(UUID().uuidString)
        let file = root.appendingPathComponent("history.sqlite")
        defer { try? FileManager.default.removeItem(at: root) }
        var date = Date(timeIntervalSince1970: 1000)
        let board = MemoryClipboard()
        var policy = HistoryPolicy()
        policy.maxItems = 1
        policy.lifetime = 15
        func reopen() -> ClipboardHistory {
            let h = ClipboardHistory(board: board, file: file, keyProvider: testKey, now: { date })
            h.configure(policy)
            precondition(!h.storageFailed)
            return h
        }
        var history = reopen()
        try history.setBoard(name: "  Release notes ")
        try history.setBoard(name: "Empty")
        do {
            try history.setBoard(name: "empty")
            preconditionFailure("Duplicate pinboard")
        } catch LibraryError.boardName {}
        board.text = "secret"
        history.poll(bundleID: "notes")
        let id = history.clips[0].id
        try history.organize(id, title: "Project code", favorite: true, toggleBoard: "Release notes")
        try history.setBoard("Release notes", name: "Team's notes")
        precondition(history.clips[0].details.boards == ["Team's notes"])
        precondition(HistorySearch(history.clips, query: "project", scope: .favorites).results == [0])
        precondition(history.clips[0].content == ClipContent("secret"))
        date.addTimeInterval(1)
        board.text = "ordinary"
        history.poll()
        date.addTimeInterval(1)
        let snippet = try history.saveSnippet(title: "Greeting", text: "Hi", board: "Team's notes")
        precondition(history.clips.count == 3 && board.text == "ordinary")
        try history.organize(snippet, favorite: true)
        try history.saveSnippet(id: snippet, title: "Welcome", text: "Hello\nthere")
        precondition(history.clips.first?.id == snippet && history.clips[0].details.favorite)
        precondition(HistorySearch(history.clips, query: "welcome", scope: .snippets).results == [0])
        precondition(!FileManager.default.fileExists(atPath: file.path))
        precondition(reopen().boards.isEmpty && reopen().clips.isEmpty)
        policy.persistent = true
        history.configure(policy)
        history = reopen()
        precondition(history.boards == ["Empty", "Team's notes"])
        precondition(history.items == ["Hello\nthere", "ordinary", "secret"])
        precondition(HistorySearch(history.clips, scope: .board("Team's notes")).results == [0, 2])
        try history.organize(id, title: "Updated label")
        history = reopen()
        precondition(history.clips.last?.details.title == "Updated label")
        date.addTimeInterval(20)
        history.expire()
        precondition(history.items == ["Hello\nthere", "secret"])
        board.text = "ordinary again"
        history.poll()
        history.clear()
        history = reopen()
        precondition(history.items == ["Hello\nthere", "secret"] && history.boards.count == 2)
        history.deleteBoard("Team's notes")
        history = reopen()
        precondition(history.clips.allSatisfy { $0.details.boards.isEmpty } && history.clips.count == 2)
        policy.excludedApps["notes"] = "Notes"
        history.configure(policy)
        history = reopen()
        precondition(history.items == ["Hello\nthere"])
        policy.maxBytes = history.pinnedBytes
        history.configure(policy)
        board.text = "x"
        precondition(history.poll() == nil)
        do {
            try history.saveSnippet(id: snippet, title: "Title", text: "Too long for this limit")
            preconditionFailure("Over-budget edit")
        } catch LibraryError.full {}
        precondition(history.items == ["Hello\nthere"])
        history.clear(includingPins: true)
        precondition(!FileManager.default.fileExists(atPath: file.path))
        history = reopen()
        precondition(history.clips.isEmpty && history.boards.isEmpty)

        board.text = "recopy"
        history.poll()
        let pinned = history.clips[0].id
        try history.organize(pinned, title: "Label", favorite: true)
        board.text = "recopy"
        history.poll()
        precondition(history.clips.count == 1 && history.clips[0].pinned)
        date.addTimeInterval(16)
        try history.organize(pinned, favorite: false)
        precondition(history.clips.isEmpty && reopen().clips.isEmpty)
    }
}
