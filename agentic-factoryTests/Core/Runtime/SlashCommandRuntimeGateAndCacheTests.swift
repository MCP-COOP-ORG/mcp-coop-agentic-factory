//
//  SlashCommandRuntimeGateAndCacheTests.swift
//  agentic-factoryTests
//  Core/Runtime
//  Модульные тесты Swift Testing для подсистемы Slash-команд: SlashCommandInputParser, инвариант 100% Server Prefix KV-Cache (AC-4, AC-7),
//  SlashCommandExecutionGate, интеграция в ReAct-цикл и SlashCommandOutputExtractor (AC-2..AC-9 / Zero Magic Tokens)
//

import Foundation
import Synchronization
import Testing
@testable import MCP_Coop_Agentic_Factory

// MARK: - Тестовый мок часов для проверки TTL префиксного кэша

private final class TestCacheClock: Sendable {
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

// MARK: - Мок потокового клиента для многошагового ReAct-цикла

private final class MockReActSlashStreamingClient: LLMStreamingClientProtocol, Sendable {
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

// MARK: - Тестовый набор SlashCommandRuntimeGateAndCacheTests

@Suite("Slash Command Input Parser, KV-Cache Invariant, Gate & Extractor Tests (AC-2..AC-9)", .serialized)
struct SlashCommandRuntimeGateAndCacheTests {
    private static let tempDirPrefix = "mcpcoop-slash-gate-tests-"
    private static let testAPIKey = "sk-test-slash-key"
    private static let sampleSystemPrompt = "You are an autonomous engineering agent."
    private static let customMCPReadOnlyToolName = "mcp_docs_search"
    private static let customMCPMutatingToolName = "mcp_deploy_service"

    private static let thkModel = LLMModelDescriptor(
        title: "Claude 4.6 Thinking [THK]",
        provider: "Anthropic",
        modelIdentifier: "claude-thinking-4-6",
        recommendedTag: .thinking,
        isDefault: true
    )
    private static let excModel = LLMModelDescriptor(
        title: "Claude 4.5 Execution [EXC]",
        provider: "Anthropic",
        modelIdentifier: "claude-exec-4-5",
        recommendedTag: .execution,
        isDefault: false
    )

    // MARK: - 1. Парсинг явных встроенных команд ядра (AC-2, AC-4, AC-5)

