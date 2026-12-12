// ABOUTME: PresentationStateTests/OrchestrationStoreContextGraphTests.swift
// ROLE: Модульные тесты реактивного слоя Context Graph Mission Map в OrchestrationStore.
// BOUNDARIES: Запрещены зависимости от SwiftUI/AppKit/Engine* и реальный дисковый ввод-вывод.
// CONTEXT: Верифицирует переключение линз, фильтров, Local Focus, openContextNodeInObsidian, @Mention и живой радар.

import Domain
import Foundation
import PresentationState
import Testing

@Suite("OrchestrationStore Context Graph Mission Map")
@MainActor
struct OrchestrationStoreContextGraphTests {
    @Test
    func `Переключение линз, фильтров и Local Focus обновляет projectedContextGraph`() {
        let store = OrchestrationStore(
            activeSessionID: UUID(),
            initialSnapshot: .previewSample
        )

        #expect(!store.projectedContextGraph.visibleNodes.isEmpty)
        store.setContextGraphLens(.tokens)
        #expect(store.contextGraphLens == .tokens)

        let firstNode = store.contextGraph?.orderedNodes.first
        #expect(firstNode != nil)
        if let firstNode {
            store.focusContextGraphLocally(on: firstNode.id, hops: 1)
            #expect(store.contextGraphLocalFocus?.centerNodeID == firstNode.id)
            #expect(store.contextGraphLocalFocus?.hops == 1)

            store.exitContextGraphLocalFocus()
            #expect(store.contextGraphLocalFocus == nil)
        }

        store.updateContextGraphFilter(ContextGraphFilterCriteria(onlyWithIssues: true))
        #expect(store.contextGraphFilter.isActive)
        store.resetContextGraphFilters()
        #expect(!store.contextGraphFilter.isActive)
    }

    @Test
    func `openContextNodeInObsidian делегирует путь в порт, а makeAtMentionCandidate формирует корректный @-меншен`() {
        var openedPaths: [String] = []
        let port = OrchestrationActionPort(
            contextGraph: ContextGraphActionPort(
                openContextNodeInObsidian: { path in
                    openedPaths.append(path)
                }
            )
        )
        let store = OrchestrationStore(
            activeSessionID: UUID(),
            initialSnapshot: .previewSample,
            port: port
        )

        if let node = store.contextGraph?.orderedNodes.first {
            store.openContextNodeInObsidian(node)
            #expect(openedPaths == [node.canonicalFilePath])

            let candidate = store.makeAtMentionCandidate(for: node)
            #expect(candidate.category == .contextGraph)
            #expect(candidate.badge == .contextNode)
            #expect(candidate.insertionToken == node.fileStem)
        }
    }

    @Test
    func `Живой радар накапливает visitedNodeHitCounts и сбрасывается при clearActiveSession`() {
        let store = OrchestrationStore(
            activeSessionID: UUID(),
            initialSnapshot: .previewSample
        )

        guard let nodeID = store.contextGraph?.orderedNodes.first?.id else {
            Issue.record("Preview context graph must contain at least one node")
            return
        }

        store.recordContextGraphNodeAccess(nodeID: nodeID, actorTag: .defaultRoot)
        store.recordContextGraphNodeAccess(nodeID: nodeID, actorTag: AgentInstanceID(roleSlug: "explorer"))
        #expect(store.contextGraphLiveActivity.activeNodeIDs.contains(nodeID))
        #expect(store.contextGraphLiveActivity.visitedNodeHitCounts[nodeID] == 2)
        #expect(store.contextGraphLiveActivity.lastAccessedByActor[nodeID] == AgentInstanceID(roleSlug: "explorer"))

        store.clearActiveContextGraphPulse(nodeID: nodeID)
        #expect(!store.contextGraphLiveActivity.activeNodeIDs.contains(nodeID))
        #expect(store.contextGraphLiveActivity.visitedNodeHitCounts[nodeID] == 2)

        store.focusContextGraphLocally(on: nodeID, hops: 1)
        store.clearActiveSession()
        #expect(store.contextGraphLocalFocus == nil)
        #expect(store.contextGraphLiveActivity == .idle)
    }

    @Test
    func `resetAndRefreshContextGraph сбрасывает фильтры, Local Focus, инкрементирует токен и обновляет граф`() async {
        var refreshCallCount = 0
        let initialOrchestration = OrchestrationSnapshot.previewSample
        let expectedGraph = initialOrchestration.contextGraph ?? .empty
        let port = OrchestrationActionPort(
            contextGraph: ContextGraphActionPort(
                refreshContextGraph: { _ in
                    refreshCallCount += 1
                    return expectedGraph
                }
            )
        )
        let store = OrchestrationStore(
            activeSessionID: UUID(),
            initialSnapshot: initialOrchestration,
            port: port
        )

        guard let nodeID = expectedGraph.orderedNodes.first?.id else {
            Issue.record("Preview context graph must contain at least one node")
            return
        }

        store.setContextGraphLens(.tokens)
        store.updateContextGraphFilter(ContextGraphFilterCriteria(onlyWithIssues: true, maxTreeDepth: 2))
        store.focusContextGraphLocally(on: nodeID, hops: 1)
        let initialToken = store.contextGraphViewportResetToken

        await store.resetAndRefreshContextGraph()

        #expect(store.contextGraphLens == .architecture)
        #expect(store.contextGraphFilter.maxTreeDepth == ContextGraphFilterCriteria.defaultMaxTreeDepth)
        #expect(!store.contextGraphFilter.isActive)
        #expect(store.contextGraphLocalFocus == nil)
        #expect(store.contextGraphViewportResetToken == initialToken + 1)
        #expect(refreshCallCount == 1)
    }

    @Test
    func `requestContextGraphCamera publishes monotonic zoom and fit commands`() {
        let store = OrchestrationStore(
            activeSessionID: UUID(),
            initialSnapshot: .previewSample
        )

        #expect(store.contextGraphState.cameraShortcutCommand == nil)

        store.requestContextGraphCamera(.zoomIn)
        #expect(store.contextGraphState.cameraShortcutCommand == ContextGraphCameraShortcutCommand(
            nonce: 1,
            kind: .zoomIn
        ))

        store.requestContextGraphCamera(.zoomOut)
        #expect(store.contextGraphState.cameraShortcutCommand == ContextGraphCameraShortcutCommand(
            nonce: 2,
            kind: .zoomOut
        ))

        store.requestContextGraphCamera(.fitToScreen)
        #expect(store.contextGraphState.cameraShortcutCommand == ContextGraphCameraShortcutCommand(
            nonce: 3,
            kind: .fitToScreen
        ))
    }
}
