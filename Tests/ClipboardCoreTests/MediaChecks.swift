import AppKit
import ClipboardCore
import ImageIO

extension HistoryChecks {
    static func sampleImage(_ format: ClipImage.Format) -> ClipContent {
        let ctx = CGContext(data: nil, width: 32, height: 16, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(red: 0.3, green: 0.6, blue: 0.9, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: 32, height: 16))
        let bytes = NSMutableData()
        let destination = CGImageDestinationCreateWithData(bytes, format.rawValue as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, ctx.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(destination))
        let item = NSPasteboardItem()
        precondition(item.setData(bytes as Data, forType: .init(format.rawValue)))
        let value = ClipContent.readItems([item], limit: 100000)!
        precondition(value.kind == .image && value.image?.format == format)
        precondition(value.image?.width == 32 && value.image?.height == 16)
        precondition(value.image?.thumbnail(maxPixels: 12)?.width == 12)
        precondition(ClipContent.readItems([item], limit: value.byteCount - 1) == nil)
        precondition(ClipContent.readItems(value.pasteboardItems()!, limit: value.byteCount) == value)
        return value
    }

    static func testMedia() throws {
        let images = ClipImage.Format.allCases.map { sampleImage($0) }
        let image = images[0]
        // A single pasteboard item can offer image and text representations together.
        let mixedItem = image.pasteboardItem()!
        let rich = Data("opaque rtf".utf8)
        let html = Data("<b>caption</b>".utf8)
        precondition(mixedItem.setString("caption", forType: .string))
        precondition(mixedItem.setData(rich, forType: .rtf))
        precondition(mixedItem.setData(html, forType: .html))
        precondition(mixedItem.setString("https://example.org", forType: .URL))
        let mixed = ClipContent.readItems([mixedItem], limit: 1_000_000)!
        precondition(mixed.image?.hasPlainText == true && mixed.text == "caption")
        precondition(mixed.rtf == rich && mixed.html == html && mixed.url == "https://example.org")
        precondition(mixed.plain == ClipContent("caption"))
        precondition(ClipContent.readItems([mixedItem], limit: mixed.byteCount - 1) == nil)
        let restoredItem = mixed.pasteboardItem()!
        precondition(restoredItem.string(forType: .string) == "caption")
        precondition(restoredItem.data(forType: .rtf) == rich && restoredItem.data(forType: .html) == html)
        precondition(restoredItem.string(forType: .URL) == "https://example.org")
        precondition(restoredItem.data(forType: .init(mixed.image!.format.rawValue)) == mixed.image!.data)
        let encoded = try PropertyListEncoder().encode(mixed.image!)
        let decoded = try PropertyListDecoder().decode(ClipImage.self, from: encoded)
        precondition(decoded == mixed.image!)
        precondition(image.pasteboardItem()!.string(forType: .string) == nil)
        precondition(ClipImage(Data(), limit: 100) == nil)
        let fm = FileManager.default
        let folder = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent(".build")
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: folder) }
        let file = folder.appendingPathComponent("Notes #1 🍃.txt")
        try Data("sample".utf8).write(to: file)
        let urls = [file, folder]
        let group = ClipContent.fileGroup(urls)!
        let items = group.pasteboardItems()!
        precondition(group.filesAvailable && items.count == 2)
        precondition(ClipContent.readItems(items, limit: group.byteCount) == group)
        precondition(ClipContent.readItems(items, limit: group.byteCount - 1) == nil)
        precondition(ClipContent.readItems(items + [image.pasteboardItem()!], limit: 100000) == nil)
        precondition(ClipContent.fileGroup([URL(string: "https://example.org/a")!]) == nil)
        precondition(ClipContent.fileGroup([URL(string: "file://example.org/a")!]) == nil)
        precondition(ClipContent.combined([group, group], separator: ",")?.files == urls + urls)

        let board = MemoryClipboard()
        let database = folder.appendingPathComponent("history.sqlite")
        var policy = HistoryPolicy()
        policy.persistent = true
        policy.excludedApps["excluded"] = "Test"
        let history = ClipboardHistory(board: board, file: database, keyProvider: testKey)
        history.configure(policy)
        board.content = image
        precondition(history.poll(bundleID: "excluded") == nil && board.readCount == 0)
        for content in [image, group, image, ClipContent("note")] {
            board.content = content
            history.poll(source: "Test")
        }
        let restored = ClipboardHistory(board: board, file: database, keyProvider: testKey)
        restored.configure(policy)
        let clips = restored.clips
        precondition(clips.map(\.content) == [ClipContent("note"), image, group])
        precondition(HistorySearch(clips, kind: .image).results == [1])
        precondition(HistorySearch(clips, query: "notes", source: .app("Test"), kind: .files).results == [2])
        precondition(HistorySearch(clips, kind: .text).results == [0])
        var selection = OrderedSelection()
        selection.toggle(clips[1].id)
        precondition(selection.output(in: clips, cursor: clips[0].id, plain: true) == image)
        selection.toggle(clips[2].id)
        selection.toggle(clips[0].id)
        precondition(selection.output(in: clips, cursor: clips[0].id) == nil)
        var stack = PasteStack()
        stack.start(contents: selection.orderedContent(in: clips)!)
        precondition(!stack.canCombine && !stack.advance(.remaining) { _ in preconditionFailure() })
        precondition(stack.entries.count == 3 && stack.advance { $0 == image })
        precondition(stack.advance { $0 == group })
        precondition(stack.advance { $0 == ClipContent("note") })
        try fm.removeItem(at: file)
        precondition(!group.filesAvailable)
        stack.start(contents: [group])
        precondition(!stack.advance { $0.filesAvailable } && stack.active)
        restored.onRemove = { stack.purge($0) }
        restored.delete(clips[2].id)
        precondition(!stack.active && fm.fileExists(atPath: folder.path))
    }
}
