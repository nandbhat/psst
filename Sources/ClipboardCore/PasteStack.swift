import Foundation

/// A repeated copy is a distinct row, even when history groups the two copies.
public struct PasteStack {
    public struct Entry: Identifiable {
        public let id = UUID()
        public let content: ClipContent
        public var text: String { content.text }
    }

    public enum Delivery {
        case next
        case row(UUID)
        case remaining
    }

    public private(set) var entries: [Entry] = []
    public private(set) var collecting = false
    private var previous: [Entry]?
    private var separator = "\n"

    public var items: [String] { entries.map(\.text) }
    public var active: Bool { collecting || !entries.isEmpty }
    public var next: String? { entries.first?.text }
    public var canCombine: Bool {
        entries.count > 1 && (entries.allSatisfy { $0.content.isText } || entries.allSatisfy { $0.content.files != nil })
    }
    public var canUndo: Bool { previous != nil }

    public init() {}

    public mutating func start(_ selection: [String], separator: String = "\n") {
        start(contents: selection.map { ClipContent($0) }, separator: separator)
    }

    public mutating func start(contents selection: [ClipContent], separator: String = "\n") {
        entries = selection.map { Entry(content: $0) }
        self.separator = separator
        collecting = selection.isEmpty
        previous = nil
    }

    public mutating func collect(_ text: String) {
        collect(ClipContent(text))
    }

    public mutating func collect(_ value: ClipContent) {
        guard collecting, !value.text.isEmpty else { return }
        let entry = Entry(content: value)
        entries.append(entry)
        // Undoing an earlier drag or skip must preserve subsequent copies.
        previous?.append(entry)
    }

    public mutating func move(_ id: UUID, toGap gap: Int) {
        guard let source = entries.firstIndex(where: { $0.id == id }),
              (0...entries.count).contains(gap) else { return }
        let destination = gap > source ? gap - 1 : gap
        guard destination != source else { return }
        previous = entries
        let entry = entries.remove(at: source)
        entries.insert(entry, at: destination)
    }

    public mutating func skip() {
        guard !entries.isEmpty else { return }
        previous = entries
        entries.removeFirst()
        if entries.isEmpty { collecting = false }
    }

    public mutating func undo() {
        guard let previous else { return }
        entries = previous
        self.previous = nil
    }

    @discardableResult
    public mutating func advance(_ delivery: Delivery = .next, deliver: (ClipContent) -> Bool) -> Bool {
        guard !entries.isEmpty else { return false }
        let range: Range<Int>
        switch delivery {
        case .next: range = 0..<1
        case .row(let id):
            guard let index = entries.firstIndex(where: { $0.id == id }) else { return false }
            range = index..<(index + 1)
        case .remaining: range = entries.indices
        }
        guard let content = ClipContent.combined(entries[range].map(\.content), separator: separator),
              deliver(content) else { return false }
        previous = entries
        collecting = false
        entries.removeSubrange(range)
        return true
    }

    public mutating func purge(_ removed: [Clip]) {
        let values = Set(removed.map(\.content))
        entries.removeAll { values.contains($0.content) }
        previous?.removeAll { values.contains($0.content) }
        if previous?.isEmpty == true { previous = nil }
    }

    public mutating func cancel() {
        self = PasteStack()
    }
}
