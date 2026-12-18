// Compiled alongside HistoryPanel.swift by profile.sh. Never touch the system clipboard.
import Darwin
import QuartzCore
import ImageIO

@MainActor
private final class SampleBoard: TextClipboard {
    var changeCount = 0
    var value: ClipContent?
    func readContent(limit: Int) -> ClipContent? { value }
    func writeContent(_ content: ClipContent) -> Bool {
        value = content
        changeCount += 1
        return true
    }
}

@main
private enum Profile {
    static func footprint() -> Double {
        var info = rusage_info_v2()
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(getpid(), RUSAGE_INFO_V2, $0)
            }
        }
        precondition(status == 0)
        return Double(info.ri_phys_footprint) / 1_000_000
    }

    static func cpuSeconds() -> Double {
        var info = rusage()
        precondition(getrusage(RUSAGE_SELF, &info) == 0)
        return Double(info.ru_utime.tv_sec + info.ru_stime.tv_sec)
            + Double(info.ru_utime.tv_usec + info.ru_stime.tv_usec) / 1e6
    }

    static func samplePNG(_ index: Int) -> ClipContent {
        let ctx = CGContext(data: nil, width: 2560, height: 1440, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(red: CGFloat(index) / 100, green: 0.4, blue: 0.8, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: 2560, height: 1440))
        let bytes = NSMutableData()
        let dest = CGImageDestinationCreateWithData(bytes, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(dest))
        return ClipContent("Image · 2560 × 1440", image: ClipImage(bytes as Data, limit: bytes.length)!)
    }

    @MainActor static func main() {
        if CommandLine.arguments.contains("--check-flow") {
            _ = NSApplication.shared
            HistoryPanel().checkKeyboardFlow()
            return
        }
        let board = SampleBoard()
        let history = ClipboardHistory(board: board)
        let images = CommandLine.arguments.contains("--images")
        for i in 0..<100 {
            if images && i >= 94 {
                _ = board.writeContent(autoreleasepool { samplePNG(i) })
                history.poll(source: "Screenshots")
                continue
            }
            _ = board.writeContent(ClipContent("Record \(i) " + String(repeating: "Northwind Studio customer record ", count: 30)))
            history.poll(source: "Notes")
        }
        precondition(history.clips.count == 100)
        let panel = HistoryPanel()
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        panel.setFrame(PanelLayout.frame(in: screen), display: false)
        print(String(format: "Before layout %.2f MB", footprint()))
        var samples = [Double]()
        let quick = CommandLine.arguments.contains("--first")
        for _ in 0...(quick ? 0 : 30) {
            autoreleasepool {
                let start = CACurrentMediaTime()
                let selection = Selection()
                selection.filter(history.clips, query: "", source: .all)
                let strip = HistoryStrip(clips: history.clips, boards: [], persistent: false,
                    organize: { _ in }, paused: false, selection: selection, canPaste: true,
                    paste: {}, delete: { _ in }, startStack: {}, close: {}, resize: { _, _ in })
                let prepared = CACurrentMediaTime()
                let host = NSHostingView(rootView: strip)
                host.sizingOptions = []
                let created = CACurrentMediaTime()
                panel.contentView = host
                let attached = CACurrentMediaTime()
                host.layoutSubtreeIfNeeded()
                samples.append((CACurrentMediaTime() - start) * 1000)
                if samples.count == 1 {
                    print(String(format: "First layout %.2f ms (data %.2f, host %.2f, attach %.2f, layout %.2f)",
                                 samples[0], (prepared-start)*1000, (created-prepared)*1000,
                                 (attached-created)*1000, (CACurrentMediaTime()-attached)*1000))
                }
                precondition(selection.field != nil && host.bounds.width > 0)
                panel.contentView = nil
            }
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        if quick {
            print(String(format: "After closing %.2f MB", footprint()))
            return
        }
        let first = samples.removeFirst()
        samples.sort()
        print(String(format: "Offscreen layout first %.2f ms, warm median %.2f ms, p95 %.2f ms",
                     first, (samples[14] + samples[15]) / 2, samples[28]))
        let schedule = CaptureSchedule()
        let interval = schedule.interval(at: ProcessInfo.processInfo.systemUptime, collecting: false)
        let timer = Timer(timeInterval: interval, repeats: true) { _ in
            MainActor.assumeIsolated { _ = history.poll() }
        }
        RunLoop.main.add(timer, forMode: .common)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 1))
        print(String(format: "Closed panel %.2f MB, sampling 60 s", footprint()))
        fflush(stdout)
        let start = CACurrentMediaTime()
        let cpu = cpuSeconds()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 60))
        let usage = 100 * (cpuSeconds() - cpu) / (CACurrentMediaTime() - start)
        timer.invalidate()
        print(String(format: "Idle %.3f%% CPU, %.2f MB physical footprint", usage, footprint()))
        withExtendedLifetime(panel) {}
    }
}

private extension HistoryPanel {
    func checkKeyboardFlow() {
        let board = SampleBoard()
        let history = ClipboardHistory(board: board)
        for sample in ["Fern Alpha", "Birch", "Fern Beta"] {
            _ = board.writeContent(ClipContent(sample))
            history.poll(source: "Notes")
        }
        clips = history.clips
        selection.filter(clips, query: "Fern", source: .app("Notes"), kind: .text)
        let strip = HistoryStrip(clips: clips, boards: [], persistent: false, organize: { _ in },
                                 paused: false, selection: selection, canPaste: true, paste: {},
                                 delete: { _ in }, startStack: {}, close: {}, resize: { _, _ in })
        let host = NSHostingView(rootView: strip)
        host.sizingOptions = []
        setFrame(CGRect(x: -8000, y: -8000, width: 1280, height: 308), display: false)
        contentView = host
        orderFront(nil)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
        makeFirstResponder(nil)
        func press(_ key: Int) {
            sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
                isARepeat: false, keyCode: UInt16(key))!)
        }
        precondition(selection.index == 0)
        press(kVK_Tab)
        precondition(selection.field?.currentEditor() != nil)
        press(kVK_DownArrow)
        precondition(selection.index == 2)
        press(kVK_UpArrow)
        precondition(selection.index == 0)
        press(kVK_Escape)
        precondition(selection.search.query.isEmpty && selection.search.kind == .text && selection.search.source == .app("Notes"))
        precondition(selection.search.results.count == 3 && isVisible)
        press(kVK_Escape)
        precondition(!isVisible)
        print("Panel keyboard checks passed")
    }
}
