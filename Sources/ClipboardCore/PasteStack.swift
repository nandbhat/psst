import Foundation

/// A repeated copy is a distinct row, even when history groups the two copies.
public struct PasteStack {
    public struct Entry: Identifiable {
        public let id = UUID()
        public let text: String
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
    public var canUndo: Bool { previous != nil }

    public init() {}

    public mutating func start(_ selection: [String], separator: String = "\n") {
        entries = selection.map { Entry(text: $0) }
        self.separator = separator
        collecting = selection.isEmpty
        previous = nil
    }

    public mutating func collect(_ text: String) {
        guard collecting, !text.isEmpty else { return }
        let entry = Entry(text: text)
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
    public mutating func advance(_ delivery: Delivery = .next, deliver: (String) -> Bool) -> Bool {
        guard !entries.isEmpty else { return false }
        let range: Range<Int>
        switch delivery {
        case .next: range = 0..<1
        case .row(let id):
            guard let index = entries.firstIndex(where: { $0.id == id }) else { return false }
            range = index..<(index + 1)
        case .remaining: range = entries.indices
        }
        let text = entries[range].map(\.text).joined(separator: separator)
        guard deliver(text) else { return false }
        previous = entries
        collecting = false
        entries.removeSubrange(range)
        return true
    }

    public mutating func purge(_ removed: [Clip]) {
        let texts = Set(removed.map(\.text))
        entries.removeAll { texts.contains($0.text) }
        previous?.removeAll { texts.contains($0.text) }
        if previous?.isEmpty == true { previous = nil }
    }

    public mutating func cancel() {
        self = PasteStack()
    }
}
