import CryptoKit
import AppKit
import ClipboardCore

@MainActor
final class MemoryClipboard: TextClipboard {
    var changeCount = 0
    var writable = true
    var content: ClipContent? { didSet { changeCount += 1 } }
    var text: String? {
        get { content?.text }
        set { content = newValue.map { ClipContent($0) } }
    }
    var readCount = 0
    func readContent(limit: Int) -> ClipContent? { readCount += 1; return content }
    func writeContent(_ value: ClipContent) -> Bool {
        guard writable else { return false }
        content = value
        return true
    }
}

@MainActor
@main
enum HistoryChecks {
    // Synthetic databases never use the user's login keychain.
    static let testKey: (Bool) -> SymmetricKey = {
        let key = SymmetricKey(size: .bits256)
        return { _ in key }
    }()

    static func testIdlePolling() {
        let board = MemoryClipboard()
        let history = ClipboardHistory(board: board)
        var lookups = 0
        func lookup() -> String {
            lookups += 1
            return "test.notes"
        }
        for _ in 0..<100 { history.poll(source: lookup(), bundleID: lookup()) }
        history.togglePause()
        board.text = "ignored"
        history.poll(source: lookup(), bundleID: lookup())
        precondition(lookups == 0 && board.readCount == 0)
        history.togglePause()
        board.text = "visible"
        history.poll(source: lookup(), bundleID: lookup())
        precondition(lookups == 2 && history.clips.first?.bundleID == "test.notes")
    }

    static func main() throws {
        if CommandLine.arguments.contains("--benchmark") { benchmark() }
        try testEncryption()
        try testRetention()
        try testFormats()
        try testMedia()
        try testLibrary()
        testPanel()
        testIconTint()
        testSearch()
        testSelection()
        testReordering()
        testSeparators()
        testPaste()
        testStack()
        testStackControls()
        testOrderedForm()
        testHistory()
        testIdlePolling()
        testCaptureSchedule()
        if CommandLine.arguments.contains("--integration") {
            testExcludedCopies()
            testFormatPasteboard()
            testTextInsertion()
        }
        print("History checks passed")
    }

    static func testSelection() {
        let board = MemoryClipboard()
        let history = ClipboardHistory(board: board)
        for value in ["d", "c", "b", "a"] {
            board.text = value
            history.poll()
        }
        let clips = history.clips
        let ids = clips.map(\.id)
        var order = OrderedSelection()
        precondition(order.text(in: clips, cursor: ids[1]) == "b")
        order.toggle(ids[2])
        order.toggle(ids[0])
        order.toggle(ids[1])
        precondition(order.text(in: clips, cursor: ids[3]) == "c\na\nb")
        order.toggle(ids[0])
        precondition(order.position(of: ids[0]) == nil && order.position(of: ids[1]) == 2)
        order.toggle(ids[0])
        precondition(order.position(of: ids[0]) == 3)
        board.text = "b"
        history.poll()
        precondition(order.text(in: history.clips, cursor: ids[3]) == "c\nb\na")
        precondition(order.text(in: Array(clips.dropFirst()), cursor: ids[3]) == nil)

        var range = OrderedSelection()
        range.extend(to: ids[1], from: ids[3], visible: ids)
        precondition(range.ids == [ids[3], ids[2], ids[1]])
        range.extend(to: ids[0], from: ids[1], visible: ids)
        precondition(range.ids == Array(ids.reversed()))
        range = OrderedSelection()
        range.toggle(ids[1])
        range.extend(to: ids[3], from: ids[2], visible: ids)
        precondition(range.ids == [ids[1], ids[2], ids[3]])
        range.extend(to: ids[0], from: ids[2], visible: [ids[0], ids[2]])
        precondition(range.ids == [ids[1], ids[2], ids[3], ids[0]])

        var keyboard = OrderedSelection()
        keyboard.selectRange(from: ids[1], to: ids[3], visible: ids)
        precondition(keyboard.ids == [ids[1], ids[2], ids[3]])
        keyboard.selectRange(from: ids[1], to: ids[2], visible: ids)
        precondition(keyboard.ids == [ids[1], ids[2]])
        keyboard.selectRange(from: ids[1], to: ids[0], visible: ids)
        precondition(keyboard.ids == [ids[0], ids[1]])
        keyboard.selectRange(from: ids[1], to: ids[1], visible: [ids[1], ids[3]])
        precondition(keyboard.ids == [ids[1]])
        keyboard.selectRange(from: ids[0], to: ids[3], visible: [ids[1], ids[3]])
        precondition(keyboard.ids == [ids[1]])

        let text = range.text(in: clips, cursor: ids[0])
        precondition(text == "b\nc\nd\na")
        precondition(history.preparePaste(text!, target: 42) != nil)
        history.poll()
        precondition(board.text == text && history.items == ["b", "a", "c", "d"])
    }

