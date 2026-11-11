//
//  SubagentWorkingContextTracker.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel/Subagents
//  Потокобезопасный трекер рабочего контекста, жизненного цикла резидентных саб-агентов (Sleep / Working / Standby / Stopped), реконструкции из JSONL и детерминированного генератора <subagent_memory_footprint> (SDD AC-3, AC-6, AC-10, AC-11 / Synchronization.Mutex / SRP / Sendable / Zero Magic)
//

import Foundation
import Synchronization

/// Потокобезопасный сервис отслеживания активной памяти и состояния жизненного цикла резидентных саб-агентов по ключу `(sessionID, actorTag)` (`AC-3`, `AC-6`, `AC-10`, `AC-11`).
///
/// **Why & How:**
/// 1. Не блокирует `@MainActor` во время параллельного `fan-out` исполнения нескольких саб-агентов (`Synchronization.Mutex`).
/// 2. Собирает реальный `SubagentWorkingContextSnapshot` (`activeBrief`, `recommendedNodeIDs`, `queriedNodeIDs`, `touchedFiles` с токенами и флагом модификации, `estimatedWindowTokens`) для честной вкладки `Workspace -> Context`.
/// 3. Детерминированно реконструирует состояние и память при переключении чатов из `events-SA-N.jsonl` после последнего маркера `resetMemory: true`.
/// 4. Формирует 3-строчный блок `<subagent_memory_footprint>` (~30 токенов, `0` вызовов LLM) в конце каждого хода саб-агента (`AC-11`).
nonisolated public final class SubagentWorkingContextTracker: Sendable {
    struct SessionAgentKey: Hashable, Sendable {
        let sessionID: UUID
        let actorTag: AgentActorTag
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

    private let storage: Mutex<[SessionAgentKey: MutableAgentContextState]>

    public init() {
        self.storage = Mutex([:])
    }

    // MARK: - Чтение состояний и снимков контекста

    /// Возвращает текущее состояние жизненного цикла саб-агента в рамках сессии (по умолчанию `.sleeping`).
    public func lifecycleState(sessionID: UUID, actorTag: AgentActorTag) -> SubagentLifecycleState {
        let key = SessionAgentKey(sessionID: sessionID, actorTag: actorTag)
        return storage.withLock { map in
            map[key]?.lifecycleState ?? .sleeping
        }
    }

    /// Возвращает карту состояний жизненного цикла всех объявленных саб-агентов отряда для указанной сессии (`AC-2`, `AC-3`).
    public func statesBySubagent(
        sessionID: UUID?,
        declaredAgents: [AgentActorTag]
    ) -> [AgentActorTag: SubagentLifecycleState] {
        let subagents = declaredAgents.filter(\.isSubAgent)
        guard let sessionID else {
            return Dictionary(uniqueKeysWithValues: subagents.map { ($0, .sleeping) })
        }
        return storage.withLock { map in
            var result: [AgentActorTag: SubagentLifecycleState] = [:]
            for agent in subagents {
                let key = SessionAgentKey(sessionID: sessionID, actorTag: agent)
                result[agent] = map[key]?.lifecycleState ?? .sleeping
            }
            return result
        }
    }

    /// Возвращает текущий слепок рабочего контекста конкретного саб-агента (`Context (0)` в состоянии `.sleeping`).
    public func workingContextSnapshot(
        sessionID: UUID,
        actorTag: AgentActorTag
    ) -> SubagentWorkingContextSnapshot {
        let key = SessionAgentKey(sessionID: sessionID, actorTag: actorTag)
        return storage.withLock { map in
            map[key]?.snapshot ?? .empty
        }
    }

    /// Возвращает карту слепков рабочего контекста всех объявленных саб-агентов отряда для указанной сессии (`AC-10`).
    public func snapshotsBySubagent(
        sessionID: UUID?,
        declaredAgents: [AgentActorTag]
    ) -> [AgentActorTag: SubagentWorkingContextSnapshot] {
        let subagents = declaredAgents.filter(\.isSubAgent)
        guard let sessionID else {
            return Dictionary(uniqueKeysWithValues: subagents.map { ($0, .empty) })
        }
        return storage.withLock { map in
            var result: [AgentActorTag: SubagentWorkingContextSnapshot] = [:]
            for agent in subagents {
                let key = SessionAgentKey(sessionID: sessionID, actorTag: agent)
                result[agent] = map[key]?.snapshot ?? .empty
            }
            return result
        }
    }

    /// Возвращает объединённый набор разрешённых корневых узлов `.context/` для тёплого окна саб-агента (`AC-6`, `AC-10`).
    public func scopedNodeIDs(
        sessionID: UUID,
        actorTag: AgentActorTag,
        additionalNodeIDs: [String] = [],
        resetContext: Bool = false
    ) -> Set<String> {
        let key = SessionAgentKey(sessionID: sessionID, actorTag: actorTag)
        return storage.withLock { map in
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

    // MARK: - Мутации хода делегирования и вызовов инструментов

    /// Регистрирует пробуждение саб-агента (`sleeping | standby | stopped -> working`), обновляя активный бриф и рекомендованные узлы `.context/`.
    @discardableResult
    public func recordDelegationStarted(
        sessionID: UUID,
        request: SubagentDelegationRequest,
        resolvedRecommendedNodeIDs: [String] = [],
        estimatedInitialTokens: Int = 0
    ) -> SubagentWorkingContextSnapshot {
        let key = SessionAgentKey(sessionID: sessionID, actorTag: request.targetAgent)
        let effectiveNodes = resolvedRecommendedNodeIDs.isEmpty ? request.targetContextNodeIDs : resolvedRecommendedNodeIDs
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

    /// Обновляет рабочий контекст саб-агента по результату выполненного инструмента (`query_context`, `read_file`, `write_file`, `edit_file`).
    @discardableResult
    public func recordToolCallCompleted(
        sessionID: UUID,
        actorTag: AgentActorTag,
        call: AgentToolCall,
        result: AgentToolResult,
        workspaceRootURL: URL?,
        contextGraph: ContextGraphSnapshot
    ) -> SubagentWorkingContextSnapshot {
        guard actorTag.isSubAgent, !result.isError else {
            return workingContextSnapshot(sessionID: sessionID, actorTag: actorTag)
        }
        let args = (try? AgentToolArgumentDecoder.decodeObject(from: call.argumentsJSON)) ?? [:]
        let toolKind = AgentToolKind(rawValue: call.toolName)
        let key = SessionAgentKey(sessionID: sessionID, actorTag: actorTag)

        return storage.withLock { map in
            var entry = map[key] ?? MutableAgentContextState()
            if !entry.lifecycleState.hasWarmMemory {
                entry.lifecycleState = .working
            }

            switch toolKind {
            case .queryContext:
                if let rawNodeID = (args[AgentToolTokens.nodeIDParam] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !rawNodeID.isEmpty {
                    let canonicalID = contextGraph.resolveNode(matching: rawNodeID)?.id ?? rawNodeID
                    entry.appendUniqueQueried([canonicalID])
                } else if !entry.recommendedNodeIDs.isEmpty {
                    entry.appendUniqueQueried(entry.recommendedNodeIDs)
                }

            case .readFile:
                if let rawPath = args[AgentToolTokens.pathParam] as? String {
                    let normalizedPath = Self.normalizeRelativePath(rawPath, workspaceRootURL: workspaceRootURL)
                    let tokens = HarnessRuleParser.estimateTokens(for: result.content)
                    entry.upsertTouchedFile(
                        relativePath: normalizedPath,
                        wasModified: false,
                        estimatedTokens: tokens
                    )
                }

            case .writeFile, .editFile:
                var paths = result.modifiedRelativePaths
                if paths.isEmpty, let rawPath = args[AgentToolTokens.pathParam] as? String {
                    paths = [Self.normalizeRelativePath(rawPath, workspaceRootURL: workspaceRootURL)]
                }
                for path in paths {
                    let normalizedPath = Self.normalizeRelativePath(path, workspaceRootURL: workspaceRootURL)
                    let fileTokens = Self.estimateDiskOrPayloadFileTokens(
                        relativePath: normalizedPath,
                        workspaceRootURL: workspaceRootURL,
                        args: args
                    )
                    entry.upsertTouchedFile(
                        relativePath: normalizedPath,
                        wasModified: true,
                        estimatedTokens: fileTokens
                    )
                }

            case .searchCodebase, .runCommand, .delegateSubagent, .none:
                break
            }

            map[key] = entry
            return entry.snapshot
        }
    }

    /// Фиксирует фактический объём активного окна токенов саб-агента по телеметрии шага LLM (`usage.totalTokens`).
    @discardableResult
    public func recordStepWindowTokens(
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

    /// Завершает ход делегирования саб-агента переходом в `.standby` или `.stopped`.
    @discardableResult
    public func recordDelegationFinished(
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

    /// Переводит саб-агента в `.sleeping` и полностью обнуляет его активный рабочий контекст (`AC-3`, `AC-6`).
    public func resetSubagentToSleep(sessionID: UUID, actorTag: AgentActorTag) {
        let key = SessionAgentKey(sessionID: sessionID, actorTag: actorTag)
        storage.withLock { map in
            var entry = map[key] ?? MutableAgentContextState()
            entry.resetToSleep()
            map[key] = entry
        }
    }

    /// Очищает все записи указанной сессии (при удалении или откате сессии).
    public func invalidateSession(_ sessionID: UUID) {
        storage.withLock { map in
            map = map.filter { $0.key.sessionID != sessionID }
        }
    }

    /// Полная очистка трекера.
    public func invalidateAll() {
        storage.withLock { map in
            map.removeAll()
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

    // MARK: - Фасад к SubagentMemoryFootprintFormatter (AC-11 / 100% DRY)

    /// Делегирует форматирование `<subagent_memory_footprint>` специализированному `SubagentMemoryFootprintFormatter` (`SRP`).
    public static func formatMemoryFootprint(
        roleSpec: SystemHarnessAgentRoleSpec,
        state: SubagentLifecycleState,
        snapshot: SubagentWorkingContextSnapshot,
        isKVCacheWarm: Bool? = nil
    ) -> String {
        SubagentMemoryFootprintFormatter.format(
            roleSpec: roleSpec,
            state: state,
            snapshot: snapshot,
            isKVCacheWarm: isKVCacheWarm
        )
    }

    // MARK: - Вспомогательные утилиты нормализации путей и оценки токенов

    static func normalizeRelativePath(_ rawPath: String, workspaceRootURL: URL?) -> String {
        var trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if let workspaceRootURL, trimmed.hasPrefix(SandboxTokens.pathSeparator) {
            let rootStandard = workspaceRootURL.resolvingSymlinksInPath().standardizedFileURL.path + SandboxTokens.pathSeparator
            let candidateStandard = URL(fileURLWithPath: trimmed).resolvingSymlinksInPath().standardizedFileURL.path
            if candidateStandard.hasPrefix(rootStandard) {
                trimmed = String(candidateStandard.dropFirst(rootStandard.count))
            }
        }
        while trimmed.hasPrefix(AgentCacheTokens.dotSlashPrefix) || trimmed.hasPrefix(AgentCacheTokens.slashPrefix) {
            if trimmed.hasPrefix(AgentCacheTokens.dotSlashPrefix) {
                trimmed = String(trimmed.dropFirst(AgentCacheTokens.dotSlashPrefix.count))
            } else if trimmed.hasPrefix(AgentCacheTokens.slashPrefix) {
                trimmed = String(trimmed.dropFirst(AgentCacheTokens.slashPrefix.count))
            }
        }
        return trimmed
    }

    static func estimateDiskOrPayloadFileTokens(
        relativePath: String,
        workspaceRootURL: URL?,
        args: [String: Any]
    ) -> Int {
        if let workspaceRootURL, !relativePath.isEmpty {
            let fileURL = workspaceRootURL.appendingPathComponent(relativePath)
            if let text = try? String(contentsOf: fileURL, encoding: .utf8) {
                return HarnessRuleParser.estimateTokens(for: text)
            }
        }
        if let content = args[AgentToolTokens.contentParam] as? String {
            return HarnessRuleParser.estimateTokens(for: content)
        }
        if let replacement = args[AgentToolTokens.replacementParam] as? String {
            return HarnessRuleParser.estimateTokens(for: replacement)
        }
        return 0
    }
}
