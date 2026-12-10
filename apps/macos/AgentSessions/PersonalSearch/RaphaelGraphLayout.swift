import Foundation

/// Force-directed layout: pairwise repulsion, spring edges and a pull to the origin,
/// cooled until the mean kinetic energy falls below `restEnergy`.
struct RaphaelGraphLayout: Sendable {
    struct Parameters: Sendable {
        var repulsion = 220.0
        var springLength = 34.0
        var springStrength = 0.5
        var centring = 0.1
        var velocityDecay = 0.4
        var alphaDecay = 0.0228
        var restEnergy = 0.0004
    }

    var parameters = Parameters()
    private(set) var positions: [SIMD2<Double>]
    private var velocities: [SIMD2<Double>]
    private let springs: [(Int, Int)]
    private let degrees: [Double]
    private(set) var alpha: Double
    private(set) var energy = Double.infinity
    var pinned: [Int: SIMD2<Double>] = [:]

    var isAtRest: Bool { pinned.isEmpty && energy < parameters.restEnergy }

    init(count: Int, springs: [(Int, Int)], placed: [Int: SIMD2<Double>] = [:], alpha: Double = 1) {
        self.springs = springs.filter { $0.0 != $0.1 && $0.0 < count && $0.1 < count }
        var degrees = [Double](repeating: 0, count: count)
        for (a, b) in self.springs { degrees[a] += 1; degrees[b] += 1 }
        self.degrees = degrees
        self.alpha = alpha
        velocities = Array(repeating: .zero, count: count)
        positions = Array(repeating: .zero, count: count)
        var neighbours = [[Int]](repeating: [], count: count)
        for (a, b) in self.springs { neighbours[a].append(b); neighbours[b].append(a) }
        for i in 0..<count {
            if let point = placed[i] { positions[i] = point; continue }
            let angle = Double(i) * 2.399963229728653
            let spiral = SIMD2(cos(angle), sin(angle)) * (8 * (Double(i) + 0.5).squareRoot())
            if let anchor = neighbours[i].lazy.compactMap({ placed[$0] }).first {
                positions[i] = anchor + spiral / (Double(i) + 0.5).squareRoot()
            } else {
                positions[i] = spiral
            }
        }
    }

    mutating func reheat(to value: Double) {
        alpha = max(alpha, value)
        energy = .infinity
    }

    @discardableResult
    mutating func tick() -> Double {
        let count = positions.count
        guard count > 0 else { energy = 0; return 0 }
        let p = parameters
        for i in 0..<count {
            for j in (i + 1)..<count {
                var delta = positions[i] - positions[j]
                var distance2 = (delta * delta).sum()
                if distance2 < 1e-6 {
                    delta = SIMD2(Double(i - j) * 1e-3, 1e-3)
                    distance2 = (delta * delta).sum()
                }
                let push = delta * (p.repulsion * alpha / max(distance2, 4))
                velocities[i] += push
                velocities[j] -= push
            }
        }
        for (a, b) in springs {
            let delta = positions[b] + velocities[b] - positions[a] - velocities[a]
            let length = max((delta * delta).sum().squareRoot(), 1e-6)
            let pull = delta * ((length - p.springLength) / length * p.springStrength * alpha / max(1, min(degrees[a], degrees[b])))
            let bias = degrees[a] / (degrees[a] + degrees[b])
            velocities[b] -= pull * bias
            velocities[a] += pull * (1 - bias)
        }
        var kinetic = 0.0
        for i in 0..<count {
            if let pin = pinned[i] {
                positions[i] = pin
                velocities[i] = .zero
                continue
            }
            velocities[i] -= positions[i] * (p.centring * alpha)
            velocities[i] *= 1 - p.velocityDecay
            positions[i] += velocities[i]
            kinetic += (velocities[i] * velocities[i]).sum()
        }
        alpha -= alpha * p.alphaDecay
        energy = kinetic / Double(count)
        return energy
    }
}
