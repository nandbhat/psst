import AppKit
import ClipboardCore

extension HistoryChecks {
    static func testIconTint() {
        func tint(_ color: NSColor, fraction: CGFloat = 1) -> NSColor? {
            let ctx = CGContext(data: nil, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
            ctx.setFillColor(color.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: 20, height: 20 * fraction))
            return IconTint.color(for: ctx.makeImage()!)
        }
        precondition(tint(.gray) == nil && tint(.white) == nil)
        let red = tint(.red, fraction: 0.25)!
        precondition(red.redComponent > red.blueComponent && red.redComponent > red.greenComponent)
        func linear(_ x: CGFloat) -> Double {
            x <= 0.04045 ? Double(x) / 12.92 : pow((Double(x) + 0.055) / 1.055, 2.4)
        }
        let rainbow = CGContext(data: nil, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for (i, color) in [NSColor.red, .green, .blue, .yellow].enumerated() {
            rainbow.setFillColor(color.cgColor)
            rainbow.fill(CGRect(x: i * 5, y: 0, width: 5, height: 20))
        }
        precondition(IconTint.color(for: rainbow.makeImage()!) == nil)
        var colors = Set<NSColor>()
        for i in 0..<12 {
            let c = tint(NSColor(hue: CGFloat(i) / 12, saturation: 1, brightness: 1, alpha: 1))!
            colors.insert(c)
            let luminance = 0.2126 * linear(c.redComponent) + 0.7152 * linear(c.greenComponent)
                + 0.0722 * linear(c.blueComponent)
            precondition(1.05 / (0.05 + luminance) >= 4.5)
        }
        precondition(colors.count == 12)
    }
}
