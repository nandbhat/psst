// Render the original CocoPaste mark at each macOS icon resolution.
import CoreGraphics
import Foundation
import ImageIO

let output = URL(fileURLWithPath: CommandLine.arguments[1])
let types = [16: ["icp4", "ic11"], 32: ["icp5", "ic12"], 128: ["ic07", "ic13"],
             256: ["ic08", "ic14"], 512: ["ic09", "ic10"]]
var icons = Data()

func chunk(_ type: String, _ data: Data) -> Data {
    var length = UInt32(data.count + 8).bigEndian
    return Data(type.utf8) + Data(bytes: &length, count: 4) + data
}
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: Int) -> CGColor {
    let c = [16, 8, 0].map { CGFloat((hex >> $0) & 255) / 255 }
    return CGColor(colorSpace: rgb, components: c + [1])!
}

for size in [16, 32, 128, 256, 512] {
    for density in [1, 2] {
        let pixels = size * density
        let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                bytesPerRow: 0, space: rgb,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let scale = CGFloat(pixels) / 1024
        context.scaleBy(x: scale, y: scale)
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
            CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h),
                   cornerWidth: r, cornerHeight: r, transform: nil)
        }
        let tile = rect(92, 92, 840, 840, 192)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -12 * scale), blur: 24 * scale,
                          color: color(0x15113b).copy(alpha: 0.3))
        context.addPath(tile)
        context.fillPath()
        context.restoreGState()
        context.addPath(tile)
        context.clip()
        let gradient = CGGradient(colorsSpace: rgb, colors: [color(0x7165fa), color(0x302395)] as CFArray,
                                  locations: [0, 1])!
        context.drawLinearGradient(gradient, start: CGPoint(x: 320, y: 932),
                                   end: CGPoint(x: 740, y: 92), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        context.saveGState()
        context.translateBy(x: 512, y: 510)
        context.rotate(by: 0.18)
        context.setFillColor(color(0x68e6cd))
        context.addPath(rect(-274, -158, 548, 384, 92))
        context.fillPath()
        context.restoreGState()
        let bubble = CGMutablePath()
        bubble.addPath(rect(242, 318, 540, 352, 88))
        bubble.move(to: CGPoint(x: 344, y: 342))
        bubble.addLine(to: CGPoint(x: 344, y: 236))
        bubble.addQuadCurve(to: CGPoint(x: 368, y: 226), control: CGPoint(x: 344, y: 210))
        bubble.addLine(to: CGPoint(x: 510, y: 342))
        bubble.closeSubpath()
        context.setFillColor(color(0xffffff))
        context.setShadow(offset: CGSize(width: 0, height: -8 * scale), blur: 22 * scale,
                          color: color(0x180d5a).copy(alpha: 0.32))
        context.addPath(bubble)
        context.fillPath()
        context.setShadow(offset: .zero, blur: 0, color: nil)
        context.setFillColor(color(0x4032b6))
        for x in [384, 512, 640] {
            context.fillEllipse(in: CGRect(x: x - 39, y: 455, width: 78, height: 78))
        }
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(destination))
        icons.append(chunk(types[size]![density - 1], data as Data))
    }
}
try chunk("icns", icons).write(to: output)
