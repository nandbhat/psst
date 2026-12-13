import AppKit

/// Use the strongest hue from a small sRGB sample. Fixed shades keep the
/// white title readable even when the original app icon is very bright.
public enum IconTint {
    private static let shades = [
        0xD0374A, 0xBB520A, 0x986900, 0x537C12,
        0x21834D, 0x037F65, 0x007B83, 0x126FC1,
        0x4C59CE, 0x8141CA, 0xAD319D, 0xC42B74
    ]

    public static func color(for image: CGImage) -> NSColor? {
        let size = 20
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                      bytesPerRow: size * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                                          CGBitmapInfo.byteOrder32Big.rawValue),
              let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
        var weights = Array(repeating: 0.0, count: shades.count)
        for i in stride(from: 0, to: size * size * 4, by: 4) where bytes[i + 3] > 160 {
            let r = Double(bytes[i]), g = Double(bytes[i + 1]), b = Double(bytes[i + 2])
            let peak = max(r, g, b)
            let chroma = peak - min(r, g, b)
            guard chroma > 35 else { continue }
            let hue: Double
            if peak == r { hue = (g - b) / chroma + 6 }
            else if peak == g { hue = (b - r) / chroma + 2 }
            else { hue = (r - g) / chroma + 4 }
            weights[Int((hue * 2).rounded()) % shades.count] += chroma
        }
        guard let winner = weights.indices.max(by: { weights[$0] < weights[$1] }),
              weights[winner] > 1000, weights[winner] > weights.reduce(0, +) * 0.35 else { return nil }
        let rgb = shades[winner]
        return NSColor(srgbRed: CGFloat(rgb >> 16) / 255,
                       green: CGFloat((rgb >> 8) & 255) / 255,
                       blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}
