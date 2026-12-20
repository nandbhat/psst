import CryptoKit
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
    fileprivate(set) public var source: String?
    public let bundleID: String?
    public let copiedAt: Date
    // Older databases have neither field.
    fileprivate(set) public var organization: ClipOrganization?
    fileprivate(set) public var revision: UUID?
    public var details: ClipOrganization { organization ?? ClipOrganization() }
    public var pinned: Bool { details.pinned }
}

@MainActor
public final class ClipboardHistory {
    public private(set) var clips: [Clip] = []
    public private(set) var boards: [String] = []
    public var pinnedBytes: Int { clips.reduce(0) { $0 + ($1.pinned ? $1.content.byteCount : 0) } }
    public var items: [String] { clips.map(\.text) }
    public private(set) var isPaused = false
    public private(set) var policy = HistoryPolicy()
    public private(set) var storageFailed = false
    public enum CaptureIssue: Equatable { case tooLarge, pinsFull, unsupported, saveFailed }
    public var onCaptureIssue: ((CaptureIssue) -> Void)?
    public var onRemove: (([Clip]) -> Void)?
    private let board: TextClipboard
    private var lastChange: Int
    private var store: HistoryStore?
    private var couldNotOpen = false
    private var erasePending = false
    private let now: () -> Date

    public init(board: TextClipboard = NSPasteboard.general, file: URL? = nil,
                keyProvider: ((Bool) throws -> SymmetricKey)? = nil,
                now: @escaping () -> Date = Date.init) {
        self.board = board
        self.now = now
        store = file.map { HistoryStore(file: $0, keyProvider: keyProvider ?? HistoryKey.load) }
        lastChange = board.changeCount
    }

    public func configure(_ settings: HistoryPolicy) {
        let opening = settings.persistent && !policy.persistent
        let disabling = !settings.persistent && policy.persistent
        policy = settings
        do {
            if opening {
                guard var disk = store else { throw CocoaError(.fileNoSuchFile) }
                var restored = try disk.load()
                for i in restored.indices where restored[i].details.snippet && restored[i].source == "psst" {
                    restored[i].source = "CocoPaste"
                }
                store = disk
                couldNotOpen = false
                erasePending = false
                boards = Array(Set(boards + disk.boards)).sorted()
                let ids = Set(clips.map(\.id))
                clips += restored.filter { !ids.contains($0.id) }
            } else if !settings.persistent {
                guard !couldNotOpen else { throw CocoaError(.fileReadNoPermission) }
                if disabling || erasePending {
                    erasePending = true
                    try store?.erase()
                    erasePending = false
                }
            }
            storageFailed = false
        } catch {
            storageFailed = true
            if opening {
                // A failed first key creation can leave a zero-byte SQLite file.
                // Preserve any existing library, even if the user clears the in-memory session.
                couldNotOpen = store?.hasExistingData ?? true
            }
            policy.persistent = false
        }
        trim()
        persist()
    }

    private func persist() {
        guard policy.persistent else { return }
        do {
            try store?.save(clips, boards: boards)
            storageFailed = false
        } catch {
            storageFailed = true
        }
    }

    @discardableResult
    public func poll(source: @autoclosure () -> String? = nil,
                     bundleID resolveID: @autoclosure () -> String? = nil) -> ClipContent? {
        expire()
        let change = board.changeCount
        guard change != lastChange else { return nil }
        lastChange = change
        guard !isPaused else { return nil }
        let bundleID = resolveID()
        guard !excluded(bundleID) else { return nil }
        let read = board.readForCapture(limit: policy.maxBytes)
        guard board.changeCount == change else { return nil }
        switch read {
        case .ignored: return nil
        case .tooLarge: onCaptureIssue?(.tooLarge)
        case .unsupported: onCaptureIssue?(.unsupported)
        case .value(let value):
            guard !value.text.isEmpty else { return nil }
            guard value.byteCount <= policy.maxBytes else { onCaptureIssue?(.tooLarge); return nil }
            let previouslyFailed = storageFailed
            guard remember(value, source: source(), bundleID: bundleID) else {
                onCaptureIssue?(.pinsFull)
                return nil
            }
            if storageFailed && !previouslyFailed { onCaptureIssue?(.saveFailed) }
            return value
        }
        return nil
    }

    private func excluded(_ id: String?) -> Bool {
        guard let id else { return false }
        return policy.excludedApps[id] != nil
    }

    @discardableResult
    private func remember(_ value: ClipContent, source: String?, bundleID: String? = nil) -> Bool {
        let index = clips.firstIndex { !$0.details.snippet && $0.content == value }
        if index == nil && pinnedBytes + value.byteCount > policy.maxBytes { return false }
        let previous = index.map { clips.remove(at: $0) }
        clips.insert(Clip(id: previous?.id ?? UUID(), text: value.text, rtf: value.rtf,
                          html: value.html, url: value.url, image: value.image,
                          files: value.files, source: source,
                          bundleID: bundleID, copiedAt: now(), organization: previous?.organization, revision: UUID()), at: 0)
        trim()
        persist()
        return true
    }

