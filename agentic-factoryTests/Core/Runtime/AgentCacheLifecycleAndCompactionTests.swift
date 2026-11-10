//
//  AgentCacheLifecycleAndCompactionTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные тесты Swift Testing для 5-контурной системы кеширования рантайма (AC-1..AC-5):
//  BranchPromptCacheCoordinator (Контур #1), ToolOutputReadCacheStore (Контур #4), CacheAwareContextCompactor (Контур #5)
//

import Foundation
import Testing
import Synchronization
@testable import MCP_Coop_Agentic_Factory

// MARK: - Мок-часы с поддержкой сдвига времени через Synchronization.Mutex

private final class MockClock: Sendable {
    private let current: Mutex<Date>

    init(initialDate: Date = Date(timeIntervalSince1970: 1_700_000_000)) {
        self.current = Mutex(initialDate)
    }

    var now: Date {
        current.withLock { $0 }
    }

    func advance(by seconds: TimeInterval) {
        current.withLock { $0 = $0.addingTimeInterval(seconds) }
    }
}

// MARK: - Вспомогательные фабрики тестовых данных

private enum TestCacheFixtures {
    static let sessionA = UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")!
    static let sessionB = UUID(uuidString: "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb")!

    static let readTool = AgentToolDefinition(
        name: AgentToolTokens.readFileToolName,
        description: "Read file contents",
        properties: [
            AgentToolParameterProperty(name: AgentToolTokens.pathParam, type: "string", description: "Path to file")
        ],
        requiredParameters: [AgentToolTokens.pathParam]
    )

    static let editTool = AgentToolDefinition(
        name: AgentToolTokens.editFileToolName,
        description: "Edit file contents",
        properties: [
            AgentToolParameterProperty(name: AgentToolTokens.pathParam, type: "string", description: "Path to file")
        ],
        requiredParameters: [AgentToolTokens.pathParam]
    )

    static func makeNode(id: String, title: String, updatedAt: String = "2026-11-10", tokens: Int = 120) -> ContextGraphNodeDescriptor {
        ContextGraphNodeDescriptor(
            id: id,
            fileStem: id.replacingOccurrences(of: ":", with: "-"),
            kind: .module,
            layer: .domain,
            title: title,
            summaryText: "Summary for \(id)",
            markdownBody: "# \(title)\nDescription",
            updatedAt: updatedAt,
            tags: ["test"],
            sourceFiles: ["Sources/\(title).swift"],
            missingSourceFiles: [],
            relations: [],
            astSymbols: [],
            validationIssues: [],
            canonicalFilePath: "/path/\(id).md",
            relativeDisplayPath: ".context/\(id).md",
            markdownTokens: tokens,
            querySliceTokens: 250
        )
    }
}

// MARK: - Тестовый набор 5-контурного кеширования

@Suite("Agent Cache Lifecycle, Read Deduplication & Context Compaction Tests (AC-1..AC-5)")
struct AgentCacheLifecycleAndCompactionTests {

    // MARK: - Блок 1: BranchPromptCacheCoordinator (Контур #1)

    @Test("AC-2: Cold start initializes pinned state, returns coldExpired, coldStart, and no delta")
    func coordinatorColdStart() {
        let clock = MockClock()
        let coordinator = BranchPromptCacheCoordinator(nowProvider: { clock.now })
        let node1 = TestCacheFixtures.makeNode(id: "module:core", title: "CoreModule")
        let snapshot = ContextGraphSnapshot(orderedNodes: [node1])

        let result = coordinator.prepareStepPrefix(
            sessionID: TestCacheFixtures.sessionA,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            candidateSystemPrompt: "System Prompt v1",
            tools: [TestCacheFixtures.readTool],
            contextGraph: snapshot
        )

        #expect(result.windowState == .coldExpired)
        #expect(result.cacheBustReason == .coldStart)
        #expect(result.isSystemPromptPinned == false)
        #expect(result.effectiveSystemPrompt == "System Prompt v1")
        #expect(result.contextGraphDeltaBlock == nil)
        #expect(result.shouldRunColdCacheCompaction == false)
        #expect(result.prefixHash.count == AgentCacheTokens.shortHashPrefixLength)
    }

