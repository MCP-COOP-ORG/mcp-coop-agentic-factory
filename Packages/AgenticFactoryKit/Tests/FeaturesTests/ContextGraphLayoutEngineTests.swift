// ABOUTME: FeaturesTests/ContextGraphLayoutEngineTests.swift
// ROLE: Юнит-тесты SIMD2-движка раскладки ContextGraphLayoutEngine (Barnes-Hut, Collide, Radial, Pin/Unpin, topologyChanged, засыпание).
// BOUNDARIES: Тестирует исключительно ContextGraphLayoutEngine в @MainActor-изоляции без окон AppKit и дискового ввода-вывода.
// CONTEXT: Верифицирует детерминированную сходимость, отсутствие наложений кружков и фиксацию Pin для карты контекста.

import CoreGraphics
import Domain
@testable import FeatureOrchestration
import Foundation
import Testing

@Suite("ContextGraphLayoutEngine")
@MainActor
struct ContextGraphLayoutEngineTests {
    // MARK: - Хелперы синтетических сцен

    private static func makeProjectedNode(
        id: String,
        kind: ContextEntityKind = .module,
        treeDepth: Int = 1,
        normalizedRadius: Double = 0.5
    ) -> ContextGraphProjectedNode {
        let descriptor = ContextGraphNodeDescriptor(
            id: id,
            fileStem: id,
            kind: kind,
            layer: .domain,
            title: id,
            summaryText: "",
            markdownBody: "",
            updatedAt: "2026-11-21",
            tags: [],
            sourceFiles: [],
            missingSourceFiles: [],
            treeDepth: treeDepth,
            parentNodeID: nil,
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/tmp/\(id).md",
            relativeDisplayPath: ".context/\(id).md",
            markdownTokens: 100,
            querySliceTokens: 50
        )
        return ContextGraphProjectedNode(
            node: descriptor,
            degree: 1,
            normalizedRadius: normalizedRadius,
            isTurnZeroIncluded: treeDepth <= 2,
            isInActorScope: true,
            isDimmed: false,
            heatLevel: 0,
            isPulsing: false,
            lastAccessedBy: nil,
            hasUntrackedWarning: false
        )
    }

    private static func makeEdge(
        sourceID: String,
        targetID: String,
        isTierA: Bool = true
    ) -> ContextGraphProjectedEdge {
        ContextGraphProjectedEdge(
            id: "\(sourceID)->\(targetID):CONTAINS",
            sourceID: sourceID,
            targetID: targetID,
            kind: isTierA ? .contains : .uses,
            isTierA: isTierA,
            isBroken: false,
            isPulsing: false
        )
    }

