import ClipboardCore
import Foundation

extension HistoryChecks {
    static func benchmark() {
        let board = MemoryClipboard()
        let history = ClipboardHistory(board: board)
        let body = String(repeating: "Northwind Studio customer record ", count: 30)
        for i in 0..<100 {
            board.text = "\(i) " + body + (i.isMultiple(of: 10) ? "Café" : "")
            history.poll()
        }
        let clips = history.clips
        precondition(clips.count == 100)
        var selection = OrderedSelection()
        for index in [2, 0, 1] { selection.toggle(clips[index].id) }
        let expected = [2, 0, 1].map { clips[$0].text }
        func measure(_ label: String, run: () -> Bool) {
            precondition(run())
            var times = [Double]()
            for _ in 0..<100 {
                let start = DispatchTime.now().uptimeNanoseconds
                let valid = run()
                times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
                precondition(valid)
            }
            times.sort()
            print(label, String(format: "median %.3f ms, p95 %.3f ms", (times[49] + times[50]) / 2, times[94]))
        }
        measure("Search 100 text clips") {
            HistorySearch(clips, query: "cafe").results.count == 10
        }
        measure("Resolve three ordered clips") {
            selection.orderedTexts(in: clips) == expected
        }
        var sequence = 0
        measure("Capture into full in-memory history") {
            sequence += 1
            board.text = "New \(sequence) " + body
            return history.poll() != nil && history.clips.count == 100
        }
    }
}