    @Test("AC-2: Hot window at t = +299s keeps system prompt pinned, generates context_graph_delta, and appends to tail message")
    func coordinatorHotWindowAt299sWithGraphDelta() throws {
        let clock = MockClock()
        let coordinator = BranchPromptCacheCoordinator(nowProvider: { clock.now })
        let node1 = TestCacheFixtures.makeNode(id: "module:core", title: "CoreModule")
        let snapshot1 = ContextGraphSnapshot(orderedNodes: [node1])

        // Шаг 1: Холодный старт
        _ = coordinator.prepareStepPrefix(
            sessionID: TestCacheFixtures.sessionA,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            candidateSystemPrompt: "System Prompt v1",
            tools: [TestCacheFixtures.readTool],
            contextGraph: snapshot1
        )

        // Сдвигаем время на 299s (< 300s TTL)
        clock.advance(by: 299)

        // Шаг 2: Граф мутировал (добавлен новый узел и untracked файл), а промпт кандидат пытается обновиться
        let node2 = TestCacheFixtures.makeNode(id: "module:new-feature", title: "NewFeature")
        let snapshot2 = ContextGraphSnapshot(
            orderedNodes: [node1, node2],
            untrackedSwiftRelativePaths: ["Sources/NewFeature.swift"]
        )

        let result = coordinator.prepareStepPrefix(
            sessionID: TestCacheFixtures.sessionA,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            candidateSystemPrompt: "MUTATED Candidate System Prompt v2",
            tools: [TestCacheFixtures.readTool],
            contextGraph: snapshot2
        )

        // 1. Системный промпт остался замороженным байт-в-байт
        #expect(result.windowState == .hot)
        #expect(result.cacheBustReason == .none)
        #expect(result.isSystemPromptPinned == true)
        #expect(result.effectiveSystemPrompt == "System Prompt v1")
        #expect(result.shouldRunColdCacheCompaction == false)

        // 2. Инкрементальная дельта сгенерирована
        let deltaBlock = try #require(result.contextGraphDeltaBlock)
        #expect(deltaBlock.contains(AgentCacheTokens.contextGraphDeltaOpenTag))
        #expect(deltaBlock.contains(AgentCacheTokens.contextGraphDeltaCloseTag))
        #expect(deltaBlock.contains("module:new-feature"))
        #expect(deltaBlock.contains("Sources/NewFeature.swift"))

        // 3. Проверка аккуратного дописывания дельты в хвост диалога
        let initialMessages = [
            LLMChatMessage(
                role: .user,
                content: "Implement NewFeature.",
                toolCalls: [],
                toolCallID: "call_prev",
                toolName: "read_file",
                isToolError: false
            )
        ]
        let updatedMessages = BranchPromptCacheCoordinator.appendingContextDeltaIfNeeded(deltaBlock, to: initialMessages)
        #expect(updatedMessages.count == 1)
        #expect(updatedMessages[0].content.contains("Implement NewFeature.\n\n<context_graph_delta>"))
        #expect(updatedMessages[0].role == .user)
        #expect(updatedMessages[0].toolCallID == "call_prev")
        #expect(updatedMessages[0].toolName == "read_file")
        #expect(updatedMessages[0].isToolError == false)
    }

    @Test("AC-2: Modifying tools in hot window detects toolsChanged reason")
    func coordinatorToolsChangedInHotWindow() {
        let clock = MockClock()
        let coordinator = BranchPromptCacheCoordinator(nowProvider: { clock.now })
        let node1 = TestCacheFixtures.makeNode(id: "module:core", title: "CoreModule")
        let snapshot = ContextGraphSnapshot(orderedNodes: [node1])

        _ = coordinator.prepareStepPrefix(
            sessionID: TestCacheFixtures.sessionA,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            candidateSystemPrompt: "System Prompt v1",
            tools: [TestCacheFixtures.readTool],
            contextGraph: snapshot
        )

        // Сдвигаем на 100s (< 300s) и добавляем editTool
        clock.advance(by: 100)
        let result = coordinator.prepareStepPrefix(
            sessionID: TestCacheFixtures.sessionA,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            candidateSystemPrompt: "System Prompt v1",
            tools: [TestCacheFixtures.readTool, TestCacheFixtures.editTool],
            contextGraph: snapshot
        )

        #expect(result.windowState == .hot)
        #expect(result.cacheBustReason == .toolsChanged)
        #expect(result.isSystemPromptPinned == true)
        #expect(result.effectiveSystemPrompt == "System Prompt v1")
    }

    @Test("AC-2: Cold window at t = +301s refreshes pinned system prompt and signals compaction")
    func coordinatorColdWindowAt301s() {
        let clock = MockClock()
        let coordinator = BranchPromptCacheCoordinator(nowProvider: { clock.now })
        let node1 = TestCacheFixtures.makeNode(id: "module:core", title: "CoreModule")
        let snapshot = ContextGraphSnapshot(orderedNodes: [node1])

        _ = coordinator.prepareStepPrefix(
            sessionID: TestCacheFixtures.sessionA,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            candidateSystemPrompt: "System Prompt v1",
            tools: [TestCacheFixtures.readTool],
            contextGraph: snapshot
        )

        // Сдвигаем на 301s (>= 300s TTL)
        clock.advance(by: 301)
        let result = coordinator.prepareStepPrefix(
            sessionID: TestCacheFixtures.sessionA,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            candidateSystemPrompt: "System Prompt v2 (REFRESHED)",
            tools: [TestCacheFixtures.readTool],
            contextGraph: snapshot
        )

        #expect(result.windowState == .coldExpired)
        #expect(result.cacheBustReason == .ttlExpired)
        #expect(result.isSystemPromptPinned == false)
        #expect(result.effectiveSystemPrompt == "System Prompt v2 (REFRESHED)")
        #expect(result.shouldRunColdCacheCompaction == true)
        #expect(result.contextGraphDeltaBlock == nil)
    }

