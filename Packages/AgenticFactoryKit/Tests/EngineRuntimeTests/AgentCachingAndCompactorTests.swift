// ABOUTME: EngineRuntimeTests/AgentCachingAndCompactorTests.swift
// ROLE: Модульные тесты 5-контурного кэша агента (BranchPromptCacheCoordinator, ToolOutputReadCacheStore, CacheAwareContextCompactor).
// BOUNDARIES: Запрещены файловый и сетевой I/O; тестируются детерминизм префикса, изоляция веток и маскирование паспортов.
// CONTEXT: Тестовый сьют EngineRuntimeTests пакета AgenticFactoryKit.

import CommonFoundation
import Domain
@testable import EngineRuntime
import Foundation
import Testing

@Suite("5-Contour Agent Caching & Observation Masking Compactor")
struct AgentCachingAndCompactorTests {
    @Test
    func `BranchPromptCacheCoordinator pins system prompt in 5-min hot window, isolates branches, and emits graph deltas`() {
        let baseDate = Date(timeIntervalSince1970: 1_700_000_000)
        let elapsedSeconds = MutexBox<TimeInterval>(0)
        let coordinator = BranchPromptCacheCoordinator(nowProvider: {
            baseDate.addingTimeInterval(elapsedSeconds.value)
        })
        let sessionID = UUID()

        let coldPrep = coordinator.prepareStepPrefix(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            moduleKind: .thinking,
            candidateSystemPrompt: "Pinned header v1",
            tools: [],
            contextGraph: .empty
        )
        #expect(coldPrep.windowState == .coldExpired)
        #expect(coldPrep.cacheBustReason == .coldStart)
        #expect(!coldPrep.isSystemPromptPinned)
        #expect(!coldPrep.shouldRunColdCacheCompaction)
        #expect(coordinator.hasHotWindow(sessionID: sessionID, actorTag: .defaultRoot, moduleKind: .thinking))
        #expect(!coordinator.hasHotWindow(sessionID: sessionID, actorTag: .defaultRoot, moduleKind: .execution))

        _ = elapsedSeconds.swap(120)
        let updatedGraph = ContextGraphSnapshot(untrackedSwiftRelativePaths: ["Sources/NewService.swift"])
        assertHotWindowPinnedAndDeltaAppended(
            coordinator: coordinator,
            sessionID: sessionID,
            coldHash: coldPrep.prefixHash,
            updatedGraph: updatedGraph
        )

        _ = elapsedSeconds.swap(450)
        let expiredPrep = coordinator.prepareStepPrefix(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            moduleKind: .thinking,
            candidateSystemPrompt: "Refreshed header v2",
            tools: [],
            contextGraph: updatedGraph
        )
        #expect(expiredPrep.windowState == .coldExpired)
        #expect(expiredPrep.cacheBustReason == .ttlExpired)
        #expect(expiredPrep.effectiveSystemPrompt == "Refreshed header v2")
        #expect(expiredPrep.shouldRunColdCacheCompaction)
    }

    private func assertHotWindowPinnedAndDeltaAppended(
        coordinator: BranchPromptCacheCoordinator,
        sessionID: UUID,
        coldHash: String,
        updatedGraph: ContextGraphSnapshot
    ) {
        let hotPrep = coordinator.prepareStepPrefix(
            sessionID: sessionID,
            actorTag: .defaultRoot,
            moduleKind: .thinking,
            candidateSystemPrompt: "Modified header v2 (must stay pinned)",
            tools: [],
            contextGraph: updatedGraph
        )
        #expect(hotPrep.windowState == .hot)
        #expect(hotPrep.isSystemPromptPinned)
        #expect(hotPrep.effectiveSystemPrompt == "Pinned header v1")
        #expect(hotPrep.prefixHash == coldHash)
        let deltaBlock = hotPrep.contextGraphDeltaBlock ?? ""
        #expect(deltaBlock.contains(AgentCacheTokens.contextGraphDeltaOpenTag))
        #expect(deltaBlock.contains("Sources/NewService.swift"))

        let messages = [
            LLMChatMessage(role: .user, content: "First"),
            LLMChatMessage(role: .user, content: "Second")
        ]
        let appended = BranchPromptCacheCoordinator.appendingContextDeltaIfNeeded(
            hotPrep.contextGraphDeltaBlock,
            slashCommandDirectiveBlock: "<slash_directive>/plan</slash_directive>",
            to: messages
        )
        #expect(appended[0].content == "First")
        #expect(appended[1].content.hasPrefix("Second"))
        #expect(appended[1].content.contains("Sources/NewService.swift"))
        #expect(appended[1].content.contains("<slash_directive>/plan</slash_directive>"))
    }