    @Test("AC-2, AC-4: SlashCommandInputParser parses built-in slash commands preserving clean visible prompt and rendering directives")
    func explicitBuiltInSlashCommandsParsing() {
        let harnessProvider = DefaultSystemHarnessProvider.shared
        let catalog = harnessProvider.builtInSlashCommands

        // 1. Команда /plan
        let planParsed = SlashCommandInputParser.parse(
            prompt: "/plan design authentication service",
            catalog: catalog,
            harnessProvider: harnessProvider,
            activeStickyMode: nil
        )
        #expect(planParsed.explicitDescriptor?.slug == BuiltInSlashCommandKind.plan.rawValue)
        #expect(planParsed.visibleUserPrompt == "/plan design authentication service")
        #expect(planParsed.outboundUserMessageBody == "design authentication service")
        #expect(planParsed.blocksMutatingToolsInTurn == true)
        #expect(planParsed.effectiveIterationMultiplier == SlashCommandTokens.defaultStandardIterationMultiplier)
        #expect(planParsed.renderedDirectiveXML != nil)
        #expect(planParsed.renderedDirectiveXML?.contains("<\(SlashCommandTokens.directiveTagName)") == true)
        #expect(planParsed.renderedDirectiveXML?.contains("name=\"plan\"") == true)
        #expect(planParsed.renderedDirectiveXML?.contains("read_only=\"true\"") == true)

        // 2. Команда /grill-me
        let grillParsed = SlashCommandInputParser.parse(
            prompt: "/grill-me select architecture patterns",
            catalog: catalog,
            harnessProvider: harnessProvider,
            activeStickyMode: nil
        )
        #expect(grillParsed.explicitDescriptor?.slug == BuiltInSlashCommandKind.grillMe.rawValue)
        #expect(grillParsed.visibleUserPrompt == "/grill-me select architecture patterns")
        #expect(grillParsed.outboundUserMessageBody == "select architecture patterns")
        #expect(grillParsed.blocksMutatingToolsInTurn == true)
        #expect(grillParsed.renderedDirectiveXML?.contains("name=\"grill-me\"") == true)

        // 3. Команда /goal (множитель итераций x3)
        let goalParsed = SlashCommandInputParser.parse(
            prompt: "/goal implement full test suite",
            catalog: catalog,
            harnessProvider: harnessProvider,
            activeStickyMode: nil
        )
        #expect(goalParsed.explicitDescriptor?.slug == BuiltInSlashCommandKind.goal.rawValue)
        #expect(goalParsed.visibleUserPrompt == "/goal implement full test suite")
        #expect(goalParsed.outboundUserMessageBody == "implement full test suite")
        #expect(goalParsed.blocksMutatingToolsInTurn == false)
        #expect(goalParsed.effectiveIterationMultiplier == SlashCommandTokens.defaultGoalIterationMultiplier)
        #expect(goalParsed.renderedDirectiveXML?.contains("name=\"goal\"") == true)
        #expect(goalParsed.renderedDirectiveXML?.contains("read_only=\"false\"") == true)

        // 4. Команда /compact (kernel action, директива nil)
        let compactParsed = SlashCommandInputParser.parse(
            prompt: "/compact focus on auth",
            catalog: catalog,
            harnessProvider: harnessProvider,
            activeStickyMode: nil
        )
        #expect(compactParsed.explicitDescriptor?.slug == BuiltInSlashCommandKind.compact.rawValue)
        #expect(compactParsed.explicitDescriptor?.executionStyle == .kernelAction)
        #expect(compactParsed.visibleUserPrompt == "/compact focus on auth")
        #expect(compactParsed.rawArguments == "focus on auth")
        #expect(compactParsed.renderedDirectiveXML == nil)

        // 5. Команда /learn без дополнительных аргументов
        let learnParsed = SlashCommandInputParser.parse(
            prompt: "/learn",
            catalog: catalog,
            harnessProvider: harnessProvider,
            activeStickyMode: nil
        )
        #expect(learnParsed.explicitDescriptor?.slug == BuiltInSlashCommandKind.learn.rawValue)
        #expect(learnParsed.visibleUserPrompt == "/learn")
        #expect(learnParsed.blocksMutatingToolsInTurn == false)
        #expect(learnParsed.renderedDirectiveXML?.contains("name=\"learn\"") == true)

        // 6. Команда /plan в середине предложения и /grill-me в конце после текста пользователя
        let midPromptPlan = SlashCommandInputParser.parse(
            prompt: "Да, отлично, теперь нужен /plan на русском по фазам",
            catalog: catalog,
            harnessProvider: harnessProvider,
            activeStickyMode: nil
        )
        #expect(midPromptPlan.explicitDescriptor?.slug == BuiltInSlashCommandKind.plan.rawValue)
        #expect(midPromptPlan.outboundUserMessageBody == "Да, отлично, теперь нужен на русском по фазам")
        #expect(midPromptPlan.blocksMutatingToolsInTurn == true)
        #expect(midPromptPlan.renderedDirectiveXML?.contains("name=\"plan\"") == true)

        let trailingGrill = SlashCommandInputParser.parse(
            prompt: "волтлудвтй проверь архитектуру /grill-me",
            catalog: catalog,
            harnessProvider: harnessProvider,
            activeStickyMode: nil
        )
        #expect(trailingGrill.explicitDescriptor?.slug == BuiltInSlashCommandKind.grillMe.rawValue)
        #expect(trailingGrill.outboundUserMessageBody == "волтлудвтй проверь архитектуру")
        #expect(trailingGrill.blocksMutatingToolsInTurn == true)

        // 7. Упоминание `/plan` в обратных кавычках кода и в файловом пути не триггерит директиву
        let backtickMention = SlashCommandInputParser.parse(
            prompt: "Объясни как работает `/plan` внутри системы",
            catalog: catalog,
            harnessProvider: harnessProvider,
            activeStickyMode: nil
        )
        #expect(backtickMention.explicitDescriptor == nil)
        #expect(backtickMention.renderedDirectiveXML == nil)

        let filePathMention = SlashCommandInputParser.parse(
            prompt: "Посмотри файл Core/plan/Service.swift",
            catalog: catalog,
            harnessProvider: harnessProvider,
            activeStickyMode: nil
        )
        #expect(filePathMention.explicitDescriptor == nil)
        #expect(filePathMention.renderedDirectiveXML == nil)
    }

