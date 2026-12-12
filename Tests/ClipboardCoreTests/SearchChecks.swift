import ClipboardCore

extension HistoryChecks {
    static func testSearch() {
        let board = MemoryClipboard()
        let history = ClipboardHistory(board: board)
        let longText = String(repeating: "x", count: 600) + "Café receipt"
        for (value, app) in [(longText, "Notes"), ("Tea receipt", "Mail"),
                             ("CAFE receipt", "Mail"), ("Other", nil)] {
            board.text = value
            history.poll(source: app)
        }
        let clips = history.clips
        let results = HistorySearch(clips, query: "cafe")
        precondition(results.results == [1, 3])
        precondition(results.navigate(from: 1, by: 1) == 3)
        precondition(results.navigate(from: 3, by: 1) == 3)
        precondition(results.navigate(from: 3, by: -1) == 1)
        precondition(results.quickIndex(1) == 1 && results.quickIndex(2) == 3)
        precondition(results.quickIndex(0) == nil && results.quickIndex(3) == nil)
        precondition(HistorySearch(clips, source: .unknown).results == [0])
        precondition(HistorySearch(clips, source: .app("Mail")).results == [1, 2])
        precondition(HistorySearch(clips, query: "cafe", source: .app("Notes")).results == [3])
        precondition(results.filterSummary == nil)
        precondition(HistorySearch(clips, kind: .image).filterSummary == "Images")
        precondition(HistorySearch(clips, source: .unknown).filterSummary == "Unknown app")
        let filtered = HistorySearch(clips, query: "cafe", source: .app("Mail"), kind: .text)
        precondition(filtered.filterSummary == "Mail · Text" && filtered.results == [1])
        precondition(HistorySearch(clips, query: filtered.query).results == [1, 3])
        let empty = HistorySearch(clips, query: "tea", source: .app("Notes"))
        precondition(empty.quickIndex(1) == nil && empty.navigate(from: 0, by: 1) == nil)

        var marked = OrderedSelection()
        marked.toggle(clips[2].id)
        marked.extend(to: clips[3].id, from: clips[1].id, visible: results.results.map { clips[$0].id })
        precondition(marked.orderedTexts(in: clips) == ["Tea receipt", "CAFE receipt", longText])
        let quick = clips[results.quickIndex(2)!]
        precondition(history.preparePaste(quick.text, target: 42) != nil)
        precondition(board.text == longText && history.clips.map(\.id) == clips.map(\.id))
        precondition(HistorySearch(clips).results == [0, 1, 2, 3])

        for i in 1...12 {
            board.text = "value \(i)"
            history.poll()
        }
        let many = HistorySearch(history.clips, query: "value")
        precondition(many.quickIndex(9) == 8 && many.quickIndex(10) == nil)
        precondition(HistorySearch([]).results.isEmpty)
    }
}
