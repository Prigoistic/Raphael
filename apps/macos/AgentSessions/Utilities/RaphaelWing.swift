import CoreGraphics
import Foundation

/// The website's broad nib (`apps/web/pen.mjs`, `scribe.mjs`): centreline strokes in
/// writing order, pulled through a nib held at a fixed angle. Shared by the in-app
/// name and the icon generator.
struct RaphaelNib: Sendable {
    static let nameStrokes = [
        "M44 40 C 54 26, 64 20, 70 26 C 70 80, 64 150, 54 202",
        "M66 30 C 116 6, 170 26, 160 70 C 152 104, 108 114, 70 108",
        "M82 110 C 104 126, 120 162, 132 188 C 140 204, 156 206, 172 194",
        "M246 104 C 224 86, 190 94, 186 138 C 183 178, 210 206, 236 178 C 244 166, 248 140, 250 96",
        "M250 96 C 247 140, 244 186, 256 201 C 262 208, 276 201, 286 188",
        "M290 112 C 300 98, 310 92, 318 96 C 316 160, 312 230, 304 284",
        "M316 124 C 336 94, 378 90, 384 132 C 390 176, 356 210, 318 192",
        "M392 40 C 406 20, 426 14, 428 30 C 426 90, 420 150, 412 202",
        "M420 140 C 434 106, 458 90, 474 100 C 486 110, 480 160, 478 186 C 477 202, 490 208, 506 194",
        "M574 104 C 552 86, 518 94, 514 138 C 511 178, 538 206, 564 178 C 572 166, 576 140, 578 96",
        "M578 96 C 575 140, 572 186, 584 201 C 590 208, 604 201, 614 188",
        "M624 160 C 652 156, 682 140, 678 112 C 674 92, 642 92, 630 120 C 618 150, 628 196, 660 200 C 676 202, 688 194, 696 184",
        "M708 38 C 720 22, 734 16, 736 24 C 732 80, 726 150, 728 188 C 730 206, 750 206, 770 188",
    ]

    /// "Raphael" as the website writes it.
    static let name = RaphaelNib(strokes: nameStrokes, box: CGRect(x: 30, y: 10, width: 760, height: 280), slant: 0.18, width: 15)

    /// The icon's R: the name's first three strokes, slanted less and boxed tighter.
    static func initial(width: CGFloat) -> RaphaelNib {
        RaphaelNib(strokes: Array(nameStrokes.prefix(3)), box: CGRect(x: 30, y: 0, width: 170, height: 215), slant: 0.12, width: width)
    }

    struct Stroke: Sendable {
        let points: [CGPoint]
        let length: CGFloat
    }

    let strokes: [Stroke]
    let box: CGRect
    let width: CGFloat
    var angle: CGFloat = 38 * .pi / 180

    static let step: CGFloat = 1.2
    static let pause: Double = 0.07

    init(strokes: [String], box: CGRect, slant: CGFloat, width: CGFloat) {
        self.box = box
        self.width = width
        self.strokes = strokes.map { path in
            let points = Self.resample(Self.cubics(path), step: Self.step).map { CGPoint(x: $0.x - ($0.y - 200) * slant, y: $0.y) }
            return Stroke(points: points, length: CGFloat(points.count - 1) * Self.step)
        }
    }

    /// Seconds to write every stroke at `speed` box units per second, pauses included.
    func duration(speed: CGFloat) -> Double {
        strokes.reduce(0) { $0 + Double($1.length / speed) + Self.pause }
    }

    /// The written ink at `time` seconds: one filled ribbon per stroke and its hairline spine,
    /// fitted into `rect` (y down).
    func ink(in rect: CGRect, time: Double = .infinity, speed: CGFloat = 1050) -> (ribbons: [CGPath], spine: CGPath, spineWidth: CGFloat) {
        let k = min(rect.width / box.width, rect.height / box.height)
        let origin = CGPoint(x: rect.midX - box.midX * k, y: rect.midY - box.midY * k)
        let nib = CGVector(dx: cos(angle) * width * k / 2, dy: -sin(angle) * width * k / 2)
        var ribbons: [CGPath] = []
        let spine = CGMutablePath()
        var start = 0.0
        for stroke in strokes {
            let duration = Double(stroke.length / speed)
            let t = min(1, max(0, (time - start) / duration))
            start += duration + Self.pause
            guard t > 0 else { break }
            let eased = t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
            let count = max(1, Int(eased * Double(stroke.points.count - 1))) + 1
            let points = stroke.points.prefix(count).map { CGPoint(x: origin.x + $0.x * k, y: origin.y + $0.y * k) }
            let ribbon = CGMutablePath()
            ribbon.addLines(between: points.map { CGPoint(x: $0.x + nib.dx, y: $0.y + nib.dy) }
                + points.reversed().map { CGPoint(x: $0.x - nib.dx, y: $0.y - nib.dy) })
            ribbon.closeSubpath()
            ribbons.append(ribbon)
            spine.addLines(between: points)
        }
        return (ribbons, spine, max(0.5, k * 1.1))
    }

    private static func cubics(_ path: String) -> [[CGPoint]] {
        let numbers = path.split(whereSeparator: { " ,MC".contains($0) }).compactMap { Double($0) }
        let points = stride(from: 0, to: numbers.count - 1, by: 2).map { CGPoint(x: numbers[$0], y: numbers[$0 + 1]) }
        return stride(from: 0, to: points.count - 3, by: 3).map { Array(points[$0...$0 + 3]) }
    }

    private static func resample(_ segments: [[CGPoint]], step: CGFloat) -> [CGPoint] {
        var dense: [CGPoint] = []
        for c in segments {
            for i in (dense.isEmpty ? 0 : 1)...256 {
                let t = CGFloat(i) / 256, u = 1 - t
                let a = u * u * u, b = 3 * u * u * t, d = 3 * u * t * t, e = t * t * t
                dense.append(CGPoint(x: a * c[0].x + b * c[1].x + d * c[2].x + e * c[3].x,
                                     y: a * c[0].y + b * c[1].y + d * c[2].y + e * c[3].y))
            }
        }
        guard var previous = dense.first else { return [] }
        var output = [previous]
        var travelled: CGFloat = 0
        for point in dense.dropFirst() {
            var segment = hypot(point.x - previous.x, point.y - previous.y)
            while travelled + segment >= step {
                let f = (step - travelled) / segment
                previous = CGPoint(x: previous.x + (point.x - previous.x) * f, y: previous.y + (point.y - previous.y) * f)
                output.append(previous)
                segment = hypot(point.x - previous.x, point.y - previous.y)
                travelled = 0
            }
            travelled += segment
            previous = point
        }
        return output
    }
}
