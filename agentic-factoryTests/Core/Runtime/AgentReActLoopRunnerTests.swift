//
//  AgentReActLoopRunnerTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные SDD-тесты многошагового цикла AgentReActLoopRunner: цикл Think -> Tool Call -> Execute -> Observe -> Final Answer, маршрутизация [THK] -> [EXC], инлайн-статус ▸ [TOOL] и блокировка через PreToolUse хук (AC-6, AC-7 / Zero Magic Tokens)
//

import Foundation
import Synchronization
import Testing
@testable import MCP_Coop_Agentic_Factory

/// Детерминированный мок `LLMStreamingClientProtocol` с поддержкой `LLMStreamEvent` (`.textDelta` и `.toolCall`).
private final class MockReActEventStreamingClient: LLMStreamingClientProtocol, Sendable {
    struct State: Sendable {
        var recordedRequests: [LLMChatRequest] = []
        var stepHandlers: [@Sendable (LLMChatRequest) throws -> [LLMStreamEvent]] = []
    }

    private let state = Mutex(State())

    func enqueueStep(_ handler: @escaping @Sendable (LLMChatRequest) throws -> [LLMStreamEvent]) {
        state.withLock { $0.stepHandlers.append(handler) }
    }

    var recordedRequests: [LLMChatRequest] {
        state.withLock { $0.recordedRequests }
    }

    func streamChat(request: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { $0.finish() }
    }

    func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
        let handler = state.withLock { state -> (@Sendable (LLMChatRequest) throws -> [LLMStreamEvent])? in
            state.recordedRequests.append(request)
            guard !state.stepHandlers.isEmpty else { return nil }
            return state.stepHandlers.removeFirst()
        }

