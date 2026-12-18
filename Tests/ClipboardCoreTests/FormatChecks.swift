import AppKit
import ClipboardCore

extension HistoryChecks {
    static func testFormats() throws {
        let rtf = Data(#"{\rtf1\ansi\b Hello}"#.utf8)
        let html = Data(#"<strong>Hello</strong><img src="https://example.invalid/image">"#.utf8)
        let url = "https://example.org/docs?q=swift#hello"
        let rich = ClipContent("Hello", rtf: rtf, html: html, url: url)
        let plain = ClipContent("Hello")
        let item = rich.pasteboardItem()!
        precondition(Set(item.types) == [.string, .rtf, .html, .URL])
        precondition(ClipContent.read(from: item, limit: 4096) == rich)
        precondition(rich.plain.pasteboardItem()?.types == [.string])
        precondition(ClipContent.capture(text: "Hello", rtf: rtf, html: html, url: url,
                                         limit: rich.byteCount) == rich)
        precondition(ClipContent.capture(text: "Hello", rtf: rtf, html: html, url: url,
                                         limit: rich.byteCount - 1) == nil)
        precondition(ClipContent.capture(text: nil, rtf: rtf, html: nil, url: nil,
                                         limit: 4096)?.text == "Hello")
        precondition(ClipContent.capture(text: nil, rtf: nil, html: nil, url: url,
                                         limit: 4096)?.text == url)
        precondition(ClipContent.capture(text: url, rtf: nil, html: nil, url: nil,
                                         limit: 4096)?.url == url)
        for value in ["file:///tmp/test", "Read " + url, "javascript:void(0)", "https://"] {
            precondition(ClipContent.capture(text: value, rtf: nil, html: nil, url: nil,
                                             limit: 4096)?.url == nil)
        }

        let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent(".build").appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("history.sqlite")
        let board = MemoryClipboard()
        let history = ClipboardHistory(board: board, file: file, keyProvider: testKey)
        var policy = HistoryPolicy()
        policy.persistent = true
        policy.excludedApps["hidden"] = "Hidden"
        history.configure(policy)
        board.content = rich
        precondition(history.poll(bundleID: "hidden") == nil && board.readCount == 0)
        board.content = rich
        history.poll(source: "Notes")
        board.content = plain
        history.poll()
        board.content = rich
        history.poll(source: "Notes")
        precondition(history.clips.map(\.content) == [rich, plain])
        let restored = ClipboardHistory(board: board, file: file, keyProvider: testKey)
        restored.configure(policy)
        let clips = restored.clips
        precondition(clips.map(\.content) == [rich, plain])
        precondition(HistorySearch(clips, query: "example.org").results == [0])
        precondition(HistorySearch(clips, query: "example.invalid").results.isEmpty)

        var order = OrderedSelection()
        order.toggle(clips[0].id)
        let cursor = clips[1].id
        precondition(order.output(in: clips, cursor: cursor) == rich)
        precondition(order.output(in: clips, cursor: cursor, plain: true) == plain)
        precondition(restored.preparePaste(rich, target: nil) != nil && board.content == rich)
        precondition(restored.preparePaste(rich.plain, target: nil) != nil && board.content == plain)
        precondition(restored.poll() == nil && restored.clips.count == 2)
        order.toggle(cursor)
        precondition(order.output(in: clips, cursor: cursor, separator: "/") == ClipContent("Hello/Hello"))
        var stack = PasteStack()
        stack.start(contents: order.orderedContent(in: clips)!)
        precondition(stack.advance { $0 == rich })
        stack.undo()
        stack.purge([clips[0]])
        precondition(stack.entries.map(\.content) == [plain])
        stack.start([])
        stack.collect(rich)
        stack.collect(plain)
        precondition(stack.advance(.remaining) { $0 == ClipContent("Hello\nHello") })

        policy.maxBytes = plain.byteCount
        restored.configure(policy)
        precondition(restored.clips.map(\.content) == [plain])
        board.content = rich
        precondition(restored.poll() == nil)
        let legacy = try PropertyListSerialization.data(fromPropertyList: [
            "id": UUID().uuidString, "text": "old clip", "copiedAt": Date()
        ], format: .binary, options: 0)
        let clip = try PropertyListDecoder().decode(Clip.self, from: legacy)
        precondition(clip.content == ClipContent("old clip"))
    }

    static func testFormatPasteboard() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let rich = ClipContent("Hello", rtf: Data(#"{\rtf1 Hello}"#.utf8),
                               html: Data("<b>Hello</b>".utf8), url: "https://example.org")
        precondition(board.writeContent(rich))
        precondition(board.readContent(limit: 4096) == rich)
        precondition(board.writeContent(rich.plain))
        precondition(board.pasteboardItems?.first?.types == [.string])
    }
}
