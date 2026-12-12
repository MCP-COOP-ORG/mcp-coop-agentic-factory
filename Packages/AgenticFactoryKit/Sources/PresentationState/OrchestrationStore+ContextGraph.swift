// ABOUTME: PresentationState/OrchestrationStore+ContextGraph.swift
// ROLE: Расширение OrchestrationStore для управления проекцией Context Graph Mission Map, линзами, фильтрами, Local Focus и живым радаром.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*; делегирует платформенные вызовы через OrchestrationActionPort.
// CONTEXT: Связывает чистый движок ContextGraphProjectionEngine с реактивным UI-слоем FeatureOrchestration и биндером событий.

package import Domain
import Foundation

package extension OrchestrationStore {
    // MARK: - Проксируемые токены состояния карты контекста

    /// Монотонно растущий токен сброса локального состояния холста и камеры в `ContextGraphWidget`.
    internal(set) var contextGraphViewportResetToken: Int {
        get { contextGraphState.contextGraphViewportResetToken }
        set { contextGraphState.contextGraphViewportResetToken = newValue }
    }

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
    func setContextGraphLens(_ lens: ContextGraphLensMode) {
        guard contextGraphLens != lens else { return }
        contextGraphLens = lens
        recomputeProjectedContextGraph()
    }

    /// Применяет обновлённые критерии фильтрации узлов и скоупа субагентов.
    func updateContextGraphFilter(_ filter: ContextGraphFilterCriteria) {
        guard contextGraphFilter != filter else { return }
        contextGraphFilter = filter
        recomputeProjectedContextGraph()
    }

    /// Сбрасывает все фильтры карты контекста к значениям по умолчанию.
    func resetContextGraphFilters() {
        guard contextGraphFilter != .default else { return }
        contextGraphFilter = .default
        recomputeProjectedContextGraph()
    }

    /// Включает режим локального фокуса вокруг указанного узла на `1–2` хопа.
    func focusContextGraphLocally(
        on nodeID: String,
        hops: Int = ContextGraphTokens.defaultQueryDepth
    ) {
        let next = ContextGraphLocalFocus(centerNodeID: nodeID, hops: hops)
        guard contextGraphLocalFocus != next else { return }
        contextGraphLocalFocus = next
        recomputeProjectedContextGraph()
    }

    /// Выходит из режима локального фокуса, возвращая полный граф с текущими фильтрами.
    func exitContextGraphLocalFocus() {
        guard contextGraphLocalFocus != nil else { return }
        contextGraphLocalFocus = nil
        recomputeProjectedContextGraph()
    }

    /// Публикует команду масштабирования или подгонки камеры графа контекста с клавиатуры.
    func requestContextGraphCamera(_ kind: ContextGraphCameraShortcutKind) {
        let nextNonce = (contextGraphState.cameraShortcutCommand?.nonce ?? 0) &+ 1
        contextGraphState.cameraShortcutCommand = ContextGraphCameraShortcutCommand(
            nonce: nextNonce,
            kind: kind
        )
    }

    /// Атомарно сбрасывает линзу, фильтры, локальный фокус, состояние холста и запускает пересканирование графа.
    func resetAndRefreshContextGraph() async {
        contextGraphLens = .architecture
        contextGraphFilter = .default
        contextGraphLocalFocus = nil
        recomputeProjectedContextGraph()
        contextGraphViewportResetToken &+= 1
        await refreshContextGraph()
    }

    // MARK: - Интеграция с Obsidian и @-меншенами

    /// Открывает Markdown-файл узла в Obsidian (или в Finder при отсутствии Obsidian).
    func openContextNodeInObsidian(_ node: ContextGraphNodeDescriptor) {
        guard !node.canonicalFilePath.isEmpty else { return }
        port.openContextNodeInObsidian(node.canonicalFilePath)
    }

    /// Формирует дескриптор `@`-меншена для быстрой вставки узла графа в композер промпта.
    func makeAtMentionCandidate(for node: ContextGraphNodeDescriptor) -> AtMentionCandidateDescriptor {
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
    func recordContextGraphNodeAccess(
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
    func clearActiveContextGraphPulse(nodeID: String) {
        contextGraphLiveActivity.clearActivePulse(nodeID: nodeID)
        recomputeProjectedContextGraph()
    }
}