    @Test("AC-2: Invalidate session drops only target session without affecting others")
    func coordinatorInvalidateSession() {
        let clock = MockClock()
        let coordinator = BranchPromptCacheCoordinator(nowProvider: { clock.now })
        let node = TestCacheFixtures.makeNode(id: "module:core", title: "CoreModule")
        let snapshot = ContextGraphSnapshot(orderedNodes: [node])

        _ = coordinator.prepareStepPrefix(
            sessionID: TestCacheFixtures.sessionA,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            candidateSystemPrompt: "Prompt A",
            tools: [TestCacheFixtures.readTool],
            contextGraph: snapshot
        )
        _ = coordinator.prepareStepPrefix(
            sessionID: TestCacheFixtures.sessionB,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            candidateSystemPrompt: "Prompt B",
            tools: [TestCacheFixtures.readTool],
            contextGraph: snapshot
        )

        clock.advance(by: 50)
        coordinator.invalidateSession(TestCacheFixtures.sessionA)

        // Session A была сброшена -> холодный старт
        let resultA = coordinator.prepareStepPrefix(
            sessionID: TestCacheFixtures.sessionA,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            candidateSystemPrompt: "Prompt A New",
            tools: [TestCacheFixtures.readTool],
            contextGraph: snapshot
        )
        #expect(resultA.cacheBustReason == .coldStart)
        #expect(resultA.isSystemPromptPinned == false)

        // Session B осталась нетронутой -> горячая
        let resultB = coordinator.prepareStepPrefix(
            sessionID: TestCacheFixtures.sessionB,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            candidateSystemPrompt: "Prompt B New",
            tools: [TestCacheFixtures.readTool],
            contextGraph: snapshot
        )
        #expect(resultB.cacheBustReason == .none)
        #expect(resultB.isSystemPromptPinned == true)
        #expect(resultB.effectiveSystemPrompt == "Prompt B")
    }

    // MARK: - Блок 2: ToolOutputReadCacheStore (Контур #4)

    @Test("AC-4: First read_file call returns full content and miss; second call returns deterministic stub and saved tokens")
    func toolOutputReadCacheDeduplication() {
        let store = ToolOutputReadCacheStore()
        let largeFileContent = String(repeating: "func performCalculation() -> Int { return 42 }\n", count: 100)
        let targetKey = ToolOutputReadCacheStore.makeReadFileTargetKey(path: "Sources/CoreEngine.swift")

        // Шаг 1: Первое чтение файла
        let result1 = store.deduplicateIfUnchanged(
            sessionID: TestCacheFixtures.sessionA,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            stepIndex: 1,
            toolName: AgentToolTokens.readFileToolName,
            targetKey: targetKey,
            freshOutput: largeFileContent
        )
        #expect(result1.wasCacheHit == false)
        #expect(result1.output == largeFileContent)
        #expect(result1.savedTokens == 0)

        // Шаг 2: Повторный вызов read_file с тем же содержимым
        let result2 = store.deduplicateIfUnchanged(
            sessionID: TestCacheFixtures.sessionA,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            stepIndex: 2,
            toolName: AgentToolTokens.readFileToolName,
            targetKey: targetKey,
            freshOutput: largeFileContent
        )
        #expect(result2.wasCacheHit == true)
        #expect(result2.savedTokens > 0)
        #expect(result2.output.hasPrefix(AgentCacheTokens.readCacheStubPrefix))
        #expect(result2.output.contains("step #1"))
    }

    @Test("AC-4: Read_file with different line range does not conflict with full file read")
    func toolOutputReadCacheLineRangeDifferentiation() {
        let store = ToolOutputReadCacheStore()
        let fullContent = String(repeating: "Line of code\n", count: 80)
        let sliceContent = "Line 10\nLine 11\nLine 12"

        let fullKey = ToolOutputReadCacheStore.makeReadFileTargetKey(path: "Sources/CoreEngine.swift")
        let sliceKey = ToolOutputReadCacheStore.makeReadFileTargetKey(path: "Sources/CoreEngine.swift", startLine: 10, endLine: 20)

        _ = store.deduplicateIfUnchanged(
            sessionID: TestCacheFixtures.sessionA,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            stepIndex: 1,
            toolName: AgentToolTokens.readFileToolName,
            targetKey: fullKey,
            freshOutput: fullContent
        )

        let sliceResult = store.deduplicateIfUnchanged(
            sessionID: TestCacheFixtures.sessionA,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            stepIndex: 2,
            toolName: AgentToolTokens.readFileToolName,
            targetKey: sliceKey,
            freshOutput: sliceContent
        )

        #expect(sliceResult.wasCacheHit == false)
        #expect(sliceResult.output == sliceContent)
    }

    @Test("AC-4: Query_context deduplicates by query, depth, and includeAST")
    func toolOutputQueryContextDeduplication() {
        let store = ToolOutputReadCacheStore()
        let contextSliceOutput = String(repeating: "- Node: [[mod-core-runtime]]\n", count: 50)
        let queryKey = ToolOutputReadCacheStore.makeQueryContextTargetKey(query: "graph:index", depth: 1, includeAST: true)

        let res1 = store.deduplicateIfUnchanged(
            sessionID: TestCacheFixtures.sessionA,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            stepIndex: 1,
            toolName: AgentToolTokens.queryContextToolName,
            targetKey: queryKey,
            freshOutput: contextSliceOutput
        )
        #expect(res1.wasCacheHit == false)

        let res2 = store.deduplicateIfUnchanged(
            sessionID: TestCacheFixtures.sessionA,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            stepIndex: 2,
            toolName: AgentToolTokens.queryContextToolName,
            targetKey: queryKey,
            freshOutput: contextSliceOutput
        )
        #expect(res2.wasCacheHit == true)
        #expect(res2.savedTokens > 0)
        #expect(res2.output.contains(AgentCacheTokens.readCacheStubPrefix))
    }

