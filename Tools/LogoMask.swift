import AppKit
let source = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: "Assets/CocoPaste-logo.png")))!
let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 960, pixelsHigh: 960, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
let bytes = image.bitmapData!
for y in 0..<960 {
for x in 0..<960 {
let c = source.colorAt(x: x + 140, y: y + 170)!
let a = y + 170 < 750 ? (0.87 - c.greenComponent) / 0.74 : (y + 170 < 900 ? (0.90 - c.redComponent) / 0.46 : (c.greenComponent - c.redComponent - 0.1) / 0.4)
let offset = y * image.bytesPerRow + x * 4
bytes[offset] = 0; bytes[offset + 1] = 0; bytes[offset + 2] = 0; bytes[offset + 3] = UInt8(max(0, min(1, a)) * 255)
}
}
try! image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "Assets/CocoPaste-menu-template.png"))