    private func trim() {
        let date = now()
        var bytes = pinnedBytes
        var unpinned = 0
        var kept: [Clip] = []
        var removed: [Clip] = []
        for clip in clips {
            let expired = policy.lifetime > 0 && date.timeIntervalSince(clip.copiedAt) >= policy.lifetime
            if excluded(clip.bundleID) {
                if clip.pinned { bytes -= clip.content.byteCount }
                removed.append(clip)
            } else if clip.pinned {
                kept.append(clip)
            } else if expired || unpinned >= policy.maxItems || bytes + clip.content.byteCount > policy.maxBytes {
                removed.append(clip)
            } else {
                kept.append(clip)
                unpinned += 1
                bytes += clip.content.byteCount
            }
        }
        clips = kept
        if !removed.isEmpty { onRemove?(removed) }
    }

    public func expire() {
        guard policy.lifetime > 0, let oldest = clips.last(where: { !$0.pinned }),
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

    public func clear(includingPins: Bool = false) {
        let removed = clips.filter { includingPins || !$0.pinned }
        clips.removeAll { includingPins || !$0.pinned }
        if includingPins { boards.removeAll() }
        lastChange = board.changeCount
        if !removed.isEmpty { onRemove?(removed) }
        if !clips.isEmpty || !boards.isEmpty {
            persist()
            return
        }
        do {
            guard !couldNotOpen else { throw CocoaError(.fileReadNoPermission) }
            try store?.erase()
            storageFailed = false
        } catch {
            storageFailed = true
        }
    }

    public func setBoard(_ old: String? = nil, name: String) throws {
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, key.count <= 60,
              !(boards + ["History", "Snippets", "Favorites"]).contains(where: {
                  $0 != old && $0.localizedCaseInsensitiveCompare(key) == .orderedSame
              }) else { throw LibraryError.boardName }
        if let old {
            guard let index = boards.firstIndex(of: old) else { throw LibraryError.missing }
            boards[index] = key
            replaceMembership(old, with: key)
        } else {
            boards.append(key)
        }
        boards.sort()
        persist()
    }

    public func deleteBoard(_ name: String) {
        boards.removeAll { $0 == name }
        replaceMembership(name, with: nil)
        trim()
        persist()
    }

    private func replaceMembership(_ old: String, with new: String?) {
        for i in clips.indices where clips[i].details.boards.contains(old) {
            clips[i].organization?.boards.remove(old)
            if let new { clips[i].organization?.boards.insert(new) }
            clips[i].revision = UUID()
        }
    }

    public func organize(_ id: UUID, title: String? = nil, favorite: Bool? = nil,
                         toggleBoard: String? = nil) throws {
        guard let index = clips.firstIndex(where: { $0.id == id }) else { throw LibraryError.missing }
        var details = clips[index].details
        if let title {
            let value = title.trimmingCharacters(in: .whitespacesAndNewlines)
            details.title = value.isEmpty ? nil : value
        }
        if let favorite { details.favorite = favorite }
        if let name = toggleBoard {
            guard boards.contains(name) else { throw LibraryError.missing }
            if details.boards.remove(name) == nil { details.boards.insert(name) }
        }
        clips[index].organization = details
        clips[index].revision = UUID()
        trim()
        persist()
    }

    @discardableResult
    public func saveSnippet(id: UUID? = nil, title: String, text: String, board: String? = nil) throws -> UUID {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw LibraryError.empty }
        let old = clips.first { $0.id == id && $0.details.snippet }
        guard id == nil || old != nil else { throw LibraryError.missing }
        guard pinnedBytes - (old?.content.byteCount ?? 0) + text.utf8.count <= policy.maxBytes
        else { throw LibraryError.full }
        var details = old?.details ?? ClipOrganization()
        details.snippet = true
        let label = title.trimmingCharacters(in: .whitespacesAndNewlines)
        details.title = label.isEmpty ? nil : label
        if let board {
            guard boards.contains(board) else { throw LibraryError.missing }
            details.boards.insert(board)
        }
        let key = id ?? UUID()
        let snippet = Clip(id: key, text: text, rtf: nil, html: nil, url: nil, image: nil, files: nil,
                           source: "CocoPaste", bundleID: nil, copiedAt: now(), organization: details, revision: UUID())
        clips.removeAll { $0.id == key }
        clips.insert(snippet, at: 0)
        trim()
        persist()
        return key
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
        if !isPaused && !clips.contains(where: { $0.details.snippet && $0.content == value }) {
            // A menu recopy must not bypass future exclusions for its original source.
            let original = clips.first { $0.content == value }
            remember(value, source: original?.source ?? "CocoPaste", bundleID: original?.bundleID)
        }
        return true
    }
}
