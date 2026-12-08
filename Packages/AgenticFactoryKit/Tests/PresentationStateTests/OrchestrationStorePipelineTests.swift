// ABOUTME: PresentationStateTests/OrchestrationStorePipelineTests.swift
// ROLE: Модульные тесты реактивного слоя Pipeline в OrchestrationStore.
// BOUNDARIES: Запрещены зависимости от SwiftUI/AppKit/Engine* и реальный дисковый ввод-вывод.
// CONTEXT: Верифицирует Pin/Drag-and-Drop, проекции харнесса, цепочки моделей слотов, каскадный Stop и liveActivity.

import Domain
import Foundation
import PresentationState
import Testing

@Suite("OrchestrationStore Pipeline Mission Control")
@MainActor
struct OrchestrationStorePipelineTests {
    private func makeModel(
        id: UUID = UUID(),
        title: String,
        tag: AgentModelModuleKind,
        isDefault: Bool = false
    ) -> LLMModelDescriptor {
        LLMModelDescriptor(
            id: id,
            title: title,
            provider: "OpenRouter",
            modelIdentifier: "openrouter/\(title.lowercased())",
            recommendedTag: tag,
            isDefault: isDefault
        )
    }

    @Test
    func `Pin и Drag-and-Drop вызывают saveSubagentGridSnapshot и сохраняют инвариант Pinned -> Unpinned`() async {
        var savedSnapshots: [SessionTileListSnapshot] = []
        let port = OrchestrationActionPort(
            pipeline: PipelineActionPort(
                saveSubagentGridSnapshot: { _, snapshot in
                    savedSnapshots.append(snapshot)
                }
            )
        )
        let store = OrchestrationStore(
            activeSessionID: UUID(),
            initialSnapshot: .previewSample,
            port: port
        )

        let explorer = AgentInstanceID(roleSlug: "explorer")
        let reviewer = AgentInstanceID(roleSlug: "reviewer")
        let browser = AgentInstanceID(roleSlug: "browser")

        #expect(store.orderedSubagentEntries.map(\.actorTag.code) == [
            "explorer-1",
            "implementer-1",
            "reviewer-1",
            "browser-1"
        ])
        #expect(store.orderedSubagentEntries.first?.isPinned == true)

        await store.toggleSubagentPin(reviewer)
        #expect(savedSnapshots.count == 1)
        #expect(store.orderedSubagentEntries.map(\.actorTag.code) == [
            "explorer-1",
            "reviewer-1",
            "implementer-1",
            "browser-1"
        ])

        await store.moveSubagent(reviewer, before: explorer)
        #expect(savedSnapshots.count == 2)
        #expect(store.orderedSubagentEntries.map(\.actorTag.code) == [
            "reviewer-1",
            "explorer-1",
            "implementer-1",
            "browser-1"
        ])

        await store.moveSubagent(browser, before: explorer)
        #expect(savedSnapshots.count == 2)
    }

    @Test
    func `Проекции 4 категорий харнесса фильтруют отключённые элементы`() async {
        let store = OrchestrationStore(initialSnapshot: .previewSample)
        let rules = store.activeHarnessItems(for: .rules)
        let mcp = store.activeHarnessItems(for: .mcp)
        #expect(rules.count == 1)
        #expect(mcp.count == 1)
        #expect(store.activeHarnessItems(for: .skills).isEmpty)
        #expect(store.activeHarnessItems(for: .hooks).isEmpty)

        if let firstRule = rules.first {
            await store.setHarnessEntityEnabled(firstRule.id, isEnabled: false)
            #expect(store.activeHarnessItems(for: .rules).isEmpty)
        }
    }

    @Test
    func `Перестановка фолбэков, честный Models (0), изоляция DEC и сброс переопределения`() async {
        let thk1 = makeModel(title: "Claude Opus", tag: .thinking, isDefault: true)
        let thk2 = makeModel(title: "Claude Sonnet", tag: .thinking)
        let dec1 = makeModel(title: "Gemini Flash", tag: .decision)
        let models = [thk1, thk2, dec1]

        var recordedChains: [[UUID]] = []
        var resetSlots: [AgentModelModuleKind] = []

        let port = OrchestrationActionPort(
            pipeline: PipelineActionPort(
                setSlotModelChain: { _, _, _, chain in
                    recordedChains.append(chain)
                },
                resetSlotToCatalogDefault: { _, _, slot in
                    resetSlots.append(slot)
                }
            )
        )

        let store = OrchestrationStore(
            activeSessionID: UUID(),
            initialSnapshot: .empty,
            port: port
        )

        let decPopover = store.sortedPopoverModels(for: .decision, models: models)
        #expect(decPopover.map(\.id) == [dec1.id])

        await store.moveModelInSlot(
            slot: .thinking,
            fromIndex: 1,
            toIndex: 0,
            catalogModels: models,
            engineeringMode: .graph
        )
        #expect(recordedChains.last == [thk2.id, thk1.id])
        #expect(store.sessionOverriddenSlots.contains(.thinking))

        await store.toggleModelInSlot(
            slot: .thinking,
            modelID: thk2.id,
            catalogModels: models,
            engineeringMode: .graph
        )
        await store.toggleModelInSlot(
            slot: .thinking,
            modelID: thk1.id,
            catalogModels: models,
            engineeringMode: .graph
        )
        let emptySummary = store.slotSummary(for: .thinking, models: models, engineeringMode: .graph)
        #expect(emptySummary.resolvedModelIDs.isEmpty)
        #expect(emptySummary.degradationHint == .thinkingDisconnected)

        await store.resetSlotToCatalogDefault(slot: .thinking)
        #expect(resetSlots == [.thinking])
        #expect(!store.sessionOverriddenSlots.contains(.thinking))
        let restoredSummary = store.slotSummary(for: .thinking, models: models, engineeringMode: .graph)
        #expect(restoredSummary.resolvedModelIDs == [thk1.id, thk2.id])
    }

    @Test
    func `Каскадный Stop и управление liveActivity сбрасывают активное состояние`() async {
        var cascadeCalled = false
        let port = OrchestrationActionPort(
            pipeline: PipelineActionPort(
                stopMainAgentCascade: { _ in
                    cascadeCalled = true
                }
            )
        )
        let store = OrchestrationStore(
            activeSessionID: UUID(),
            initialSnapshot: .previewSample,
            port: port
        )

        #expect(store.activeWorkingSubagentCount == 1)
        #expect(store.isPipelineActive == true)

        store.applyLiveActivity(
            PipelineLiveActivityState(
                isMainAgentWorking: true,
                activeCognitiveModules: [.thinking, .execution],
                activeHarnessCategories: [.hooks, .mcp]
            )
        )
        #expect(store.liveActivity.isMainAgentWorking == true)
        #expect(store.liveActivity.activeCognitiveModules == [.thinking, .execution])

        await store.requestCascadeStop()
        #expect(cascadeCalled == true)
        #expect(store.liveActivity == .idle)
        #expect(store.activeWorkingSubagentCount == 0)
        #expect(store.isPipelineActive == false)

        store.applyLiveActivity(PipelineLiveActivityState(isMainAgentWorking: true))
        store.resetLiveActivity()
        #expect(store.liveActivity == .idle)
    }
}
