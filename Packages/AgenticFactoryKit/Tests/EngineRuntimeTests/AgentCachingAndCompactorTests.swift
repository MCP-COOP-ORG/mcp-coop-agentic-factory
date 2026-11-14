// ABOUTME: EngineRuntimeTests/AgentCachingAndCompactorTests.swift
// ROLE: Модульные тесты 5-контурного кэша агента (BranchPromptCacheCoordinator, ToolOutputReadCacheStore, CacheAwareContextCompactor).
// BOUNDARIES: Запрещены файловый и сетевой I/O; тестируются детерминизм префикса, изоляция веток и маскирование паспортов.
// CONTEXT: spec/phase-2-headless-engine-sdd.md (Slice 2.5 — 5-Contour Agent Caching & Context Compactor)

import CommonFoundation
import Domain
import Foundation
import Testing
@testable import EngineRuntime

@Suite("5-Contour Agent Caching & Observation Masking Compactor")
struct AgentCachingAndCompactorTests {
    @Test("BranchPromptCacheCoordinator pins system prompt in 5-min hot window, isolates branches, and emits graph deltas")
    func branchPromptCacheLifecycleAndGraphDeltas() {
        let baseDate = Date(timeIntervalSince1970: 1_700_000_000)
        let elapsedSeconds = MutexBox<TimeInterval>(0)
        let coordinator = BranchPromptCacheCoordinator(nowProvider: {
            baseDate.addingTimeInterval(elapsedSeconds.value)
        })

        let sessionID = UUID()
        let initialGraph = ContextGraphSnapshot.empty

        // Шаг 1: Холодный старт для ветки [THK]
        let coldPrep = coordinator.prepareStepPrefix(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            candidateSystemPrompt: "Pinned header v1",
            tools: [],
            contextGraph: initialGraph
        )
        #expect(coldPrep.windowState == .coldExpired)
        #expect(coldPrep.cacheBustReason == .coldStart)
        #expect(!coldPrep.isSystemPromptPinned)
        #expect(!coldPrep.shouldRunColdCacheCompaction)

        // Ветка [EXC] изолирована и также стартует холодной
        #expect(coordinator.hasHotWindow(sessionID: sessionID, actorTag: .mainAgent, moduleKind: .thinking))
        #expect(!coordinator.hasHotWindow(sessionID: sessionID, actorTag: .mainAgent, moduleKind: .execution))

        // Шаг 2 (+120s < 300s): Горячее окно удерживает "Pinned header v1" и формирует <context_graph_delta> для нового файла
        _ = elapsedSeconds.swap(120)
        let updatedGraph = ContextGraphSnapshot(untrackedSwiftRelativePaths: ["Sources/NewService.swift"])

        let hotPrep = coordinator.prepareStepPrefix(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            candidateSystemPrompt: "Modified header v2 (must stay pinned)",
            tools: [],
            contextGraph: updatedGraph
        )
        #expect(hotPrep.windowState == .hot)
        #expect(hotPrep.isSystemPromptPinned)
        #expect(hotPrep.effectiveSystemPrompt == "Pinned header v1")
        #expect(hotPrep.prefixHash == coldPrep.prefixHash)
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

        // Шаг 3 (+450s -> 330s после шага 2 >= 300s): Окно остыло, префикс обновляется и разрешается компакция
        _ = elapsedSeconds.swap(450)
        let expiredPrep = coordinator.prepareStepPrefix(
            sessionID: sessionID,
            actorTag: .mainAgent,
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

    @Test("ToolOutputReadCacheStore deduplicates unchanged reads, respects ETag guards, and invalidates on mutation")
    func readCacheDeduplicationAndInvalidation() {
        let store = ToolOutputReadCacheStore()
        let sessionID = UUID()
        let targetKey = ToolOutputReadCacheStore.makeReadFileTargetKey(
            path: "./Sources/App.swift",
            startLine: 1,
            endLine: 50
        )
        #expect(targetKey == "Sources/App.swift#1-50")

        let largeFileContent = String(repeating: "public struct Widget { let value: Int }\n", count: 30)
        let firstRead = store.deduplicateIfUnchanged(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .execution,
            stepIndex: 1,
            toolName: AgentToolTokens.readFileToolName,
            targetKey: targetKey,
            freshOutput: largeFileContent
        )
        #expect(!firstRead.wasCacheHit)
        #expect(firstRead.output == largeFileContent)

        let secondRead = store.deduplicateIfUnchanged(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .execution,
            stepIndex: 2,
            toolName: AgentToolTokens.readFileToolName,
            targetKey: targetKey,
            freshOutput: largeFileContent
        )
        #expect(secondRead.wasCacheHit)
        #expect(secondRead.savedTokens > 0)
        #expect(secondRead.output.hasPrefix(AgentCacheTokens.readCacheStubPrefix))

        let branchKey = AgentBranchCacheKey(sessionID: sessionID, actorTag: .mainAgent, moduleKind: .execution)
        store.recordReadCacheHit(branchKey: branchKey, savedTokens: secondRead.savedTokens)
        let metrics = store.consumePendingReadMetricsAndAdvanceStep(branchKey: branchKey)
        #expect(metrics.hitsCount == 1)
        #expect(metrics.savedTokens == secondRead.savedTokens)

        // Мутация файла мгновенно инвалидирует его диапазоны в кэше
        store.invalidateFile(sessionID: sessionID, relativePath: "/Sources/App.swift")
        let thirdReadAfterEdit = store.deduplicateIfUnchanged(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .execution,
            stepIndex: 3,
            toolName: AgentToolTokens.readFileToolName,
            targetKey: targetKey,
            freshOutput: largeFileContent
        )
        #expect(!thirdReadAfterEdit.wasCacheHit)
    }

    @Test("CacheAwareContextCompactor masks old tool results while protecting recent working memory and errors")
    func observationMaskingCompactorInvariants() {
        let heavyReadOutput = String(repeating: "// Detailed source line for compaction check with full signature\n", count: 40)
        let heavyCommandOutput = (1...50)
            .map { "Build diagnostic line #\($0): compiling Swift 6 strict concurrency module target" }
            .joined(separator: "\n")
        let errorToolOutput = String(repeating: "Compiler error diagnostics for failed build step\n", count: 40)

        var history: [LLMChatMessage] = [
            LLMChatMessage(role: .user, content: "Refactor EngineRuntime"),
            LLMChatMessage(
                role: .agent,
                content: "Reading target file",
                toolCalls: [
                    AgentToolCall(
                        id: "call_read_1",
                        toolName: AgentToolTokens.readFileToolName,
                        argumentsJSON: "{\"path\":\"Sources/Engine.swift\"}"
                    )
                ]
            ),
            LLMChatMessage(
                role: .user,
                content: heavyReadOutput,
                toolCallID: "call_read_1",
                toolName: AgentToolTokens.readFileToolName
            ),
            LLMChatMessage(
                role: .agent,
                content: "Running build",
                toolCalls: [
                    AgentToolCall(
                        id: "call_cmd_2",
                        toolName: AgentToolTokens.runCommandToolName,
                        argumentsJSON: "{\"command\":\"swift build\"}"
                    )
                ]
            ),
            LLMChatMessage(
                role: .user,
                content: heavyCommandOutput,
                toolCallID: "call_cmd_2",
                toolName: AgentToolTokens.runCommandToolName
            ),
            LLMChatMessage(
                role: .user,
                content: errorToolOutput,
                toolCallID: "call_err_3",
                toolName: AgentToolTokens.runCommandToolName,
                isToolError: true
            )
        ]

        // Добавляем 6 защищённых свежих сообщений
        for idx in 1...AgentCacheTokens.protectedRecentMessagesCount {
            history.append(LLMChatMessage(role: .user, content: "Recent message #\(idx) " + String(repeating: "x", count: 600)))
        }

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
}