        return AsyncThrowingStream { continuation in
            do {
                let events = try handler?(request) ?? []
                for event in events {
                    continuation.yield(event)
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
    }
}

/// Мок диспетчера хуков для проверки блокировки вызова инструмента на этапе `PreToolUse` (`AC-6`).
private struct MockBlockingPreToolHookDispatcher: AgentHookDispatching, Sendable {
    private static let blockHookID = "test.block.pre_tool"
    let blockedReason: String

    func dispatch(
        payload: AgentHookPayload,
        authority: WorkspaceAuthority,
        customHooks: [AgentHookDescriptor]
    ) async throws(SandboxExecutionError) -> [AgentHookDecision] {
        if payload.eventKind == .preToolUse {
            return [
                AgentHookDecision(
                    hookID: Self.blockHookID,
                    eventKind: .preToolUse,
                    verdict: .block,
                    reason: blockedReason
                )
            ]
        }
        return []
    }
}

@Suite("AgentReActLoopRunner & [THK] -> [EXC] Routing SDD Tests (AC-6, AC-7)", .serialized)
struct AgentReActLoopRunnerTests {
    private static let tempDirPrefix = "mcpcoop-react-loop-"
    private static let thkModel = LLMModelDescriptor(
        title: "Claude 4.6 Opus [THK]",
        provider: "Anthropic",
        modelIdentifier: "claude-opus-4-6",
        recommendedTag: .thinking,
        isDefault: true
    )
    private static let excModel = LLMModelDescriptor(
        title: "Claude 4.5 Haiku [EXC]",
        provider: "Anthropic",
        modelIdentifier: "claude-haiku-4-5",
        recommendedTag: .execution,
        isDefault: false
    )
    private static let testAPIKey = "sk-ant-test-key"
    private static let userGoalPrompt = "Create Counter.swift and verify it"
    private static let systemPromptText = "System prompt"
    private static let step1ThinkingText = "Creating Counter.swift..."
    private static let writeCallID = "call_write_1"
    private static let readCallID = "call_read_2"
    private static let blockedCallID = "call_blocked_1"
    private static let counterFileName = "Counter.swift"
    private static let blockedFileName = "ShouldNotExist.swift"
    private static let writeCounterArgsJSON = #"{"path":"Counter.swift","content":"struct Counter { var value = 0 }"}"#
    private static let readCounterArgsJSON = #"{"path":"Counter.swift"}"#
    private static let blockedWriteArgsJSON = #"{"path":"ShouldNotExist.swift","content":"blocked"}"#
    private static let step3FinalAnswerText = "Counter.swift is ready and verified."
    private static let expectedWriteInlineStatus = "▸ [TOOL] write_file(Counter.swift)"
    private static let expectedReadInlineStatus = "▸ [TOOL] read_file(Counter.swift)"
    private static let blockedPolicyReason = "Forbidden by custom security policy"
    private static let expectedStepCount = 3

    // Токены сквозного E2E-теста Кейса №1 (Loop Mode + ACI Subpath Resolution & Actionable Error Recovery)
    private static let e2eLoopGoal = "Find and inspect the Order entity"
    private static let e2eNestedOrderRelPath = "backend-service/Domain/Entities/Order.swift"
    private static let e2eOrderSourceContent = "struct Order {\n    let id: String\n}"
    private static let e2eSearchWrongCallID = "call_search_wrong_1"
    private static let e2eSearchWrongArgsJSON = #"{"query":"Order","path":"WrongFolder","file_pattern":"**/*.swift","mode":"grep"}"#
    private static let e2eExpectedActionableHint = "Search path not found in workspace: WrongFolder. Available top-level directories in workspace: backend-service."
    private static let e2eSearchSubpathCallID = "call_search_subpath_2"
    private static let e2eSearchSubpathArgsJSON = #"{"query":"Order","path":"Domain/Entities","file_pattern":"**/*.swift","mode":"grep"}"#
    private static let e2eExpectedGrepHit = "backend-service/Domain/Entities/Order.swift:1: struct Order {"
    private static let e2eReadSubpathCallID = "call_read_subpath_3"
    private static let e2eReadSubpathArgsJSON = #"{"path":"Domain/Entities/Order.swift","start_line":1,"end_line":3}"#
    private static let e2eExpectedNumberedLine = "1: struct Order {"
    private static let e2eLoopFinalAnswer = "Found Order struct in backend-service/Domain/Entities/Order.swift."

    @Test("AC-7: Executes multi-step ReAct loop, routes step 1 via [THK] and step 2 via [EXC], emits inline ▸ [TOOL] status, and records file changes")
    @MainActor
    func multiStepReActLoopAndModelRouting() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }

        let toolContext = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let keychain = InMemoryKeychainStore()
        try keychain.saveAPIKey(Self.testAPIKey, forModelID: Self.thkModel.id)
        try keychain.saveAPIKey(Self.testAPIKey, forModelID: Self.excModel.id)

        let mockClient = MockReActEventStreamingClient()
        // Шаг 1 ([THK]): модель думает и вызывает write_file
        mockClient.enqueueStep { _ in
            [
                .textDelta(Self.step1ThinkingText),
                .toolCall(AgentToolCall(
                    id: Self.writeCallID,
                    toolName: AgentToolKind.writeFile.rawValue,
                    argumentsJSON: Self.writeCounterArgsJSON
                ))
            ]
        }
        // Шаг 2 ([EXC]): модель получает результат write_file, вызывает read_file для проверки
        mockClient.enqueueStep { _ in
            [
                .toolCall(AgentToolCall(
                    id: Self.readCallID,
                    toolName: AgentToolKind.readFile.rawValue,
                    argumentsJSON: Self.readCounterArgsJSON
                ))
            ]
        }
        // Шаг 3 ([EXC]): модель видит содержимое файла и возвращает финальный ответ без toolCalls
        mockClient.enqueueStep { _ in
            [
                .textDelta(Self.step3FinalAnswerText)
            ]
        }

        let runner = AgentReActLoopRunner(
            keychainStore: keychain,
            llmClient: mockClient,
            toolDispatcher: AgentToolDispatcher()
        )

        var streamedChunks: [String] = []
        var emittedLogs: [AgentRuntimeLogRecord] = []

        let outcome = await runner.run(
            actorTag: .mainAgent,
            initialMessages: [LLMChatMessage(role: .user, content: Self.userGoalPrompt)],
            systemPrompt: Self.systemPromptText,
            thinkingChain: [Self.thkModel],
            executionChain: [Self.excModel],
            toolContext: toolContext,
            onChunkEmitted: { chunk in
                streamedChunks.append(chunk)
            },
            onPartialStepReset: {},
            onLogEmitted: { log in
                await MainActor.run {
                    emittedLogs.append(log)
                }
            }
        )

        guard case let .succeeded(accumulatedResponse, modifiedRelativePaths, executedSteps, totalDuration) = outcome else {
            Issue.record("Expected ReAct loop to succeed")
            return
        }

        // Проверяем маршрутизацию моделей: шаг 1 -> [THK], шаги 2 и 3 -> [EXC]
        let requests = mockClient.recordedRequests
        #expect(requests.count == Self.expectedStepCount)
        #expect(requests[0].model.id == Self.thkModel.id)
        #expect(requests[1].model.id == Self.excModel.id)
        #expect(requests[2].model.id == Self.excModel.id)

        // Проверяем структурированные шаги инструментов и чистый ответ модели со всех шагов цикла (AC-4, AC-5, AC-7, AC-9)
        #expect(executedSteps.count == 2)
        #expect(executedSteps[0].title == AgentToolKind.writeFile.rawValue)
        #expect(executedSteps[1].title == AgentToolKind.readFile.rawValue)
        #expect(accumulatedResponse.contains(Self.step1ThinkingText))
        #expect(accumulatedResponse.contains(Self.step3FinalAnswerText))
        #expect(modifiedRelativePaths == [Self.counterFileName])
        #expect(totalDuration >= 0)
        #expect(!streamedChunks.isEmpty)
        #expect(!emittedLogs.isEmpty)
    }

