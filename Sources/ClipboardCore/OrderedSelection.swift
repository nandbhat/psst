import Foundation

/// The cursor can move without changing the order of the marked clips.
public struct OrderedSelection {
    public private(set) var ids: [UUID] = []
    private var anchor: UUID?

    public init() {}

    public mutating func toggle(_ id: UUID) {
        if let index = ids.firstIndex(of: id) {
            ids.remove(at: index)
        } else {
            ids.append(id)
        }
        anchor = id
    }

    public mutating func extend(to target: UUID, from cursor: UUID, visible: [UUID]) {
        guard let end = visible.firstIndex(of: target) else { return }
        let start = anchor.flatMap { visible.firstIndex(of: $0) }
            ?? visible.firstIndex(of: cursor) ?? end
        anchor = visible[start]
        for index in stride(from: start, through: end, by: start <= end ? 1 : -1) {
            let id = visible[index]
            if !ids.contains(id) { ids.append(id) }
        }
    }
    public mutating func selectRange(from startID: UUID, to target: UUID, visible: [UUID]) {
        guard let start = visible.firstIndex(of: startID), let end = visible.firstIndex(of: target) else { return }
        ids = Array(visible[min(start, end)...max(start, end)])
        anchor = startID
    }


    // List drops refer to a gap in the original list, before removing the row.
    public mutating func move(from source: Int, toGap gap: Int) {
        guard ids.indices.contains(source), (0...ids.count).contains(gap) else { return }
        let id = ids.remove(at: source)
        ids.insert(id, at: gap > source ? gap - 1 : gap)
    }

    public mutating func move(_ id: UUID, by step: Int) {
        guard let source = ids.firstIndex(of: id), step == -1 || step == 1,
              ids.indices.contains(source + step) else { return }
        ids.swapAt(source, source + step)
    }

    public mutating func reverse() { ids.reverse() }

    public mutating func remove(_ id: UUID) {
        ids.removeAll { $0 == id }
        if anchor == id { anchor = nil }
    }

    public func position(of id: UUID) -> Int? {
        ids.firstIndex(of: id).map { $0 + 1 }
    }

    public func orderedContent(in history: [Clip]) -> [ClipContent]? {
        let byID = Dictionary(uniqueKeysWithValues: history.map { ($0.id, $0.content) })
        let values = ids.compactMap { byID[$0] }
        // Never silently paste a partial selection.
        guard values.count == ids.count else { return nil }
        return values
    }

    public func orderedTexts(in history: [Clip]) -> [String]? {
        orderedContent(in: history)?.map(\.text)
    }

    public func output(in history: [Clip], cursor: UUID, separator: String = "\n",
                       plain: Bool = false) -> ClipContent? {
        if ids.count <= 1 {
            guard let clip = history.first(where: { $0.id == (ids.first ?? cursor) }) else { return nil }
            return plain ? clip.content.plain : clip.content
        }
        guard let parts = orderedContent(in: history) else { return nil }
        return ClipContent.combined(parts, separator: separator)
    }

    public func text(in history: [Clip], cursor: UUID, separator: String = "\n") -> String? {
        output(in: history, cursor: cursor, separator: separator)?.text
    }
}
