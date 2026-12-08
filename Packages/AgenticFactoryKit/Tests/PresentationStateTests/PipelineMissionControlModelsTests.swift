// ABOUTME: PresentationStateTests/PipelineMissionControlModelsTests.swift
// ROLE: Модульные тесты алгоритмов сетки субагентов и проекций когнитивных слотов карты Pipeline.
// BOUNDARIES: Запрещены зависимости от SwiftUI, AppKit, XCTest и сетевого или дискового ввода-вывода.
// CONTEXT: Верифицирует детерминированность PipelineSubagentGridOrderEngine и PipelineSlotResolutionSummary на граничных случаях.

import Domain
import Foundation
@testable import PresentationState
import Testing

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

    @Test
    func `Упорядочивание сетки корректно работает для 0, 4 и 40 субагентов и игнорирует Coordinator`() {
        #expect(PipelineSubagentGridOrderEngine.orderedTags(catalogTags: [.defaultRoot], snapshot: nil).isEmpty)

        let fourTags: [AgentActorTag] = [.defaultRoot] + (1 ... 4).map { AgentInstanceID(
            roleSlug: "explorer",
            ordinal: $0
        ) }
        let orderedFour = PipelineSubagentGridOrderEngine.orderedTags(catalogTags: fourTags, snapshot: nil)
        #expect(orderedFour.map(\.code) == ["explorer-1", "explorer-2", "explorer-3", "explorer-4"])

        let fortyTags = (1 ... 40).map { AgentInstanceID(roleSlug: "explorer", ordinal: $0) }
        let orderedForty = PipelineSubagentGridOrderEngine.orderedTags(catalogTags: fortyTags, snapshot: nil)
        #expect(orderedForty.count == 40)
        #expect(orderedForty.first == AgentInstanceID(roleSlug: "explorer", ordinal: 1))
        #expect(orderedForty.last == AgentInstanceID(roleSlug: "explorer", ordinal: 40))
    }

    @Test
    func `Pin перемещает субагента в начало, Unpin возвращает в группу Unpinned, новые роли добавляются в конец`() {
        let initialCatalog: [AgentActorTag] = (1 ... 4).map { AgentInstanceID(roleSlug: "explorer", ordinal: $0) }

        var snapshot = PipelineSubagentGridOrderEngine.togglePin(
            AgentInstanceID(roleSlug: "explorer", ordinal: 3),
            in: nil,
            catalogTags: initialCatalog
        )
        snapshot = PipelineSubagentGridOrderEngine.togglePin(
            AgentInstanceID(roleSlug: "explorer", ordinal: 1),
            in: snapshot,
            catalogTags: initialCatalog
        )

        let afterTwoPins = PipelineSubagentGridOrderEngine.orderedTags(catalogTags: initialCatalog, snapshot: snapshot)
        #expect(afterTwoPins.map(\.code) == ["explorer-3", "explorer-1", "explorer-2", "explorer-4"])
        #expect(snapshot.pinnedTileIDs == ["explorer-3", "explorer-1"])

        let extendedCatalog = initialCatalog + [AgentInstanceID(roleSlug: "explorer", ordinal: 5)]
        let withNewRole = PipelineSubagentGridOrderEngine.orderedTags(catalogTags: extendedCatalog, snapshot: snapshot)
        #expect(withNewRole.map(\.code) == ["explorer-3", "explorer-1", "explorer-2", "explorer-4", "explorer-5"])

        let afterUnpin = PipelineSubagentGridOrderEngine.togglePin(
            AgentInstanceID(roleSlug: "explorer", ordinal: 3),
            in: snapshot,
            catalogTags: extendedCatalog
        )
        let orderedAfterUnpin = PipelineSubagentGridOrderEngine.orderedTags(
            catalogTags: extendedCatalog,
            snapshot: afterUnpin
        )
        #expect(orderedAfterUnpin.map(\.code) == ["explorer-1", "explorer-3", "explorer-2", "explorer-4", "explorer-5"])
        #expect(afterUnpin.pinnedTileIDs == ["explorer-1"])
    }

    @Test
    func `Drag and Drop меняет порядок внутри Pinned и Unpinned, но игнорирует кросс-групповой перенос`() {
        let catalog: [AgentActorTag] = (1 ... 4).map { AgentInstanceID(roleSlug: "explorer", ordinal: $0) }
        let initial = SessionTileListSnapshot(
            orderedTileIDs: ["explorer-1", "explorer-2", "explorer-3", "explorer-4"],
            pinnedTileIDs: ["explorer-1", "explorer-2"]
        )

        let pinnedMoved = PipelineSubagentGridOrderEngine.reorder(
            source: AgentInstanceID(roleSlug: "explorer", ordinal: 2),
            before: AgentInstanceID(roleSlug: "explorer", ordinal: 1),
            in: initial,
            catalogTags: catalog
        )
        #expect(pinnedMoved.orderedTileIDs == ["explorer-2", "explorer-1", "explorer-3", "explorer-4"])
        #expect(pinnedMoved.pinnedTileIDs == ["explorer-2", "explorer-1"])

        let unpinnedMoved = PipelineSubagentGridOrderEngine.reorder(
            source: AgentInstanceID(roleSlug: "explorer", ordinal: 4),
            before: AgentInstanceID(roleSlug: "explorer", ordinal: 3),
            in: pinnedMoved,
            catalogTags: catalog
        )
        #expect(unpinnedMoved.orderedTileIDs == ["explorer-2", "explorer-1", "explorer-4", "explorer-3"])

        let crossGroupIgnored = PipelineSubagentGridOrderEngine.reorder(
            source: AgentInstanceID(roleSlug: "explorer", ordinal: 3),
            before: AgentInstanceID(roleSlug: "explorer", ordinal: 1),
            in: unpinnedMoved,
            catalogTags: catalog
        )
        #expect(crossGroupIgnored == unpinnedMoved)
    }

    @Test
    func `Резолюция слота изолирует DEC и показывает Default-бейдж только при отсутствии профильных моделей`() {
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

    @Test
    func `Честный пустой массив моделей формирует корректные подсказки деградации`() {
        let thkModel = makeModel(title: "Think", tag: .thinking, isDefault: true)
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

    @Test
    func `PipelineLiveActivityState хранит ровно один активный модуль на агента и поддерживает параллельность`() {
        var activity = PipelineLiveActivityState(isMainAgentWorking: true)
        activity.setActiveModule(.thinking, for: .defaultRoot)
        #expect(activity.activeCognitiveModules == [.thinking])

        activity.setActiveModule(.decision, for: .defaultRoot)
        #expect(activity.activeCognitiveModules == [.decision])

        activity.setActiveModule(.execution, for: AgentInstanceID(roleSlug: "browser"))
        #expect(activity.activeCognitiveModules == [.decision, .execution])

        activity.clearActiveModule(for: AgentInstanceID(roleSlug: "browser"))
        #expect(activity.activeCognitiveModules == [.decision])

        activity.clearActiveModule(for: .defaultRoot)
        #expect(activity.activeCognitiveModules.isEmpty)
    }
}