    @Test("AC-4: InvalidateFile purges modified file and query_context, but keeps other file cache intact")
    func toolOutputInvalidateFileSelectivePurge() {
        let store = ToolOutputReadCacheStore()
        let fileAContent = String(repeating: "File A Code\n", count: 80)
        let fileBContent = String(repeating: "File B Code\n", count: 80)
        let queryContent = String(repeating: "Context Graph AST\n", count: 60)

        let keyA = ToolOutputReadCacheStore.makeReadFileTargetKey(path: "Sources/FileA.swift")
        let keyB = ToolOutputReadCacheStore.makeReadFileTargetKey(path: "Sources/FileB.swift")
        let keyQ = ToolOutputReadCacheStore.makeQueryContextTargetKey(query: "graph:index", depth: 1, includeAST: true)

        _ = store.deduplicateIfUnchanged(sessionID: TestCacheFixtures.sessionA, actorTag: .mainAgent, moduleKind: .thinking, stepIndex: 1, toolName: AgentToolTokens.readFileToolName, targetKey: keyA, freshOutput: fileAContent)
        _ = store.deduplicateIfUnchanged(sessionID: TestCacheFixtures.sessionA, actorTag: .mainAgent, moduleKind: .thinking, stepIndex: 1, toolName: AgentToolTokens.readFileToolName, targetKey: keyB, freshOutput: fileBContent)
        _ = store.deduplicateIfUnchanged(sessionID: TestCacheFixtures.sessionA, actorTag: .mainAgent, moduleKind: .thinking, stepIndex: 1, toolName: AgentToolTokens.queryContextToolName, targetKey: keyQ, freshOutput: queryContent)

        // Мутация FileA.swift
        store.invalidateFile(sessionID: TestCacheFixtures.sessionA, relativePath: "Sources/FileA.swift")

        // 1. FileA сброшен -> промах
        let checkA = store.deduplicateIfUnchanged(sessionID: TestCacheFixtures.sessionA, actorTag: .mainAgent, moduleKind: .thinking, stepIndex: 2, toolName: AgentToolTokens.readFileToolName, targetKey: keyA, freshOutput: fileAContent)
        #expect(checkA.wasCacheHit == false)

        // 2. query_context сброшен (так как AST мог измениться) -> промах
        let checkQ = store.deduplicateIfUnchanged(sessionID: TestCacheFixtures.sessionA, actorTag: .mainAgent, moduleKind: .thinking, stepIndex: 2, toolName: AgentToolTokens.queryContextToolName, targetKey: keyQ, freshOutput: queryContent)
        #expect(checkQ.wasCacheHit == false)

        // 3. FileB остался живым -> попадание!
        let checkB = store.deduplicateIfUnchanged(sessionID: TestCacheFixtures.sessionA, actorTag: .mainAgent, moduleKind: .thinking, stepIndex: 2, toolName: AgentToolTokens.readFileToolName, targetKey: keyB, freshOutput: fileBContent)
        #expect(checkB.wasCacheHit == true)
        #expect(checkB.savedTokens > 0)
    }

    @Test("AC-4: InvalidateBranchOnCommandOrCompaction clears branch while session invalidation purges entire session")
    func toolOutputBranchAndSessionInvalidation() {
        let store = ToolOutputReadCacheStore()
        let content = String(repeating: "Code line\n", count: 50)
        let key = ToolOutputReadCacheStore.makeReadFileTargetKey(path: "Sources/App.swift")

        _ = store.deduplicateIfUnchanged(sessionID: TestCacheFixtures.sessionA, actorTag: .mainAgent, moduleKind: .thinking, stepIndex: 1, toolName: AgentToolTokens.readFileToolName, targetKey: key, freshOutput: content)
        _ = store.deduplicateIfUnchanged(sessionID: TestCacheFixtures.sessionB, actorTag: .mainAgent, moduleKind: .thinking, stepIndex: 1, toolName: AgentToolTokens.readFileToolName, targetKey: key, freshOutput: content)

        // Сброс ветки Session A из-за команды run_command
        store.invalidateBranchOnCommandOrCompaction(sessionID: TestCacheFixtures.sessionA, actorTag: .mainAgent, moduleKind: .thinking)

        let checkA = store.deduplicateIfUnchanged(sessionID: TestCacheFixtures.sessionA, actorTag: .mainAgent, moduleKind: .thinking, stepIndex: 2, toolName: AgentToolTokens.readFileToolName, targetKey: key, freshOutput: content)
        #expect(checkA.wasCacheHit == false)

        let checkB = store.deduplicateIfUnchanged(sessionID: TestCacheFixtures.sessionB, actorTag: .mainAgent, moduleKind: .thinking, stepIndex: 2, toolName: AgentToolTokens.readFileToolName, targetKey: key, freshOutput: content)
        #expect(checkB.wasCacheHit == true)

        // Сброс всей Session B при Undo
        store.invalidateSession(TestCacheFixtures.sessionB)
        let checkBAfterUndo = store.deduplicateIfUnchanged(sessionID: TestCacheFixtures.sessionB, actorTag: .mainAgent, moduleKind: .thinking, stepIndex: 3, toolName: AgentToolTokens.readFileToolName, targetKey: key, freshOutput: content)
        #expect(checkBAfterUndo.wasCacheHit == false)
    }

    // MARK: - Блок 3: CacheAwareContextCompactor (Контур #5)

