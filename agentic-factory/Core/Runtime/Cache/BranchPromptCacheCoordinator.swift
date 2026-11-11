//
//  BranchPromptCacheCoordinator.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Cache
//  Координатор жизненного цикла серверного префиксного KV-кеша Контура #1: 5-минутное горячее окно, заморозка systemPrompt и паспортов истории, инкрементальный расчет <context_graph_delta> и сигналов компакции (SDD AC-1, AC-2 / con-runtime-agent-caching / Swift 6 Strict Concurrency / Synchronization.Mutex / Zero Magic / 100% DRY)
//

import Foundation
import Synchronization

// MARK: - Результат подготовки префикса (Zero Magic / Sendable / Equatable)

/// Результат подготовки шага и разрешения эффективного префикса системного промпта Контура #1 (`AC-2`).
nonisolated public struct BranchPrefixPreparationResult: Sendable, Equatable {
    /// Эффективный системный промпт (замороженный `pinnedSystemPrompt` в горячем окне или свежий `candidateSystemPrompt` при остывании/холодном старте).
    public let effectiveSystemPrompt: String?
    /// Инкрементальный XML-блок дельты графа контекста `<context_graph_delta>...</context_graph_delta>` (если `nil` — граф не менялся или префикс обновлен целиком).
    public let contextGraphDeltaBlock: String?
    /// Состояние температурного окна серверного KV-кеша (`hot` или `coldExpired`).
    public let windowState: AgentCacheWindowState
    /// Причина сброса или обновления префикса (`none`, `coldStart`, `ttlExpired`, `toolsChanged`).
    public let cacheBustReason: AgentCacheBustReason
    /// Короткий `SHA-256` дайджест префикса (`systemPrompt + tools`) для телеметрии и sticky KV-routing.
    public let prefixHash: String
    /// Флаг заморозки системного промпта в рамках 5-минутного горячего окна.
    public let isSystemPromptPinned: Bool
    /// Сигнал для Контура #5: разрешено ли запустить компакцию старых наблюдений на остывшем кеше без штрафа по серверному KV-кешу.
    public let shouldRunColdCacheCompaction: Bool

    public init(
        effectiveSystemPrompt: String?,
        contextGraphDeltaBlock: String?,
        windowState: AgentCacheWindowState,
        cacheBustReason: AgentCacheBustReason,
        prefixHash: String,
        isSystemPromptPinned: Bool,
        shouldRunColdCacheCompaction: Bool
    ) {
        self.effectiveSystemPrompt = effectiveSystemPrompt
        self.contextGraphDeltaBlock = contextGraphDeltaBlock
        self.windowState = windowState
        self.cacheBustReason = cacheBustReason
        self.prefixHash = prefixHash
        self.isSystemPromptPinned = isSystemPromptPinned
        self.shouldRunColdCacheCompaction = shouldRunColdCacheCompaction
    }
}

// MARK: - Внутреннее состояние ветки кеша

nonisolated private struct NodeDigestInfo: Sendable, Equatable {
    let updatedAt: String
    let markdownTokens: Int
}

nonisolated private struct BranchState: Sendable {
    var pinnedSystemPrompt: String?
    var pinnedToolsSignature: String
    var pinnedContextGraphDigest: String
    var pinnedNodeInfo: [String: NodeDigestInfo]
    var pinnedUntrackedPaths: Set<String>
    var lastStepCompletedAt: Date?
    var compactedPassportsByToolCallID: [String: String] = [:]
}

// MARK: - Координатор префиксного кеша ветки (Контур #1)

