import Foundation

public enum PanelLayout {
    public static func isCompactInspection(text: String, hasMedia: Bool) -> Bool {
        let sample = text.prefix(241)
        return !hasMedia && sample.count <= 240 && sample.filter(\.isNewline).count < 5
    }

    public static func frame(in screen: CGRect, preview: Bool = false, inspecting: Bool = false, compactInspection: Bool = false) -> CGRect {
        screen.insetBy(dx: 12, dy: 12).divided(atDistance: inspecting ? (compactInspection ? 308 : 540) : (preview ? 432 : 308), from: .minYEdge).slice
    }

    public static func noticeFrame(size: CGSize, stack: CGRect, screen: CGRect) -> CGRect {
        let bounds = screen.insetBy(dx: 8, dy: 8)
        let below = stack.minY - size.height - 10
        let y = below >= bounds.minY ? below : stack.maxY + 10
        return CGRect(x: max(bounds.minX, min(stack.midX - size.width / 2, bounds.maxX - size.width)),
                      y: max(bounds.minY, min(y, bounds.maxY - size.height)),
                      width: size.width, height: size.height)
    }

    public static func stackHeight(count: Int) -> CGFloat {
        154 + CGFloat(min(5, max(0, count))) * 34
    }

    public static func next(_ selection: Int, by delta: Int, count: Int) -> Int {
        max(0, min(selection + delta, count - 1))
    }
}
