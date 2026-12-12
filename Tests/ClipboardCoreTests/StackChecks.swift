import ClipboardCore

extension HistoryChecks {
    static func testStack() {
        let board = MemoryClipboard()
        let history = ClipboardHistory(board: board)
        var stack = PasteStack()

        func collect(_ value: String) {
            board.text = value
            if let text = history.poll() { stack.collect(text) }
        }

        collect("before")
        stack.start([])
        precondition(stack.active && stack.collecting && stack.next == nil)
        precondition(!stack.advance { _ in preconditionFailure() })
        stack.cancel()
        precondition(!stack.active)
        stack.start([])
        collect("first")
        collect("first")
        collect("")
        collect("last")
        precondition(history.items == ["last", "first", "before"])
        precondition(stack.items == ["first", "first", "last"])

        let firstID = stack.entries[0].id
        let secondID = stack.entries[1].id
        precondition(firstID != secondID)
        board.writable = false
        precondition(!stack.advance { history.preparePaste($0, target: 10) != nil })
        precondition(stack.items.count == 3 && stack.next == "first")
        precondition(stack.entries.first?.id == firstID)
        board.writable = true
        var sent: [String] = []
        func dispatch(_ text: ClipContent) -> Bool {
            guard let pending = history.preparePaste(text, target: 10) else { return false }
            return pending.finish(frontmost: 10, allowed: true) { _ in
                sent.append(text.text)
                return true
            } == .sent
        }

        precondition(stack.advance(deliver: dispatch))
        precondition(stack.entries.first?.id == secondID && stack.next == "first")
        precondition(!stack.collecting && stack.items.count == 2 && history.poll() == nil)
        collect("during playback")
        precondition(stack.advance(deliver: dispatch))
        precondition(stack.next == "last")
        precondition(stack.advance(deliver: dispatch))
        precondition(!stack.active && !stack.advance(deliver: dispatch))
        precondition(sent == ["first", "first", "last"])

        let clips = history.clips
        var order = OrderedSelection()
        order.toggle(clips[1].id)
        order.toggle(clips[2].id)
        order.reverse()
        stack.start(order.orderedTexts(in: clips)!)
        precondition(stack.items == ["first", "last"] && !stack.collecting)
        precondition(stack.advance { text in
            history.preparePaste(text, target: nil)?.finish(frontmost: nil, allowed: false) { _ in
                preconditionFailure("Manual mode sent an event")
            } == .copied
        })
        precondition(board.text == "first" && stack.next == "last")
        stack.cancel()
        precondition(!stack.active && stack.items.isEmpty && history.items == clips.map(\.text))
    }
}

extension HistoryChecks {
    static func testStackControls() {
        var stack = PasteStack()
        stack.start(["A", "B", "A", "C"], separator: " • ")
        let ids = stack.entries.map(\.id)
        precondition(ids[0] != ids[2])
        stack.move(ids[2], toGap: 0)
        precondition(stack.entries.map(\.id) == [ids[2], ids[0], ids[1], ids[3]])
        stack.undo()
        precondition(stack.entries.map(\.id) == ids && !stack.canUndo)

        stack.move(ids[0], toGap: 4)
        precondition(stack.items == ["B", "A", "C", "A"])
        stack.move(ids[0], toGap: 5)
        precondition(!stack.advance(.remaining) { _ in false })
        precondition(!stack.advance(.row(ids[2])) { _ in false })
        precondition(stack.items == ["B", "A", "C", "A"])
        stack.undo()
        precondition(stack.entries.map(\.id) == ids)

        var output: [String] = []
        func deliver(_ text: ClipContent) -> Bool {
            output.append(text.text)
            return true
        }
        precondition(stack.advance(.row(ids[2]), deliver: deliver))
        precondition(stack.entries.map(\.id) == [ids[0], ids[1], ids[3]])
        precondition(!stack.advance(.row(ids[2]), deliver: deliver))
        stack.undo()
        precondition(stack.entries.map(\.id) == ids && output == ["A"])
        stack.skip()
        precondition(stack.items == ["B", "A", "C"])
        stack.move(ids[3], toGap: 0)
        precondition(stack.advance(.remaining, deliver: deliver))
        precondition(output == ["A", "C • B • A"] && !stack.active && stack.canUndo)
        stack.undo()
        precondition(stack.items == ["C", "B", "A"] && stack.active && !stack.canUndo)
        stack.cancel()
        stack.undo()
        precondition(!stack.active && !stack.canUndo)

        stack.start([])
        stack.collect("one")
        stack.collect("two")
        stack.skip()
        stack.collect("three")
        stack.undo()
        precondition(stack.items == ["one", "two", "three"] && stack.collecting)
        precondition(stack.advance(.remaining, deliver: deliver))
        precondition(output.last == "one\ntwo\nthree")
        stack.undo()
        precondition(!stack.collecting && stack.active)
        stack.start(["only"])
        precondition(!stack.canUndo)
        stack.skip()
        precondition(!stack.active && stack.canUndo)
        stack.undo()
        precondition(stack.next == "only")
        precondition(stack.advance(deliver: deliver))
        stack.cancel()
        stack.undo()
        precondition(!stack.active && !stack.canUndo)
    }
}