/// Потокобезопасный координатор серверного префиксного KV-кеша Контура #1 на базе `Synchronization.Mutex` (`SDD AC-2`).
///
/// **Why & How:**
/// Серверные модели (Anthropic Prompt Caching, OpenAI Prefix Cache, Gemini Context Caching) кешируют общий неизменяемый
/// префикс токенов на 5 минут (`300s`). Любое изменение хотя бы одного байта в `systemPrompt`, схеме `tools` или ранних сообщениях
/// инвалидирует весь префикс и приводит к 100% повторной оплате входных токенов.
///
/// Координатор решает три задачи сохранения префикса:
/// 1. **Заморозка шапки и паспортов:** В течение горячего окна `< 300s` системный промпт (`pinnedSystemPrompt`) и ранее замаскированные
///    паспорта истории (`compactedPassportsByToolCallID`) удерживаются байт-в-байт неизменными.
/// 2. **Инкрементальная дельта графа:** Любые изменения `.context/` или AST передаются не через перезапись системного промпта,
///    а в хвосте последнего сообщения через блок `<context_graph_delta>...</context_graph_delta>`, что сохраняет KV-кеш сервера.
/// 3. **Безопасная компакция:** Сигнал `shouldRunColdCacheCompaction` выставляется только тогда, когда окно уже остыло (`>= 300s`),
///    позволяя Контуру #5 замаскировать старые наблюдения без штрафа по KV-кешу.
nonisolated public final class BranchPromptCacheCoordinator: Sendable {
    private let nowProvider: @Sendable () -> Date
    private let state: Mutex<[AgentBranchCacheKey: BranchState]>

    public init(nowProvider: @escaping @Sendable () -> Date = { Date() }) {
        self.nowProvider = nowProvider
        self.state = Mutex([:])
    }

    /// Подготавливает эффективный префикс шага и определяет температурное состояние серверного кеша.
    public func prepareStepPrefix(
        sessionID: UUID,
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind,
        candidateSystemPrompt: String?,
        tools: [AgentToolDefinition],
        contextGraph: ContextGraphSnapshot
    ) -> BranchPrefixPreparationResult {
        let now = nowProvider()
        let (currentGraphDigest, currentNodeInfo, currentUntracked) = Self.computeContextGraphDigest(from: contextGraph)
        let currentToolsSignature = LLMPromptCacheWirePolicy.makeToolsSignatureHash(tools)
        let key = AgentBranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)

        return state.withLock { branches in
            guard var branch = branches[key], let lastCompleted = branch.lastStepCompletedAt else {
                // Холодный старт: первая фиксация шапки для данной ветки
                let prefixHash = LLMPromptCacheWirePolicy.makePrefixSignatureHash(
                    systemPrompt: candidateSystemPrompt,
                    toolsSignatureHash: currentToolsSignature
                )
                let newBranch = BranchState(
                    pinnedSystemPrompt: candidateSystemPrompt,
                    pinnedToolsSignature: currentToolsSignature,
                    pinnedContextGraphDigest: currentGraphDigest,
                    pinnedNodeInfo: currentNodeInfo,
                    pinnedUntrackedPaths: currentUntracked,
                    lastStepCompletedAt: now,
                    compactedPassportsByToolCallID: branches[key]?.compactedPassportsByToolCallID ?? [:]
                )
                branches[key] = newBranch
                return BranchPrefixPreparationResult(
                    effectiveSystemPrompt: candidateSystemPrompt,
                    contextGraphDeltaBlock: nil,
                    windowState: .coldExpired,
                    cacheBustReason: .coldStart,
                    prefixHash: prefixHash,
                    isSystemPromptPinned: false,
                    shouldRunColdCacheCompaction: false
                )
            }

            let elapsed = now.timeIntervalSince(lastCompleted)
            if elapsed < AgentCacheTokens.hotCacheTTLSeconds {
                // Горячее окно (< 300s): замораживаем systemPrompt для 100% KV-hit на сервере LLM
                let toolsChanged = branch.pinnedToolsSignature != currentToolsSignature
                let cacheBustReason: AgentCacheBustReason = toolsChanged ? .toolsChanged : .none
                if toolsChanged {
                    branch.pinnedToolsSignature = currentToolsSignature
                }

                let deltaBlock: String?
                if currentGraphDigest != branch.pinnedContextGraphDigest {
                    let summaryLines = Self.computeDeltaSummaryLines(
                        pinnedNodeInfo: branch.pinnedNodeInfo,
                        currentNodeInfo: currentNodeInfo,
                        pinnedUntracked: branch.pinnedUntrackedPaths,
                        currentUntracked: currentUntracked,
                        currentDigest: currentGraphDigest
                    )
                    deltaBlock = AgentCacheTokens.makeContextGraphDeltaBlock(summaryLines: summaryLines)
                } else {
                    deltaBlock = nil
                }

                branch.lastStepCompletedAt = now
                branches[key] = branch

                let prefixHash = LLMPromptCacheWirePolicy.makePrefixSignatureHash(
                    systemPrompt: branch.pinnedSystemPrompt,
                    toolsSignatureHash: branch.pinnedToolsSignature
                )
                return BranchPrefixPreparationResult(
                    effectiveSystemPrompt: branch.pinnedSystemPrompt,
                    contextGraphDeltaBlock: deltaBlock,
                    windowState: .hot,
                    cacheBustReason: cacheBustReason,
                    prefixHash: prefixHash,
                    isSystemPromptPinned: true,
                    shouldRunColdCacheCompaction: false
                )
            } else {
                // Окно остыло (>= 300s): обновляем замороженный префикс свежими данными
                branch.pinnedSystemPrompt = candidateSystemPrompt
                branch.pinnedToolsSignature = currentToolsSignature
                branch.pinnedContextGraphDigest = currentGraphDigest
                branch.pinnedNodeInfo = currentNodeInfo
                branch.pinnedUntrackedPaths = currentUntracked
                branch.lastStepCompletedAt = now
                branches[key] = branch

                let prefixHash = LLMPromptCacheWirePolicy.makePrefixSignatureHash(
                    systemPrompt: candidateSystemPrompt,
                    toolsSignatureHash: currentToolsSignature
                )
                return BranchPrefixPreparationResult(
                    effectiveSystemPrompt: candidateSystemPrompt,
                    contextGraphDeltaBlock: nil,
                    windowState: .coldExpired,
                    cacheBustReason: .ttlExpired,
                    prefixHash: prefixHash,
                    isSystemPromptPinned: false,
                    shouldRunColdCacheCompaction: true
                )
            }
        }
    }

    /// Регистрирует успешное завершение шага и сдвигает таймер горячего окна.
    public func recordStepCompleted(sessionID: UUID, actorTag: AgentActorTag, moduleKind: AgentModelModuleKind) {
        let now = nowProvider()
        let key = AgentBranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)
        state.withLock { branches in
            if var branch = branches[key] {
                branch.lastStepCompletedAt = now
                branches[key] = branch
            } else {
                branches[key] = BranchState(
                    pinnedSystemPrompt: nil,
                    pinnedToolsSignature: "",
                    pinnedContextGraphDigest: "",
                    pinnedNodeInfo: [:],
                    pinnedUntrackedPaths: [],
                    lastStepCompletedAt: now
                )
            }
        }
    }

    /// Применяет ранее замаскированные паспорта Контура #5 к массиву сообщений ветки, удерживая стабильный префикс диалога.
    public func applyExistingCompactedPassports(
        to messages: [LLMChatMessage],
        branchKey: AgentBranchCacheKey
    ) -> [LLMChatMessage] {
        let passports = state.withLock { branches in
            branches[branchKey]?.compactedPassportsByToolCallID ?? [:]
        }
        guard !passports.isEmpty else { return messages }
        return messages.map { msg in
            guard let callID = msg.toolCallID, let passport = passports[callID] else {
                return msg
            }
            return msg.replacingContent(passport)
        }
    }

    /// Запоминает сгенерированные Контуром #5 паспорта сжатия для указанной ветки.
    public func rememberCompactedPassports(
        from compactedMessages: [LLMChatMessage],
        branchKey: AgentBranchCacheKey
    ) {
        state.withLock { branches in
            var branch = branches[branchKey] ?? BranchState(
                pinnedSystemPrompt: nil,
                pinnedToolsSignature: "",
                pinnedContextGraphDigest: "",
                pinnedNodeInfo: [:],
                pinnedUntrackedPaths: [],
                lastStepCompletedAt: nil
            )
            for msg in compactedMessages {
                if let callID = msg.toolCallID, msg.content.hasPrefix(AgentCacheTokens.compactedPrefix) {
                    branch.compactedPassportsByToolCallID[callID] = msg.content
                }
            }
            branches[branchKey] = branch
        }
    }

    /// Инвалидирует состояние всех веток указанной сессии (при откате Undo, очистке сессии или чекпоинте /compact).
    public func invalidateSession(_ sessionID: UUID) {
        state.withLock { branches in
            branches = branches.filter { $0.key.sessionID != sessionID }
        }
    }

    /// Инвалидирует конкретную изолированную ветку сессии (100% DRY).
    public func invalidateBranch(
        sessionID: UUID,
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind
    ) {
        let key = AgentBranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)
        state.withLock { branches in
            _ = branches.removeValue(forKey: key)
        }
    }

    /// Инвалидирует все когнитивные ветки префиксного кеша указанного агента в рамках сессии (при `reset_context: true` или ручном `Sleep` саб-агента — `AC-6`, `AC-11`).
    public func invalidateAgent(sessionID: UUID, actorTag: AgentActorTag) {
        state.withLock { branches in
            branches = branches.filter { key, _ in
                !(key.sessionID == sessionID && key.actorTag == actorTag)
            }
        }
    }

    /// Проверяет, находится ли префикс ветки агента в активном 5-минутном горячем окне серверного `KV-cache` (`AC-11`).
    public func hasHotWindow(
        sessionID: UUID,
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind = .execution
    ) -> Bool {
        let now = nowProvider()
        let key = AgentBranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)
        return state.withLock { branches in
            guard let lastCompleted = branches[key]?.lastStepCompletedAt else {
                return false
            }
            return now.timeIntervalSince(lastCompleted) < AgentCacheTokens.hotCacheTTLSeconds
        }
    }

    /// Полный сброс всех кешированных префиксов.
    public func invalidateAll() {
        state.withLock { branches in
            branches.removeAll()
        }
    }

    /// Аккуратно дописывает инкрементальную дельту графа контекста и/или хвостовую XML-директиву Slash-команды в хвост последнего сообщения диалога.
    public static func appendingContextDeltaIfNeeded(
        _ deltaBlock: String?,
        slashCommandDirectiveBlock: String? = nil,
        to messages: [LLMChatMessage]
    ) -> [LLMChatMessage] {
        guard !messages.isEmpty else {
            return messages
        }

        var blocksToAppend: [String] = []
        if let delta = deltaBlock?.trimmingCharacters(in: .whitespacesAndNewlines), !delta.isEmpty {
            blocksToAppend.append(delta)
        }
        if let directive = slashCommandDirectiveBlock?.trimmingCharacters(in: .whitespacesAndNewlines), !directive.isEmpty {
            blocksToAppend.append(directive)
        }

        guard !blocksToAppend.isEmpty else {
            return messages
        }

        let combinedSection = blocksToAppend.joined(separator: CognitiveNodeChainExecutor.paragraphSeparator)
        var result = messages
        let lastIndex = result.count - 1
        let lastMessage = result[lastIndex]
        let updatedContent = lastMessage.content.isEmpty
            ? combinedSection
            : "\(lastMessage.content)\(CognitiveNodeChainExecutor.paragraphSeparator)\(combinedSection)"
        result[lastIndex] = lastMessage.replacingContent(updatedContent)
        return result
    }

    // MARK: - Вспомогательные детерминированные вычисления (SHA-256 / DRY / Zero Magic)

    private static func computeContextGraphDigest(
        from snapshot: ContextGraphSnapshot
    ) -> (digest: String, nodeInfo: [String: NodeDigestInfo], untracked: Set<String>) {
        var nodeInfo: [String: NodeDigestInfo] = [:]
        for node in snapshot.orderedNodes {
            nodeInfo[node.id] = NodeDigestInfo(updatedAt: node.updatedAt, markdownTokens: node.markdownTokens)
        }
        for (id, node) in snapshot.nodesByID where nodeInfo[id] == nil {
            nodeInfo[id] = NodeDigestInfo(updatedAt: node.updatedAt, markdownTokens: node.markdownTokens)
        }
        let sortedNodeIDs = nodeInfo.keys.sorted()
        var lines: [String] = []
        lines.reserveCapacity(sortedNodeIDs.count + snapshot.untrackedSwiftRelativePaths.count)
        let sep = AgentCacheTokens.keySeparator
        for id in sortedNodeIDs {
            if let info = nodeInfo[id] {
                lines.append("\(id)\(sep)\(info.updatedAt)\(sep)\(info.markdownTokens)")
            }
        }
        let sortedUntracked = snapshot.untrackedSwiftRelativePaths.sorted()
        for path in sortedUntracked {
            lines.append("\(AgentCacheTokens.untrackedDigestPrefix)\(path)")
        }
        let raw = lines.joined(separator: CognitiveNodeChainExecutor.newlineString)
        let digest = LLMPromptCacheWirePolicy.sha256Hex(raw)
        return (digest, nodeInfo, Set(sortedUntracked))
    }

    private static func computeDeltaSummaryLines(
        pinnedNodeInfo: [String: NodeDigestInfo],
        currentNodeInfo: [String: NodeDigestInfo],
        pinnedUntracked: Set<String>,
        currentUntracked: Set<String>,
        currentDigest: String
    ) -> [String] {
        var summaryLines: [String] = []
        let pinnedIDs = Set(pinnedNodeInfo.keys)
        let currentIDs = Set(currentNodeInfo.keys)

        for id in currentIDs.subtracting(pinnedIDs).sorted() {
            if let info = currentNodeInfo[id] {
                summaryLines.append(AgentCacheTokens.formatDeltaAddedNode(id: id, updatedAt: info.updatedAt, tokens: info.markdownTokens))
            }
        }

        for id in currentIDs.intersection(pinnedIDs).sorted() {
            if let currentInfo = currentNodeInfo[id], let pinnedInfo = pinnedNodeInfo[id], currentInfo != pinnedInfo {
                summaryLines.append(AgentCacheTokens.formatDeltaModifiedNode(id: id, updatedAt: currentInfo.updatedAt, tokens: currentInfo.markdownTokens))
            }
        }

        for id in pinnedIDs.subtracting(currentIDs).sorted() {
            summaryLines.append(AgentCacheTokens.formatDeltaRemovedNode(id: id))
        }

        for path in currentUntracked.subtracting(pinnedUntracked).sorted() {
            summaryLines.append(AgentCacheTokens.formatDeltaAddedUntrackedFile(path: path))
        }

        for path in pinnedUntracked.subtracting(currentUntracked).sorted() {
            summaryLines.append(AgentCacheTokens.formatDeltaRemovedUntrackedFile(path: path))
        }

        if summaryLines.isEmpty {
            let shortDigest = String(currentDigest.prefix(AgentCacheTokens.shortHashPrefixLength))
            summaryLines.append(AgentCacheTokens.formatDeltaFallbackDigest(shortDigest: shortDigest))
        }

        return summaryLines
    }
}