    // MARK: - 2. Парсинг пользовательских пакетов SKILL.md и интерполяция $ARGUMENTS (AC-2, AC-4)

    @Test("AC-2: SlashCommandInputParser strips YAML frontmatter and interpolates $ARGUMENTS for custom AAIF SKILL.md")
    func customSkillParsingAndArgumentInterpolation() throws {
        let tempDir = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let skillFile = tempDir.appendingPathComponent("SKILL.md")
        let rawSkillContent = """
        ---
        name: Swift Specialist
        description: Swift strict concurrency guidelines
        user-invocable: true
        argument-hint: "[target-path]"
        ---
        # Swift Concurrency Skill
        Target module: $ARGUMENTS
        Please inspect $ARGUMENTS and ensure @Sendable compliance.
        """
        try rawSkillContent.write(to: skillFile, atomically: true, encoding: .utf8)

        let stripped = SlashCommandInputParser.stripYAMLFrontmatter(from: rawSkillContent)
        #expect(!stripped.contains("---"))
        #expect(stripped.contains("# Swift Concurrency Skill"))

        let customDescriptor = SlashCommandDescriptor(
            id: "skill:slash:swift-specialist",
            slug: "swift-specialist",
            title: "Swift Specialist",
            source: .skill(
                skillEntityID: "skill-swift",
                scope: .local,
                canonicalFilePath: skillFile.path
            ),
            symbolName: "swift",
            summary: "Swift concurrency helper",
            argumentHint: "[target-path]",
            executionStyle: .workflowDirective,
            lifecycleMode: .oneShot,
            blocksMutatingTools: false
        )

        let harnessProvider = DefaultSystemHarnessProvider.shared
        let parsed = SlashCommandInputParser.parse(
            prompt: "/swift-specialist Sources/Core/Network",
            catalog: [customDescriptor],
            harnessProvider: harnessProvider,
            activeStickyMode: nil
        )

        #expect(parsed.explicitDescriptor?.slug == "swift-specialist")
        #expect(parsed.visibleUserPrompt == "/swift-specialist Sources/Core/Network")
        #expect(parsed.outboundUserMessageBody == "Sources/Core/Network")
        #expect(parsed.renderedDirectiveXML != nil)
        #expect(parsed.renderedDirectiveXML?.contains("source=\"skill\"") == true)
        #expect(parsed.renderedDirectiveXML?.contains("Target module: Sources/Core/Network") == true)
        #expect(parsed.renderedDirectiveXML?.contains("inspect Sources/Core/Network and ensure") == true)
        #expect(parsed.renderedDirectiveXML?.contains(SlashCommandTokens.argumentsPlaceholder) == false)
    }

    // MARK: - 3. Переходы состояний Sticky Read-Only режима (AC-3, AC-5)

    @Test("AC-3, AC-5: Sticky Read-Only mode activates on /plan, persists on follow-up, and is reset by /goal")
    func stickyModeTransitionsAcrossTurns() {
        let harnessProvider = DefaultSystemHarnessProvider.shared
        let catalog = harnessProvider.builtInSlashCommands
        let turn1ID = UUID()

        // 1. Первый ход: активация /plan
        let parsed1 = SlashCommandInputParser.parse(
            prompt: "/plan refactor caching layer",
            catalog: catalog,
            harnessProvider: harnessProvider,
            activeStickyMode: nil
        )
        let mode1 = SlashCommandInputParser.nextStickyModeAfterTurn(
            currentStickyMode: nil,
            parsedInvocation: parsed1,
            turnMessageID: turn1ID
        )
        #expect(mode1 != nil)
        #expect(mode1?.commandKind == .plan)
        #expect(mode1?.blocksMutatingTools == true)
        #expect(mode1?.activatedAtTurnMessageID == turn1ID)

        // 2. Второй ход: обычный follow-up пользователя без ведущего слэша при активном режиме
        let parsed2 = SlashCommandInputParser.parse(
            prompt: "Please consider SQLite memory storage instead",
            catalog: catalog,
            harnessProvider: harnessProvider,
            activeStickyMode: mode1
        )
        #expect(parsed2.explicitDescriptor == nil)
        #expect(parsed2.blocksMutatingToolsInTurn == true)
        #expect(parsed2.visibleUserPrompt == "Please consider SQLite memory storage instead")
        #expect(parsed2.renderedDirectiveXML?.contains("name=\"plan\" source=\"system\" lifecycle=\"sticky_read_only\" read_only=\"true\"") == true)

        let mode2 = SlashCommandInputParser.nextStickyModeAfterTurn(
            currentStickyMode: mode1,
            parsedInvocation: parsed2,
            turnMessageID: UUID()
        )
        #expect(mode2 == mode1)

        // 3. Третий ход: вызов /goal сбрасывает Sticky Read-Only
        let parsed3 = SlashCommandInputParser.parse(
            prompt: "/goal implement migration",
            catalog: catalog,
            harnessProvider: harnessProvider,
            activeStickyMode: mode2
        )
        #expect(parsed3.explicitDescriptor?.slug == BuiltInSlashCommandKind.goal.rawValue)
        #expect(parsed3.blocksMutatingToolsInTurn == false)

        let mode3 = SlashCommandInputParser.nextStickyModeAfterTurn(
            currentStickyMode: mode2,
            parsedInvocation: parsed3,
            turnMessageID: UUID()
        )
        #expect(mode3 == nil)
    }

