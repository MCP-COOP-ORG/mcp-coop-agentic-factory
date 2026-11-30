// ABOUTME: FeatureOrchestration/Context/ContextGraphLayoutEngine.swift
// ROLE: Главный @Observable координатор раскладки узлов графа с постоянным Pin и публикацией координат из фонового решателя.
// BOUNDARIES: Без SwiftUI View-кода и импортов Engine*; тяжёлая физика выполняется в ContextGraphPhysicsKernel (@concurrent).
// CONTEXT: Вычисляет стабильные позиции узлов ContextGraphCanvasView без блокировки @MainActor.

import Domain
import simd
import SwiftUI

// MARK: - Координатор раскладки (вычисления вынесены в @concurrent)

@MainActor
@Observable
final class ContextGraphLayoutEngine {
    private(set) var positions: [String: CGPoint] = [:]
    private(set) var pinnedNodeIDs: Set<String> = []
    private(set) var isSettled: Bool = true

    @ObservationIgnored private var physics = ContextGraphPhysicsState()
    @ObservationIgnored private var topologyEpoch: UInt64 = 0
    @ObservationIgnored private var simulationTask: Task<Void, Never>?

    func sync(scene: ContextGraphProjectedScene) {
        let newIDs = scene.visibleNodes.map(\.id)
        let newEdgeIDs = scene.visibleEdges.map(\.id)
        let newRadii = scene.visibleNodes.map { Double(ContextGraphCanvasRenderer.nodeRadius(for: $0)) }
        let newDepths = scene.visibleNodes.map(\.node.treeDepth)
        let topologyChanged = newIDs != physics.nodeIDs || newEdgeIDs != physics.edgeIDs
        let radiiChanged = newRadii != physics.radii

        guard topologyChanged || radiiChanged else { return }

        if !topologyChanged {
            physics.radii = newRadii
            physics.depths = newDepths
            reheat(to: ContextGraphPhysicsTokens.dragReheatAlpha)
            return
        }

        topologyEpoch &+= 1
        var oldPointsByID: [String: SIMD2<Double>] = [:]
        var oldVelocitiesByID: [String: SIMD2<Double>] = [:]
        for (idx, id) in physics.nodeIDs.enumerated() {
            oldPointsByID[id] = physics.points[idx]
            oldVelocitiesByID[id] = physics.velocities[idx]
        }

        physics.nodeIDs = newIDs
        physics.edgeIDs = newEdgeIDs
        physics.indexByID = Dictionary(uniqueKeysWithValues: newIDs.enumerated().map { ($1, $0) })
        physics.radii = newRadii
        physics.depths = newDepths
        pinnedNodeIDs = pinnedNodeIDs.intersection(Set(newIDs))
        physics.pinnedNodeIDs = pinnedNodeIDs

        var nextPoints: [SIMD2<Double>] = []
        var nextVelocities: [SIMD2<Double>] = []
        nextPoints.reserveCapacity(newIDs.count)
        nextVelocities.reserveCapacity(newIDs.count)

        for (index, id) in newIDs.enumerated() {
            if let existing = oldPointsByID[id] {
                nextPoints.append(existing)
                nextVelocities.append(oldVelocitiesByID[id] ?? .zero)
            } else {
                let orbit = Double(newDepths[index]) * ContextGraphPhysicsTokens.radialOrbitStep
                let spiral = ContextGraphPhysicsTokens.initialRingStep * sqrt(Double(index + 1))
                let radius = orbit > 0 ? orbit : spiral
                let angle = Double(index) * ContextGraphPhysicsTokens.goldenAngle
                nextPoints.append(SIMD2<Double>(cos(angle) * radius, sin(angle) * radius))
                nextVelocities.append(.zero)
            }
        }
        physics.points = nextPoints
        physics.velocities = nextVelocities
        physics.edges = scene.visibleEdges.compactMap { edge in
            guard let source = physics.indexByID[edge.sourceID],
                  let target = physics.indexByID[edge.targetID] else {
                return nil
            }
            return ContextGraphPhysicsEdge(source: source, target: target, isTierA: edge.isTierA)
        }

        publishPositions()
        reheat(to: ContextGraphPhysicsTokens.initialAlpha)
    }

