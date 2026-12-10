import AppKit

// Code-native artwork: the returning arch in ivory on a vermilion tile.
// Usage: swift generate_raphael_icon.swift /path/to/Assets.xcassets
let root = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "/tmp/raphael-icons")
let iconSet = root.appendingPathComponent("AppIcon.appiconset")
let markSet = root.appendingPathComponent("RaphaelMark.imageset")
try FileManager.default.createDirectory(at: iconSet, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: markSet, withIntermediateDirectories: true)

func rgba(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: red / 255, green: green / 255, blue: blue / 255, alpha: alpha)
}

func archPath() -> CGPath {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 8, y: 38))
    path.addLine(to: CGPoint(x: 8, y: 23))
    path.addArc(center: CGPoint(x: 24, y: 23), radius: 16, startAngle: .pi, endAngle: 2 * .pi, clockwise: false)
    path.addLine(to: CGPoint(x: 40, y: 38))
    path.move(to: CGPoint(x: 16, y: 38))
    path.addLine(to: CGPoint(x: 16, y: 23))
    path.addArc(center: CGPoint(x: 24, y: 23), radius: 8, startAngle: .pi, endAngle: 2 * .pi, clockwise: false)
    path.addLine(to: CGPoint(x: 32, y: 30))
    path.addArc(center: CGPoint(x: 26, y: 30), radius: 6, startAngle: 0, endAngle: .pi, clockwise: false)
    path.addLine(to: CGPoint(x: 20, y: 25))
    return path
}

func drawIcon(size: Int, to path: URL) throws {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                            bytesPerRow: size * 4, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let unit = CGFloat(size) / 1024
    context.scaleBy(x: unit, y: unit)
    context.translateBy(x: 0, y: 1024)
    context.scaleBy(x: 1, y: -1)

    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10 * unit), blur: 24 * unit, color: rgba(60, 12, 6, 0.35))
    context.addPath(tile)
    context.setFillColor(rgba(179, 54, 31))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(tile)
    context.clip()
    let body = CGGradient(colorsSpace: space, colors: [rgba(226, 88, 58), rgba(179, 54, 31), rgba(111, 26, 16)] as CFArray, locations: [0, 0.55, 1])!
    context.drawLinearGradient(body, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
    let sheen = CGGradient(colorsSpace: space, colors: [rgba(255, 255, 255, 0.28), rgba(255, 255, 255, 0)] as CFArray, locations: [0, 1])!
    context.drawRadialGradient(sheen, startCenter: CGPoint(x: 347, y: 141), startRadius: 0, endCenter: CGPoint(x: 347, y: 141), endRadius: 680, options: [])
    context.restoreGState()

    context.addPath(CGPath(roundedRect: CGRect(x: 101.5, y: 101.5, width: 821, height: 821), cornerWidth: 184, cornerHeight: 184, transform: nil))
    context.setStrokeColor(rgba(255, 255, 255, 0.25))
    context.setLineWidth(3)
    context.strokePath()

    let small = size <= 64
    context.saveGState()
    context.translateBy(x: 512, y: 530)
    context.scaleBy(x: 13.2, y: 13.2)
    context.translateBy(x: -24, y: -23)
    context.addPath(archPath())
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.setLineWidth(small ? 3.6 : 3.1)
    if !small {
        context.setShadow(offset: CGSize(width: 0, height: -22 * unit), blur: 44 * unit, color: rgba(58, 10, 4, 0.45))
    }
    context.setStrokeColor(rgba(255, 246, 240))
    context.strokePath()
    context.restoreGState()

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