    static func testReordering() {
        let board = MemoryClipboard()
        let history = ClipboardHistory(board: board)
        for value in ["name", "email", "company", "city"] {
            board.text = value
            history.poll()
        }
        let ids = history.clips.map(\.id)
        var selection = OrderedSelection()
        for id in ids { selection.toggle(id) }

        // Exercise every insertion gap including both sides of the dragged row.
        for source in ids.indices {
            for gap in 0...ids.count {
                var dragged = selection
                dragged.move(from: source, toGap: gap)
                let destination = gap > source ? gap - 1 : gap
                precondition(dragged.position(of: ids[source]) == destination + 1)
                precondition(dragged.ids.filter { $0 != ids[source] } == ids.filter { $0 != ids[source] })
            }
        }

        selection.move(ids[0], by: -1)
        selection.move(ids[3], by: 1)
        selection.move(from: 0, toGap: 5)
        selection.move(from: -1, toGap: 0)
        precondition(selection.ids == ids)
        selection.move(from: 0, toGap: 4)
        selection.move(ids[2], by: -1)
        selection.move(ids[3], by: 1)
        precondition(selection.ids == [ids[2], ids[1], ids[0], ids[3]])
        selection.reverse()
        selection.remove(ids[0])
        selection.remove(ids[0])
        precondition(selection.ids == [ids[3], ids[1], ids[2]])
        precondition(selection.position(of: ids[1]) == 2)
        let text = selection.text(in: history.clips, cursor: ids[0])
        precondition(text == "name\ncompany\nemail")
        precondition(history.preparePaste(text!, target: 42) != nil)
        history.poll()
        precondition(board.text == text)
        for id in selection.ids { selection.remove(id) }
        selection.reverse()
        precondition(selection.ids.isEmpty)
        precondition(history.clips.map(\.id) == ids)
    }

    static func testSeparators() {
        let board = MemoryClipboard()
        let history = ClipboardHistory(board: board)
        let values = [" A", "B\nC", "🍃 "]
        for value in values.reversed() {
            board.text = value
            history.poll()
        }
        let ids = history.clips.map(\.id)
        var selection = OrderedSelection()
        let cases: [(PasteSeparator, String)] = [
            (.newline, "\n"), (.space, " "), (.tab, "\t"), (.comma, ","),
            (.none, ""), (.custom, " → \\n ")
        ]
        precondition(cases.count == PasteSeparator.allCases.count)
        precondition(PasteSeparator.custom.value(custom: "") == "")
        for id in ids { selection.toggle(id) }
        for (option, expected) in cases {
            let separator = option.value(custom: " → \\n ")
            let preview = selection.text(in: history.clips, cursor: ids[0], separator: separator)
            precondition(preview == " A" + expected + "B\nC" + expected + "🍃 ")
            precondition(history.preparePaste(preview!, target: 42) != nil)
            history.poll()
            precondition(board.text == preview && history.items == values)
        }
        selection.reverse()
        selection.remove(ids[1])
        let revised = PasteSeparator.custom.value(custom: " / ")
        precondition(selection.text(in: history.clips, cursor: ids[1], separator: revised) == "🍃  /  A")
        selection.remove(ids[0])
        precondition(selection.text(in: history.clips, cursor: ids[1], separator: revised) == "🍃 ")
    }

    static func testPaste() {
        let board = MemoryClipboard()
        let history = ClipboardHistory(board: board)
        board.text = "first"
        history.poll(source: "Notes")
        board.text = "second"
        history.poll(source: "Mail")
        let original = history.clips
        var sent: [pid_t] = []
        func send(_ pid: pid_t) -> Bool {
            sent.append(pid)
            return true
        }
        func prepare(_ target: pid_t? = 42) -> PendingPaste {
            guard let paste = history.preparePaste("first", target: target) else {
                preconditionFailure("Clipboard write failed")
            }
            return paste
        }

        precondition(prepare().finish(frontmost: 42, allowed: false, send: send) == .copied)
        precondition(board.text == "first")
        precondition(prepare().finish(frontmost: 43, allowed: true, send: send) == .copied)
        precondition(prepare(nil).finish(frontmost: nil, allowed: true, send: send) == .copied)
        precondition(prepare().finish(frontmost: 42, allowed: true) { _ in false } == .copied)
        precondition(sent.isEmpty)
        precondition(prepare().finish(frontmost: 42, allowed: true, send: send) == .sent)
        precondition(sent == [42])
        history.poll(source: "CocoPaste")
        precondition(history.clips.map(\.id) == original.map(\.id))
        precondition(history.clips[1].source == "Notes")
        precondition(history.clips[1].copiedAt == original[1].copiedAt)

        let once = prepare()
        precondition(once.finish(frontmost: 42, allowed: true, focusMatches: { false }, send: send) == .copied)
        precondition(once.finish(frontmost: 42, allowed: true, send: send) == .alreadyFinished)
        let changed = prepare()
        precondition(changed.finish(frontmost: 42, allowed: true, focusMatches: {
            board.text = "newer copy during focus check"
            return true
        }, send: send) == .clipboardChanged)
        var pid: pid_t = 42
        let switched = prepare()
        precondition(switched.finish(frontmost: pid, allowed: true, focusMatches: {
            pid = 44
            return true
        }, send: send) == .copied)
        precondition(sent == [42])

        let stale = prepare()
        board.text = "new copy"
        precondition(stale.finish(frontmost: 42, allowed: true, send: send) == .clipboardChanged)
        precondition(sent == [42])
        history.poll()
        precondition(history.items == ["new copy", "second", "first"])
        board.writable = false
        precondition(history.preparePaste("first", target: 42) == nil)
    }

