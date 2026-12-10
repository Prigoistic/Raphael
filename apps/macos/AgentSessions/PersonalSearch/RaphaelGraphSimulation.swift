import Foundation
import Combine
import os

/// Runs `RaphaelGraphLayout` on a background task and publishes frames until it comes to rest.
@MainActor
final class RaphaelGraphSimulation: ObservableObject {
    @Published private(set) var graph = RaphaelGraph()
    @Published private(set) var positions: [CGPoint] = []
    @Published private(set) var isRunning = false
    private(set) var ticks = 0
    private var indices: [String: Int] = [:]
    private var placed: [String: SIMD2<Double>] = [:]
    private var worker: Task<Void, Never>?
    private var generation = 0
    private let pins = OSAllocatedUnfairLock<[Int: SIMD2<Double>]>(initialState: [:])

    static let ticksPerFrame = 3
    static let frame = Duration.milliseconds(16)

    func index(of id: String) -> Int? { indices[id] }

    func show(_ next: RaphaelGraph) {
        let order = Dictionary(uniqueKeysWithValues: next.nodes.enumerated().map { ($1.id, $0) })
        let springs = next.edges.compactMap { edge in order[edge.from].flatMap { a in order[edge.to].map { (a, $0) } } }
        var known: [Int: SIMD2<Double>] = [:]
        for (i, node) in next.nodes.enumerated() { known[i] = placed[node.id] }
        let fresh = next.nodes.count - known.count
        let alpha = known.isEmpty ? 1 : min(1, 0.25 + Double(fresh) / Double(max(1, next.nodes.count)))
        graph = next
        indices = order
        let layout = RaphaelGraphLayout(count: next.nodes.count, springs: springs, placed: known, alpha: alpha)
        positions = layout.positions.map { CGPoint(x: $0.x, y: $0.y) }
        pins.withLock { $0 = [:] }
        run(layout)
    }

    func pin(_ index: Int, at point: CGPoint) {
        guard positions.indices.contains(index) else { return }
        pins.withLock { $0[index] = SIMD2(Double(point.x), Double(point.y)) }
        positions[index] = point
        if worker == nil { run(current(alpha: 0.3)) }
    }

    func release(_ index: Int) {
        pins.withLock { $0[index] = nil }
    }

    func stop() {
        worker?.cancel()
        worker = nil
        isRunning = false
    }

    private func current(alpha: Double) -> RaphaelGraphLayout {
        let springs = graph.edges.compactMap { edge in indices[edge.from].flatMap { a in indices[edge.to].map { (a, $0) } } }
        let placed = Dictionary(uniqueKeysWithValues: positions.enumerated().map { ($0, SIMD2(Double($1.x), Double($1.y))) })
        return RaphaelGraphLayout(count: positions.count, springs: springs, placed: placed, alpha: alpha)
    }

    private func run(_ start: RaphaelGraphLayout) {
        worker?.cancel()
        generation += 1
        let generation = generation
        let pins = pins
        let perFrame = Self.ticksPerFrame
        let frame = Self.frame
        isRunning = true
        worker = Task.detached(priority: .userInitiated) { [weak self] in
            var layout = start
            var ticks = 0
            while !Task.isCancelled {
                layout.pinned = pins.withLock { $0 }
                if !layout.pinned.isEmpty { layout.reheat(to: 0.12) }
                for _ in 0..<perFrame { layout.tick() }
                ticks += perFrame
                let points = layout.positions
                let done = layout.isAtRest
                await self?.publish(points, generation: generation, ticks: ticks, done: done)
                if done { return }
                try? await Task.sleep(for: frame)
            }
        }
    }

    private func publish(_ points: [SIMD2<Double>], generation: Int, ticks: Int, done: Bool) {
        guard generation == self.generation else { return }
        positions = points.map { CGPoint(x: $0.x, y: $0.y) }
        for (id, i) in indices { placed[id] = points[i] }
        self.ticks = ticks
        if done {
            worker = nil
            isRunning = false
        }
    }
}
