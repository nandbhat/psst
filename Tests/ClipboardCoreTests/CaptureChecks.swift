import ClipboardCore

extension HistoryChecks {
    static func testCaptureSchedule() {
        var schedule = CaptureSchedule()
        precondition(schedule.interval(at: 0, collecting: false) == 0.4)
        precondition(schedule.interval(at: 0, collecting: true) == 0.05)
        schedule.didCapture(at: 10)
        precondition(schedule.interval(at: 11, collecting: false) == 0.05)
        schedule.didCapture(at: 11)
        precondition(schedule.interval(at: 12, collecting: false) == 0.05)
        precondition(schedule.interval(at: 12.5, collecting: false) == 0.4)
        precondition(schedule.interval(at: 13, collecting: true) == 0.05)

        // Each simulated copy replaces the previous clipboard contents. No sleeps.
        let copies = ["company", "email", "email", "name"]
        func simulate(collecting: Bool, fixedInterval: Int? = nil) -> [String] {
            var timing = CaptureSchedule()
            let board = MemoryClipboard()
            let history = ClipboardHistory(board: board)
            var stack = PasteStack()
            if collecting { stack.start([]) }
            var next = 0
            var tick = 0
            var captured: [String] = []
            while tick <= 800 {
                while next < copies.count && next * 75 + 360 <= tick {
                    board.text = copies[next]
                    next += 1
                }
                let time = Double(tick) / 1000
                if let clip = history.poll() {
                    captured.append(clip.text)
                    stack.collect(clip)
                    timing.didCapture(at: time)
                }
                let interval = timing.interval(at: time, collecting: stack.collecting)
                tick += fixedInterval ?? Int(interval * 1000)
            }
            if fixedInterval == nil {
                precondition(history.items == ["name", "email", "company"])
            }
            return collecting ? stack.items : captured
        }
        precondition(simulate(collecting: false, fixedInterval: 400) == ["company", "name"])
        precondition(simulate(collecting: true, fixedInterval: 100) == ["company", "email", "name"])
        precondition(simulate(collecting: false) == copies)
        precondition(simulate(collecting: true) == copies)
    }
}