    // MARK: - 4. Инвариант 100% сохранности Server Prefix KV-Cache (AC-4, AC-7)

    @Test("AC-4, AC-7: Sequential turns preserve pinnedSystemPrompt and toolsSignature yielding 0 prefix cache busts")
    func serverPrefixKVCachePreservationAcrossTurns() {
        let clock = TestCacheClock()
        let coordinator = BranchPromptCacheCoordinator(nowProvider: { clock.now })
        let sessionID = UUID()
        let actorTag = AgentActorTag.mainAgent
        let tools = [
            AgentToolDefinition(name: AgentToolKind.readFile.rawValue, description: "Read", properties: []),
            AgentToolDefinition(name: AgentToolKind.writeFile.rawValue, description: "Write", properties: []),
            AgentToolDefinition(name: AgentToolKind.searchCodebase.rawValue, description: "Search", properties: [])
        ]
        let emptyGraph = ContextGraphSnapshot.empty

        // Ход 1 (/plan): холодная фиксация шапки
        let prep1 = coordinator.prepareStepPrefix(
            sessionID: sessionID,
            actorTag: actorTag,
            moduleKind: .thinking,
            candidateSystemPrompt: Self.sampleSystemPrompt,
            tools: tools,
            contextGraph: emptyGraph
        )
        #expect(prep1.cacheBustReason == .coldStart)
        #expect(prep1.effectiveSystemPrompt == Self.sampleSystemPrompt)

        // Завершаем первый шаг
        coordinator.recordStepCompleted(
            sessionID: sessionID,
            actorTag: actorTag,
            moduleKind: .thinking
        )

        // Сдвигаем часы на 45 секунд (в пределах 300s TTL)
        clock.advance(by: 45)

        // Ход 2 (follow-up ответ): системный промпт и схемы tools идентичны на 100%
        let prep2 = coordinator.prepareStepPrefix(
            sessionID: sessionID,
            actorTag: actorTag,
            moduleKind: .thinking,
            candidateSystemPrompt: Self.sampleSystemPrompt,
            tools: tools,
            contextGraph: emptyGraph
        )
        #expect(prep2.isSystemPromptPinned == true)
        #expect(prep2.cacheBustReason == .none)
        #expect(prep2.windowState == .hot)
        #expect(prep2.prefixHash == prep1.prefixHash)

        // Директива инжектируется в хвост последнего сообщения через appendingContextDeltaIfNeeded
        let originalMessages = [
            LLMChatMessage(role: .user, content: "Review database schemas"),
            LLMChatMessage(role: .agent, content: "Here is the schema analysis")
        ]
        let augmentedMessages = BranchPromptCacheCoordinator.appendingContextDeltaIfNeeded(
            nil,
            slashCommandDirectiveBlock: "<slash_command_directive name=\"plan\">Follow-up</slash_command_directive>",
            to: originalMessages
        )
        #expect(augmentedMessages.count == 2)
        #expect(augmentedMessages[1].content.contains("<slash_command_directive"))

        // Ход 3 (Proceed): переход к реализации
        clock.advance(by: 30)
        let prep3 = coordinator.prepareStepPrefix(
            sessionID: sessionID,
            actorTag: actorTag,
            moduleKind: .thinking,
            candidateSystemPrompt: Self.sampleSystemPrompt,
            tools: tools,
            contextGraph: emptyGraph
        )
        #expect(prep3.isSystemPromptPinned == true)
        #expect(prep3.cacheBustReason == .none)
        #expect(prep3.prefixHash == prep1.prefixHash)
    }

