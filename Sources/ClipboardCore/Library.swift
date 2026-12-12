import Foundation

public struct ClipOrganization: Codable, Equatable {
    public var title: String?
    public var favorite = false
    public var boards: Set<String> = []
    public var snippet = false
    public init() {}

    public var pinned: Bool { favorite || snippet || !boards.isEmpty }
}

public enum LibraryScope: Hashable {
    case history, favorites, snippets, board(String)

    public var title: String {
        switch self {
        case .history: return "History"
        case .favorites: return "Favorites"
        case .snippets: return "Snippets"
        case .board(let name): return name
        }
    }

    public func includes(_ clip: Clip) -> Bool {
        switch self {
        case .history: return true
        case .favorites: return clip.details.favorite
        case .snippets: return clip.details.snippet
        case .board(let name): return clip.details.boards.contains(name)
        }
    }
}

public enum LibraryError: String, Error {
    case boardName = "Choose a unique pinboard name with 1–60 characters."
    case missing = "This item is no longer available."
    case empty = "Enter some snippet text."
    case full = "Saved clips would exceed the size limit. Remove a pin or increase the limit."
}