    func beginDrag(nodeID: String, to worldPoint: CGPoint) {
        physics.draggedNodeID = nodeID
        setNodePoint(nodeID: nodeID, to: worldPoint)
        reheat(to: ContextGraphPhysicsTokens.dragReheatAlpha)
    }

    func updateDrag(nodeID: String, to worldPoint: CGPoint) {
        physics.draggedNodeID = nodeID
        setNodePoint(nodeID: nodeID, to: worldPoint)
    }

    func endDrag() {
        physics.draggedNodeID = nil
        reheat(to: ContextGraphPhysicsTokens.dragReheatAlpha)
    }

    func togglePin(nodeID: String) {
        if pinnedNodeIDs.contains(nodeID) {
            pinnedNodeIDs.remove(nodeID)
            physics.pinnedNodeIDs = pinnedNodeIDs
            reheat(to: ContextGraphPhysicsTokens.dragReheatAlpha)
        } else {
            pinnedNodeIDs.insert(nodeID)
            physics.pinnedNodeIDs = pinnedNodeIDs
            if let idx = physics.indexByID[nodeID] {
                physics.velocities[idx] = .zero
            }
        }
    }

    func isPinned(_ nodeID: String) -> Bool {
        pinnedNodeIDs.contains(nodeID)
    }

    func stop() {
        simulationTask?.cancel()
        simulationTask = nil
    }

    func boundingRect(padding: CGFloat) -> CGRect? {
        guard !physics.points.isEmpty else { return nil }
        var minX = Double.greatestFiniteMagnitude
        var maxX = -Double.greatestFiniteMagnitude
        var minY = Double.greatestFiniteMagnitude
        var maxY = -Double.greatestFiniteMagnitude
        for pt in physics.points {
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

    // MARK: - Внутренний цикл симуляции (@concurrent)

    private func setNodePoint(nodeID: String, to worldPoint: CGPoint) {
        guard let idx = physics.indexByID[nodeID] else { return }
        physics.points[idx] = SIMD2<Double>(Double(worldPoint.x), Double(worldPoint.y))
        physics.velocities[idx] = .zero
        positions[nodeID] = worldPoint
    }

    private func publishPositions() {
        var next: [String: CGPoint] = Dictionary(minimumCapacity: physics.nodeIDs.count)
        for (idx, id) in physics.nodeIDs.enumerated() {
            let pt = physics.points[idx]
            next[id] = CGPoint(x: pt.x, y: pt.y)
        }
        positions = next
    }

    private func reheat(to targetAlpha: Double) {
        physics.alpha = max(physics.alpha, targetAlpha)
        guard !physics.nodeIDs.isEmpty else {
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
        let warmupTarget = physics.nodeIDs.count > ContextGraphPhysicsTokens.largeGraphThreshold
            ? ContextGraphPhysicsTokens.largeGraphWarmupTicks
            : ContextGraphPhysicsTokens.smallGraphWarmupTicks
        let warmupIterations = min(ContextGraphPhysicsTokens.maxBatchTicks, warmupTarget)
        let warmupEpoch = topologyEpoch
        let warmed = await ContextGraphPhysicsKernel.runWarmupBatch(physics, iterations: warmupIterations)
        guard !Task.isCancelled else {
            simulationTask = nil
            return
        }
        if warmupEpoch == topologyEpoch {
            applySteppedPhysics(warmed)
            publishPositions()
        }

        while !Task.isCancelled, physics.alpha >= ContextGraphPhysicsTokens.minAlpha {
            let tickEpoch = topologyEpoch
            let stepped = await ContextGraphPhysicsKernel.runSingleTick(physics)
            guard !Task.isCancelled else { break }
            if tickEpoch == topologyEpoch {
                applySteppedPhysics(stepped)
                publishPositions()
            }
            try? await Task.sleep(for: ContextGraphPhysicsTokens.tickInterval)
        }
        isSettled = true
        simulationTask = nil
    }

    private func applySteppedPhysics(_ stepped: ContextGraphPhysicsState) {
        guard stepped.nodeIDs.count == physics.nodeIDs.count else { return }
        for idx in physics.nodeIDs.indices {
            let id = physics.nodeIDs[idx]
            if id == physics.draggedNodeID || pinnedNodeIDs.contains(id) {
                continue
            }
            physics.points[idx] = stepped.points[idx]
            physics.velocities[idx] = stepped.velocities[idx]
        }
        physics.alpha = stepped.alpha
    }
}
