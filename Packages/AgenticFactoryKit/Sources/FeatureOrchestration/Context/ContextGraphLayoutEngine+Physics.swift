// ABOUTME: FeatureOrchestration/Context/ContextGraphLayoutEngine+Physics.swift
// ROLE: Неизолированный SIMD2-решатель физики раскладки графа контекста (Barnes-Hut, Spring, Collide, Radial) на @concurrent пуле.
// BOUNDARIES: Строго nonisolated value-типы без SwiftUI View и без зависимостей от @MainActor / Engine*.
// CONTEXT: Выносит тяжёлые вычисления warmup и пошаговой симуляции ContextGraphLayoutEngine с главного потока.

import Foundation
import simd

nonisolated enum ContextGraphPhysicsTokens {
    static let initialAlpha: Double = 1.0
    static let minAlpha: Double = 0.008
    static let alphaDecay: Double = 0.025
    static let velocityDecay: Double = 0.62
    static let repulsionStrength: Double = 2600.0
    static let barnesHutTheta: Double = 0.85
    static let barnesHutThreshold: Int = 150
    static let linkDistanceTierA: Double = 82.0
    static let linkDistanceTierB: Double = 124.0
    static let linkStrengthTierA: Double = 0.28
    static let linkStrengthTierB: Double = 0.10
    static let centerGravity: Double = 0.020
    static let radialOrbitStep: Double = 92.0
    static let radialStrength: Double = 0.045
    static let collidePadding: Double = 10.0
    static let collideStrength: Double = 0.42
    static let collidePairwiseLimit: Int = 450
    static let minDistanceSq: Double = 16.0
    static let minQuadSpan: Double = 100.0
    static let quadPadding: Double = 20.0
    static let minQuadHalfSize: Double = 1.0
    static let initialRingStep: Double = 24.0
    static let goldenAngle: Double = 2.399963229728653
    static let dragReheatAlpha: Double = 0.25
    static let maxBatchTicks: Int = 60
    static let largeGraphThreshold: Int = 120
    static let largeGraphWarmupTicks: Int = 40
    static let smallGraphWarmupTicks: Int = 18
    static let warmupYieldInterval: Int = 8
    static let tickIntervalMilliseconds = 16
    static let tickInterval: Duration = .milliseconds(tickIntervalMilliseconds)
    static let minCollisionDistance: Double = 0.5
    static let minRadialEpsilon: Double = 0.001
    static let halfFactor: Double = 0.5
}

nonisolated struct ContextGraphPhysicsEdge: Sendable {
    let source: Int
    let target: Int
    let isTierA: Bool
}

nonisolated struct ContextGraphPhysicsState: Sendable {
    var nodeIDs: [String] = []
    var edgeIDs: [String] = []
    var indexByID: [String: Int] = [:]
    var points: [SIMD2<Double>] = []
    var velocities: [SIMD2<Double>] = []
    var radii: [Double] = []
    var depths: [Int] = []
    var edges: [ContextGraphPhysicsEdge] = []
    var pinnedNodeIDs: Set<String> = []
    var draggedNodeID: String?
    var alpha: Double = 0
}

