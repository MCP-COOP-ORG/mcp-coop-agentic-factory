// ABOUTME: DomainTests/PipelineMissionControlModelsTests.swift
// ROLE: Модульные тесты алгоритмов сетки субагентов и проекций когнитивных слотов карты Pipeline.
// BOUNDARIES: Запрещены зависимости от SwiftUI, AppKit, XCTest и сетевого или дискового ввода-вывода.
// CONTEXT: Верифицирует детерминированность PipelineSubagentGridOrderEngine и PipelineSlotResolutionSummary на граничных случаях.

import Foundation
import Testing
import Domain

@Suite("Pipeline Mission Control Models")
struct PipelineMissionControlModelsTests {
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

    @Test("Упорядочивание сетки корректно работает для 0, 4 и 40 субагентов и игнорирует MA")
    func gridOrderHandlesZeroFourAndFortySubagents() {
        #expect(PipelineSubagentGridOrderEngine.orderedTags(catalogTags: [.mainAgent], snapshot: nil).isEmpty)

        let fourTags: [AgentActorTag] = [.mainAgent] + (1...4).map { .subAgent(index: $0) }
        let orderedFour = PipelineSubagentGridOrderEngine.orderedTags(catalogTags: fourTags, snapshot: nil)
        #expect(orderedFour.map(\.code) == ["SA-1", "SA-2", "SA-3", "SA-4"])

        let fortyTags = (1...40).map { AgentActorTag.subAgent(index: $0) }
        let orderedForty = PipelineSubagentGridOrderEngine.orderedTags(catalogTags: fortyTags, snapshot: nil)
        #expect(orderedForty.count == 40)
        #expect(orderedForty.first == .subAgent(index: 1))
        #expect(orderedForty.last == .subAgent(index: 40))
    }

    @Test("Pin перемещает субагента в начало, Unpin возвращает в группу Unpinned, новые роли добавляются в конец")
    func pinUnpinAndAppendNewRoles() {
        let initialCatalog: [AgentActorTag] = (1...4).map { .subAgent(index: $0) }

        var snapshot = PipelineSubagentGridOrderEngine.togglePin(.subAgent(index: 3), in: nil, catalogTags: initialCatalog)
        snapshot = PipelineSubagentGridOrderEngine.togglePin(.subAgent(index: 1), in: snapshot, catalogTags: initialCatalog)

        let afterTwoPins = PipelineSubagentGridOrderEngine.orderedTags(catalogTags: initialCatalog, snapshot: snapshot)
        #expect(afterTwoPins.map(\.code) == ["SA-3", "SA-1", "SA-2", "SA-4"])
        #expect(snapshot.pinnedTileIDs == ["SA-3", "SA-1"])

        let extendedCatalog = initialCatalog + [.subAgent(index: 5)]
        let withNewRole = PipelineSubagentGridOrderEngine.orderedTags(catalogTags: extendedCatalog, snapshot: snapshot)
        #expect(withNewRole.map(\.code) == ["SA-3", "SA-1", "SA-2", "SA-4", "SA-5"])

        let afterUnpin = PipelineSubagentGridOrderEngine.togglePin(.subAgent(index: 3), in: snapshot, catalogTags: extendedCatalog)
        let orderedAfterUnpin = PipelineSubagentGridOrderEngine.orderedTags(catalogTags: extendedCatalog, snapshot: afterUnpin)
        #expect(orderedAfterUnpin.map(\.code) == ["SA-1", "SA-3", "SA-2", "SA-4", "SA-5"])
        #expect(afterUnpin.pinnedTileIDs == ["SA-1"])
    }

    @Test("Drag and Drop меняет порядок внутри Pinned и Unpinned, но игнорирует кросс-групповой перенос")
    func reorderRespectsGroupBoundaries() {
        let catalog: [AgentActorTag] = (1...4).map { .subAgent(index: $0) }
        let initial = SessionTileListSnapshot(
            orderedTileIDs: ["SA-1", "SA-2", "SA-3", "SA-4"],
            pinnedTileIDs: ["SA-1", "SA-2"]
        )

        let pinnedMoved = PipelineSubagentGridOrderEngine.reorder(
            source: .subAgent(index: 2),
            before: .subAgent(index: 1),
            in: initial,
            catalogTags: catalog
        )
        #expect(pinnedMoved.orderedTileIDs == ["SA-2", "SA-1", "SA-3", "SA-4"])
        #expect(pinnedMoved.pinnedTileIDs == ["SA-2", "SA-1"])

        let unpinnedMoved = PipelineSubagentGridOrderEngine.reorder(
            source: .subAgent(index: 4),
            before: .subAgent(index: 3),
            in: pinnedMoved,
            catalogTags: catalog
        )
        #expect(unpinnedMoved.orderedTileIDs == ["SA-2", "SA-1", "SA-4", "SA-3"])

        let crossGroupIgnored = PipelineSubagentGridOrderEngine.reorder(
            source: .subAgent(index: 3),
            before: .subAgent(index: 1),
            in: unpinnedMoved,
            catalogTags: catalog
        )
        #expect(crossGroupIgnored == unpinnedMoved)
    }