    // MARK: - 5. Рантайм-гейт изоляции инструментов SlashCommandExecutionGate (AC-4, AC-5, AC-8)

    @Test("AC-4, AC-5: SlashCommandExecutionGate blocks mutating tools and allows read-only tools without schema change")
    func executionGateToolInterceptionAndIterationScaling() {
        let readCall = AgentToolCall(id: "call_read", toolName: AgentToolKind.readFile.rawValue, argumentsJSON: "{}")
        let searchCall = AgentToolCall(id: "call_search", toolName: AgentToolKind.searchCodebase.rawValue, argumentsJSON: "{}")
        let queryContextCall = AgentToolCall(id: "call_qc", toolName: AgentToolKind.queryContext.rawValue, argumentsJSON: "{}")
        let consultCall = AgentToolCall(id: "call_consult", toolName: AgentCognitiveToolKind.consultDecision.rawValue, argumentsJSON: "{}")
        let writeCall = AgentToolCall(id: "call_write", toolName: AgentToolKind.writeFile.rawValue, argumentsJSON: "{}")
        let editCall = AgentToolCall(id: "call_edit", toolName: AgentToolKind.editFile.rawValue, argumentsJSON: "{}")
        let runCommandCall = AgentToolCall(id: "call_cmd", toolName: AgentToolKind.runCommand.rawValue, argumentsJSON: "{}")
        let delegateCall = AgentToolCall(id: "call_delegate", toolName: AgentCognitiveToolKind.delegateExecution.rawValue, argumentsJSON: "{}")
        let mcpSafeCall = AgentToolCall(id: "call_mcp_safe", toolName: Self.customMCPReadOnlyToolName, argumentsJSON: "{}")
        let mcpMutatingCall = AgentToolCall(id: "call_mcp_mut", toolName: Self.customMCPMutatingToolName, argumentsJSON: "{}")

        let allowedMCPs: Set<String> = [Self.customMCPReadOnlyToolName]

        // 1. При blocksMutatingTools == false все инструменты разрешены
        #expect(SlashCommandExecutionGate.interceptToolCallIfNeeded(writeCall, blocksMutatingTools: false) == nil)
        #expect(SlashCommandExecutionGate.interceptToolCallIfNeeded(runCommandCall, blocksMutatingTools: false) == nil)

        // 2. При blocksMutatingTools == true безопасные инструменты разрешены
        #expect(SlashCommandExecutionGate.interceptToolCallIfNeeded(readCall, blocksMutatingTools: true, allowedReadOnlyMCPToolNames: allowedMCPs) == nil)
        #expect(SlashCommandExecutionGate.interceptToolCallIfNeeded(searchCall, blocksMutatingTools: true, allowedReadOnlyMCPToolNames: allowedMCPs) == nil)
        #expect(SlashCommandExecutionGate.interceptToolCallIfNeeded(queryContextCall, blocksMutatingTools: true, allowedReadOnlyMCPToolNames: allowedMCPs) == nil)
        #expect(SlashCommandExecutionGate.interceptToolCallIfNeeded(consultCall, blocksMutatingTools: true, allowedReadOnlyMCPToolNames: allowedMCPs) == nil)
        #expect(SlashCommandExecutionGate.interceptToolCallIfNeeded(mcpSafeCall, blocksMutatingTools: true, allowedReadOnlyMCPToolNames: allowedMCPs) == nil)

        // 3. При blocksMutatingTools == true мутирующие инструменты блокируются с ошибкой
        let writeBlocked = SlashCommandExecutionGate.interceptToolCallIfNeeded(writeCall, blocksMutatingTools: true, allowedReadOnlyMCPToolNames: allowedMCPs)
        #expect(writeBlocked?.isError == true)
        #expect(writeBlocked?.content.contains("write_file") == true)
        #expect(writeBlocked?.content.contains("blocked by active Sticky Read-Only Mode") == true)

        let editBlocked = SlashCommandExecutionGate.interceptToolCallIfNeeded(editCall, blocksMutatingTools: true, allowedReadOnlyMCPToolNames: allowedMCPs)
        #expect(editBlocked?.isError == true)

        let runCmdBlocked = SlashCommandExecutionGate.interceptToolCallIfNeeded(runCommandCall, blocksMutatingTools: true, allowedReadOnlyMCPToolNames: allowedMCPs)
        #expect(runCmdBlocked?.isError == true)

        let delegateBlocked = SlashCommandExecutionGate.interceptToolCallIfNeeded(delegateCall, blocksMutatingTools: true, allowedReadOnlyMCPToolNames: allowedMCPs)
        #expect(delegateBlocked?.isError == true)

        let mcpMutBlocked = SlashCommandExecutionGate.interceptToolCallIfNeeded(mcpMutatingCall, blocksMutatingTools: true, allowedReadOnlyMCPToolNames: allowedMCPs)
        #expect(mcpMutBlocked?.isError == true)

        // 4. Масштабирование бюджета итераций (/goal — AC-8) с верхним предохранителем cap = 60
        #expect(SlashCommandExecutionGate.scaledLimit(20, multiplier: 1) == 20)
        #expect(SlashCommandExecutionGate.scaledLimit(20, multiplier: 3) == 60)
        #expect(SlashCommandExecutionGate.scaledLimit(30, multiplier: 3) == 60)
        #expect(SlashCommandExecutionGate.scaledLimit(100, multiplier: 3) == 60)
    }

