// ABOUTME: PresentationState/OrchestrationStore+ContextGraph.swift
// ROLE: Расширение OrchestrationStore для управления проекцией Context Graph Mission Map, линзами, фильтрами, Local Focus и живым радаром.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*; делегирует платформенные вызовы через OrchestrationActionPort.
// CONTEXT: Связывает чистый движок ContextGraphProjectionEngine с реактивным UI-слоем FeatureOrchestration и биндером событий.

package import Domain
import Foundation

extension OrchestrationStore {
    // MARK: - Кэшированный пересчёт проекции карты контекста

    /// Пересчитывает кэшированную детерминированную проекцию графа только при изменении входных данных.
    internal func recomputeProjectedContextGraph() {
        guard let snapshot = contextGraph, !snapshot.isEmpty else {
            if projectedContextGraph != .empty {
                projectedContextGraph = .empty
            }
            return
        }
        let next = ContextGraphProjectionEngine.project(
            snapshot: snapshot,
            lens: contextGraphLens,
            filter: contextGraphFilter,
            localFocus: contextGraphLocalFocus,
            liveActivity: contextGraphLiveActivity,
            subagentContexts: subagentWorkingContexts,
            roleSpecsByTag: roleSpecsByTag
        )
        if projectedContextGraph != next {
            projectedContextGraph = next
        }
    }

    // MARK: - Управление линзой, фильтрами и локальным фокусом

    /// Переключает активную визуальную линзу карты контекста.
    package func setContextGraphLens(_ lens: ContextGraphLensMode) {
        guard contextGraphLens != lens else { return }
        contextGraphLens = lens
        recomputeProjectedContextGraph()
    }

    /// Применяет обновлённые критерии фильтрации узлов и скоупа субагентов.
    package func updateContextGraphFilter(_ filter: ContextGraphFilterCriteria) {
        guard contextGraphFilter != filter else { return }
        contextGraphFilter = filter
        recomputeProjectedContextGraph()
    }

    /// Сбрасывает все фильтры карты контекста к значениям по умолчанию.
    package func resetContextGraphFilters() {
        guard contextGraphFilter != .default else { return }
        contextGraphFilter = .default
        recomputeProjectedContextGraph()
    }

    /// Включает режим локального фокуса вокруг указанного узла на `1–2` хопа.
    package func focusContextGraphLocally(
        on nodeID: String,
        hops: Int = ContextGraphTokens.defaultQueryDepth
    ) {
        let next = ContextGraphLocalFocus(centerNodeID: nodeID, hops: hops)
        guard contextGraphLocalFocus != next else { return }
        contextGraphLocalFocus = next
        recomputeProjectedContextGraph()
    }

    /// Выходит из режима локального фокуса, возвращая полный граф с текущими фильтрами.
    package func exitContextGraphLocalFocus() {
        guard contextGraphLocalFocus != nil else { return }
        contextGraphLocalFocus = nil
        recomputeProjectedContextGraph()
    }

    // MARK: - Интеграция с Obsidian и @-меншенами

    /// Открывает Markdown-файл узла в Obsidian (или в Finder при отсутствии Obsidian).
    package func openContextNodeInObsidian(_ node: ContextGraphNodeDescriptor) {
        guard !node.canonicalFilePath.isEmpty else { return }
        port.openContextNodeInObsidian(node.canonicalFilePath)
    }

    /// Формирует дескриптор `@`-меншена для быстрой вставки узла графа в композер промпта.
    package func makeAtMentionCandidate(for node: ContextGraphNodeDescriptor) -> AtMentionCandidateDescriptor {
        AtMentionCandidateDescriptor(
            id: "ctx:\(node.id)",
            category: .contextGraph,
            badge: .contextNode,
            insertionToken: node.fileStem,
            title: node.title,
            subtitle: node.relativeDisplayPath,
            target: .contextNode(nodeID: node.id, relativeFilePath: node.relativeDisplayPath),
            isPrioritySessionItem: false
        )
    }

    // MARK: - Живой радар обращений query_context

    /// Фиксирует живое обращение агента к узлу графа, запуская импульс и наращивая тепловой след сессии.
    package func recordContextGraphNodeAccess(
        nodeID: String,
        actorTag: AgentActorTag,
        fromSourceNodeID: String? = nil
    ) {
        contextGraphLiveActivity.recordAccess(
            nodeID: nodeID,
            actorTag: actorTag,
            fromSourceNodeID: fromSourceNodeID
        )
        recomputeProjectedContextGraph()
    }

    /// Снимает активный импульс с узла по истечении таймера, сохраняя тепловой след за сессию.
    package func clearActiveContextGraphPulse(nodeID: String) {
        contextGraphLiveActivity.clearActivePulse(nodeID: nodeID)
        recomputeProjectedContextGraph()
    }

    /// Полностью очищает состояние живого радара и тепловой след при сбросе сессии.
    package func resetContextGraphLiveActivity() {
        guard contextGraphLiveActivity != .idle else { return }
        contextGraphLiveActivity = .idle
        recomputeProjectedContextGraph()
    }
}