    @Test
    func `ToolOutputReadCacheStore deduplicates unchanged reads, respects ETag guards, and invalidates on mutation`() {
        let store = ToolOutputReadCacheStore()
        let sessionID = UUID()
        let targetKey = ToolOutputReadCacheStore.makeReadFileTargetKey(
            path: "./Sources/App.swift",
            startLine: 1,
            endLine: 50
        )
        #expect(targetKey == "Sources/App.swift#1-50")

        let largeFileContent = String(repeating: "public struct Widget { let value: Int }\n", count: 30)
        let branchKey = AgentBranchCacheKey(sessionID: sessionID, actorTag: .defaultRoot, moduleKind: .execution)
        let firstRead = store.deduplicateIfUnchanged(
            branch: branchKey,
            stepIndex: 1,
            toolName: AgentToolTokens.readFileToolName,
            targetKey: targetKey,
            freshOutput: largeFileContent
        )
        #expect(!firstRead.wasCacheHit)
        #expect(firstRead.output == largeFileContent)

        let secondRead = store.deduplicateIfUnchanged(
            branch: branchKey,
            stepIndex: 2,
            toolName: AgentToolTokens.readFileToolName,
            targetKey: targetKey,
            freshOutput: largeFileContent
        )
        #expect(secondRead.wasCacheHit)
        #expect(secondRead.savedTokens > 0)
        #expect(secondRead.output.hasPrefix(AgentCacheTokens.readCacheStubPrefix))

        store.recordReadCacheHit(branchKey: branchKey, savedTokens: secondRead.savedTokens)
        let metrics = store.consumePendingReadMetricsAndAdvanceStep(branchKey: branchKey)
        #expect(metrics.hitsCount == 1)
        #expect(metrics.savedTokens == secondRead.savedTokens)

        // Мутация файла мгновенно инвалидирует его диапазоны в кэше
        store.invalidateFile(sessionID: sessionID, relativePath: "/Sources/App.swift")
        let thirdReadAfterEdit = store.deduplicateIfUnchanged(
            branch: branchKey,
            stepIndex: 3,
            toolName: AgentToolTokens.readFileToolName,
            targetKey: targetKey,
            freshOutput: largeFileContent
        )
        #expect(!thirdReadAfterEdit.wasCacheHit)
    }

    @Test
    func `CacheAwareContextCompactor masks old tool results while protecting recent working memory and errors`() {
        let errorToolOutput = String(repeating: "Compiler error diagnostics for failed build step\n", count: 40)
        let history = makeCompactorTestHistory(errorToolOutput: errorToolOutput)

        // На горячем окне ниже лимита 96K компакция не трогает префикс
        let skippedHot = CacheAwareContextCompactor.compactIfNeeded(
            messages: history,
            systemPrompt: "System",
            windowState: .hot,
            shouldRunColdCacheCompaction: false,
            rateLimitMode: .unlimited
        )
        #expect(!skippedHot.compactionApplied)

        // На остывшем окне старые успешные tool_result маскируются в паспорта, а ошибки и свежие сообщения сохраняются
        let compactedCold = CacheAwareContextCompactor.compactIfNeeded(
            messages: history,
            systemPrompt: "System",
            windowState: .coldExpired,
            shouldRunColdCacheCompaction: true,
            rateLimitMode: .unlimited
        )
        #expect(compactedCold.compactionApplied)
        #expect(compactedCold.compactedMessagesCount == 2)
        #expect(compactedCold.savedTokens > 0)
        #expect(compactedCold.messages[0].content == "Refactor EngineRuntime")
        #expect(compactedCold.messages[2].content.hasPrefix(AgentCacheTokens.compactedPrefix))
        #expect(compactedCold.messages[2].content.contains("Sources/Engine.swift"))
        #expect(compactedCold.messages[4].content.hasPrefix(AgentCacheTokens.compactedPrefix))
        #expect(compactedCold.messages[5].content == errorToolOutput)
    }