    static func testPanel() {
        precondition(PanelLayout.isCompactInspection(text: "A short clip", hasMedia: false))
        precondition(!PanelLayout.isCompactInspection(text: "A short clip", hasMedia: true))
        precondition(!PanelLayout.isCompactInspection(text: String(repeating: "x", count: 241), hasMedia: false))
        precondition(!PanelLayout.isCompactInspection(text: "1\n2\n3\n4\n5\n6", hasMedia: false))
        precondition(PanelLayout.stackHeight(count: 1) < PanelLayout.stackHeight(count: 3))
        precondition(PanelLayout.stackHeight(count: 5) == PanelLayout.stackHeight(count: 500))
        for screen in [CGRect(x: -1920, y: 64, width: 1920, height: 980),
                       CGRect(x: 0, y: -720, width: 1280, height: 720)] {
            let frame = PanelLayout.frame(in: screen)
            precondition(frame.minY == screen.minY + 12)
            precondition(frame.midX == screen.midX && screen.contains(frame))
            precondition(frame.height == 308)
            let compact = PanelLayout.frame(in: screen, inspecting: true, compactInspection: true)
            let full = PanelLayout.frame(in: screen, inspecting: true)
            precondition(compact.height == 308 && full.height == 540)
            let expanded = PanelLayout.frame(in: screen, preview: true)
            precondition(expanded.minY == frame.minY && expanded.height == 432)
            precondition(screen.contains(expanded))
            for x in [screen.minX, screen.maxX - 352] {
                for y in [screen.minY, screen.maxY - 324] {
                    let stack = CGRect(x: x, y: y, width: 352, height: 324)
                    let notice = PanelLayout.noticeFrame(size: CGSize(width: 380, height: 44),
                                                         stack: stack, screen: screen)
                    precondition(screen.contains(notice) && !notice.intersects(stack))
                    precondition(y == screen.minY ? notice.minY > stack.maxY : notice.maxY < stack.minY)
                }
            }
        }
        precondition(PanelLayout.next(0, by: 1, count: 0) == 0)
        precondition(PanelLayout.next(0, by: -1, count: 3) == 0)
        precondition(PanelLayout.next(0, by: 1, count: 3) == 1)
        precondition(PanelLayout.next(2, by: 1, count: 3) == 2)
    }

    static func testHistory() {
        let board = MemoryClipboard()
        func write(_ text: String) { board.text = text }
        write("before launch")
        let history = ClipboardHistory(board: board)
        history.poll()
        history.togglePause()
        write("paused")
        history.poll()
        write("also paused")
        history.togglePause()
        history.poll()
        write("")
        history.poll()
        precondition(history.items == [])
        for i in 0...100 {
            write(String(i))
            history.poll()
        }
        precondition(history.items == (1...100).reversed().map(String.init))
        let old = history.clips[55]
        write("45")
        history.poll(source: "Notes")
        precondition(history.clips[0].id == old.id)
        precondition(history.clips[0].source == "Notes")
        precondition(history.clips[0].copiedAt >= old.copiedAt)
        precondition(history.items.count == 100)
        precondition(history.items.prefix(2) == ["45", "100"])
        precondition(history.copy("10"))
        precondition(board.text == "10")
        precondition(history.items.first == "10")
        history.clear()
        history.poll()
        precondition(history.items.isEmpty)
        precondition(board.text == "10")
    }

    static func testExcludedCopies() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let history = ClipboardHistory(board: board)
        var issues = [ClipboardHistory.CaptureIssue]()
        history.onCaptureIssue = { issues.append($0) }
        history.togglePause()
        board.clearContents()
        board.setString("paused", forType: .string)
        history.togglePause()
        history.poll()
        for marker in ["ConcealedType", "TransientType", "AutoGeneratedType"] {
            board.clearContents()
            board.setString("ignore", forType: .string)
            board.setData(Data(), forType: .init("org.nspasteboard." + marker))
            history.poll()
        }
        board.clearContents()
        board.setString("", forType: .string)
        history.poll()
        precondition(history.items.isEmpty)
        board.clearContents()
        board.setString("  hello\n🌏", forType: .string)
        history.poll()
        precondition(history.items == ["  hello\n🌏"] && issues.isEmpty)
        var tiny = HistoryPolicy()
        tiny.maxBytes = 16
        history.configure(tiny)
        precondition(board.writeContent(sampleImage(.png)))
        history.poll()
        history.poll()
        precondition(issues == [.tooLarge])
        precondition(board.writeContent(ClipContent("just fits")))
        history.poll()
        try! history.organize(history.clips[0].id, favorite: true)
        precondition(board.writeContent(ClipContent("too much")))
        history.poll()
        precondition(issues == [.tooLarge, .pinsFull])
    }
}