    // MARK: - 6. Интеграция гейта в AgentReActLoopRunner (AC-5)

    @Test("AC-5: AgentReActLoopRunner intercepts mutating tools in Read-Only mode and publishes read-only-gate step")
    func reActLoopRunnerEnforcesStickyReadOnlyGate() async throws {
        let workspaceRoot = try SandboxTestSupport.makeTemporaryDirectory(prefix: Self.tempDirPrefix)
        defer { try? FileManager.default.removeItem(at: workspaceRoot) }

        let context = SandboxTestSupport.makeProjectToolContext(rootURL: workspaceRoot)
        let mockClient = MockReActSlashStreamingClient()
        let keychain = InMemoryKeychainStore()
        try keychain.saveAPIKey(Self.testAPIKey, forModelID: Self.thkModel.id)
        try keychain.saveAPIKey(Self.testAPIKey, forModelID: Self.excModel.id)

        // Шаг 1: модель пытается вызвать write_file в Read-Only режиме
        mockClient.enqueueStep { _ in
            [
                .toolCall(AgentToolCall(
                    id: "call_illegal_write",
                    toolName: AgentToolKind.writeFile.rawValue,
                    argumentsJSON: "{\"path\":\"Unauthorized.swift\",\"content\":\"let bad = 1\"}"
                ))
            ]
        }
        // Шаг 2: модель видит отказ гейта и возвращает план
        mockClient.enqueueStep { _ in
            [
                .textDelta("Understood that write is blocked. Here is my proposed architecture plan.")
            ]
        }

        let runner = AgentReActLoopRunner(
            keychainStore: keychain,
            llmClient: mockClient,
            toolDispatcher: AgentToolDispatcher()
        )

        let outcome = await runner.run(
            actorTag: .mainAgent,
            initialMessages: [LLMChatMessage(role: .user, content: "Create Unauthorized.swift")],
            systemPrompt: Self.sampleSystemPrompt,
            thinkingChain: [Self.thkModel],
            executionChain: [Self.excModel],
            toolContext: context,
            blocksMutatingTools: true,
            onChunkEmitted: { _ in },
            onPartialStepReset: {},
            onLogEmitted: { _ in }
        )

        guard case let .succeeded(accumulatedResponse, modifiedPaths, executedSteps, _) = outcome else {
            Issue.record("Expected ReAct loop to succeed with gate interception")
            return
        }

        // Проверяем: файл на диске НЕ создан
        let forbiddenFilePath = workspaceRoot.appendingPathComponent("Unauthorized.swift").path
        #expect(!FileManager.default.fileExists(atPath: forbiddenFilePath))
        #expect(modifiedPaths.isEmpty)

        // Проверяем: в шагах зафиксирован шаг processStepReadOnlyGate
        let hasGateStep = executedSteps.contains(where: {
            if case let .custom(identifier) = $0.kind {
                return identifier == SlashCommandTokens.processStepReadOnlyGate
            }
            return false
        })
        #expect(hasGateStep)
        #expect(accumulatedResponse.contains("Here is my proposed architecture plan"))
    }

    // MARK: - 7. Экстрактор структурированных ответов SlashCommandOutputExtractor (AC-6, AC-7, AC-9)