    @Test
    func `CacheAwareContextCompactor triggers proactive compaction above 80% of modelContextWindowTokens`() {
        let errorToolOutput = String(repeating: "Compiler error diagnostics for failed build step\n", count: 40)
        let history = makeCompactorTestHistory(errorToolOutput: errorToolOutput)
        let estimatedTokens = CacheAwareContextCompactor.estimateConversationTokens(
            systemPrompt: "System",
            messages: history
        )

        // При окне модели значительно больше текущего объёма (< 80%) на горячем кэше компакция не запускается
        let wideWindow = estimatedTokens * 4
        let belowThreshold = CacheAwareContextCompactor.compactIfNeeded(
            messages: history,
            systemPrompt: "System",
            windowState: .hot,
            shouldRunColdCacheCompaction: false,
            rateLimitMode: .unlimited,
            modelContextWindowTokens: wideWindow
        )
        #expect(!belowThreshold.compactionApplied)

        // При заполнении >= 80% от modelContextWindowTokens срабатывает проактивная компакция даже в .unlimited + .hot
        let tightWindow = max(1, Int(Double(estimatedTokens) / AgentCacheTokens.proactiveContextWindowRatio))
        let aboveThreshold = CacheAwareContextCompactor.compactIfNeeded(
            messages: history,
            systemPrompt: "System",
            windowState: .hot,
            shouldRunColdCacheCompaction: false,
            rateLimitMode: .unlimited,
            modelContextWindowTokens: tightWindow
        )
        #expect(aboveThreshold.compactionApplied)
        #expect(aboveThreshold.compactedMessagesCount == 2)
        #expect(aboveThreshold.savedTokens > 0)
    }

    @Test
    func `CognitiveNodeChainExecutor compaction targets prioritized ready model when primary is in 429 cooldown`() {
        let errorToolOutput = String(repeating: "Compiler error diagnostics for failed build step\n", count: 40)
        let history = makeCompactorTestHistory(errorToolOutput: errorToolOutput)
        let estimatedTokens = CacheAwareContextCompactor.estimateConversationTokens(
            systemPrompt: "System",
            messages: history
        )

        let primaryWide = LLMModelDescriptor(
            title: "Primary Wide Cooldown",
            provider: "OpenAI",
            modelIdentifier: "gpt-wide",
            telemetryMetadata: LLMModelTelemetryMetadata(contextWindowTokens: estimatedTokens * 10)
        )
        let backupTight = LLMModelDescriptor(
            title: "Backup Tight Ready",
            provider: "Anthropic",
            modelIdentifier: "claude-tight",
            telemetryMetadata: LLMModelTelemetryMetadata(
                contextWindowTokens: max(1, Int(Double(estimatedTokens) / AgentCacheTokens.proactiveContextWindowRatio))
            )
        )

        let coordinator = LLMRateLimitThrottleCoordinator(
            minimumPacingMilliseconds: 0,
            cooldownScheduleSeconds: [30]
        )
        _ = coordinator.recordRateLimitHit(for: primaryWide, retryAttempt: 0, mode: .rateLimited)

        let executor = CognitiveNodeChainExecutor(
            keychainStore: CompactionTestKeychainStore(),
            llmClient: CompactionNoOpStreamingClient(),
            rateLimitCoordinator: coordinator,
            rateLimitMode: .rateLimited,
            sleepProvider: { _ in }
        )

        let prepared = executor.prepareStepCachingContext(
            CognitiveNodeChainExecutor.StepFallbackRequest(
                actorTag: .defaultRoot,
                chain: [primaryWide, backupTight],
                messages: history,
                systemPrompt: "System",
                tools: []
            )
        )
        #expect(prepared.compactionResult.compactionApplied)
        #expect(prepared.compactionResult.compactedMessagesCount == 2)
    }

