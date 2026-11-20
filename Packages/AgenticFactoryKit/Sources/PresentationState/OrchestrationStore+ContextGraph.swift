// ABOUTME: PresentationState/OrchestrationStore+ContextGraph.swift
// ROLE: Расширение OrchestrationStore для управления проекцией Context Graph Mission Map, линзами, фильтрами, Local Focus и живым радаром.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*; делегирует платформенные вызовы через OrchestrationActionPort.
// CONTEXT: Связывает чистый движок ContextGraphProjectionEngine с реактивным UI-слоем FeatureOrchestration и биндером событий.

package import Domain
import Foundation

extension OrchestrationStore {
    // MARK: - Вычисляемая проекция карты контекста

    /// Текущая детерминированная проекция графа с учётом линзы, фильтров, локального фокуса и активности агентов.
    package var projectedContextGraph: ContextGraphProjectedScene {
        guard let snapshot = contextGraph, !snapshot.isEmpty else {
            return .empty
        }
        return ContextGraphProjectionEngine.project(
            snapshot: snapshot,
            lens: contextGraphLens,
            filter: contextGraphFilter,
            localFocus: contextGraphLocalFocus,
            liveActivity: contextGraphLiveActivity,
            subagentContexts: subagentWorkingContexts,
            roleSpecsByTag: roleSpecsByTag
        )
    }

    // MARK: - Управление линзой, фильтрами и локальным фокусом

    /// Переключает активную визуальную линзу карты контекста.
    package func setContextGraphLens(_ lens: ContextGraphLensMode) {
        contextGraphLens = lens
    }

    /// Применяет обновлённые критерии фильтрации узлов и скоупа субагентов.
    package func updateContextGraphFilter(_ filter: ContextGraphFilterCriteria) {
        contextGraphFilter = filter
    }

    /// Сбрасывает все фильтры карты контекста к значениям по умолчанию.
    package func resetContextGraphFilters() {
        contextGraphFilter = .default
    }

    /// Включает режим локального фокуса вокруг указанного узла на `1–2` хопа.
    package func focusContextGraphLocally(
        on nodeID: String,
        hops: Int = ContextGraphTokens.defaultQueryDepth
    ) {
        contextGraphLocalFocus = ContextGraphLocalFocus(centerNodeID: nodeID, hops: hops)
    }

    /// Выходит из режима локального фокуса, возвращая полный граф с текущими фильтрами.
    package func exitContextGraphLocalFocus() {
        contextGraphLocalFocus = nil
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
    }

    /// Снимает активный импульс с узла по истечении таймера, сохраняя тепловой след за сессию.
    package func clearActiveContextGraphPulse(nodeID: String) {
        contextGraphLiveActivity.clearActivePulse(nodeID: nodeID)
    }

    /// Полностью очищает состояние живого радара и тепловой след при сбросе сессии.
    package func resetContextGraphLiveActivity() {
        contextGraphLiveActivity = .idle
    }
}