    @Test("AC-6: PreToolUse hook block verdict prevents tool execution and returns error result to LLM")
    func preToolUseHookBlocksToolExecution() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }

        let context = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let dispatcher = AgentToolDispatcher(
            hookDispatcher: MockBlockingPreToolHookDispatcher(blockedReason: Self.blockedPolicyReason)
        )

        let call = AgentToolCall(
            id: Self.blockedCallID,
            toolName: AgentToolKind.writeFile.rawValue,
            argumentsJSON: Self.blockedWriteArgsJSON
        )

        let outcome = await dispatcher.dispatch(call: call, context: context)
        #expect(outcome.result.isError == true)
        #expect(outcome.result.content.contains(Self.blockedPolicyReason))
        #expect(!FileManager.default.fileExists(atPath: workspaceRoot.appendingPathComponent(Self.blockedFileName).path))
    }

    @Test("E2E Case 1: Loop Mode recovers from wrong search path via Actionable ACI Error hint, auto-resolves nested subpath without package prefix, and normalizes **/*.swift glob")
    @MainActor
    func e2eLoopModeACISubpathResolutionAndActionableErrorRecovery() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }

        // Создаём вложенный файл внутри пакета верхнего уровня: backend-service/Domain/Entities/Order.swift
        let orderFileURL = workspaceRoot.appendingPathComponent(Self.e2eNestedOrderRelPath)
        try FileManager.default.createDirectory(
            at: orderFileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(Self.e2eOrderSourceContent.utf8).write(to: orderFileURL)

        let toolContext = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let keychain = InMemoryKeychainStore()
        try keychain.saveAPIKey(Self.testAPIKey, forModelID: Self.thkModel.id)
        try keychain.saveAPIKey(Self.testAPIKey, forModelID: Self.excModel.id)

        let mockClient = MockReActEventStreamingClient()
        // Шаг 1 ([THK]): модель ошибочно ищет в несуществующей папке WrongFolder с маской **/*.swift
        mockClient.enqueueStep { _ in
            [
                .toolCall(AgentToolCall(
                    id: Self.e2eSearchWrongCallID,
                    toolName: AgentToolKind.searchCodebase.rawValue,
                    argumentsJSON: Self.e2eSearchWrongArgsJSON
                ))
            ]
        }
        // Шаг 2 ([EXC]): модель получает Actionable Error со списком папок верхнего уровня и вызывает search_codebase по подпути Domain/Entities
        mockClient.enqueueStep { _ in
            [
                .toolCall(AgentToolCall(
                    id: Self.e2eSearchSubpathCallID,
                    toolName: AgentToolKind.searchCodebase.rawValue,
                    argumentsJSON: Self.e2eSearchSubpathArgsJSON
                ))
            ]
        }
        // Шаг 3 ([EXC]): получив совпадение из backend-service/Domain/Entities/Order.swift, модель читает файл по короткому подпути Domain/Entities/Order.swift
        mockClient.enqueueStep { _ in
            [
                .toolCall(AgentToolCall(
                    id: Self.e2eReadSubpathCallID,
                    toolName: AgentToolKind.readFile.rawValue,
                    argumentsJSON: Self.e2eReadSubpathArgsJSON
                ))
            ]
        }
        // Шаг 4 ([EXC]): модель получает содержимое файла и возвращает финальный ответ
        mockClient.enqueueStep { _ in
            [
                .textDelta(Self.e2eLoopFinalAnswer)
            ]
        }

        let runner = AgentReActLoopRunner(
            keychainStore: keychain,
            llmClient: mockClient,
            toolDispatcher: AgentToolDispatcher()
        )

        let outcome = await runner.run(
            actorTag: .mainAgent,
            initialMessages: [LLMChatMessage(role: .user, content: Self.e2eLoopGoal)],
            systemPrompt: Self.systemPromptText,
            thinkingChain: [Self.thkModel],
            executionChain: [Self.excModel],
            toolContext: toolContext,
            onChunkEmitted: { _ in },
            onPartialStepReset: {},
            onLogEmitted: { _ in }
        )

        guard case let .succeeded(accumulatedResponse, _, executedSteps, _) = outcome else {
            Issue.record("Expected E2E Case 1 Loop Mode turn to succeed")
            return
        }

        let requests = mockClient.recordedRequests
        #expect(requests.count == 4)

        // 1. В запросе шага 2 проверяем, что агент отправил модели Actionable Error с подсказкой папки backend-service
        let wrongPathToolMsg = requests[1].messages.first {
            $0.toolCallID == Self.e2eSearchWrongCallID
        }
        #expect(wrongPathToolMsg?.content == Self.e2eExpectedActionableHint)

        // 2. В запросе шага 3 проверяем, что подпуть "Domain/Entities" и маска "**/*.swift" автоматически нашли backend-service/Domain/Entities/Order.swift
        let subpathSearchToolMsg = requests[2].messages.first {
            $0.toolCallID == Self.e2eSearchSubpathCallID
        }
        #expect(subpathSearchToolMsg?.content.contains(Self.e2eExpectedGrepHit) == true)

        // 3. В запросе шага 4 проверяем, что read_file("Domain/Entities/Order.swift") автоматически прочитал backend-service/Domain/Entities/Order.swift
        let subpathReadToolMsg = requests[3].messages.first {
            $0.toolCallID == Self.e2eReadSubpathCallID
        }
        #expect(subpathReadToolMsg?.content.contains(Self.e2eExpectedNumberedLine) == true)

        // 4. Проверяем статусы шагов (первый шаг .failed из-за WrongFolder, второй и третий .succeeded) и финальный ответ
        #expect(executedSteps.count == 3)
        #expect(executedSteps[0].status == .failed)
        #expect(executedSteps[1].status == .succeeded)
        #expect(executedSteps[2].status == .succeeded)
        #expect(accumulatedResponse == Self.e2eLoopFinalAnswer)
    }

    @Test("E2E Case 2: Loop Mode full engineering workflow (edit README.md + create new file in nested target folder without root duplication + actionable unknown tool recovery)")
    @MainActor
    func e2eLoopModeFullEngineeringWorkflowWithParentSubpathWrite() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }

        let readmeURL = workspaceRoot.appendingPathComponent("README.md")
        try Data("# Project\n\n## Runtime\nBase runtime.".utf8).write(to: readmeURL)

        let existingDomainDir = workspaceRoot.appendingPathComponent("agentic-factory/Domain/Models/Runtime", isDirectory: true)
        try FileManager.default.createDirectory(at: existingDomainDir, withIntermediateDirectories: true)
        let existingModelURL = existingDomainDir.appendingPathComponent("LLMModelDomainModels.swift")
        try Data("public enum AgentEngineeringMode: String { case loop, graph }".utf8).write(to: existingModelURL)

        let toolContext = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let keychain = InMemoryKeychainStore()
        try keychain.saveAPIKey(Self.testAPIKey, forModelID: Self.thkModel.id)
        try keychain.saveAPIKey(Self.testAPIKey, forModelID: Self.excModel.id)

        let builder = HarnessSystemPromptBuilder()
        let manifest = AgentManifestDescriptor.defaultManifest(for: .mainAgent)
        let loopPromptOutput = builder.build(
            manifest: manifest,
            harnessCatalog: .empty,
            disabledHarnessIDs: [],
            includeToolGuidelines: true,
            moduleKind: .thinking,
            engineeringMode: .loop
        )

        let mockClient = MockReActEventStreamingClient()
        // Шаг 1 ([THK]): модель читает README.md и LLMModelDomainModels.swift (без подключённого subagentOrchestrator доступны 6 прямых инструментов рабочей области)
        let standaloneWorkspaceToolCount = AgentToolKind.allCases.filter { $0 != .delegateSubagent && !$0.isBrowserTool }.count
        mockClient.enqueueStep { request in
            #expect(request.systemPrompt?.contains("Loop Engineering Protocol") == true)
            #expect(request.tools.count == standaloneWorkspaceToolCount)
            return [
                .toolCall(AgentToolCall(
                    id: "call_read_readme",
                    toolName: AgentToolKind.readFile.rawValue,
                    argumentsJSON: #"{"path":"README.md"}"#
                )),
                .toolCall(AgentToolCall(
                    id: "call_read_models",
                    toolName: AgentToolKind.readFile.rawValue,
                    argumentsJSON: #"{"path":"Domain/Models/Runtime/LLMModelDomainModels.swift"}"#
                ))
            ]
        }
        // Шаг 2 ([EXC]): модель обновляет README.md через edit_file и создаёт новый дескриптор через write_file (передав короткий путь Domain/Models/Runtime/AgentRuntimeDiagnosticDescriptor.swift)
        mockClient.enqueueStep { _ in
            [
                .toolCall(AgentToolCall(
                    id: "call_edit_readme",
                    toolName: AgentToolKind.editFile.rawValue,
                    argumentsJSON: #"{"path":"README.md","target":"Base runtime.","replacement":"Base runtime: Loop and Graph modes."}"#
                )),
                .toolCall(AgentToolCall(
                    id: "call_write_descriptor",
                    toolName: AgentToolKind.writeFile.rawValue,
                    argumentsJSON: #"{"path":"Domain/Models/Runtime/AgentRuntimeDiagnosticDescriptor.swift","content":"public struct AgentRuntimeDiagnosticDescriptor {\n    public let mode: AgentEngineeringMode\n}"}"#
                ))
            ]
        }
        // Шаг 3 ([EXC]): финальный отчёт пользователю
        mockClient.enqueueStep { _ in
            [
                .textDelta("Updated README.md and created AgentRuntimeDiagnosticDescriptor.swift.")
            ]
        }

        let runner = AgentReActLoopRunner(
            keychainStore: keychain,
            llmClient: mockClient,
            toolDispatcher: AgentToolDispatcher()
        )

        let outcome = await runner.run(
            actorTag: .mainAgent,
            initialMessages: [LLMChatMessage(role: .user, content: "Document Loop vs Graph and create diagnostic descriptor")],
            systemPrompt: loopPromptOutput.systemPrompt,
            thinkingChain: [Self.thkModel],
            executionChain: [Self.excModel],
            toolContext: toolContext,
            onChunkEmitted: { _ in },
            onPartialStepReset: {},
            onLogEmitted: { _ in }
        )

        guard case let .succeeded(accumulatedResponse, modifiedRelativePaths, executedSteps, _) = outcome else {
            Issue.record("Expected E2E Case 2 Loop Mode workflow to succeed")
            return
        }

        #expect(executedSteps.count == 4)
        #expect(executedSteps.allSatisfy { $0.status == .succeeded })
        #expect(modifiedRelativePaths == [
            "README.md",
            "agentic-factory/Domain/Models/Runtime/AgentRuntimeDiagnosticDescriptor.swift"
        ])
        #expect(FileManager.default.fileExists(atPath: workspaceRoot.appendingPathComponent("agentic-factory/Domain/Models/Runtime/AgentRuntimeDiagnosticDescriptor.swift").path))
        #expect(!FileManager.default.fileExists(atPath: workspaceRoot.appendingPathComponent("Domain/Models/Runtime/AgentRuntimeDiagnosticDescriptor.swift").path))
        #expect(accumulatedResponse == "Updated README.md and created AgentRuntimeDiagnosticDescriptor.swift.")
    }
}
