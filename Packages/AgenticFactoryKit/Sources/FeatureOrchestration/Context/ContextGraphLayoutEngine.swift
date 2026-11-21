// ABOUTME: FeatureOrchestration/Context/ContextGraphLayoutEngine.swift
// ROLE: Векторизованный SIMD2 Barnes-Hut + Spring + Collide + Radial движок раскладки узлов с постоянным Pin и засыпанием при сходимости.
// BOUNDARIES: Чистый @MainActor @Observable движок координат без SwiftUI View-кода и импортов Engine*.
// CONTEXT: Вычисляет стабильные позиции узлов ContextGraphCanvasView с 0% CPU в покое и без наложения кружков.

import Domain
import simd
import SwiftUI

// MARK: - Локальный движок раскладки (SIMD2 Barnes-Hut + Spring + Collide + Radial)

@MainActor
@Observable
final class ContextGraphLayoutEngine {
    private enum Tokens {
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

    private(set) var positions: [String: CGPoint] = [:]
    private(set) var pinnedNodeIDs: Set<String> = []
    private(set) var isSettled: Bool = true

    @ObservationIgnored private var nodeIDs: [String] = []
    @ObservationIgnored private var edgeIDs: [String] = []
    @ObservationIgnored private var indexByID: [String: Int] = [:]
    @ObservationIgnored private var points: [SIMD2<Double>] = []
    @ObservationIgnored private var velocities: [SIMD2<Double>] = []
    @ObservationIgnored private var radii: [Double] = []
    @ObservationIgnored private var depths: [Int] = []
    @ObservationIgnored private var edges: [(source: Int, target: Int, isTierA: Bool)] = []
    @ObservationIgnored private var draggedNodeID: String?
    @ObservationIgnored private var alpha: Double = 0
    @ObservationIgnored private var simulationTask: Task<Void, Never>?

    func sync(scene: ContextGraphProjectedScene) {
        let newIDs = scene.visibleNodes.map(\.id)
        let newEdgeIDs = scene.visibleEdges.map(\.id)
        let newRadii = scene.visibleNodes.map { node in
            Double(ContextGraphCanvasRenderer.nodeRadius(for: node))
        }
        let newDepths = scene.visibleNodes.map(\.node.treeDepth)
        let topologyChanged = newIDs != nodeIDs || newEdgeIDs != edgeIDs
        let radiiChanged = newRadii != radii

        guard topologyChanged || radiiChanged else { return }

        if !topologyChanged {
            radii = newRadii
            depths = newDepths
            reheat(to: Tokens.dragReheatAlpha)
            return
        }

        var oldPointsByID: [String: SIMD2<Double>] = [:]
        var oldVelocitiesByID: [String: SIMD2<Double>] = [:]
        for (idx, id) in nodeIDs.enumerated() {
            oldPointsByID[id] = points[idx]
            oldVelocitiesByID[id] = velocities[idx]
        }

        nodeIDs = newIDs
        edgeIDs = newEdgeIDs
        indexByID = Dictionary(uniqueKeysWithValues: newIDs.enumerated().map { ($1, $0) })
        radii = newRadii
        depths = newDepths
        pinnedNodeIDs = pinnedNodeIDs.intersection(Set(newIDs))

        points = []
        points.reserveCapacity(newIDs.count)
        velocities = []
        velocities.reserveCapacity(newIDs.count)

        for (index, id) in newIDs.enumerated() {
            if let existing = oldPointsByID[id] {
                points.append(existing)
                velocities.append(oldVelocitiesByID[id] ?? .zero)
            } else {
                let orbit = Double(newDepths[index]) * Tokens.radialOrbitStep
                let spiral = Tokens.initialRingStep * sqrt(Double(index + 1))
                let radius = orbit > 0 ? orbit : spiral
                let angle = Double(index) * Tokens.goldenAngle
                points.append(SIMD2<Double>(cos(angle) * radius, sin(angle) * radius))
                velocities.append(.zero)
            }
        }

        edges = scene.visibleEdges.compactMap { edge in
            guard let source = indexByID[edge.sourceID],
                  let target = indexByID[edge.targetID] else {
                return nil
            }
            return (source: source, target: target, isTierA: edge.isTierA)
        }

        publishPositions()
        reheat(to: Tokens.initialAlpha)
    }

    func beginDrag(nodeID: String, to worldPoint: CGPoint) {
        draggedNodeID = nodeID
        setNodePoint(nodeID: nodeID, to: worldPoint)
        reheat(to: Tokens.dragReheatAlpha)
    }

