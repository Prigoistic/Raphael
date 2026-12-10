import SwiftUI

/// The name written with the broad nib. With `writes`, it writes itself once when it
/// appears (instantly under Reduce Motion) and is static afterwards.
struct RaphaelWordmark: View {
    var ink: Color = RaphaelIdentity.gold
    var writes = false

    static let speed: CGFloat = 1300

    var body: some View {
        Group {
            if writes {
                DrawIn(duration: RaphaelNib.name.duration(speed: Self.speed)) { canvas(time: $0) }
            } else {
                canvas(time: .infinity)
            }
        }
        .aspectRatio(RaphaelNib.name.box.width / RaphaelNib.name.box.height, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: "Raphael"))
        .accessibilityAddTraits(.isHeader)
    }

    private func canvas(time: Double) -> some View {
        Canvas { context, size in
            let written = RaphaelNib.name.ink(in: CGRect(origin: .zero, size: size), time: time, speed: Self.speed)
            for ribbon in written.ribbons { context.fill(Path(ribbon), with: .color(ink)) }
            context.stroke(Path(written.spine), with: .color(ink),
                           style: StrokeStyle(lineWidth: written.spineWidth, lineCap: .round, lineJoin: .round))
        }
    }
}

/// A one-time draw-in clock: `content` receives the seconds since `trigger` last
/// changed until `duration` passes, then the view stops updating.
struct DrawIn<Content: View>: View {
    var trigger: AnyHashable = 0
    let duration: Double
    @ViewBuilder var content: (Double) -> Content
    @State private var elapsed = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        content(elapsed)
            .task(id: trigger) {
                guard !reduceMotion else { elapsed = .infinity; return }
                let start = ContinuousClock.now
                elapsed = 0
                while elapsed < duration {
                    do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
                    elapsed = (ContinuousClock.now - start) / .seconds(1)
                }
            }
    }
}
