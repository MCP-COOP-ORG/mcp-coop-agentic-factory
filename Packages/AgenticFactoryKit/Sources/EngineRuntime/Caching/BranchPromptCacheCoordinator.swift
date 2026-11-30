// ABOUTME: EngineRuntime/Caching/BranchPromptCacheCoordinator.swift
// ROLE: Координатор серверного префиксного KV-кеша Контура #1 с заморозкой префикса, LRU-квотами веток и расчётом <context_graph_delta>.
// BOUNDARIES: Потокобезопасный nonisolated-класс на базе MutexBox; запрещены сетевой I/O, обращение к Kernel/Graph и зависимость от SwiftUI.
// CONTEXT: Используется раннерами ReAct и CognitiveGraph для поддержания 5-минутного окна серверного KV-кеша, вытеснения старых веток по квотам и сигнализации холодного сжатия.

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
        static let paragraphSeparator = AgentToolTokens.paragraphSeparator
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
        var compactedOrder: [String] = []
        var lastAccessSequence: UInt64 = 0
    }

    private struct CoordinatorState: Sendable {
        var branches: [AgentBranchCacheKey: BranchState] = [:]
        var nextAccessSequence: UInt64 = 0
        let maxBranches: Int
        let maxCompactedPassportsPerBranch: Int

        mutating func nextSequence() -> UInt64 {
            nextAccessSequence &+= 1
            return nextAccessSequence
        }

        mutating func evictExcessBranches(preserving pinnedKey: AgentBranchCacheKey) {
            while branches.count > maxBranches {
                let candidates = branches.keys.filter { $0 != pinnedKey }
                guard let victim = candidates.min(by: {
                    (branches[$0]?.lastAccessSequence ?? 0) < (branches[$1]?.lastAccessSequence ?? 0)
                }) else { break }
                branches.removeValue(forKey: victim)
            }
        }
    }

    private let nowProvider: @Sendable () -> Date
    private let state: MutexBox<CoordinatorState>

    package init(
        nowProvider: @escaping @Sendable () -> Date = { Date() },
        maxBranches: Int = AgentCacheTokens.promptCacheMaxBranches,
        maxCompactedPassportsPerBranch: Int = AgentCacheTokens.promptCacheMaxCompactedPassportsPerBranch
    ) {
        self.nowProvider = nowProvider
        self.state = MutexBox(CoordinatorState(
            maxBranches: max(1, maxBranches),
            maxCompactedPassportsPerBranch: max(1, maxCompactedPassportsPerBranch)
        ))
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
        let stepSignature = StepSnapshotSignature(
            toolsSignature: currentToolsSignature,
            graphDigest: currentGraphDigest,
            nodeInfo: currentNodeInfo,
            untracked: currentUntracked
        )

        return state.withLock { coordinator in
            let seq = coordinator.nextSequence()
            defer {
                coordinator.branches[key]?.lastAccessSequence = seq
                coordinator.evictExcessBranches(preserving: key)
            }
            guard let branch = coordinator.branches[key], let lastCompleted = branch.lastStepCompletedAt else {
                return Self.prepareColdStart(
                    branches: &coordinator.branches,
                    key: key,
                    now: now,
                    candidateSystemPrompt: candidateSystemPrompt,
                    signature: stepSignature
                )
            }

            if now.timeIntervalSince(lastCompleted) < AgentCacheTokens.hotCacheTTLSeconds {
                return Self.prepareHotStep(
                    branches: &coordinator.branches,
                    key: key,
                    branch: branch,
                    now: now,
                    signature: stepSignature
                )
            }

            return Self.prepareExpiredStep(
                branches: &coordinator.branches,
                key: key,
                branch: branch,
                now: now,
                candidateSystemPrompt: candidateSystemPrompt,
                signature: stepSignature
            )
        }
    }

    private struct StepSnapshotSignature {
        let toolsSignature: String
        let graphDigest: String
        let nodeInfo: [String: NodeDigestInfo]
        let untracked: Set<String>
    }

    private static func prepareColdStart(
        branches: inout [AgentBranchCacheKey: BranchState],
        key: AgentBranchCacheKey,
        now: Date,
        candidateSystemPrompt: String?,
        signature: StepSnapshotSignature
    ) -> BranchPrefixPreparationResult {
        let prefixHash = LLMPromptCacheWirePolicy.makePrefixSignatureHash(
            systemPrompt: candidateSystemPrompt,
            toolsSignatureHash: signature.toolsSignature
        )
        branches[key] = BranchState(
            pinnedSystemPrompt: candidateSystemPrompt,
            pinnedToolsSignature: signature.toolsSignature,
            pinnedContextGraphDigest: signature.graphDigest,
            pinnedNodeInfo: signature.nodeInfo,
            pinnedUntrackedPaths: signature.untracked,
            lastStepCompletedAt: now,
            compactedPassportsByToolCallID: branches[key]?.compactedPassportsByToolCallID ?? [:],
            compactedOrder: branches[key]?.compactedOrder ?? []
        )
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

    private static func prepareHotStep(
        branches: inout [AgentBranchCacheKey: BranchState],
        key: AgentBranchCacheKey,
        branch: BranchState,
        now: Date,
        signature: StepSnapshotSignature
    ) -> BranchPrefixPreparationResult {
        var updatedBranch = branch
        let toolsChanged = updatedBranch.pinnedToolsSignature != signature.toolsSignature
        let cacheBustReason: AgentCacheBustReason = toolsChanged ? .toolsChanged : .none
        if toolsChanged {
            updatedBranch.pinnedToolsSignature = signature.toolsSignature
        }

        let deltaBlock: String?
        if signature.graphDigest != updatedBranch.pinnedContextGraphDigest {
            let summaryLines = computeDeltaSummaryLines(
                pinnedNodeInfo: updatedBranch.pinnedNodeInfo,
                currentNodeInfo: signature.nodeInfo,
                pinnedUntracked: updatedBranch.pinnedUntrackedPaths,
                currentUntracked: signature.untracked,
                currentDigest: signature.graphDigest
            )
            deltaBlock = AgentCacheTokens.makeContextGraphDeltaBlock(summaryLines: summaryLines)
        } else {
            deltaBlock = nil
        }

        updatedBranch.lastStepCompletedAt = now
        branches[key] = updatedBranch

        let prefixHash = LLMPromptCacheWirePolicy.makePrefixSignatureHash(
            systemPrompt: updatedBranch.pinnedSystemPrompt,
            toolsSignatureHash: updatedBranch.pinnedToolsSignature
        )
        return BranchPrefixPreparationResult(
            effectiveSystemPrompt: updatedBranch.pinnedSystemPrompt,
            contextGraphDeltaBlock: deltaBlock,
            windowState: .hot,
            cacheBustReason: cacheBustReason,
            prefixHash: prefixHash,
            isSystemPromptPinned: true,
            shouldRunColdCacheCompaction: false
        )
    }

    private static func prepareExpiredStep(
        branches: inout [AgentBranchCacheKey: BranchState],
        key: AgentBranchCacheKey,
        branch: BranchState,
        now: Date,
        candidateSystemPrompt: String?,
        signature: StepSnapshotSignature
    ) -> BranchPrefixPreparationResult {
        var updatedBranch = branch
        updatedBranch.pinnedSystemPrompt = candidateSystemPrompt
        updatedBranch.pinnedToolsSignature = signature.toolsSignature
        updatedBranch.pinnedContextGraphDigest = signature.graphDigest
        updatedBranch.pinnedNodeInfo = signature.nodeInfo
        updatedBranch.pinnedUntrackedPaths = signature.untracked
        updatedBranch.lastStepCompletedAt = now
        branches[key] = updatedBranch

        let prefixHash = LLMPromptCacheWirePolicy.makePrefixSignatureHash(
            systemPrompt: candidateSystemPrompt,
            toolsSignatureHash: signature.toolsSignature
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

    /// Применяет ранее замаскированные паспорта Контура #5 к массиву сообщений ветки, сохраняя префикс диалога.
    package func applyExistingCompactedPassports(
        to messages: [LLMChatMessage],
        branchKey: AgentBranchCacheKey
    ) -> [LLMChatMessage] {
        let passports = state.withLock { coordinator in
            coordinator.branches[branchKey]?.compactedPassportsByToolCallID ?? [:]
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
        state.withLock { coordinator in
            let seq = coordinator.nextSequence()
            var branch = coordinator.branches[branchKey] ?? BranchState(
                pinnedSystemPrompt: nil,
                pinnedToolsSignature: "",
                pinnedContextGraphDigest: "",
                pinnedNodeInfo: [:],
                pinnedUntrackedPaths: [],
                lastStepCompletedAt: nil
            )
            branch.lastAccessSequence = seq
            for msg in compactedMessages {
                if let callID = msg.toolCallID, msg.content.hasPrefix(AgentCacheTokens.compactedPrefix) {
                    if branch.compactedPassportsByToolCallID[callID] == nil {
                        branch.compactedOrder.append(callID)
                    }
                    branch.compactedPassportsByToolCallID[callID] = msg.content
                }
            }
            while branch.compactedOrder.count > coordinator.maxCompactedPassportsPerBranch {
                let evictedCallID = branch.compactedOrder.removeFirst()
                branch.compactedPassportsByToolCallID.removeValue(forKey: evictedCallID)
            }
            coordinator.branches[branchKey] = branch
            coordinator.evictExcessBranches(preserving: branchKey)
        }
    }

    package func invalidateSession(_ sessionID: UUID) {
        state.withLock { coordinator in
            coordinator.branches = coordinator.branches.filter { $0.key.sessionID != sessionID }
        }
    }

    package func invalidateAgent(sessionID: UUID, actorTag: AgentActorTag) {
        state.withLock { coordinator in
            coordinator.branches = coordinator.branches.filter { key, _ in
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
        return state.withLock { coordinator in
            guard let lastCompleted = coordinator.branches[key]?.lastStepCompletedAt else {
                return false
            }
            return now.timeIntervalSince(lastCompleted) < AgentCacheTokens.hotCacheTTLSeconds
        }
    }

    package func invalidateAll() {
        state.withLock { coordinator in
            coordinator.branches.removeAll()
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
