public enum PasteSeparator: String, CaseIterable {
    case newline = "Newline"
    case space = "Space"
    case tab = "Tab"
    case comma = "Comma"
    case none = "None"
    case custom = "Custom"

    public func value(custom: String) -> String {
        switch self {
        case .newline: return "\n"
        case .space: return " "
        case .tab: return "\t"
        case .comma: return ","
        case .none: return ""
        case .custom: return custom
        }
    }
}
