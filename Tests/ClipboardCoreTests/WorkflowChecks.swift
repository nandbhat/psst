import AppKit
import ClipboardCore

extension HistoryChecks {
    static func testTextInsertion() {
        _ = NSApplication.shared
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let destination = NSTextView(frame: NSRect(x: 0, y: 0, width: 300, height: 100))
        let writer = ClipboardHistory(board: board)
        for value in ["Plain text", "🤫 Café 👋", "1\n2"] {
            destination.string = "Prefix  Suffix"
            destination.setSelectedRange(NSRange(location: 7, length: 0))
            let pending = writer.preparePaste(value, target: 42)!
            let result = pending.finish(frontmost: 42, allowed: true) { _ in
                destination.readSelection(from: board, type: .string)
            }
            precondition(result == .sent && destination.string == "Prefix " + value + " Suffix")
        }
    }

    // Simulate the receiver reading the clipboard immediately. No system keys or global clipboard.
    static func testOrderedForm() {
        let board = MemoryClipboard()
        let history = ClipboardHistory(board: board)
        let expected = ["Northwind Studio", "hello@example.org", "Mira Chen"]
        for value in expected {
            board.text = value
            history.poll()
        }
        let clips = history.clips
        var order = OrderedSelection()
        for query in ["Studio", "Mira", "@example"] {
            let matches = HistorySearch(clips, query: query)
            precondition(matches.results.count == 1)
            order.toggle(clips[matches.results[0]].id)
        }
        order.move(clips[1].id, by: -1)
        precondition(order.text(in: clips, cursor: clips[0].id) == expected.joined(separator: "\n"))

        let fields = expected.map { _ in NSTextField() }
        var stack = PasteStack()
        stack.start(contents: order.orderedContent(in: clips)!)
        let first = stack.entries.first?.id
        precondition(!stack.advance { value in
            let paste = history.preparePaste(value, target: 42)!
            board.text = "Another copy"
            let result = paste.finish(frontmost: 42, allowed: true) { _ in
                preconditionFailure("Clipboard replacement must cancel delivery")
            }
            precondition(result == .clipboardChanged)
            return result == .sent
        })
        precondition(stack.entries.first?.id == first && board.text == "Another copy")

        for field in fields {
            precondition(stack.advance { value in
                let paste = history.preparePaste(value, target: 42)!
                return paste.finish(frontmost: 42, allowed: true) { pid in
                    guard pid == 42, let text = board.text else { return false }
                    field.stringValue = text
                    return true
                } == .sent
            })
            precondition(history.poll() == nil)
        }
        precondition(fields.map(\.stringValue) == expected && !stack.active)
        precondition(!stack.advance { _ in preconditionFailure("Extra paste after completion") })
        precondition(history.clips.map(\.id) == clips.map(\.id))

        for (target, allowed) in [(pid_t(43), true), (pid_t(42), false)] {
            let paste = history.preparePaste("Manual", target: 42)!
            let result = paste.finish(frontmost: target, allowed: allowed) { _ in
                preconditionFailure("Unexpected delivery after focus or permission change")
            }
            precondition(result == .copied && board.text == "Manual")
        }
    }
}
