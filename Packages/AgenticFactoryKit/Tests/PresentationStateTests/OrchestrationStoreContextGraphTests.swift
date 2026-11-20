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
    @Test("Переключение линз, фильтров и Local Focus обновляет projectedContextGraph")
    func lensesFiltersAndLocalFocus() {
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

    @Test("openContextNodeInObsidian делегирует путь в порт, а makeAtMentionCandidate формирует корректный @-меншен")
    func obsidianAndAtMentionIntegration() {
        var openedPaths: [String] = []
        let port = OrchestrationActionPort(
            openContextNodeInObsidian: { path in
                openedPaths.append(path)
            }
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

    @Test("Живой радар накапливает visitedNodeHitCounts и сбрасывается при clearActiveSession")
    func liveRadarAccumulationAndSessionReset() {
        let store = OrchestrationStore(
            activeSessionID: UUID(),
            initialSnapshot: .previewSample
        )

        guard let nodeID = store.contextGraph?.orderedNodes.first?.id else {
            Issue.record("Preview context graph must contain at least one node")
            return
        }

        store.recordContextGraphNodeAccess(nodeID: nodeID, actorTag: .mainAgent)
        store.recordContextGraphNodeAccess(nodeID: nodeID, actorTag: .subAgent(index: 1))
        #expect(store.contextGraphLiveActivity.activeNodeIDs.contains(nodeID))
        #expect(store.contextGraphLiveActivity.visitedNodeHitCounts[nodeID] == 2)
        #expect(store.contextGraphLiveActivity.lastAccessedByActor[nodeID] == .subAgent(index: 1))

        store.clearActiveContextGraphPulse(nodeID: nodeID)
        #expect(!store.contextGraphLiveActivity.activeNodeIDs.contains(nodeID))
        #expect(store.contextGraphLiveActivity.visitedNodeHitCounts[nodeID] == 2)

        store.focusContextGraphLocally(on: nodeID, hops: 1)
        store.clearActiveSession()
        #expect(store.contextGraphLocalFocus == nil)
        #expect(store.contextGraphLiveActivity == .idle)
    }
}
