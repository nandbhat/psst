import Foundation

/// Result indices refer to the panel's immutable snapshot, including after filtering.
public struct HistorySearch {
    public enum Source: Hashable {
        case all, app(String), unknown
    }

    public let scope: LibraryScope
    public let kind: ClipKind?
    public let query: String
    public let source: Source
    public let results: [Int]

    public init(_ clips: [Clip], query: String = "", source: Source = .all, kind: ClipKind? = nil,
                scope: LibraryScope = .history) {
        self.scope = scope
        self.kind = kind
        self.query = query
        self.source = source
        results = clips.indices.filter { index in
            let clip = clips[index]
            guard scope.includes(clip) else { return false }
            if let kind, clip.content.kind != kind { return false }
            switch source {
            case .all: break
            case .app(let name): guard clip.source == name else { return false }
            case .unknown: guard clip.source == nil else { return false }
            }
            return query.isEmpty || clip.text.localizedStandardContains(query) ||
                clip.url?.localizedStandardContains(query) == true ||
                clip.details.title?.localizedStandardContains(query) == true
        }
    }

    public var filterSummary: String? {
        let app: String
        switch source {
        case .all: return kind?.rawValue
        case .unknown: app = "Unknown app"
        case .app(let name): app = name
        }
        return kind.map { app + " · " + $0.rawValue } ?? app
    }

    public func quickIndex(_ digit: Int) -> Int? {
        guard (1...9).contains(digit), digit <= results.count else { return nil }
        return results[digit - 1]
    }

    public func navigate(from index: Int, by step: Int) -> Int? {
        guard let position = results.firstIndex(of: index) else { return results.first }
        return results[PanelLayout.next(position, by: step, count: results.count)]
    }
}