    private static func waitUntilSettled(_ engine: ContextGraphLayoutEngine) async {
        for _ in 0..<250 {
            if engine.isSettled { return }
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    // MARK: - Тесты

    @Test("Симуляция инициализирует позиции, вычисляет boundingRect и засыпает (0% CPU)")
    func settlesAndComputesBoundingRect() async {
        let engine = ContextGraphLayoutEngine()
        defer { engine.stop() }

        let nodes = [
            Self.makeProjectedNode(id: "root", kind: .index, treeDepth: 0, normalizedRadius: 0.9),
            Self.makeProjectedNode(id: "sys-1", kind: .system, treeDepth: 1, normalizedRadius: 0.5),
            Self.makeProjectedNode(id: "mod-1", kind: .module, treeDepth: 2, normalizedRadius: 0.3)
        ]
        let edges = [
            Self.makeEdge(sourceID: "root", targetID: "sys-1"),
            Self.makeEdge(sourceID: "sys-1", targetID: "mod-1")
        ]
        let scene = ContextGraphProjectedScene(
            visibleNodes: nodes,
            visibleEdges: edges,
            turnZeroTokenBudget: 300,
            totalTokenBudget: 300,
            untrackedFileCount: 0,
            totalIssueCount: 0,
            shouldFadeLabelsByDefault: false
        )

        engine.sync(scene: scene)
        #expect(engine.positions.count == 3)
        let bounds = engine.boundingRect(padding: 20)
        #expect(bounds != nil)
        #expect((bounds?.width ?? 0) >= 40)

        await Self.waitUntilSettled(engine)
        #expect(engine.isSettled)
    }

    @Test("Pin/Unpin фиксирует позицию узла во время симуляции и очищается при удалении узла")
    func pinFixationAndPruning() async {
        let engine = ContextGraphLayoutEngine()
        defer { engine.stop() }

        let nodes = [
            Self.makeProjectedNode(id: "n0", treeDepth: 0),
            Self.makeProjectedNode(id: "n1", treeDepth: 1)
        ]
        let scene = ContextGraphProjectedScene(
            visibleNodes: nodes,
            visibleEdges: [Self.makeEdge(sourceID: "n0", targetID: "n1")],
            turnZeroTokenBudget: 200,
            totalTokenBudget: 200,
            untrackedFileCount: 0,
            totalIssueCount: 0,
            shouldFadeLabelsByDefault: false
        )

        engine.sync(scene: scene)
        let fixedPoint = CGPoint(x: 120, y: -80)
        engine.beginDrag(nodeID: "n0", to: fixedPoint)
        engine.togglePin(nodeID: "n0")
        engine.endDrag()

        #expect(engine.isPinned("n0"))
        try? await Task.sleep(for: .milliseconds(80))
        #expect(engine.positions["n0"] == fixedPoint)

        // При обновлении сцены без n0 пин должен автоматически очиститься.
        let prunedScene = ContextGraphProjectedScene(
            visibleNodes: [Self.makeProjectedNode(id: "n1", treeDepth: 1)],
            visibleEdges: [],
            turnZeroTokenBudget: 100,
            totalTokenBudget: 100,
            untrackedFileCount: 0,
            totalIssueCount: 0,
            shouldFadeLabelsByDefault: false
        )
        engine.sync(scene: prunedScene)
        #expect(!engine.isPinned("n0"))
    }

    @Test("CollideForce разводит узлы без наложения кружков и реагирует на смену состава рёбер")
    func collideSeparationAndEdgeTopologyChange() async {
        let engine = ContextGraphLayoutEngine()
        defer { engine.stop() }

        let nodes = (0..<6).map { index in
            Self.makeProjectedNode(id: "m-\(index)", treeDepth: 1, normalizedRadius: 0.8)
        }
        let sceneA = ContextGraphProjectedScene(
            visibleNodes: nodes,
            visibleEdges: [Self.makeEdge(sourceID: "m-0", targetID: "m-1")],
            turnZeroTokenBudget: 600,
            totalTokenBudget: 600,
            untrackedFileCount: 0,
            totalIssueCount: 0,
            shouldFadeLabelsByDefault: false
        )

        engine.sync(scene: sceneA)
        await Self.waitUntilSettled(engine)

        let minExpectedDistance = ContextGraphCanvasRenderer.nodeRadius(for: nodes[0]) * 2
        for i in 0..<nodes.count {
            for j in (i + 1)..<nodes.count {
                guard let p1 = engine.positions[nodes[i].id],
                      let p2 = engine.positions[nodes[j].id] else { continue }
                let distance = hypot(p2.x - p1.x, p2.y - p1.y)
                #expect(distance >= minExpectedDistance)
            }
        }

        // Тот же count рёбер (1), но другое ребро — движок обязан распознать смену топологии.
        let sceneB = ContextGraphProjectedScene(
            visibleNodes: nodes,
            visibleEdges: [Self.makeEdge(sourceID: "m-2", targetID: "m-5")],
            turnZeroTokenBudget: 600,
            totalTokenBudget: 600,
            untrackedFileCount: 0,
            totalIssueCount: 0,
            shouldFadeLabelsByDefault: false
        )
        engine.sync(scene: sceneB)
        #expect(!engine.isSettled)
    }

    @Test("Barnes-Hut путь корректно работает на графе > 150 узлов без NaN-координат")
    func barnesHutLargeGraphProducesFiniteCoordinates() async {
        let engine = ContextGraphLayoutEngine()
        defer { engine.stop() }

        let nodes = (0..<170).map { index in
            Self.makeProjectedNode(
                id: "node-\(index)",
                kind: index == 0 ? .index : .module,
                treeDepth: index == 0 ? 0 : (index % 3) + 1,
                normalizedRadius: 0.3
            )
        }
        let edges = (1..<170).map { index in
            Self.makeEdge(sourceID: "node-\(index / 4)", targetID: "node-\(index)")
        }
        let scene = ContextGraphProjectedScene(
            visibleNodes: nodes,
            visibleEdges: edges,
            turnZeroTokenBudget: 17_000,
            totalTokenBudget: 17_000,
            untrackedFileCount: 0,
            totalIssueCount: 0,
            shouldFadeLabelsByDefault: true
        )

        engine.sync(scene: scene)
        try? await Task.sleep(for: .milliseconds(80))

        #expect(engine.positions.count == 170)
        for point in engine.positions.values {
            #expect(point.x.isFinite && point.y.isFinite)
        }
    }
}