    @Test("Резолюция слота изолирует DEC и показывает Default-бейдж только при отсутствии профильных моделей")
    func slotResolutionIsolatesDecisionAndDefaultBadge() {
        let thkDefault = makeModel(title: "Default THK", tag: .thinking, isDefault: true)
        let catalog = LLMModelCatalogConfiguration(models: [thkDefault])

        let decSummary = PipelineSlotResolutionSummary.resolve(
            slot: .decision,
            configuredChain: nil,
            catalog: catalog,
            engineeringMode: .graph,
            isSessionOverride: false
        )
        #expect(decSummary.resolvedModelIDs.isEmpty)
        #expect(decSummary.showsDefaultFallbackBadge == false)
        #expect(decSummary.degradationHint == .decisionSkipped)

        let decLoopSummary = PipelineSlotResolutionSummary.resolve(
            slot: .decision,
            configuredChain: nil,
            catalog: catalog,
            engineeringMode: .loop,
            isSessionOverride: false
        )
        #expect(decLoopSummary.degradationHint == nil)

        let excSummary = PipelineSlotResolutionSummary.resolve(
            slot: .execution,
            configuredChain: nil,
            catalog: catalog,
            engineeringMode: .graph,
            isSessionOverride: false
        )
        #expect(excSummary.resolvedModelIDs == [thkDefault.id])
        #expect(excSummary.showsDefaultFallbackBadge == true)
        #expect(excSummary.degradationHint == nil)

        let excProfile = makeModel(title: "Dedicated EXC", tag: .execution)
        let catalogWithExec = LLMModelCatalogConfiguration(models: [thkDefault, excProfile])
        let excProfileSummary = PipelineSlotResolutionSummary.resolve(
            slot: .execution,
            configuredChain: nil,
            catalog: catalogWithExec,
            engineeringMode: .graph,
            isSessionOverride: false
        )
        #expect(excProfileSummary.resolvedModelIDs == [excProfile.id])
        #expect(excProfileSummary.showsDefaultFallbackBadge == false)
    }

    @Test("Честный пустой массив моделей формирует корректные подсказки деградации")
    func explicitEmptyChainProducesHonestDegradationHints() {
        let thkModel = makeModel(title: "THK", tag: .thinking, isDefault: true)
        let catalog = LLMModelCatalogConfiguration(models: [thkModel])

        let emptyThk = PipelineSlotResolutionSummary.resolve(
            slot: .thinking,
            configuredChain: [],
            catalog: catalog,
            engineeringMode: .loop,
            isSessionOverride: true
        )
        #expect(emptyThk.resolvedModelIDs.isEmpty)
        #expect(emptyThk.isSessionOverride == true)
        #expect(emptyThk.degradationHint == .thinkingDisconnected)

        let emptyExc = PipelineSlotResolutionSummary.resolve(
            slot: .execution,
            configuredChain: [],
            catalog: catalog,
            engineeringMode: .graph,
            isSessionOverride: true
        )
        #expect(emptyExc.resolvedModelIDs.isEmpty)
        #expect(emptyExc.degradationHint == .executionHandledByThinking)
    }

    @Test("PipelineLiveActivityState хранит ровно один активный модуль на агента и поддерживает параллельность")
    func liveActivityTracksSingleModulePerActorAndSupportsParallelSubagents() {
        var activity = PipelineLiveActivityState(isMainAgentWorking: true)
        activity.setActiveModule(.thinking, for: .mainAgent)
        #expect(activity.activeCognitiveModules == [.thinking])

        activity.setActiveModule(.decision, for: .mainAgent)
        #expect(activity.activeCognitiveModules == [.decision])

        activity.setActiveModule(.execution, for: .subAgent(index: 4))
        #expect(activity.activeCognitiveModules == [.decision, .execution])

        activity.clearActiveModule(for: .subAgent(index: 4))
        #expect(activity.activeCognitiveModules == [.decision])

        activity.clearActiveModule(for: .mainAgent)
        #expect(activity.activeCognitiveModules.isEmpty)
    }
}
