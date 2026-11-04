import AppKit
import CoreText

// Code-native artwork: a Roman serif monogram on an oxblood seal.
// Usage: swift generate_raphael_icon.swift /path/to/Assets.xcassets
let root = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "/tmp/raphael-icons")
let iconSet = root.appendingPathComponent("AppIcon.appiconset")
let markSet = root.appendingPathComponent("RaphaelMark.imageset")
try FileManager.default.createDirectory(at: iconSet, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: markSet, withIntermediateDirectories: true)

func rgba(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: red / 255, green: green / 255, blue: blue / 255, alpha: alpha)
}

func drawIcon(size: Int, to path: URL) throws {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                            bytesPerRow: size * 4, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    context.setFillColor(rgba(92, 39, 48))
    context.addPath(CGPath(roundedRect: CGRect(x: 64, y: 64, width: 896, height: 896),
                           cornerWidth: 200, cornerHeight: 200, transform: nil))
    context.fillPath()
    context.setStrokeColor(rgba(210, 183, 137, 0.6))
    context.setLineWidth(3)
    context.addPath(CGPath(roundedRect: CGRect(x: 105, y: 105, width: 814, height: 814),
                           cornerWidth: 163, cornerHeight: 163, transform: nil))
    context.strokePath()
    let font = CTFontCreateWithName("Baskerville-SemiBold" as CFString, 820, nil)
    let attributes: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): rgba(246, 234, 212)
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: "R", attributes: attributes))
    let bounds = CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds])
    context.textPosition = CGPoint(x: (1024 - bounds.width) / 2 - bounds.minX,
                                   y: (1024 - bounds.height) / 2 - bounds.minY)
    CTLineDraw(line, context)
    let bitmap = NSBitmapImageRep(cgImage: context.makeImage()!)
    try bitmap.representation(using: .png, properties: [:])!.write(to: path)
}

var entries: [[String: String]] = []
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let filename = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try drawIcon(size: size * scale, to: iconSet.appendingPathComponent(filename))
        entries.append(["filename": filename, "idiom": "mac", "scale": "\(scale)x", "size": "\(size)x\(size)"])
    }
}
let iconMetadata: [String: Any] = ["images": entries, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: iconMetadata, options: [.prettyPrinted, .sortedKeys])
    .write(to: iconSet.appendingPathComponent("Contents.json"))
try drawIcon(size: 256, to: markSet.appendingPathComponent("raphael-mark.png"))
let markMetadata: [String: Any] = ["images": [["filename": "raphael-mark.png", "idiom": "universal", "scale": "1x"]],
                                  "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: markMetadata, options: [.prettyPrinted, .sortedKeys])
    .write(to: markSet.appendingPathComponent("Contents.json"))
print("Generated Raphael icon sizes and in-app mark at \(root.path)")