    func updateDrag(nodeID: String, to worldPoint: CGPoint) {
        draggedNodeID = nodeID
        setNodePoint(nodeID: nodeID, to: worldPoint)
    }

    func endDrag() {
        draggedNodeID = nil
        reheat(to: Tokens.dragReheatAlpha)
    }

    func togglePin(nodeID: String) {
        if pinnedNodeIDs.contains(nodeID) {
            pinnedNodeIDs.remove(nodeID)
            reheat(to: Tokens.dragReheatAlpha)
        } else {
            pinnedNodeIDs.insert(nodeID)
            if let idx = indexByID[nodeID] {
                velocities[idx] = .zero
            }
        }
    }

    // periphery:ignore
    func isPinned(_ nodeID: String) -> Bool {
        pinnedNodeIDs.contains(nodeID)
    }

    func stop() {
        simulationTask?.cancel()
        simulationTask = nil
    }

    func boundingRect(padding: CGFloat) -> CGRect? {
        guard !points.isEmpty else { return nil }
        var minX = Double.greatestFiniteMagnitude
        var maxX = -Double.greatestFiniteMagnitude
        var minY = Double.greatestFiniteMagnitude
        var maxY = -Double.greatestFiniteMagnitude
        for pt in points {
            minX = min(minX, pt.x)
            maxX = max(maxX, pt.x)
            minY = min(minY, pt.y)
            maxY = max(maxY, pt.y)
        }
        let pad = Double(padding)
        return CGRect(
            x: minX - pad,
            y: minY - pad,
            width: max(pad * 2, (maxX - minX) + pad * 2),
            height: max(pad * 2, (maxY - minY) + pad * 2)
        )
    }

    // MARK: - Внутренний цикл симуляции

    private func setNodePoint(nodeID: String, to worldPoint: CGPoint) {
        guard let idx = indexByID[nodeID] else { return }
        points[idx] = SIMD2<Double>(Double(worldPoint.x), Double(worldPoint.y))
        velocities[idx] = .zero
        positions[nodeID] = worldPoint
    }

    private func publishPositions() {
        var next: [String: CGPoint] = Dictionary(minimumCapacity: nodeIDs.count)
        for (idx, id) in nodeIDs.enumerated() {
            let pt = points[idx]
            next[id] = CGPoint(x: pt.x, y: pt.y)
        }
        positions = next
    }

    private func reheat(to targetAlpha: Double) {
        alpha = max(alpha, targetAlpha)
        guard !nodeIDs.isEmpty else {
            isSettled = true
            return
        }
        isSettled = false
        if simulationTask == nil {
            simulationTask = Task { [weak self] in
                await self?.runLoop()
            }
        }
    }

    private func runLoop() async {
        let warmupTarget = nodeIDs.count > Tokens.largeGraphThreshold
            ? Tokens.largeGraphWarmupTicks
            : Tokens.smallGraphWarmupTicks
        let warmupIterations = min(Tokens.maxBatchTicks, warmupTarget)
        for tick in 0 ..< warmupIterations where !Task.isCancelled && alpha >= Tokens.minAlpha {
            stepSimulation(publish: false)
            if nodeIDs.count > Tokens.largeGraphThreshold, (tick + 1).isMultiple(of: Tokens.warmupYieldInterval) {
                await Task.yield()
            }
        }
        guard !Task.isCancelled else {
            simulationTask = nil
            return
        }
        publishPositions()

        while !Task.isCancelled, alpha >= Tokens.minAlpha {
            stepSimulation(publish: true)
            try? await Task.sleep(for: Tokens.tickInterval)
        }
        isSettled = true
        simulationTask = nil
    }

    private func stepSimulation(publish: Bool) {
        let count = nodeIDs.count
        guard count > 0 else { return }

        applyRepulsion(count: count)
        applyLinkSprings()
        applyCollideForce(count: count)
        applyRadialAndIntegrate(count: count)

        alpha *= (1.0 - Tokens.alphaDecay)
        if publish {
            publishPositions()
        }
    }

    private func applyRepulsion(count: Int) {
        if count <= Tokens.barnesHutThreshold {
            for i in 0 ..< count {
                for j in (i + 1) ..< count {
                    let delta = points[j] - points[i]
                    let distSq = max(Tokens.minDistanceSq, simd_length_squared(delta))
                    let force = (Tokens.repulsionStrength * alpha) / distSq
                    let impulse = (delta / sqrt(distSq)) * force
                    velocities[i] -= impulse
                    velocities[j] += impulse
                }
            }
        } else {
            applyBarnesHutRepulsion()
        }
    }