    @Test("AC-5: Hot window and small token count (< 96K) skips compaction")
    func compactorSkipsOnHotWindow() {
        let messages = [
            LLMChatMessage(role: .user, content: "Initial prompt"),
            LLMChatMessage(role: .agent, content: "Thinking", toolCalls: [
                AgentToolCall(id: "call_1", toolName: AgentToolTokens.readFileToolName, argumentsJSON: "{\"path\":\"App.swift\"}")
            ]),
            LLMChatMessage(role: .user, content: String(repeating: "code\n", count: 200), toolCallID: "call_1", toolName: AgentToolTokens.readFileToolName)
        ]

        let result = CacheAwareContextCompactor.compactIfNeeded(
            messages: messages,
            systemPrompt: "System",
            windowState: .hot,
            shouldRunColdCacheCompaction: false
        )

        #expect(result.compactionApplied == false)
        #expect(result.compactedMessagesCount == 0)
        #expect(result.savedTokens == 0)
        #expect(result.messages == messages)
    }

    @Test("AC-5: Cold window compacts old tool_results, preserves protected 6 messages, error messages, and protocol pairing")
    func compactorColdWindowCompactsEligibleToolResults() {
        let largeReadFile = String(repeating: "struct MyEngine { let x: Int }\n", count: 80) // > 1200 chars
        let largeRunCommand = String(repeating: "swift build warning: unused variable\n", count: 70) // > 1200 chars
        let largeQueryContext = String(repeating: "- Node: [[mod-core-runtime]] (tokens: 420)\n", count: 50) // > 1200 chars
        let largeErrorOutput = String(repeating: "Fatal compiler crash line: 42\n", count: 60) // > 1200 chars

        // Собираем историю из 12 сообщений
        var messages: [LLMChatMessage] = [
            // [0] Пользовательский промпт
            LLMChatMessage(role: .user, content: "Refactor core architecture."),
            // [1] Вызовы инструментов ассистентом
            LLMChatMessage(role: .agent, content: "Running tools", toolCalls: [
                AgentToolCall(id: "call_read", toolName: AgentToolTokens.readFileToolName, argumentsJSON: "{\"path\":\"Sources/Engine.swift\"}"),
                AgentToolCall(id: "call_cmd", toolName: AgentToolTokens.runCommandToolName, argumentsJSON: "{\"command\":\"swift test\"}"),
                AgentToolCall(id: "call_ctx", toolName: AgentToolTokens.queryContextToolName, argumentsJSON: "{\"query\":\"graph:index\"}"),
                AgentToolCall(id: "call_err", toolName: AgentToolTokens.readFileToolName, argumentsJSON: "{\"path\":\"Missing.swift\"}")
            ]),
            // [2] Кандидат 1: read_file (подлежит маскированию)
            LLMChatMessage(role: .user, content: largeReadFile, toolCallID: "call_read", toolName: AgentToolTokens.readFileToolName, isToolError: false),
            // [3] Кандидат 2: run_command (подлежит маскированию)
            LLMChatMessage(role: .user, content: largeRunCommand, toolCallID: "call_cmd", toolName: AgentToolTokens.runCommandToolName, isToolError: false),
            // [4] Кандидат 3: query_context (подлежит маскированию)
            LLMChatMessage(role: .user, content: largeQueryContext, toolCallID: "call_ctx", toolName: AgentToolTokens.queryContextToolName, isToolError: false),
            // [5] Ошибка инструмента (НЕ должна маскироваться!)
            LLMChatMessage(role: .user, content: largeErrorOutput, toolCallID: "call_err", toolName: AgentToolTokens.readFileToolName, isToolError: true)
        ]

        // [6..11] 6 недавних защищённых сообщений (protectedRecentMessagesCount)
        for i in 1...6 {
            messages.append(LLMChatMessage(role: i.isMultiple(of: 2) ? .user : .agent, content: "Protected recent message #\(i)"))
        }

        #expect(messages.count == 12)

        let result = CacheAwareContextCompactor.compactIfNeeded(
            messages: messages,
            systemPrompt: "System Prompt",
            windowState: .coldExpired,
            shouldRunColdCacheCompaction: true
        )

        #expect(result.compactionApplied == true)
        #expect(result.compactedMessagesCount == 3)
        #expect(result.savedTokens > 0)
        #expect(result.messages.count == 12)

        // 1. Проверка паспорта read_file ([2])
        let msg2 = result.messages[2]
        #expect(msg2.content.hasPrefix(AgentCacheTokens.compactedPrefix))
        #expect(msg2.content.contains("read_file: Sources/Engine.swift"))
        #expect(msg2.toolCallID == "call_read")
        #expect(msg2.toolName == AgentToolTokens.readFileToolName)
        #expect(msg2.isToolError == false)

        // 2. Проверка паспорта run_command ([3])
        let msg3 = result.messages[3]
        #expect(msg3.content.hasPrefix(AgentCacheTokens.compactedPrefix))
        #expect(msg3.content.contains("run_command output"))
        #expect(msg3.content.contains("head/tail preview:"))
        #expect(msg3.toolCallID == "call_cmd")
        #expect(msg3.toolName == AgentToolTokens.runCommandToolName)

        // 3. Проверка паспорта query_context ([4])
        let msg4 = result.messages[4]
        #expect(msg4.content.hasPrefix(AgentCacheTokens.compactedPrefix))
        #expect(msg4.content.contains("query_context result"))
        #expect(msg4.toolCallID == "call_ctx")
        #expect(msg4.toolName == AgentToolTokens.queryContextToolName)

        // 4. Ошибка инструмента НЕ тронута ([5])
        let msg5 = result.messages[5]
        #expect(msg5.content == largeErrorOutput)
        #expect(msg5.isToolError == true)

        // 5. Защищённые 6 сообщений ([6..11]) 100% нетронуты
        for i in 6..<12 {
            #expect(result.messages[i] == messages[i])
        }
    }

