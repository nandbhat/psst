import Foundation
import AppKit

public struct Clip: Identifiable, Codable {
    public let id: UUID
    public let text: String
    // Optional fields keep existing text-only SQLite records decodable.
    public let rtf: Data?
    public let html: Data?
    public let url: String?
    public let image: ClipImage?
    public let files: [URL]?
    public var content: ClipContent {
        ClipContent(text, rtf: rtf, html: html, url: url, image: image, files: files)
    }
    public let source: String?
    public let bundleID: String?
    public let copiedAt: Date
}

@MainActor
public final class ClipboardHistory {
    public private(set) var clips: [Clip] = []
    public var items: [String] { clips.map(\.text) }
    public private(set) var isPaused = false
    public private(set) var policy = HistoryPolicy()
    public private(set) var storageFailed = false
    public var onRemove: (([Clip]) -> Void)?
    private let board: TextClipboard
    private var lastChange: Int
    private var store: HistoryStore?
    private let now: () -> Date

    public init(board: TextClipboard = NSPasteboard.general, file: URL? = nil,
                now: @escaping () -> Date = Date.init) {
        self.board = board
        self.now = now
        store = file.map(HistoryStore.init)
        lastChange = board.changeCount
    }

    public func configure(_ settings: HistoryPolicy) {
        let opening = settings.persistent && !policy.persistent
        policy = settings
        do {
            if opening {
                guard var disk = store else { throw CocoaError(.fileNoSuchFile) }
                let restored = try disk.load()
                store = disk
                let ids = Set(clips.map(\.id))
                clips += restored.filter { !ids.contains($0.id) }
            } else if !settings.persistent {
                try store?.erase()
            }
            storageFailed = false
        } catch {
            storageFailed = true
            policy.persistent = false
        }
        trim()
        persist()
    }

    private func persist() {
        guard policy.persistent else { return }
        do {
            try store?.save(clips)
            storageFailed = false
        } catch {
            storageFailed = true
        }
    }

    @discardableResult
    public func poll(source: @autoclosure () -> String? = nil, bundleID: String? = nil) -> ClipContent? {
        expire()
        let change = board.changeCount
        guard change != lastChange else { return nil }
        lastChange = change
        guard !isPaused, !excluded(bundleID), let value = board.readContent(limit: policy.maxBytes),
              !value.text.isEmpty, value.byteCount <= policy.maxBytes,
              board.changeCount == change else { return nil }
        remember(value, source: source(), bundleID: bundleID)
        return value
    }

    private func excluded(_ id: String?) -> Bool {
        guard let id else { return false }
        return policy.excludedApps[id] != nil
    }

    private func remember(_ value: ClipContent, source: String?, bundleID: String? = nil) {
        let index = clips.firstIndex { $0.content == value }
        let previous = index.map { clips.remove(at: $0) }
        clips.insert(Clip(id: previous?.id ?? UUID(), text: value.text, rtf: value.rtf,
                          html: value.html, url: value.url, image: value.image,
                          files: value.files, source: source,
                          bundleID: bundleID, copiedAt: now()), at: 0)
        trim()
        persist()
    }

    private func trim() {
        let date = now()
        var bytes = 0
        var kept: [Clip] = []
        var removed: [Clip] = []
        for clip in clips {
            let expired = policy.lifetime > 0 && date.timeIntervalSince(clip.copiedAt) >= policy.lifetime
            if expired || excluded(clip.bundleID) || kept.count >= policy.maxItems ||
                bytes + clip.content.byteCount > policy.maxBytes {
                removed.append(clip)
            } else {
                kept.append(clip)
                bytes += clip.content.byteCount
            }
        }
        clips = kept
        if !removed.isEmpty { onRemove?(removed) }
    }

    public func expire() {
        guard policy.lifetime > 0, let oldest = clips.last,
              now().timeIntervalSince(oldest.copiedAt) >= policy.lifetime else { return }
        trim()
        persist()
    }

    public func delete(_ id: UUID) {
        guard let index = clips.firstIndex(where: { $0.id == id }) else { return }
        let clip = clips.remove(at: index)
        onRemove?([clip])
        persist()
    }

    public func togglePause() {
        isPaused.toggle()
        lastChange = board.changeCount
    }

    public func clear() {
        let removed = clips
        clips.removeAll()
        lastChange = board.changeCount
        if !removed.isEmpty { onRemove?(removed) }
        do {
            try store?.erase()
            storageFailed = false
        } catch {
            storageFailed = true
        }
    }

    // A paste should leave the history order, source and original timestamp intact.
    public func preparePaste(_ text: String, target: pid_t?) -> PendingPaste? {
        preparePaste(ClipContent(text), target: target)
    }

    public func preparePaste(_ value: ClipContent, target: pid_t?) -> PendingPaste? {
        guard write(value) else { return nil }
        return PendingPaste(board: board, revision: lastChange, target: target)
    }

    private func write(_ value: ClipContent) -> Bool {
        guard board.writeContent(value) else { return false }
        lastChange = board.changeCount
        return true
    }

    @discardableResult
    public func copy(_ text: String) -> Bool {
        copy(ClipContent(text))
    }

    @discardableResult
    public func copy(_ value: ClipContent) -> Bool {
        guard write(value) else { return false }
        if !isPaused {
            // A menu recopy must not bypass future exclusions for its original source.
            let original = clips.first { $0.content == value }
            remember(value, source: original?.source ?? "psst", bundleID: original?.bundleID)
        }
        return true
    }
}