    @Test("AC-6: SlashCommandOutputExtractor extracts <grill_me_question>, strips XML and sets first option as recommended")
    func outputExtractorGrillQuestionProcessing() {
        let rawResponse = """
        I have analyzed your architecture request.
        <grill_me_question>
        ```json
        {
          "question": "Which database engine should we adopt?",
          "options": [
            { "id": "opt_sqlite", "title": "SQLite", "description": "Local zero-dependency embedded database" },
            { "id": "opt_realm", "title": "Realm", "description": "Mobile object database" }
          ]
        }
        ```
        </grill_me_question>
        Let me know what you think.
        """

        let extracted = SlashCommandOutputExtractor.extract(
            from: rawResponse,
            activeStickyMode: SessionStickySlashMode(commandKind: .grillMe),
            explicitSlashKind: .grillMe
        )

        #expect(extracted.grillQuestion != nil)
        #expect(extracted.grillQuestion?.question == "Which database engine should we adopt?")
        #expect(extracted.grillQuestion?.options.count == 2)
        // Первый вариант должен быть автоматически помечен как recommended
        #expect(extracted.grillQuestion?.options.first?.isRecommended == true)
        #expect(extracted.grillQuestion?.options.last?.isRecommended == false)

        // XML-блок и markdown-ограждения вырезаны из чистого текста
        #expect(!extracted.cleanedMarkdownText.contains("<grill_me_question>"))
        #expect(!extracted.cleanedMarkdownText.contains("```json"))
        #expect(extracted.cleanedMarkdownText.contains("I have analyzed your architecture request."))
        #expect(extracted.cleanedMarkdownText.contains("Let me know what you think."))
    }

    @Test("AC-9: SlashCommandOutputExtractor extracts <harness_learn_proposal> for zero-trust persistence")
    func outputExtractorLearnProposalProcessing() {
        let rawResponse = """
        Identified recurring convention:
        <harness_learn_proposal>
        {
          "kind": "rule",
          "suggestedSlug": "swift-concurrency-rules",
          "title": "Swift Concurrency Safety",
          "summary": "Mandate @Sendable and actor isolation across domain contracts",
          "recommendedScope": "local",
          "markdownContent": "# Concurrency Safety\\nAll models must be Sendable."
        }
        </harness_learn_proposal>
        Summary finished.
        """

        let extracted = SlashCommandOutputExtractor.extract(
            from: rawResponse,
            explicitSlashKind: .learn
        )

        #expect(extracted.learnProposal != nil)
        #expect(extracted.learnProposal?.kind == .rule)
        #expect(extracted.learnProposal?.suggestedSlug == "swift-concurrency-rules")
        #expect(extracted.learnProposal?.title == "Swift Concurrency Safety")
        #expect(extracted.learnProposal?.recommendedScope == .local)
        #expect(!extracted.cleanedMarkdownText.contains("<harness_learn_proposal>"))
        #expect(extracted.cleanedMarkdownText.contains("Identified recurring convention:"))
    }

    @Test("AC-7: SlashCommandOutputExtractor handles invalid JSON gracefully and detects actionable plan")
    func outputExtractorRobustnessAndActionablePlanDetection() {
        // Невалидный JSON не приводит к крашу
        let brokenJSONResponse = """
        <grill_me_question>
        { "question": broken unclosed json...
        </grill_me_question>
        Safe text
        """
        let extractedBroken = SlashCommandOutputExtractor.extract(from: brokenJSONResponse)
        #expect(extractedBroken.grillQuestion == nil)
        #expect(extractedBroken.cleanedMarkdownText.contains("Safe text"))

        // Детектирование actionable plan при наличии артефакта плана
        let planResponse = "# Architecture Plan\n1. Define contracts\n2. Implement services"
        let extractedWithPlan = SlashCommandOutputExtractor.extract(
            from: planResponse,
            activeStickyMode: SessionStickySlashMode(commandKind: .plan),
            explicitSlashKind: .plan,
            isPlanArtifactPresent: true
        )
        #expect(extractedWithPlan.hasActionablePlan == true)

        let extractedWithoutPlan = SlashCommandOutputExtractor.extract(
            from: "Brief response without plan artifact",
            activeStickyMode: SessionStickySlashMode(commandKind: .plan),
            explicitSlashKind: .plan,
            isPlanArtifactPresent: false
        )
        #expect(extractedWithoutPlan.hasActionablePlan == false)
    }
}
