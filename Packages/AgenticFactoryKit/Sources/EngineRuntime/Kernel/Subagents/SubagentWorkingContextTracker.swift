// ABOUTME: EngineRuntime/Kernel/Subagents/SubagentWorkingContextTracker.swift
// ROLE: Потокобезопасный трекер жизненного цикла (Sleep/Working/Standby/Stopped) и рабочего окна памяти резидентных субагентов.
// BOUNDARIES: Nonisolated-класс на базе MutexBox; запрещены зависимости от SwiftUI, @MainActor, @Observable и сетевых клиентов LLM.
// CONTEXT: Отслеживает состояние и накопленный контекст субагентов для SubagentOrchestrationService, AgentKernel и RuntimeTurnOrchestrator.

package import Domain
package import Foundation
import CommonFoundation

/// Потокобезопасный сервис отслеживания активной памяти и состояния жизненного цикла резидентных саб-агентов по ключу
/// `(sessionID, actorTag)`.
package final class SubagentWorkingContextTracker: Sendable {
    struct SessionAgentKey: Hashable, Sendable {
        let sessionID: UUID
        let actorTag: AgentActorTag

        func hash(into hasher: inout Hasher) {
            hasher.combine(sessionID)
            hasher.combine(actorTag)
        }
    }

    struct MutableAgentContextState: Sendable {
        var lifecycleState: SubagentLifecycleState = .sleeping
        var activeBrief: String?
        var recommendedNodeIDs: [String] = []
        var queriedNodeIDs: [String] = []
        var orderedTouchedPaths: [String] = []
        var touchedFilesByPath: [String: SubagentTouchedFileEntry] = [:]
        var estimatedWindowTokens: Int = 0

        mutating func resetToSleep() {
            lifecycleState = .sleeping
            activeBrief = nil
            recommendedNodeIDs.removeAll()
            queriedNodeIDs.removeAll()
            orderedTouchedPaths.removeAll()
            touchedFilesByPath.removeAll()
            estimatedWindowTokens = 0
        }

        mutating func appendUniqueRecommended(_ nodeIDs: [String]) {
            for raw in nodeIDs {
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty, !recommendedNodeIDs.contains(trimmed) else { continue }
                recommendedNodeIDs.append(trimmed)
            }
        }

        mutating func appendUniqueQueried(_ nodeIDs: [String]) {
            for raw in nodeIDs {
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty, !queriedNodeIDs.contains(trimmed) else { continue }
                queriedNodeIDs.append(trimmed)
            }
        }

        mutating func upsertTouchedFile(relativePath: String, wasModified: Bool, estimatedTokens: Int) {
            let trimmed = relativePath.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            if let existing = touchedFilesByPath[trimmed] {
                touchedFilesByPath[trimmed] = SubagentTouchedFileEntry(
                    relativePath: trimmed,
                    wasModified: existing.wasModified || wasModified,
                    estimatedTokens: max(existing.estimatedTokens, max(0, estimatedTokens))
                )
            } else {
                orderedTouchedPaths.append(trimmed)
                touchedFilesByPath[trimmed] = SubagentTouchedFileEntry(
                    relativePath: trimmed,
                    wasModified: wasModified,
                    estimatedTokens: max(0, estimatedTokens)
                )
            }
        }

        var snapshot: SubagentWorkingContextSnapshot {
            guard lifecycleState.hasWarmMemory else {
                return .empty
            }
            let files = orderedTouchedPaths.compactMap { touchedFilesByPath[$0] }
            return SubagentWorkingContextSnapshot(
                activeBrief: activeBrief,
                recommendedNodeIDs: recommendedNodeIDs,
                queriedNodeIDs: queriedNodeIDs,
                touchedFiles: files,
                estimatedWindowTokens: max(0, estimatedWindowTokens)
            )
        }
    }

    private let storage: MutexBox<[SessionAgentKey: MutableAgentContextState]>

    package init() {
        self.storage = MutexBox([:])
    }

    /// Возвращает текущее состояние жизненного цикла саб-агента в рамках сессии (по умолчанию `.sleeping`).
    package func lifecycleState(sessionID: UUID, actorTag: AgentActorTag) -> SubagentLifecycleState {
        let key = SessionAgentKey(sessionID: sessionID, actorTag: actorTag)
        return storage.read { map in
            map[key]?.lifecycleState ?? .sleeping
        }
    }

    /// Возвращает карту состояний жизненного цикла всех объявленных саб-агентов отряда для указанной сессии.
    package func statesBySubagent(
        sessionID: UUID?,
        declaredAgents: [AgentActorTag]
    ) -> [AgentActorTag: SubagentLifecycleState] {
        let subagents = declaredAgents.filter { !$0.isDefaultRoot }
        guard let sessionID else {
            return Dictionary(uniqueKeysWithValues: subagents.map { ($0, .sleeping) })
        }
        return storage.read { map in
            var result: [AgentActorTag: SubagentLifecycleState] = [:]
            for agent in subagents {
                let key = SessionAgentKey(sessionID: sessionID, actorTag: agent)
                result[agent] = map[key]?.lifecycleState ?? .sleeping
            }
            return result
        }
    }

    /// Возвращает текущий слепок рабочего контекста конкретного саб-агента (`Context (0)` в состоянии `.sleeping`).
    package func workingContextSnapshot(
        sessionID: UUID,
        actorTag: AgentActorTag
    ) -> SubagentWorkingContextSnapshot {
        let key = SessionAgentKey(sessionID: sessionID, actorTag: actorTag)
        return storage.read { map in
            map[key]?.snapshot ?? .empty
        }
    }

    /// Возвращает карту слепков рабочего контекста всех объявленных саб-агентов отряда для указанной сессии.
    package func snapshotsBySubagent(
        sessionID: UUID?,
        declaredAgents: [AgentActorTag]
    ) -> [AgentActorTag: SubagentWorkingContextSnapshot] {
        let subagents = declaredAgents.filter { !$0.isDefaultRoot }
        guard let sessionID else {
            return Dictionary(uniqueKeysWithValues: subagents.map { ($0, .empty) })
        }
        return storage.read { map in
            var result: [AgentActorTag: SubagentWorkingContextSnapshot] = [:]
            for agent in subagents {
                let key = SessionAgentKey(sessionID: sessionID, actorTag: agent)
                result[agent] = map[key]?.snapshot ?? .empty
            }
            return result
        }
    }

    /// Возвращает объединённый набор разрешённых корневых узлов `.context/` для тёплого окна саб-агента.
    package func scopedNodeIDs(
        sessionID: UUID,
        actorTag: AgentActorTag,
        additionalNodeIDs: [String] = [],
        resetContext: Bool = false
    ) -> Set<String> {
        let key = SessionAgentKey(sessionID: sessionID, actorTag: actorTag)
        return storage.read { map in
            var seeds = Set<String>()
            if !resetContext, let existing = map[key], existing.lifecycleState.hasWarmMemory {
                seeds.formUnion(existing.recommendedNodeIDs)
                seeds.formUnion(existing.queriedNodeIDs)
            }
            for nodeID in additionalNodeIDs {
                let trimmed = nodeID.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    seeds.insert(trimmed)
                }
            }
            return seeds
        }
    }

    /// Регистрирует пробуждение саб-агента (`sleeping | standby | stopped -> working`), обновляя бриф и рекомендованные
    /// узлы `.context/`.
    @discardableResult
    package func recordDelegationStarted(
        sessionID: UUID,
        request: AgentDelegationSpec,
        resolvedRecommendedNodeIDs: [String] = [],
        estimatedInitialTokens: Int = 0
    ) -> SubagentWorkingContextSnapshot {
        let key = SessionAgentKey(sessionID: sessionID, actorTag: request.targetAgentID)
        let effectiveNodes = resolvedRecommendedNodeIDs.isEmpty ? request
            .targetContextNodeIDs : resolvedRecommendedNodeIDs
        return storage.withLock { map in
            var entry = map[key] ?? MutableAgentContextState()
            if request.resetContext {
                entry.resetToSleep()
            }
            entry.lifecycleState = .working
            entry.activeBrief = request.objective
            entry.appendUniqueRecommended(effectiveNodes)
            if estimatedInitialTokens > 0 {
                entry.estimatedWindowTokens = max(entry.estimatedWindowTokens, estimatedInitialTokens)
            }
            map[key] = entry
            return entry.snapshot
        }
    }

    /// Обновляет рабочий контекст саб-агента по результату выполненного инструмента (`query_context`, `read_file`,
    /// `write_file`, `edit_file`).
    @discardableResult
    package func recordToolCallCompleted(
        sessionID: UUID,
        actorTag: AgentActorTag,
        call: AgentToolCall,
        result: AgentToolResult,
        workspaceRootURL: URL?,
        contextGraph: ContextGraphSnapshot
    ) -> SubagentWorkingContextSnapshot {
        guard !actorTag.isDefaultRoot, !result.isError else {
            return workingContextSnapshot(sessionID: sessionID, actorTag: actorTag)
        }
        let args = (try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON)) ?? [:]
        let toolKind = AgentToolKind(rawValue: call.toolName)
        let key = SessionAgentKey(sessionID: sessionID, actorTag: actorTag)
        let precomputedTokensByPath = Self.precomputeModifiedFileTokens(
            toolKind: toolKind,
            args: args,
            result: result,
            workspaceRootURL: workspaceRootURL
        )

        return storage.withLock { map in
            var entry = map[key] ?? MutableAgentContextState()
            if !entry.lifecycleState.hasWarmMemory {
                entry.lifecycleState = .working
            }
            let toolApplication = CompletedToolApplication(
                toolKind: toolKind,
                args: args,
                result: result,
                workspaceRootURL: workspaceRootURL,
                contextGraph: contextGraph,
                precomputedTokensByPath: precomputedTokensByPath
            )
            Self.applyCompletedTool(toolApplication, entry: &entry)
            map[key] = entry
            return entry.snapshot
        }
    }

    private static func precomputeModifiedFileTokens(
        toolKind: AgentToolKind?,
        args: [String: Any],
        result: AgentToolResult,
        workspaceRootURL: URL?
    ) -> [String: Int] {
        guard toolKind == .writeFile || toolKind == .editFile else { return [:] }
        var paths = result.modifiedRelativePaths
        if paths.isEmpty, let rawPath = args[AgentToolTokens.pathParam] as? String {
            paths = [normalizeRelativePath(rawPath, workspaceRootURL: workspaceRootURL)]
        }
        var resultMap: [String: Int] = [:]
        for path in paths {
            let normalizedPath = normalizeRelativePath(path, workspaceRootURL: workspaceRootURL)
            resultMap[normalizedPath] = estimateDiskOrPayloadFileTokens(
                relativePath: normalizedPath,
                workspaceRootURL: workspaceRootURL,
                args: args
            )
        }
        return resultMap
    }

    private struct CompletedToolApplication {
        let toolKind: AgentToolKind?
        let args: [String: Any]
        let result: AgentToolResult
        let workspaceRootURL: URL?
        let contextGraph: ContextGraphSnapshot
        let precomputedTokensByPath: [String: Int]
    }

    private static func applyCompletedTool(
        _ application: CompletedToolApplication,
        entry: inout MutableAgentContextState
    ) {
        switch application.toolKind {
        case .queryContext:
            if let rawNodeID = (application.args[AgentToolTokens.nodeIDParam] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               !rawNodeID.isEmpty {
                let canonicalID = application.contextGraph.resolveNode(matching: rawNodeID)?.id ?? rawNodeID
                entry.appendUniqueQueried([canonicalID])
            } else if !entry.recommendedNodeIDs.isEmpty {
                entry.appendUniqueQueried(entry.recommendedNodeIDs)
            }

        case .readFile:
            if let rawPath = application.args[AgentToolTokens.pathParam] as? String {
                let normalizedPath = normalizeRelativePath(rawPath, workspaceRootURL: application.workspaceRootURL)
                let tokens = HarnessTokens.estimateTokens(for: application.result.content)
                entry.upsertTouchedFile(
                    relativePath: normalizedPath,
                    wasModified: false,
                    estimatedTokens: tokens
                )
            }

        case .writeFile, .editFile:
            for (normalizedPath, fileTokens) in application.precomputedTokensByPath.sorted(by: { $0.key < $1.key }) {
                entry.upsertTouchedFile(
                    relativePath: normalizedPath,
                    wasModified: true,
                    estimatedTokens: fileTokens
                )
            }

        default:
            break
        }
    }

    /// Фиксирует фактический объём активного окна токенов саб-агента по телеметрии шага LLM (`usage.totalTokens`).
    @discardableResult
    package func recordStepWindowTokens(
        sessionID: UUID,
        actorTag: AgentActorTag,
        totalWindowTokens: Int
    ) -> SubagentWorkingContextSnapshot {
        let key = SessionAgentKey(sessionID: sessionID, actorTag: actorTag)
        return storage.withLock { map in
            var entry = map[key] ?? MutableAgentContextState()
            entry.estimatedWindowTokens = max(0, totalWindowTokens)
            map[key] = entry
            return entry.snapshot
        }
    }

    /// Завершает ход делегирования саб-агента переходом в `.standby`, `.stopped` или `.sleeping`.
    @discardableResult
    package func recordDelegationFinished(
        sessionID: UUID,
        actorTag: AgentActorTag,
        finalState: SubagentLifecycleState,
        fallbackWindowTokens: Int? = nil
    ) -> SubagentWorkingContextSnapshot {
        let key = SessionAgentKey(sessionID: sessionID, actorTag: actorTag)
        return storage.withLock { map in
            var entry = map[key] ?? MutableAgentContextState()
            entry.lifecycleState = finalState
            if let fallbackWindowTokens, entry.estimatedWindowTokens == 0 {
                entry.estimatedWindowTokens = max(0, fallbackWindowTokens)
            }
            if finalState == .sleeping {
                entry.resetToSleep()
            }
            map[key] = entry
            return entry.snapshot
        }
    }

    /// Переводит саб-агента в `.sleeping` и полностью обнуляет его активный рабочий контекст.
    package func resetSubagentToSleep(sessionID: UUID, actorTag: AgentActorTag) {
        let key = SessionAgentKey(sessionID: sessionID, actorTag: actorTag)
        storage.withLock { map in
            var entry = map[key] ?? MutableAgentContextState()
            entry.resetToSleep()
            map[key] = entry
        }
    }

    /// Полностью удаляет рабочие контексты всех саб-агентов удалённой или закрытой сессии.
    package func evictSession(_ sessionID: UUID) {
        storage.withLock { map in
            let keysToRemove = map.keys.filter { $0.sessionID == sessionID }
            for key in keysToRemove {
                map.removeValue(forKey: key)
            }
        }
    }

    func applyReconstructedStates(
        _ rebuiltByAgent: [AgentActorTag: MutableAgentContextState],
        sessionID: UUID
    ) {
        storage.withLock { map in
            for (agent, rebuiltState) in rebuiltByAgent {
                let key = SessionAgentKey(sessionID: sessionID, actorTag: agent)
                map[key] = rebuiltState
            }
        }
    }

    static func normalizeRelativePath(_ rawPath: String, workspaceRootURL: URL?) -> String {
        AgentKernel.normalizeCheckpointRelativePath(rawPath, rootURL: workspaceRootURL)
    }

    static func estimateDiskOrPayloadFileTokens(
        relativePath: String,
        workspaceRootURL: URL?,
        args: [String: Any]
    ) -> Int {
        if let workspaceRootURL, !relativePath.isEmpty {
            let fileURL = workspaceRootURL.appendingPathComponent(relativePath)
            if let text = try? String(contentsOf: fileURL, encoding: .utf8) {
                return HarnessTokens.estimateTokens(for: text)
            }
        }
        if let content = args[AgentToolTokens.contentParam] as? String {
            return HarnessTokens.estimateTokens(for: content)
        }
        if let replacement = args[AgentToolTokens.replacementParam] as? String {
            return HarnessTokens.estimateTokens(for: replacement)
        }
        return 0
    }
}
