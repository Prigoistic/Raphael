import CoreGraphics

/// The archangel's wing, flat gold on a graphite tile. The app icon generator and the
/// in-app mark draw from this one definition, in a 100-unit box with y pointing down.
enum RaphaelWing {
    static let gold: (red: CGFloat, green: CGFloat, blue: CGFloat) = (0xd4 / 255, 0xb0 / 255, 0x6a / 255)
    static let tile: (red: CGFloat, green: CGFloat, blue: CGFloat) = (0x1c / 255, 0x1c / 255, 0x1e / 255)
    static let tileCornerRatio: CGFloat = 0.225
    static let hairlineAlpha: CGFloat = 0.1

    private typealias Curve = (CGPoint, CGPoint, CGPoint)

    private static let start = CGPoint(x: 18, y: 82)
    private static let feathers: [Curve] = [
        (CGPoint(x: 24, y: 56), CGPoint(x: 44, y: 30), CGPoint(x: 84, y: 16)),
        (CGPoint(x: 80, y: 24), CGPoint(x: 74, y: 30), CGPoint(x: 66, y: 34)),
        (CGPoint(x: 72, y: 35), CGPoint(x: 77, y: 34), CGPoint(x: 82, y: 32)),
        (CGPoint(x: 76, y: 42), CGPoint(x: 68, y: 48), CGPoint(x: 58, y: 51)),
        (CGPoint(x: 64, y: 53), CGPoint(x: 70, y: 53), CGPoint(x: 75, y: 52)),
        (CGPoint(x: 68, y: 62), CGPoint(x: 57, y: 68), CGPoint(x: 46, y: 69)),
        (CGPoint(x: 51, y: 72), CGPoint(x: 56, y: 73), CGPoint(x: 61, y: 73)),
        (CGPoint(x: 50, y: 80), CGPoint(x: 36, y: 83), CGPoint(x: 18, y: 82)),
    ]
    /// At 24 points and below the feathers merge into one blade so the shape stays legible.
    private static let blade: [Curve] = [
        (CGPoint(x: 26, y: 54), CGPoint(x: 46, y: 30), CGPoint(x: 84, y: 16)),
        (CGPoint(x: 74, y: 46), CGPoint(x: 52, y: 72), CGPoint(x: 18, y: 82)),
    ]

    /// The wing inside a tile occupying `rect`, drawn `pixels` wide on screen.
    static func path(in rect: CGRect, pixels: CGFloat) -> CGPath {
        let unit = rect.width / 100
        let transform = CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: unit, y: unit)
            .translatedBy(x: 4, y: 2)
            .scaledBy(x: 0.92, y: 0.92)
        let path = CGMutablePath()
        path.move(to: start, transform: transform)
        for (c1, c2, end) in pixels <= 24 ? blade : feathers {
            path.addCurve(to: end, control1: c1, control2: c2, transform: transform)
        }
        path.closeSubpath()
        return path
    }
}