    @Test("AC-5: Threshold trigger (>= 96K tokens) executes compaction even when windowState is hot")
    func compactorTriggersOnTokenThresholdEvenOnHotWindow() {
        let largeContent = String(repeating: "func heavyProcess() { print(\"data\") }\n", count: 80) // > 1200 chars

        var messages: [LLMChatMessage] = [
            LLMChatMessage(role: .user, content: "Initial prompt"),
            LLMChatMessage(role: .agent, content: "Run read", toolCalls: [
                AgentToolCall(id: "call_1", toolName: AgentToolTokens.readFileToolName, argumentsJSON: "{\"path\":\"App.swift\"}")
            ]),
            LLMChatMessage(role: .user, content: largeContent, toolCallID: "call_1", toolName: AgentToolTokens.readFileToolName)
        ]
        // Добавляем 6 защищённых сообщений
        for i in 1...6 {
            messages.append(LLMChatMessage(role: .agent, content: "Recent message #\(i)"))
        }

        // Создаём очень длинный системный промпт (> 96,000 токенов ~ 400KB UTF-8)
        let hugeSystemPrompt = String(repeating: "Massive context rules description line with tokens.\n", count: 8_000)
        let estimatedTokens = HarnessRuleParser.estimateTokens(for: hugeSystemPrompt)
        #expect(estimatedTokens >= AgentCacheTokens.compactionTokenThreshold)

        let result = CacheAwareContextCompactor.compactIfNeeded(
            messages: messages,
            systemPrompt: hugeSystemPrompt,
            windowState: .hot,
            shouldRunColdCacheCompaction: false
        )

        #expect(result.compactionApplied == true)
        #expect(result.compactedMessagesCount == 1)
        #expect(result.savedTokens > 0)
        #expect(result.messages[2].content.hasPrefix(AgentCacheTokens.compactedPrefix))
    }

    // MARK: - Блок 4: Сквозная интеграция раннера с моками (CognitiveNodeChainExecutor + MockClock + Undo)

