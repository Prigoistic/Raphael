import AppKit

// The R of the name, written in gold with the broad nib on an umber tile.
// Usage (from apps/macos):
//   swiftc -parse-as-library AgentSessions/Utilities/RaphaelNib.swift scripts/generate_raphael_icon.swift -o "$TMPDIR/raphael-icon"
//   "$TMPDIR/raphael-icon" AgentSessions/Assets.xcassets
@main
struct RaphaelIconGenerator {
    static func rgba(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
                blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
    }

    /// Smaller icons get a broader nib so the R stays legible.
    static func nibWidth(pixels: Int) -> CGFloat {
        pixels <= 32 ? 34 : pixels <= 64 ? 26 : 22
    }

    static func drawIcon(pixels: Int, to url: URL) throws {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: pixels * 4,
                                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let unit = CGFloat(pixels) / 1024
        context.scaleBy(x: unit, y: unit)
        context.translateBy(x: 0, y: 1024)
        context.scaleBy(x: 1, y: -1)

        let tileRect = CGRect(x: 100, y: 100, width: 824, height: 824)
        let tile = CGPath(roundedRect: tileRect, cornerWidth: 185, cornerHeight: 185, transform: nil)
        context.saveGState()
        if pixels > 64 {
            context.setShadow(offset: CGSize(width: 0, height: -10 * unit), blur: 24 * unit, color: rgba(0x000000, 0.45))
        }
        context.addPath(tile)
        context.setFillColor(rgba(0x140d08))
        context.fillPath()
        context.restoreGState()

        context.saveGState()
        context.addPath(tile)
        context.clip()
        let umber = CGGradient(colorsSpace: space, colors: [rgba(0x2b1c12), rgba(0x140d08)] as CFArray, locations: [0, 1])!
        context.drawLinearGradient(umber, start: CGPoint(x: 512, y: tileRect.minY), end: CGPoint(x: 512, y: tileRect.maxY), options: [])
        context.restoreGState()

        if pixels > 16 {
            let frame = tileRect.insetBy(dx: tileRect.width * 0.09, dy: tileRect.height * 0.09)
            context.setStrokeColor(rgba(0xd2ae66, 0.35))
            context.setLineWidth(max(tileRect.width * 0.012, 1 / unit))
            context.stroke(frame)
        }

        let gold = rgba(0xd2ae66)
        let pad = tileRect.width * (pixels <= 32 ? 0.14 : 0.2)
        let written = RaphaelNib.initial(width: nibWidth(pixels: pixels)).ink(in: tileRect.insetBy(dx: pad, dy: pad))
        context.setFillColor(gold)
        for ribbon in written.ribbons {
            context.addPath(ribbon)
            context.fillPath()
        }
        context.addPath(written.spine)
        context.setStrokeColor(gold)
        context.setLineWidth(written.spineWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.strokePath()

        let bitmap = NSBitmapImageRep(cgImage: context.makeImage()!)
        try bitmap.representation(using: .png, properties: [:])!.write(to: url)
    }

    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "/tmp/raphael-icons")
        let iconSet = root.appendingPathComponent("AppIcon.appiconset")
        let markSet = root.appendingPathComponent("RaphaelMark.imageset")
        try FileManager.default.createDirectory(at: iconSet, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: markSet, withIntermediateDirectories: true)
        var entries: [[String: String]] = []
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let filename = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
                try drawIcon(pixels: size * scale, to: iconSet.appendingPathComponent(filename))
                entries.append(["filename": filename, "idiom": "mac", "scale": "\(scale)x", "size": "\(size)x\(size)"])
            }
        }
        let iconMetadata: [String: Any] = ["images": entries, "info": ["author": "xcode", "version": 1]]
        try JSONSerialization.data(withJSONObject: iconMetadata, options: [.prettyPrinted, .sortedKeys])
            .write(to: iconSet.appendingPathComponent("Contents.json"))
        try drawIcon(pixels: 256, to: markSet.appendingPathComponent("raphael-mark.png"))
        let markMetadata: [String: Any] = ["images": [["filename": "raphael-mark.png", "idiom": "universal", "scale": "1x"]],
                                          "info": ["author": "xcode", "version": 1]]
        try JSONSerialization.data(withJSONObject: markMetadata, options: [.prettyPrinted, .sortedKeys])
            .write(to: markSet.appendingPathComponent("Contents.json"))
        print("Generated Raphael icon sizes and in-app mark at \(root.path)")
    }
}
