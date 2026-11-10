//
//  BranchPromptCacheCoordinator.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Cache
//  Координатор жизненного цикла серверного префиксного KV-кеша Контура #1: 5-минутное горячее окно, заморозка systemPrompt, инкрементальный расчет <context_graph_delta> и сигналов компакции (SDD AC-1, AC-2 / con-runtime-agent-caching / Swift 6 Strict Concurrency / Synchronization.Mutex / Zero Magic)
//

import Foundation
import Synchronization
import CryptoKit

// MARK: - Модели изоляции и результатов подготовки префикса (Zero Magic / Sendable / Equatable)

/// Ключ изоляции серверного префиксного кеша по сессии, роли агента и когнитивному модулю (`AC-2`).
nonisolated public struct BranchCacheKey: Hashable, Sendable {
    public let sessionID: UUID
    public let actorTag: AgentActorTag
    public let moduleKind: AgentModelModuleKind

    public init(sessionID: UUID, actorTag: AgentActorTag, moduleKind: AgentModelModuleKind) {
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.moduleKind = moduleKind
    }
}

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
}

// MARK: - Координатор префиксного кеша ветки (Контур #1)

/// Потокобезопасный координатор серверного префиксного KV-кеша Контура #1 на базе `Synchronization.Mutex` (`SDD AC-2`).
///
/// **Why & How:**
/// Серверные модели (Anthropic Prompt Caching, OpenAI Prefix Cache, Gemini Context Caching) кешируют общий неизменяемый
/// префикс токенов на 5 минут (`300s`). Любое изменение хотя бы одного байта в `systemPrompt` или схеме `tools`
/// инвалидирует весь префикс и приводит к 100% повторной оплате входных токенов.
///
/// Координатор решает две критические задачи:
/// 1. **Заморозка шапки:** В течение горячего окна `< 300s` системный промпт удерживается байт-в-байт неизменным (`pinnedSystemPrompt`).
/// 2. **Инкрементальная дельта графа:** Любые изменения `.context/` или AST передаются не через перезапись системного промпта,
///    а в хвосте последнего сообщения через блок `<context_graph_delta>...</context_graph_delta>`, что сохраняет KV-кеш сервера.
/// 3. **Безопасная компакция:** Сигнал `shouldRunColdCacheCompaction` выставляется только тогда, когда окно уже остыло (`>= 300s`),
///    позволяя Контуру #5 замаскировать старые наблюдения без штрафа по KV-кешу.
nonisolated public final class BranchPromptCacheCoordinator: Sendable {
    private let nowProvider: @Sendable () -> Date
    private let state: Mutex<[BranchCacheKey: BranchState]>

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
        let currentToolsSignature = Self.computeToolsSignature(tools: tools)
        let key = BranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)

        return state.withLock { branches in
            guard var branch = branches[key], let lastCompleted = branch.lastStepCompletedAt else {
                // Холодный старт: первая фиксация шапки для данной ветки
                let prefixHash = Self.computePrefixHash(systemPrompt: candidateSystemPrompt, toolsSignature: currentToolsSignature)
                let newBranch = BranchState(
                    pinnedSystemPrompt: candidateSystemPrompt,
                    pinnedToolsSignature: currentToolsSignature,
                    pinnedContextGraphDigest: currentGraphDigest,
                    pinnedNodeInfo: currentNodeInfo,
                    pinnedUntrackedPaths: currentUntracked,
                    lastStepCompletedAt: now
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

                let prefixHash = Self.computePrefixHash(systemPrompt: branch.pinnedSystemPrompt, toolsSignature: branch.pinnedToolsSignature)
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

                let prefixHash = Self.computePrefixHash(systemPrompt: candidateSystemPrompt, toolsSignature: currentToolsSignature)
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
        let key = BranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)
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

    /// Инвалидирует состояние всех веток указанной сессии (при откате Undo или очистке сессии).
    public func invalidateSession(_ sessionID: UUID) {
        state.withLock { branches in
            branches = branches.filter { $0.key.sessionID != sessionID }
        }
    }

    /// Полный сброс всех кешированных префиксов.
    public func invalidateAll() {
        state.withLock { branches in
            branches.removeAll()
        }
    }

    /// Аккуратно дописывает инкрементальную дельту графа контекста в хвост последнего сообщения диалога.
    public static func appendingContextDeltaIfNeeded(_ deltaBlock: String?, to messages: [LLMChatMessage]) -> [LLMChatMessage] {
        guard let deltaBlock = deltaBlock, !deltaBlock.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !messages.isEmpty else {
            return messages
        }
        var result = messages
        let lastIndex = result.count - 1
        let lastMessage = result[lastIndex]
        let updatedContent = lastMessage.content.isEmpty
            ? deltaBlock
            : "\(lastMessage.content)\n\n\(deltaBlock)"
        result[lastIndex] = LLMChatMessage(
            role: lastMessage.role,
            content: updatedContent,
            imageAttachments: lastMessage.imageAttachments,
            toolCalls: lastMessage.toolCalls,
            toolCallID: lastMessage.toolCallID,
            toolName: lastMessage.toolName,
            isToolError: lastMessage.isToolError
        )
        return result
    }

    // MARK: - Вспомогательные детерминированные вычисления (SHA-256 / DRY)

    private static func computeContextGraphDigest(
        from snapshot: ContextGraphSnapshot
    ) -> (digest: String, nodeInfo: [String: NodeDigestInfo], untracked: Set<String>) {
        var nodeInfo: [String: NodeDigestInfo] = [:]
        for node in snapshot.orderedNodes {
            nodeInfo[node.id] = NodeDigestInfo(updatedAt: node.updatedAt, markdownTokens: node.markdownTokens)
        }
        for (id, node) in snapshot.nodesByID {
            if nodeInfo[id] == nil {
                nodeInfo[id] = NodeDigestInfo(updatedAt: node.updatedAt, markdownTokens: node.markdownTokens)
            }
        }
        let sortedNodeIDs = nodeInfo.keys.sorted()
        var lines: [String] = []
        lines.reserveCapacity(sortedNodeIDs.count + snapshot.untrackedSwiftRelativePaths.count)
        for id in sortedNodeIDs {
            if let info = nodeInfo[id] {
                lines.append("\(id):\(info.updatedAt):\(info.markdownTokens)")
            }
        }
        let sortedUntracked = snapshot.untrackedSwiftRelativePaths.sorted()
        for path in sortedUntracked {
            lines.append("untracked:\(path)")
        }
        let raw = lines.joined(separator: "\n")
        let digest = computeSHA256Hex(for: raw)
        return (digest, nodeInfo, Set(sortedUntracked))
    }

    private static func computeToolsSignature(tools: [AgentToolDefinition]) -> String {
        let sortedTools = tools.sorted { $0.name < $1.name }
        var parts: [String] = []
        parts.reserveCapacity(sortedTools.count)
        for tool in sortedTools {
            let sortedProps = tool.properties.sorted { $0.name < $1.name }
            let propDescs = sortedProps.map { "\($0.name):\($0.type):\($0.description)" }.joined(separator: ",")
            let reqs = tool.requiredParameters.sorted().joined(separator: ",")
            parts.append("\(tool.name)|\(tool.description)|\(propDescs)|\(reqs)")
        }
        let raw = parts.joined(separator: "\n")
        return computeSHA256Hex(for: raw)
    }

    private static func computePrefixHash(systemPrompt: String?, toolsSignature: String) -> String {
        let promptPart = systemPrompt ?? ""
        let combined = "\(promptPart)|\(toolsSignature)"
        let fullSHA = computeSHA256Hex(for: combined)
        return String(fullSHA.prefix(AgentCacheTokens.shortHashPrefixLength))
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

        // Добавленные узлы (отсортированы детерминированно)
        let addedIDs = currentIDs.subtracting(pinnedIDs).sorted()
        for id in addedIDs {
            if let info = currentNodeInfo[id] {
                summaryLines.append("+ Added node: \(id) (updated: \(info.updatedAt), \(info.markdownTokens) tok)")
            }
        }

        // Изменённые узлы
        let commonIDs = currentIDs.intersection(pinnedIDs).sorted()
        for id in commonIDs {
            if let currentInfo = currentNodeInfo[id], let pinnedInfo = pinnedNodeInfo[id], currentInfo != pinnedInfo {
                summaryLines.append("~ Modified node: \(id) (updated: \(currentInfo.updatedAt), \(currentInfo.markdownTokens) tok)")
            }
        }

        // Удалённые узлы
        let removedIDs = pinnedIDs.subtracting(currentIDs).sorted()
        for id in removedIDs {
            summaryLines.append("- Removed node: \(id)")
        }

        // Добавленные неиндексированные файлы Swift
        let addedUntracked = currentUntracked.subtracting(pinnedUntracked).sorted()
        for path in addedUntracked {
            summaryLines.append("+ Untracked Swift file: \(path)")
        }

        // Удалённые или проиндексированные файлы Swift
        let removedUntracked = pinnedUntracked.subtracting(currentUntracked).sorted()
        for path in removedUntracked {
            summaryLines.append("- Indexed/Removed Swift file: \(path)")
        }

        if summaryLines.isEmpty {
            let shortDigest = String(currentDigest.prefix(AgentCacheTokens.shortHashPrefixLength))
            summaryLines.append("Context graph updated (digest: \(shortDigest))")
        }

        return summaryLines
    }

    private static func computeSHA256Hex(for string: String) -> String {
        let digest = SHA256.hash(data: Data(string.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
