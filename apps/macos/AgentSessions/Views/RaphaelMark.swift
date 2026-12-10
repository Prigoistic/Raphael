import SwiftUI

/// The gold wing on its graphite tile, drawn from `RaphaelWing` at any size.
struct RaphaelMark: View {
    var size: CGFloat = 20

    var body: some View {
        let radius = size * RaphaelWing.tileCornerRatio
        let wing = Path(RaphaelWing.path(in: CGRect(x: 0, y: 0, width: size, height: size), pixels: size))
        ZStack {
            RoundedRectangle(cornerRadius: radius).fill(Self.colour(RaphaelWing.tile))
            RoundedRectangle(cornerRadius: radius).strokeBorder(.white.opacity(RaphaelWing.hairlineAlpha), lineWidth: 1)
            wing.fill(Self.colour(RaphaelWing.gold))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private static func colour(_ rgb: (red: CGFloat, green: CGFloat, blue: CGFloat)) -> Color {
        Color(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

/// The mark and the name in the system font.
struct RaphaelBrand: View {
    var markSize: CGFloat = 20
    var textSize: CGFloat = 16

    var body: some View {
        HStack(spacing: LayoutTokens.sm) {
            RaphaelMark(size: markSize)
            Text(verbatim: "Raphael").font(.system(size: textSize, weight: .medium))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