    private func makeCompactorTestHistory(errorToolOutput: String) -> [LLMChatMessage] {
        let heavyReadOutput = String(
            repeating: "// Detailed source line for compaction check with full signature\n",
            count: 40
        )
        let heavyCommandOutput = (1 ... 50)
            .map { "Build diagnostic line #\($0): compiling Swift 6 strict concurrency module target" }
            .joined(separator: "\n")

        var history: [LLMChatMessage] = [
            LLMChatMessage(role: .user, content: "Refactor EngineRuntime"),
            LLMChatMessage(
                role: .agent, content: "Reading target file",
                toolCalls: [AgentToolCall(
                    id: "call_read_1", toolName: AgentToolTokens.readFileToolName,
                    argumentsJSON: "{\"path\":\"Sources/Engine.swift\"}"
                )]
            ),
            LLMChatMessage(
                role: .user, content: heavyReadOutput,
                toolCallID: "call_read_1", toolName: AgentToolTokens.readFileToolName
            ),
            LLMChatMessage(
                role: .agent, content: "Running build",
                toolCalls: [AgentToolCall(
                    id: "call_cmd_2", toolName: AgentToolTokens.runCommandToolName,
                    argumentsJSON: "{\"command\":\"swift build\"}"
                )]
            ),
            LLMChatMessage(
                role: .user, content: heavyCommandOutput,
                toolCallID: "call_cmd_2", toolName: AgentToolTokens.runCommandToolName
            ),
            LLMChatMessage(
                role: .user, content: errorToolOutput,
                toolCallID: "call_err_3", toolName: AgentToolTokens.runCommandToolName, isToolError: true
            )
        ]

        for idx in 1 ... AgentCacheTokens.protectedRecentMessagesCount {
            history.append(LLMChatMessage(
                role: .user,
                content: "Recent message #\(idx) " + String(repeating: "x", count: 600)
            ))
        }
        return history
    }
}

private struct CompactionTestKeychainStore: LLMKeychainStoring {
    func saveAPIKey(_ apiKey: String, forModelID modelID: UUID) throws {}
    func loadAPIKey(forModelID modelID: UUID) throws -> String? {
        nil
    }

    func deleteAPIKey(forModelID modelID: UUID) throws {}
}

private struct CompactionNoOpStreamingClient: LLMStreamingClientProtocol {
    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { $0.finish() }
    }
}

@Suite("ToolOutputReadCacheStore LRU & Byte Quota")
struct ToolOutputReadCacheStoreQuotaTests {
    @Test
    func `ToolOutputReadCacheStore evicts oldest entries when byte budget or branch cap is exceeded`() {
        let store = ToolOutputReadCacheStore(maxBranches: 2, maxEntriesPerBranch: 2, maxTotalBytes: 120)
        let sessionID = UUID()
        let branchA = AgentBranchCacheKey(sessionID: sessionID, actorTag: .defaultRoot, moduleKind: .execution)
        let branchB = AgentBranchCacheKey(
            sessionID: sessionID,
            actorTag: AgentInstanceID(roleSlug: "explorer", ordinal: 1),
            moduleKind: .thinking
        )
        let branchC = AgentBranchCacheKey(
            sessionID: sessionID,
            actorTag: AgentInstanceID(roleSlug: "architect", ordinal: 1),
            moduleKind: .thinking
        )
        let longBodyA = String(repeating: "alpha\n", count: 80)
        let longBodyB = String(repeating: "bravo\n", count: 80)

        let first = store.deduplicateIfUnchanged(
            branch: branchA, stepIndex: 1, toolName: "read_file", targetKey: "FileA.swift", freshOutput: longBodyA
        )
        #expect(!first.wasCacheHit)
        let firstRepeat = store.deduplicateIfUnchanged(
            branch: branchA, stepIndex: 2, toolName: "read_file", targetKey: "FileA.swift", freshOutput: longBodyA
        )
        #expect(firstRepeat.wasCacheHit)

        _ = store.deduplicateIfUnchanged(
            branch: branchB, stepIndex: 1, toolName: "read_file", targetKey: "FileB.swift", freshOutput: longBodyB
        )
        let evictedByBytes = store.deduplicateIfUnchanged(
            branch: branchA, stepIndex: 3, toolName: "read_file", targetKey: "FileA.swift", freshOutput: longBodyA
        )
        #expect(!evictedByBytes.wasCacheHit)

        _ = store.deduplicateIfUnchanged(
            branch: branchC, stepIndex: 1, toolName: "read_file", targetKey: "FileC.swift", freshOutput: longBodyB
        )
        let evictedByBranch = store.deduplicateIfUnchanged(
            branch: branchB, stepIndex: 2, toolName: "read_file", targetKey: "FileB.swift", freshOutput: longBodyB
        )
        #expect(!evictedByBranch.wasCacheHit)
    }
}