    @Test("E2E Scenarios A, B & C: Hot window prefix pinning + <context_graph_delta> + SHA-256 read cache hit/invalidation + Cold compaction + Model fallback + Kernel Undo invalidation")
    @MainActor
    func endToEndRunnerCachingLifecycleWithMocksAndKernelUndo() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: "mcpcoop-e2e-cache-")
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }

        let engineFilePath = "Engine.swift"
        let engineFileURL = workspaceRoot.appendingPathComponent(engineFilePath)
        let initialEngineCode = "struct Engine {\n" + String(repeating: "    let metricValue = 42\n", count: 70) + "}\n"
        try Data(initialEngineCode.utf8).write(to: engineFileURL)

        let clock = MockClock()
        let coordinator = BranchPromptCacheCoordinator(nowProvider: { clock.now })
        let readCacheStore = ToolOutputReadCacheStore()

        let primaryModel = LLMModelDescriptor(
            title: "Claude 3.7 Sonnet Primary",
            provider: "Anthropic",
            modelIdentifier: "claude-3-7-sonnet-primary"
        )
        let fallbackModel = LLMModelDescriptor(
            title: "Claude 3.5 Haiku Fallback",
            provider: "Anthropic",
            modelIdentifier: "claude-3-5-haiku-fallback"
        )
        let keychain = InMemoryKeychainStore()
        try keychain.saveAPIKey("sk-ant-primary", forModelID: primaryModel.id)
        try keychain.saveAPIKey("sk-ant-fallback", forModelID: fallbackModel.id)

        let mockClient = ClosureMockLLMStreamingClient()

        let executor = CognitiveNodeChainExecutor(
            keychainStore: keychain,
            llmClient: mockClient,
            toolDispatcher: AgentToolDispatcher(),
            promptCacheCoordinator: coordinator,
            readCacheStore: readCacheStore
        )

        let sessionID = TestCacheFixtures.sessionA
        let toolContext = AgentToolExecutionContext(
            sessionID: sessionID,
            actorTag: .mainAgent,
            workspaceAuthority: SandboxTestSupport.makeProjectAuthority(rootURL: workspaceRoot, sessionID: sessionID),
            activeModuleKind: .thinking
        )

        let node1 = TestCacheFixtures.makeNode(id: "module:core", title: "Core", tokens: 600)
        let snapshot1 = ContextGraphSnapshot(
            orderedNodes: [node1],
            systemPromptIndexTokens: 120,
            indexMarkdownTokens: 200,
            totalMarkdownTokens: 1_520
        )

        // --- СЦЕНАРИЙ A (Шаг 1, t = 0s: Холодный старт + первое чтение Engine.swift) ---
        let reports = Mutex<[CognitiveStepTelemetryReport]>([])
        _ = await executor.executeStepWithFallback(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            chain: [primaryModel],
            messages: [LLMChatMessage(role: .user, content: "Inspect Engine.swift")],
            systemPrompt: "Pinned System Prompt v1",
            tools: [TestCacheFixtures.readTool, TestCacheFixtures.editTool],
            contextGraph: snapshot1,
            branchIsolatedSavedTokens: 320,
            onChunkEmitted: { _ in },
            onPartialStepReset: {},
            onLogEmitted: { _ in },
            onStepTelemetryEmitted: { report in
                reports.withLock { $0.append(report) }
            }
        )

        let step1Report = try #require(reports.withLock { $0.first })
        #expect(step1Report.cacheAnalytics.windowState == .coldExpired)
        #expect(step1Report.cacheAnalytics.cacheBustReason == .coldStart)
        #expect(step1Report.cacheAnalytics.isSystemPromptPinned == false)
        #expect(step1Report.cacheAnalytics.branchIsolatedSavedTokens == 320)
        #expect(step1Report.cacheAnalytics.progressiveDisclosureSavedTokens == 1_400)

        // Вызов 1 read_file(Engine.swift) -> полный контент
        let readCall1 = AgentToolCall(
            id: "call_read_1",
            toolName: AgentToolKind.readFile.rawValue,
            argumentsJSON: #"{"path":"Engine.swift"}"#
        )
        let (readOutcome1, _) = await executor.executeWorkspaceToolCall(
            call: readCall1,
            toolContext: toolContext,
            onStepStarted: nil,
            onStepCompleted: nil,
            onCaptureFileCheckpoint: nil,
            onLogEmitted: { _ in }
        )
        #expect(!readOutcome1.content.hasPrefix(AgentCacheTokens.readCacheStubPrefix))
        #expect(readOutcome1.content.contains("metricValue = 42"))

        // Вызов 2 read_file(Engine.swift) без изменений -> попадание в SHA-256 Read Cache!
        let readCall2 = AgentToolCall(
            id: "call_read_2",
            toolName: AgentToolKind.readFile.rawValue,
            argumentsJSON: #"{"path":"Engine.swift"}"#
        )
        let (readOutcome2, _) = await executor.executeWorkspaceToolCall(
            call: readCall2,
            toolContext: toolContext,
            onStepStarted: nil,
            onStepCompleted: nil,
            onCaptureFileCheckpoint: nil,
            onLogEmitted: { _ in }
        )
        #expect(readOutcome2.content.hasPrefix(AgentCacheTokens.readCacheStubPrefix))

        // --- СЦЕНАРИЙ A (Шаг 2, t = +120s: Горячее окно < 300s + заморозка systemPrompt + <context_graph_delta>) ---
        clock.advance(by: 120)
        let node2 = TestCacheFixtures.makeNode(id: "module:cache", title: "Cache", tokens: 450)
        let snapshot2 = ContextGraphSnapshot(
            orderedNodes: [node1, node2],
            systemPromptIndexTokens: 150,
            indexMarkdownTokens: 200,
            totalMarkdownTokens: 1_970
        )

        _ = await executor.executeStepWithFallback(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            chain: [primaryModel],
            messages: [
                LLMChatMessage(role: .user, content: "Inspect Engine.swift"),
                LLMChatMessage.toolResult(readOutcome1)
            ],
            systemPrompt: "Mutated System Prompt v2 (Should Be Ignored While Hot)",
            tools: [TestCacheFixtures.readTool, TestCacheFixtures.editTool],
            contextGraph: snapshot2,
            branchIsolatedSavedTokens: 480,
            onChunkEmitted: { _ in },
            onPartialStepReset: {},
            onLogEmitted: { _ in },
            onStepTelemetryEmitted: { report in
                reports.withLock { $0.append(report) }
            }
        )

        let step2Request = try #require(mockClient.recordedRequests.last)
        let step2Report = try #require(reports.withLock { $0.last })

        // 1. Системный промпт остался замороженным ("Pinned System Prompt v1")
        #expect(step2Request.systemPrompt == "Pinned System Prompt v1")
        // 2. В хвост последнего сообщения дописан <context_graph_delta> с новым узлом module:cache
        #expect(step2Request.messages.last?.content.contains(AgentCacheTokens.contextGraphDeltaOpenTag) == true)
        #expect(step2Request.messages.last?.content.contains("module:cache") == true)
        // 3. Метрики шага 2 отражают горячее окно и накопленный хит Контура #4
        #expect(step2Report.cacheAnalytics.windowState == .hot)
        #expect(step2Report.cacheAnalytics.isSystemPromptPinned == true)
        #expect(step2Report.cacheAnalytics.readCacheHitsCount == 1)
        #expect(step2Report.cacheAnalytics.readCacheSavedTokens > 0)
        #expect(step2Report.cacheAnalytics.branchIsolatedSavedTokens == 480)

        // Мутация Engine.swift через edit_file должна сбросить SHA-256 Read Cache для этого файла
        let editCall = AgentToolCall(
            id: "call_edit_1",
            toolName: AgentToolKind.editFile.rawValue,
            argumentsJSON: #"{"path":"Engine.swift","target":"struct Engine {","replacement":"struct Engine {\n    let isUpdated = true"}"#
        )
        _ = await executor.executeWorkspaceToolCall(
            call: editCall,
            toolContext: toolContext,
            onStepStarted: nil,
            onStepCompleted: nil,
            onCaptureFileCheckpoint: nil,
            onLogEmitted: { _ in }
        )
        let (readAfterEdit, _) = await executor.executeWorkspaceToolCall(
            call: readCall2,
            toolContext: toolContext,
            onStepStarted: nil,
            onStepCompleted: nil,
            onCaptureFileCheckpoint: nil,
            onLogEmitted: { _ in }
        )
        #expect(!readAfterEdit.content.hasPrefix(AgentCacheTokens.readCacheStubPrefix))
        #expect(readAfterEdit.content.contains("isUpdated = true"))

        // --- СЦЕНАРИЙ B (Шаг 3, t = +305s: Остывшее окно >= 300s + обновление промпта + Observation Masking + Model Fallback) ---
        clock.advance(by: 305)
        mockClient.markFailingModel(primaryModel.id)

        var longHistory: [LLMChatMessage] = [
            LLMChatMessage(role: .user, content: "Read Engine.swift"),
            LLMChatMessage(
                role: .agent,
                content: "Reading file",
                toolCalls: [readCall1]
            ),
            LLMChatMessage.toolResult(readOutcome1)
        ]
        for idx in 1...6 {
            longHistory.append(LLMChatMessage(role: idx.isMultiple(of: 2) ? .user : .agent, content: "Recent turn #\(idx)"))
        }

        _ = await executor.executeStepWithFallback(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            chain: [primaryModel, fallbackModel],
            messages: longHistory,
            systemPrompt: "Refreshed System Prompt v3",
            tools: [TestCacheFixtures.readTool, TestCacheFixtures.editTool],
            contextGraph: snapshot2,
            branchIsolatedSavedTokens: 200,
            onChunkEmitted: { _ in },
            onPartialStepReset: {},
            onLogEmitted: { _ in },
            onStepTelemetryEmitted: { report in
                reports.withLock { $0.append(report) }
            }
        )

        let step3Request = try #require(mockClient.recordedRequests.last)
        let step3Report = try #require(reports.withLock { $0.last })

        #expect(step3Request.model.id == fallbackModel.id)
        #expect(step3Request.systemPrompt == "Refreshed System Prompt v3")
        #expect(step3Request.messages[2].content.hasPrefix(AgentCacheTokens.compactedPrefix))
        #expect(step3Request.messages[2].toolCallID == "call_read_1")
        #expect(step3Report.cacheAnalytics.windowState == .coldExpired)
        #expect(step3Report.cacheAnalytics.cacheBustReason == .modelFallback)
        #expect(step3Report.cacheAnalytics.compactionApplied == true)
        #expect(step3Report.cacheAnalytics.compactedMessagesCount == 1)
        #expect(step3Report.cacheAnalytics.compactionSavedTokens > 0)

        // --- СЦЕНАРИЙ C (Синхронная инвалидация кешей при откате Undo в AgentKernel) ---
        let sessionsRoot = workspaceRoot.appendingPathComponent("sessions", isDirectory: true)
        let eventStore = JSONLSessionEventStore(sessionsRootURL: sessionsRoot)
        let kernel = AgentKernel(
            sessionStore: eventStore,
            promptCacheCoordinator: coordinator,
            readCacheStore: readCacheStore
        )
        _ = try await kernel.bootstrapSession(
            sessionID: sessionID,
            title: "Cache Undo Session",
            authority: toolContext.workspaceAuthority
        )
        let userEvent = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: .mainAgent,
            payload: .userPromptSubmitted(promptPreview: "Undo me", blobReference: nil)
        )
        try await eventStore.appendEvent(userEvent)

        // Прогреваем координатор префикса перед Undo
        _ = coordinator.prepareStepPrefix(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            candidateSystemPrompt: "Warm Prompt Before Undo",
            tools: [TestCacheFixtures.readTool],
            contextGraph: snapshot2
        )

        try await kernel.rollbackToUserPrompt(
            eventID: userEvent.id,
            actorTag: .mainAgent,
            revertFileChanges: false
        )

        // После Undo координатор префикса для sessionID сброшен в .coldStart
        let postUndoPrep = coordinator.prepareStepPrefix(
            sessionID: sessionID,
            actorTag: .mainAgent,
            moduleKind: .thinking,
            candidateSystemPrompt: "Post-Undo Prompt",
            tools: [TestCacheFixtures.readTool],
            contextGraph: snapshot2
        )
        #expect(postUndoPrep.cacheBustReason == .coldStart)
        #expect(postUndoPrep.isSystemPromptPinned == false)
    }
}

private final class ClosureMockLLMStreamingClient: LLMStreamingClientProtocol, Sendable {
    struct State: Sendable {
        var recordedRequests: [LLMChatRequest] = []
        var failModelIDs: Set<UUID> = []
    }

    private let state = Mutex(State())

    var recordedRequests: [LLMChatRequest] {
        state.withLock { $0.recordedRequests }
    }

    func markFailingModel(_ id: UUID) {
        state.withLock { _ = $0.failModelIDs.insert(id) }
    }

    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { $0.finish() }
    }

    func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
        let shouldFail = state.withLock { state -> Bool in
            state.recordedRequests.append(request)
            return state.failModelIDs.contains(request.model.id)
        }
        return AsyncThrowingStream { continuation in
            if shouldFail {
                continuation.finish(throwing: LLMRuntimeError.rateLimitedOrQuotaExhausted(statusCode: 429, message: "Rate limit"))
            } else {
                continuation.yield(.textDelta("OK"))
                continuation.yield(.usage(LLMTokenUsage(inputTokens: 1_000, outputTokens: 50, cacheReadInputTokens: 700)))
                continuation.finish()
            }
        }
    }
}