nonisolated enum ContextGraphPhysicsKernel: Sendable {
    @concurrent
    static func runWarmupBatch(
        _ initial: ContextGraphPhysicsState,
        iterations: Int
    ) async -> ContextGraphPhysicsState {
        var state = initial
        for tick in 0 ..< iterations where !Task.isCancelled && state.alpha >= ContextGraphPhysicsTokens.minAlpha {
            stepSimulation(&state)
            if state.nodeIDs.count > ContextGraphPhysicsTokens.largeGraphThreshold,
               (tick + 1).isMultiple(of: ContextGraphPhysicsTokens.warmupYieldInterval) {
                await Task.yield()
            }
        }
        return state
    }

    @concurrent
    static func runSingleTick(_ initial: ContextGraphPhysicsState) async -> ContextGraphPhysicsState {
        var state = initial
        if state.alpha >= ContextGraphPhysicsTokens.minAlpha {
            stepSimulation(&state)
        }
        return state
    }

    static func stepSimulation(_ state: inout ContextGraphPhysicsState) {
        let count = state.nodeIDs.count
        guard count > 0 else { return }
        applyRepulsion(&state, count: count)
        applyLinkSprings(&state)
        applyCollideForce(&state, count: count)
        applyRadialAndIntegrate(&state, count: count)
        state.alpha *= (1.0 - ContextGraphPhysicsTokens.alphaDecay)
    }

    private static func applyRepulsion(_ state: inout ContextGraphPhysicsState, count: Int) {
        if count <= ContextGraphPhysicsTokens.barnesHutThreshold {
            for i in 0 ..< count {
                for j in (i + 1) ..< count {
                    let delta = state.points[j] - state.points[i]
                    let distSq = max(ContextGraphPhysicsTokens.minDistanceSq, simd_length_squared(delta))
                    let force = (ContextGraphPhysicsTokens.repulsionStrength * state.alpha) / distSq
                    let impulse = (delta / sqrt(distSq)) * force
                    state.velocities[i] -= impulse
                    state.velocities[j] += impulse
                }
            }
        } else {
            applyBarnesHutRepulsion(&state)
        }
    }

    private static func applyLinkSprings(_ state: inout ContextGraphPhysicsState) {
        for edge in state.edges {
            let delta = state.points[edge.target] - state.points[edge.source]
            let dist = max(1.0, simd_length(delta))
            let targetDist = edge.isTierA
                ? ContextGraphPhysicsTokens.linkDistanceTierA
                : ContextGraphPhysicsTokens.linkDistanceTierB
            let strength = edge.isTierA
                ? ContextGraphPhysicsTokens.linkStrengthTierA
                : ContextGraphPhysicsTokens.linkStrengthTierB
            let impulse = delta * (((dist - targetDist) / dist) * strength * state.alpha)
            state.velocities[edge.source] += impulse
            state.velocities[edge.target] -= impulse
        }
    }

    private static func applyCollideForce(_ state: inout ContextGraphPhysicsState, count: Int) {
        guard count <= ContextGraphPhysicsTokens.collidePairwiseLimit else { return }
        for i in 0 ..< count {
            for j in (i + 1) ..< count {
                let delta = state.points[j] - state.points[i]
                let minDist = state.radii[i] + state.radii[j] + ContextGraphPhysicsTokens.collidePadding
                let distSq = simd_length_squared(delta)
                guard distSq < minDist * minDist else { continue }
                let dist = max(ContextGraphPhysicsTokens.minCollisionDistance, sqrt(distSq))
                let overlap = (minDist - dist) / dist * ContextGraphPhysicsTokens.collideStrength
                let push = delta * overlap
                state.velocities[i] -= push
                state.velocities[j] += push
            }
        }
    }

    private static func applyRadialAndIntegrate(_ state: inout ContextGraphPhysicsState, count: Int) {
        for i in 0 ..< count {
            let id = state.nodeIDs[i]
            if id == state.draggedNodeID || state.pinnedNodeIDs.contains(id) {
                state.velocities[i] = .zero
                continue
            }
            let pt = state.points[i]
            var vel = state.velocities[i]
            let targetRadius = Double(state.depths[i]) * ContextGraphPhysicsTokens.radialOrbitStep
            let currentRadius = simd_length(pt)
            if currentRadius > ContextGraphPhysicsTokens.minRadialEpsilon {
                let radialCorrection = (targetRadius - currentRadius) / currentRadius
                vel += pt * (radialCorrection * ContextGraphPhysicsTokens.radialStrength * state.alpha)
            }
            vel = (vel - pt * (ContextGraphPhysicsTokens.centerGravity * state.alpha))
                * ContextGraphPhysicsTokens.velocityDecay
            state.points[i] = pt + vel
            state.velocities[i] = vel
        }
    }

    private static func applyBarnesHutRepulsion(_ state: inout ContextGraphPhysicsState) {
        var minX = Double.greatestFiniteMagnitude
        var maxX = -Double.greatestFiniteMagnitude
        var minY = Double.greatestFiniteMagnitude
        var maxY = -Double.greatestFiniteMagnitude
        for pt in state.points {
            minX = min(minX, pt.x)
            maxX = max(maxX, pt.x)
            minY = min(minY, pt.y)
            maxY = max(maxY, pt.y)
        }
        let span = max(ContextGraphPhysicsTokens.minQuadSpan, max(maxX - minX, maxY - minY))
            + ContextGraphPhysicsTokens.quadPadding
        let root = ContextGraphQuadNode(
            center: SIMD2<Double>(
                (minX + maxX) * ContextGraphPhysicsTokens.halfFactor,
                (minY + maxY) * ContextGraphPhysicsTokens.halfFactor
            ),
            halfSize: span * ContextGraphPhysicsTokens.halfFactor
        )
        for index in state.points.indices {
            root.insert(
                index: index,
                point: state.points[index],
                minHalfSize: ContextGraphPhysicsTokens.minQuadHalfSize
            )
        }
        let strength = ContextGraphPhysicsTokens.repulsionStrength * state.alpha
        for index in state.points.indices {
            root.accumulateForce(
                for: state.points[index],
                index: index,
                theta: ContextGraphPhysicsTokens.barnesHutTheta,
                strength: strength,
                minDistanceSq: ContextGraphPhysicsTokens.minDistanceSq,
                velocity: &state.velocities[index]
            )
        }
    }
}

