import AppKit
import ImageIO

public enum ClipKind: String, CaseIterable {
    case text = "Text"
    case rich = "Rich text"
    case link = "Links"
    case image = "Images"
    case files = "Files & folders"
}

public struct ClipImage: Codable, Hashable {
    public enum Format: String, Codable, CaseIterable {
        case png = "public.png"
        case jpeg = "public.jpeg"
        case tiff = "public.tiff"
    }

    public let data: Data
    public let format: Format
    public let width: Int
    public let height: Int
    // Nil for older or image-only clips; true only when the source supplied text.
    public let hasPlainText: Bool?

    public init?(_ data: Data, limit: Int, hasPlainText: Bool = false) {
        guard data.count <= limit, let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source), let format = Format(rawValue: type as String),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0 else { return nil }
        self.format = format
        self.data = data
        self.width = width
        self.height = height
        self.hasPlainText = hasPlainText ? true : nil
    }

    public func thumbnail(maxPixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: maxPixels]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

extension ClipContent {
    public var kind: ClipKind {
        if image != nil { return .image }
        if files != nil { return .files }
        if url != nil { return .link }
        return isRich ? .rich : .text
    }

    public var isText: Bool { image == nil && files == nil }

    public static func fileGroup(_ urls: [URL]) -> ClipContent? {
        guard !urls.isEmpty, urls.allSatisfy({ url in
            url.isFileURL && url.path.hasPrefix("/") &&
                (url.host == nil || url.host == "" || url.host == "localhost")
        }) else { return nil }
        let label = urls.map { $0.lastPathComponent.isEmpty ? "/" : $0.lastPathComponent }
            .joined(separator: ", ")
        return ClipContent(label, files: urls)
    }

    public static func combined(_ parts: [ClipContent], separator: String) -> ClipContent? {
        guard let first = parts.first else { return nil }
        if parts.count == 1 { return first }
        if parts.allSatisfy({ $0.files != nil }) {
            return fileGroup(parts.flatMap { $0.files ?? [] })
        }
        guard parts.allSatisfy(\.isText) else { return nil }
        return ClipContent(parts.map(\.text).joined(separator: separator))
    }

    public var filesAvailable: Bool {
        guard let files else { return true }
        return files.allSatisfy { $0.isFileURL && FileManager.default.fileExists(atPath: $0.path) }
    }

    public func pasteboardItems() -> [NSPasteboardItem]? {
        guard let files else { return pasteboardItem().map { [$0] } }
        var items: [NSPasteboardItem] = []
        for file in files {
            let item = NSPasteboardItem()
            guard item.setString(file.absoluteString, forType: .fileURL) else { return nil }
            items.append(item)
        }
        return items.isEmpty ? nil : items
    }

    public static func readItems(_ items: [NSPasteboardItem], limit: Int) -> ClipContent? {
        guard let first = items.first else { return nil }
        if items.contains(where: { $0.types.contains(.fileURL) }) {
            let urls = items.compactMap { $0.string(forType: .fileURL).flatMap(URL.init(string:)) }
            guard urls.count == items.count, let group = fileGroup(urls), group.byteCount <= limit else { return nil }
            return group
        }
        guard items.count == 1 else { return nil }
        return read(from: first, limit: limit)
    }
}
