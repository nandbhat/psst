import Foundation

public enum PanelLayout {
    public static func frame(in screen: CGRect, preview: Bool = false, inspecting: Bool = false) -> CGRect {
        screen.insetBy(dx: 12, dy: 12).divided(atDistance: inspecting ? 540 : (preview ? 376 : 252), from: .minYEdge).slice
    }

    public static func stackHeight(count: Int) -> CGFloat {
        154 + CGFloat(min(5, max(0, count))) * 34
    }

    public static func next(_ selection: Int, by delta: Int, count: Int) -> Int {
        max(0, min(selection + delta, count - 1))
    }
}