    private func applyLinkSprings() {
        for edge in edges {
            let delta = points[edge.target] - points[edge.source]
            let dist = max(1.0, simd_length(delta))
            let targetDist = edge.isTierA ? Tokens.linkDistanceTierA : Tokens.linkDistanceTierB
            let strength = edge.isTierA ? Tokens.linkStrengthTierA : Tokens.linkStrengthTierB
            let impulse = delta * (((dist - targetDist) / dist) * strength * alpha)
            velocities[edge.source] += impulse
            velocities[edge.target] -= impulse
        }
    }

    private func applyCollideForce(count: Int) {
        guard count <= Tokens.collidePairwiseLimit else { return }
        for i in 0 ..< count {
            for j in (i + 1) ..< count {
                let delta = points[j] - points[i]
                let minDist = radii[i] + radii[j] + Tokens.collidePadding
                let distSq = simd_length_squared(delta)
                guard distSq < minDist * minDist else { continue }
                let dist = max(Tokens.minCollisionDistance, sqrt(distSq))
                let overlap = (minDist - dist) / dist * Tokens.collideStrength
                let push = delta * overlap
                velocities[i] -= push
                velocities[j] += push
            }
        }
    }

    private func applyRadialAndIntegrate(count: Int) {
        for i in 0 ..< count {
            let id = nodeIDs[i]
            if id == draggedNodeID || pinnedNodeIDs.contains(id) {
                velocities[i] = .zero
                continue
            }

            let pt = points[i]
            var vel = velocities[i]

            // Мягкое притяжение к концентрической орбите по treeDepth (INDEX -> SYS -> MOD -> leaf).
            let targetRadius = Double(depths[i]) * Tokens.radialOrbitStep
            let currentRadius = simd_length(pt)
            if currentRadius > Tokens.minRadialEpsilon {
                let radialCorrection = (targetRadius - currentRadius) / currentRadius
                vel += pt * (radialCorrection * Tokens.radialStrength * alpha)
            }

            vel = (vel - pt * (Tokens.centerGravity * alpha)) * Tokens.velocityDecay
            points[i] = pt + vel
            velocities[i] = vel
        }
    }

    private func applyBarnesHutRepulsion() {
        var minX = Double.greatestFiniteMagnitude
        var maxX = -Double.greatestFiniteMagnitude
        var minY = Double.greatestFiniteMagnitude
        var maxY = -Double.greatestFiniteMagnitude
        for pt in points {
            minX = min(minX, pt.x)
            maxX = max(maxX, pt.x)
            minY = min(minY, pt.y)
            maxY = max(maxY, pt.y)
        }
        let span = max(Tokens.minQuadSpan, max(maxX - minX, maxY - minY)) + Tokens.quadPadding
        let root = QuadNode(
            center: SIMD2<Double>((minX + maxX) * Tokens.halfFactor, (minY + maxY) * Tokens.halfFactor),
            halfSize: span * Tokens.halfFactor
        )
        for index in points.indices {
            root.insert(index: index, point: points[index], minHalfSize: Tokens.minQuadHalfSize)
        }
        let strength = Tokens.repulsionStrength * alpha
        for index in points.indices {
            root.accumulateForce(
                for: points[index],
                index: index,
                theta: Tokens.barnesHutTheta,
                strength: strength,
                minDistanceSq: Tokens.minDistanceSq,
                velocity: &velocities[index]
            )
        }
    }
}

private final class QuadNode {
    let center: SIMD2<Double>
    let halfSize: Double
    var mass: Int = 0
    var centerOfMass: SIMD2<Double> = .zero
    var occupantIndex: Int?
    var occupantPoint: SIMD2<Double> = .zero
    var children: [QuadNode]?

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
        let halfFactor = 0.5
        let q = halfSize * halfFactor
        children = [
            QuadNode(center: center + SIMD2<Double>(-q, -q), halfSize: q),
            QuadNode(center: center + SIMD2<Double>(q, -q), halfSize: q),
            QuadNode(center: center + SIMD2<Double>(-q, q), halfSize: q),
            QuadNode(center: center + SIMD2<Double>(q, q), halfSize: q)
        ]
    }

    private func insertIntoChild(index: Int, point: SIMD2<Double>, minHalfSize: Double) {
        guard let children else { return }
        let right = point.x >= center.x ? 1 : 0
        let bottom = point.y >= center.y ? 2 : 0
        children[right + bottom].insert(index: index, point: point, minHalfSize: minHalfSize)
    }
}
