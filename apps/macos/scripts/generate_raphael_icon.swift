import AppKit

// The gold wing on a graphite tile. Usage (from apps/macos):
//   swiftc -parse-as-library AgentSessions/Utilities/RaphaelWing.swift scripts/generate_raphael_icon.swift -o "$TMPDIR/raphael-icon"
//   "$TMPDIR/raphael-icon" AgentSessions/Assets.xcassets
@main
struct RaphaelIconGenerator {
    static func colour(_ rgb: (red: CGFloat, green: CGFloat, blue: CGFloat), _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: alpha)
    }

    /// `inset` is the tile's margin on the canvas: macOS icons sit an 824 tile on 1024; the in-app mark fills its canvas.
    static func draw(pixels: Int, inset: CGFloat, to url: URL) throws {
        let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: pixels * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let size = CGFloat(pixels)
        context.translateBy(x: 0, y: size)
        context.scaleBy(x: 1, y: -1)

        let tileRect = CGRect(x: 0, y: 0, width: size, height: size).insetBy(dx: size * inset, dy: size * inset)
        let radius = tileRect.width * RaphaelWing.tileCornerRatio
        context.addPath(CGPath(roundedRect: tileRect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.setFillColor(colour(RaphaelWing.tile))
        context.fillPath()

        let hairline = tileRect.insetBy(dx: 0.5, dy: 0.5)
        context.addPath(CGPath(roundedRect: hairline, cornerWidth: radius - 0.5, cornerHeight: radius - 0.5, transform: nil))
        context.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: RaphaelWing.hairlineAlpha))
        context.setLineWidth(1)
        context.strokePath()

        context.addPath(RaphaelWing.path(in: tileRect, pixels: tileRect.width))
        context.setFillColor(colour(RaphaelWing.gold))
        context.fillPath()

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
                try draw(pixels: size * scale, inset: 100 / 1024, to: iconSet.appendingPathComponent(filename))
                entries.append(["filename": filename, "idiom": "mac", "scale": "\(scale)x", "size": "\(size)x\(size)"])
            }
        }
        let iconMetadata: [String: Any] = ["images": entries, "info": ["author": "xcode", "version": 1]]
        try JSONSerialization.data(withJSONObject: iconMetadata, options: [.prettyPrinted, .sortedKeys])
            .write(to: iconSet.appendingPathComponent("Contents.json"))
        try draw(pixels: 256, inset: 0, to: markSet.appendingPathComponent("raphael-mark.png"))
        let markMetadata: [String: Any] = ["images": [["filename": "raphael-mark.png", "idiom": "universal", "scale": "1x"]],
                                          "info": ["author": "xcode", "version": 1]]
        try JSONSerialization.data(withJSONObject: markMetadata, options: [.prettyPrinted, .sortedKeys])
            .write(to: markSet.appendingPathComponent("Contents.json"))
        print("Generated Raphael icon sizes and in-app mark at \(root.path)")
    }
}
