// ABOUTME: EngineRuntime/Caching/BranchPromptCacheCoordinator.swift
// ROLE: Координатор серверного префиксного KV-кеша Контура #1 (5-минутное окно, заморозка префикса и расчёт <context_graph_delta>).
// BOUNDARIES: Запрещены сетевой I/O, обращение к Kernel/Graph и зависимость от UI/AppStrings.
// CONTEXT: Модуль EngineRuntime (Caching) пакета AgenticFactoryKit.

package import Domain
package import Foundation
import CommonFoundation

/// Результат подготовки шага и разрешения эффективного префикса системного промпта Контура #1.
package struct BranchPrefixPreparationResult: Sendable, Equatable {
    package let effectiveSystemPrompt: String?
    package let contextGraphDeltaBlock: String?
    package let windowState: AgentCacheWindowState
    package let cacheBustReason: AgentCacheBustReason
    package let prefixHash: String
    package let isSystemPromptPinned: Bool
    package let shouldRunColdCacheCompaction: Bool

    package init(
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

/// Потокобезопасный координатор серверного префиксного KV-кеша Контура #1 на базе `MutexBox`.
package final class BranchPromptCacheCoordinator: Sendable {
    private enum Tokens {
        static let paragraphSeparator = "\n\n"
    }

    private struct NodeDigestInfo: Sendable, Equatable {
        let updatedAt: String
        let markdownTokens: Int
    }

    private struct BranchState: Sendable {
        var pinnedSystemPrompt: String?
        var pinnedToolsSignature: String
        var pinnedContextGraphDigest: String
        var pinnedNodeInfo: [String: NodeDigestInfo]
        var pinnedUntrackedPaths: Set<String>
        var lastStepCompletedAt: Date?
        var compactedPassportsByToolCallID: [String: String] = [:]
    }

    private let nowProvider: @Sendable () -> Date
    private let state: MutexBox<[AgentBranchCacheKey: BranchState]>

    package init(nowProvider: @escaping @Sendable () -> Date = { Date() }) {
        self.nowProvider = nowProvider
        self.state = MutexBox([:])
    }

    /// Подготавливает эффективный префикс шага и определяет температурное состояние серверного KV-кеша.
    package func prepareStepPrefix(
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
    package func recordStepCompleted(sessionID: UUID, actorTag: AgentActorTag, moduleKind: AgentModelModuleKind) {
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

    /// Применяет ранее замаскированные паспорта Контура #5 к массиву сообщений ветки, сохраняя префикс диалога.
    package func applyExistingCompactedPassports(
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
    package func rememberCompactedPassports(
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

    package func invalidateSession(_ sessionID: UUID) {
        state.withLock { branches in
            branches = branches.filter { $0.key.sessionID != sessionID }
        }
    }

    package func invalidateBranch(
        sessionID: UUID,
        actorTag: AgentActorTag,
        moduleKind: AgentModelModuleKind
    ) {
        let key = AgentBranchCacheKey(sessionID: sessionID, actorTag: actorTag, moduleKind: moduleKind)
        state.withLock { branches in
            _ = branches.removeValue(forKey: key)
        }
    }

    package func invalidateAgent(sessionID: UUID, actorTag: AgentActorTag) {
        state.withLock { branches in
            branches = branches.filter { key, _ in
                !(key.sessionID == sessionID && key.actorTag == actorTag)
            }
        }
    }

    package func hasHotWindow(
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

    package func invalidateAll() {
        state.withLock { branches in
            branches.removeAll()
        }
    }

    /// Дописывает инкрементальную дельту графа контекста и/или хвостовую XML-директиву Slash-команды в хвост последнего
    /// сообщения.
    package static func appendingContextDeltaIfNeeded(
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
        if let directive = slashCommandDirectiveBlock?.trimmingCharacters(in: .whitespacesAndNewlines),
           !directive.isEmpty {
            blocksToAppend.append(directive)
        }

        guard !blocksToAppend.isEmpty else {
            return messages
        }

        let combinedSection = blocksToAppend.joined(separator: Tokens.paragraphSeparator)
        var result = messages
        let lastIndex = result.count - 1
        let lastMessage = result[lastIndex]
        let updatedContent = lastMessage.content.isEmpty
            ? combinedSection
            : "\(lastMessage.content)\(Tokens.paragraphSeparator)\(combinedSection)"
        result[lastIndex] = lastMessage.replacingContent(updatedContent)
        return result
    }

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
        let raw = lines.joined(separator: AgentToolTokens.newlineString)
        let digest = SHA256Digest.hex(for: raw)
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
                summaryLines.append(AgentCacheTokens.formatDeltaAddedNode(
                    id: id,
                    updatedAt: info.updatedAt,
                    tokens: info.markdownTokens
                ))
            }
        }

        for id in currentIDs.intersection(pinnedIDs).sorted() {
            if let currentInfo = currentNodeInfo[id], let pinnedInfo = pinnedNodeInfo[id], currentInfo != pinnedInfo {
                summaryLines.append(AgentCacheTokens.formatDeltaModifiedNode(
                    id: id,
                    updatedAt: currentInfo.updatedAt,
                    tokens: currentInfo.markdownTokens
                ))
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