private final nonisolated class ContextGraphQuadNode {
    let center: SIMD2<Double>
    let halfSize: Double
    var mass: Int = 0
    var centerOfMass: SIMD2<Double> = .zero
    var occupantIndex: Int?
    var occupantPoint: SIMD2<Double> = .zero
    var children: [ContextGraphQuadNode]?

    init(center: SIMD2<Double>, halfSize: Double) {
        self.center = center
        self.halfSize = halfSize
    }

    func insert(index: Int, point: SIMD2<Double>, minHalfSize: Double) {
        let nextMass = mass + 1
        centerOfMass = (centerOfMass * Double(mass) + point) / Double(nextMass)
        mass = nextMass

        if children == nil, occupantIndex == nil {
            occupantIndex = index
            occupantPoint = point
            return
        }
        if children == nil, halfSize > minHalfSize {
            subdivide()
            if let existingIdx = occupantIndex {
                let existingPt = occupantPoint
                occupantIndex = nil
                insertIntoChild(index: existingIdx, point: existingPt, minHalfSize: minHalfSize)
            }
        }
        if children != nil {
            insertIntoChild(index: index, point: point, minHalfSize: minHalfSize)
        }
    }

    func accumulateForce(
        for point: SIMD2<Double>,
        index: Int,
        theta: Double,
        strength: Double,
        minDistanceSq: Double,
        velocity: inout SIMD2<Double>
    ) {
        guard mass > 0 else { return }
        if children == nil, occupantIndex == index, mass == 1 {
            return
        }

        let delta = centerOfMass - point
        let distSq = max(minDistanceSq, simd_length_squared(delta))
        let dist = sqrt(distSq)

        if children == nil || (halfSize * 2.0) / dist < theta {
            let force = (strength * Double(mass)) / distSq
            velocity -= (delta / dist) * force
        } else if let children {
            for child in children {
                child.accumulateForce(
                    for: point,
                    index: index,
                    theta: theta,
                    strength: strength,
                    minDistanceSq: minDistanceSq,
                    velocity: &velocity
                )
            }
        }
    }

    private func subdivide() {
        let q = halfSize * ContextGraphPhysicsTokens.halfFactor
        children = [
            ContextGraphQuadNode(center: center + SIMD2<Double>(-q, -q), halfSize: q),
            ContextGraphQuadNode(center: center + SIMD2<Double>(q, -q), halfSize: q),
            ContextGraphQuadNode(center: center + SIMD2<Double>(-q, q), halfSize: q),
            ContextGraphQuadNode(center: center + SIMD2<Double>(q, q), halfSize: q)
        ]
    }

    private func insertIntoChild(index: Int, point: SIMD2<Double>, minHalfSize: Double) {
        guard let children else { return }
        let right = point.x >= center.x ? 1 : 0
        let bottom = point.y >= center.y ? 2 : 0
        children[right + bottom].insert(index: index, point: point, minHalfSize: minHalfSize)
    }
}
