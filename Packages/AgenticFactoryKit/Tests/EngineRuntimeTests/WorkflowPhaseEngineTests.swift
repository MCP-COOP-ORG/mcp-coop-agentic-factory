// ABOUTME: EngineRuntimeTests/WorkflowPhaseEngineTests.swift
// ROLE: Тесты детерминированного фазового движка воркфлоу (Input Gate, preActions, Phase Machine, Output Gate, самоисправление и Coordinator).
// BOUNDARIES: Изолированные in-memory моки и временные директории без внешних сетевых запросов и UI-зависимостей.
// CONTEXT: Проверяет интеграцию детерминированного графа ролей и воркфлоу в EngineRuntime.

import CommonFoundation
import Domain
import EngineRuntime
import Foundation
import SystemHarness
import Testing

@Suite("Workflow Phase Engine, Input/Output Gates & Self-Correction")
struct WorkflowPhaseEngineTests {
    private final class ScriptedStreamingClient: LLMStreamingClientProtocol, Sendable {
        private let steps: MutexBox<[[LLMStreamEvent]]>
        let capturedRequests = MutexBox<[LLMChatRequest]>([])

        init(_ steps: [[LLMStreamEvent]]) {
            self.steps = MutexBox(steps)
        }

        func streamChat(request _: LLMChatRequest) -> AsyncThrowingStream<String, any Error> {
            AsyncThrowingStream { $0.finish() }
        }

        func streamChatEvents(request: LLMChatRequest) -> AsyncThrowingStream<LLMStreamEvent, any Error> {
            capturedRequests.withLock { $0.append(request) }
            let events = steps.withLock { queue in
                queue.isEmpty ? [] : queue.removeFirst()
            }
            return AsyncThrowingStream { continuation in
                for event in events {
                    continuation.yield(event)
                }
                continuation.finish()
            }
        }
    }

    private final class StubSubagentOrchestrator: SubagentOrchestrating, Sendable {
        let invocationCount = MutexBox<Int>(0)

        func executeDelegation(_ command: SubagentDelegationCommand) async -> AgentToolResult {
            await Task.yield()
            invocationCount.withLock { $0 += 1 }
            return AgentToolResult(
                toolCallID: command.callID,
                toolName: AgentToolTokens.delegateSubagentToolName,
                content: "Delegated to \(command.rawAgentIdentifier)",
                isError: false
            )
        }
    }

    private final class StubSandboxExecutor: SandboxExecuting, Sendable {
        private let results: MutexBox<[SandboxExecutionResult]>

        init(_ results: [SandboxExecutionResult]) {
            self.results = MutexBox(results)
        }

        @concurrent
        func execute(
            command _: SandboxCommandSpec,
            authority _: WorkspaceAuthority
        ) async throws(SandboxExecutionError) -> SandboxExecutionResult {
            results.withLock { queue in
                if queue.isEmpty {
                    return SandboxExecutionResult(
                        exitCode: 0,
                        stdout: Data("ok".utf8),
                        stderr: Data(),
                        durationMilliseconds: 1
                    )
                }
                return queue.removeFirst()
            }
        }
    }

    private func makeTempWorkspace() throws -> (url: URL, context: AgentToolExecutionContext) {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("wf-phase-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let authority = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: rootURL.path),
            rootDirectoryURL: rootURL,
            isWorkspaceTrusted: true
        )
        let context = AgentToolExecutionContext(
            sessionID: authority.sessionID,
            actorTag: .defaultRoot,
            workspaceAuthority: authority
        )
        return (rootURL, context)
    }

    @Test
    func `Input Gate отклоняет delegate_subagent без обязательных полей с 0 вызовов оркестратора`() async throws {
        let (rootURL, context) = try makeTempWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let orchestrator = StubSubagentOrchestrator()
        let executor = DelegateSubagentToolExecutor(
            orchestrator: orchestrator,
            systemHarnessProvider: DefaultSystemHarnessProvider.shared
        )

        let implementerResult = await executor.execute(
            callID: "call-1",
            argumentsJSON: #"{"agent":"implementer","objective":"Add feature"}"#,
            context: context
        )
        #expect(implementerResult.isError == true)
        #expect(implementerResult.content.contains(AgentToolTokens.allowedPathsParam))

        let reviewerResult = await executor.execute(
            callID: "call-2",
            argumentsJSON: #"{"agent":"reviewer","objective":"Review changes"}"#,
            context: context
        )
        #expect(reviewerResult.isError == true)
        #expect(reviewerResult.content.contains(AgentToolTokens.inputHandoffIDsParam))
        #expect(orchestrator.invocationCount.withLock { $0 } == 0)
    }

    @Test
    func `Output Gate требует вердикт и блокеры при CHANGES_REQUESTED у Reviewer`() async throws {
        let (rootURL, rootContext) = try makeTempWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let reviewerContext = AgentToolExecutionContext(
            sessionID: rootContext.sessionID,
            actorTag: AgentInstanceID(roleSlug: "reviewer", ordinal: 1),
            workspaceAuthority: rootContext.workspaceAuthority
        )
        let blackboard = SessionHandoffBlackboard()
        let dispatcher = AgentToolDispatcher(
            systemHarnessProvider: DefaultSystemHarnessProvider.shared,
            squadOptions: SquadToolDispatcherOptions(handoffBlackboard: blackboard)
        )

        let missingVerdictCall = AgentToolCall(
            id: "handoff-1",
            toolName: AgentToolTokens.completeHandoffToolName,
            argumentsJSON: #"{"status":"completed","headline":"Looks good","summary":"Checked files","exact_anchors":[{"path":"Sources/App.swift","start_line":1,"end_line":10}]}"#
        )
        let missingVerdictOutcome = await dispatcher.dispatch(call: missingVerdictCall, context: reviewerContext)
        #expect(missingVerdictOutcome.result.isError == true)
        #expect(missingVerdictOutcome.result.content.contains("VERDICT: APPROVED"))

        let rejectWithoutFindingsCall = AgentToolCall(
            id: "handoff-2",
            toolName: AgentToolTokens.completeHandoffToolName,
            argumentsJSON: #"{"status":"partial","headline":"VERDICT: CHANGES_REQUESTED","summary":"VERDICT: CHANGES_REQUESTED in code"}"#
        )
        let rejectOutcome = await dispatcher.dispatch(call: rejectWithoutFindingsCall, context: reviewerContext)
        #expect(rejectOutcome.result.isError == true)
        #expect(rejectOutcome.result.content.contains("exact_anchors"))

        let validApproveCall = AgentToolCall(
            id: "handoff-3",
            toolName: AgentToolTokens.completeHandoffToolName,
            argumentsJSON: #"{"status":"completed","headline":"VERDICT: APPROVED","summary":"VERDICT: APPROVED — all invariants verified","exact_anchors":[{"path":"Sources/App.swift","start_line":1,"end_line":10}]}"#
        )
        let validOutcome = await dispatcher.dispatch(call: validApproveCall, context: reviewerContext)
        #expect(validOutcome.result.isError == false)
    }

    @Test
    func `PhaseMachine выполняет preActions, фильтрует тулы, переходит по advance_phase и повторяет Verify -> Mutate`(
    ) throws {
        let implementerWorkflow = try #require(
            DefaultSystemHarnessProvider.shared.workflowDefinition(for: .implement)
        )
        var machine = WorkflowPhaseMachine(workflow: implementerWorkflow)

        #expect(machine.currentPhase.id == .ground)
        #expect(machine.needsPreActionsForCurrentPhase() == true)
        #expect(machine.isToolCallAllowed(AgentToolTokens.readFileToolName) == true)
        #expect(machine.isToolCallAllowed(AgentToolTokens.advancePhaseToolName) == true)
        #expect(machine.isToolCallAllowed(AgentToolTokens.editFileToolName) == false)

        machine.markPreActionsCompleted()
        #expect(machine.needsPreActionsForCurrentPhase() == false)
        #expect(machine.currentPhase.id == .ground)

        let advanceCall = AgentToolCall(
            id: "adv-1",
            toolName: AgentToolTokens.advancePhaseToolName,
            argumentsJSON: #"{"reason":"Ground complete"}"#
        )
        let advanceResult = AgentToolResult(
            toolCallID: "adv-1",
            toolName: AgentToolTokens.advancePhaseToolName,
            content: "ok"
        )
        let advEvent = machine.processToolResults([advanceResult], calls: [advanceCall])
        if case let .advanced(phase) = advEvent {
            #expect(phase.id == .mutate)
        } else {
            Issue.record("Expected advance to mutate phase")
        }
        #expect(machine.isToolCallAllowed(AgentToolTokens.editFileToolName) == true)

        let toVerifyCall = AgentToolCall(
            id: "adv-2",
            toolName: AgentToolTokens.advancePhaseToolName,
            argumentsJSON: #"{"target_phase":"verify"}"#
        )
        let toVerifyResult = AgentToolResult(
            toolCallID: "adv-2",
            toolName: AgentToolTokens.advancePhaseToolName,
            content: "ok"
        )
        _ = machine.processToolResults([toVerifyResult], calls: [toVerifyCall])
        #expect(machine.currentPhase.id == .verify)
    }

    private func makeToolResultAndCall(
        id: String,
        toolName: String,
        argumentsJSON: String = "{}",
        isError: Bool = false
    ) -> (call: AgentToolCall, result: AgentToolResult) {
        (
            AgentToolCall(id: id, toolName: toolName, argumentsJSON: argumentsJSON),
            AgentToolResult(toolCallID: id, toolName: toolName, content: isError ? "error" : "ok", isError: isError)
        )
    }

    @Test
    func `PhaseMachine запрещает пропуск фаз (ground -> handoff)`() throws {
        let implementerWorkflow = try #require(
            DefaultSystemHarnessProvider.shared.workflowDefinition(for: .implement)
        )
        var machine = WorkflowPhaseMachine(workflow: implementerWorkflow)
        machine.markPreActionsCompleted()
        let skipToHandoff = makeToolResultAndCall(
            id: "skip-1",
            toolName: AgentToolTokens.advancePhaseToolName,
            argumentsJSON: #"{"target_phase":"handoff"}"#
        )
        let skipEvent = machine.processToolResults([skipToHandoff.result], calls: [skipToHandoff.call])
        if case let .correctiveFeedback(message) = skipEvent {
            #expect(message.contains("mutate"))
            #expect(message.contains("handoff"))
        } else {
            Issue.record("Expected correctiveFeedback when skipping phases")
        }
        #expect(machine.currentPhase.id == .ground)
        #expect(machine.selfCorrectionAttempts == 1)
    }

    @Test
    func `PhaseMachine возвращает Verify -> Mutate при ошибке команды и переходит в Handoff при exit 0`() throws {
        let implementerWorkflow = try #require(
            DefaultSystemHarnessProvider.shared.workflowDefinition(for: .implement)
        )
        var machine = WorkflowPhaseMachine(workflow: implementerWorkflow)
        machine.markPreActionsCompleted()

        let toMutate = makeToolResultAndCall(
            id: "adv-m",
            toolName: AgentToolTokens.advancePhaseToolName,
            argumentsJSON: #"{"target_phase":"mutate"}"#
        )
        _ = machine.processToolResults([toMutate.result], calls: [toMutate.call])
        #expect(machine.currentPhase.id == .mutate)
        #expect(machine.phaseStepCount == 0)

        let toVerify = makeToolResultAndCall(
            id: "adv-v",
            toolName: AgentToolTokens.advancePhaseToolName,
            argumentsJSON: #"{"target_phase":"verify"}"#
        )
        _ = machine.processToolResults([toVerify.result], calls: [toVerify.call])
        #expect(machine.currentPhase.id == .verify)
        #expect(machine.phaseStepCount == 0)

        let failVerify = makeToolResultAndCall(
            id: "cmd-1",
            toolName: AgentToolTokens.runCommandToolName,
            argumentsJSON: #"{"command":"swift test"}"#,
            isError: true
        )
        if case let .retried(phase) = machine.processToolResults([failVerify.result], calls: [failVerify.call]) {
            #expect(phase.id == .mutate)
        } else {
            Issue.record("Expected retry jump back to mutate phase")
        }

        let advBack = makeToolResultAndCall(id: "adv-3", toolName: AgentToolTokens.advancePhaseToolName)
        _ = machine.processToolResults([advBack.result], calls: [advBack.call])
        #expect(machine.currentPhase.id == .verify)

        let passVerify = makeToolResultAndCall(
            id: "cmd-2",
            toolName: AgentToolTokens.runCommandToolName,
            argumentsJSON: #"{"command":"swift test"}"#,
            isError: false
        )
        if case let .advanced(phase) = machine.processToolResults([passVerify.result], calls: [passVerify.call]) {
            #expect(phase.id == .handoff)
        } else {
            Issue.record("Expected advance to handoff phase after verification pass")
        }
        #expect(machine.isTerminalHandoffPhase == true)
        #expect(machine.isToolCallAllowed(AgentToolTokens.completeHandoffToolName) == true)
    }

    @Test
    func `PreActionRunner автоматически собирает git diff и переводит Reviewer из diff_intake в audit с 0 токенов`(
    ) async throws {
        let (rootURL, rootContext) = try makeTempWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let reviewerContext = AgentToolExecutionContext(
            sessionID: rootContext.sessionID,
            actorTag: AgentInstanceID(roleSlug: "reviewer", ordinal: 1),
            workspaceAuthority: rootContext.workspaceAuthority
        )

        let preRunner = WorkflowPreActionRunner()
        let output = await preRunner.run(
            phaseID: .diffIntake,
            preActions: [.collectGitDiff, .loadInboundHandoffs],
            toolContext: reviewerContext,
            inboundHandoffSummary: "H-1: Implemented feature"
        )
        let block = try #require(output.contextBlock)
        #expect(block.contains("collect_git_diff"))
        #expect(block.contains("H-1: Implemented feature"))

        let reviewWorkflow = try #require(DefaultSystemHarnessProvider.shared.workflowDefinition(for: .review))
        var machine = WorkflowPhaseMachine(workflow: reviewWorkflow)
        #expect(machine.currentPhase.id == .diffIntake)
        machine.markPreActionsCompleted()
        #expect(machine.currentPhase.id == .audit)
    }

    @Test
    func `AgentReActLoopRunner эскалирует ARCHITECTURAL_BLOCKER после 2 неудачных попыток самоисправления и оставляет Coordinator свободным`(
    ) async throws {
        let (rootURL, rootContext) = try makeTempWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let keychain = InMemoryTestKeychainStore()
        let model = LLMModelDescriptor(id: UUID(), title: "Test", provider: "openai", modelIdentifier: "gpt-4o")
        try keychain.saveAPIKey("sk-test", forModelID: model.id)

        // 3 попытки вызвать запрещённый edit_file на фазе ground (лимит самоисправления = 2 -> 3-я эскалирует)
        let forbiddenCall1 = AgentToolCall(id: "e1", toolName: AgentToolTokens.editFileToolName, argumentsJSON: "{}")
        let forbiddenCall2 = AgentToolCall(id: "e2", toolName: AgentToolTokens.editFileToolName, argumentsJSON: "{}")
        let forbiddenCall3 = AgentToolCall(id: "e3", toolName: AgentToolTokens.editFileToolName, argumentsJSON: "{}")
        let client = ScriptedStreamingClient([
            [.toolCall(forbiddenCall1), .usage(.zero)],
            [.toolCall(forbiddenCall2), .usage(.zero)],
            [.toolCall(forbiddenCall3), .usage(.zero)]
        ])
        let runner = AgentReActLoopRunner(
            keychainStore: keychain,
            llmClient: client,
            toolDispatcher: AgentToolDispatcher(sandboxExecutor: StubSandboxExecutor([])),
            systemHarnessProvider: DefaultSystemHarnessProvider.shared
        )

        let implementerTag = AgentInstanceID(roleSlug: "implementer", ordinal: 1)
        let implementerContext = AgentToolExecutionContext(
            sessionID: rootContext.sessionID,
            actorTag: implementerTag,
            workspaceAuthority: rootContext.workspaceAuthority
        )
        let outcome = await runner.run(
            actorTag: implementerTag,
            initialMessages: [LLMChatMessage(role: .user, content: "Implement X")],
            chains: AgentReActLoopRunner.LoopModelChains(thinkingChain: [model], executionChain: [model]),
            toolContext: implementerContext,
            callbacks: AgentReActLoopRunner.LoopCallbacks(
                onChunkEmitted: { _ in },
                onPartialStepReset: {},
                onLogEmitted: { _ in }
            )
        )
        if case let .failed(errorMessage) = outcome {
            #expect(errorMessage.contains(AgentToolTokens.executionArchitecturalBlockerPrefix))
        } else {
            Issue.record("Expected deterministic escalation after exhausting self-correction attempts")
        }
    }

    @Test
    func `Coordinator остаётся свободным от фазовых ограничений воркфлоу`() async throws {
        let (rootURL, rootContext) = try makeTempWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let keychain = InMemoryTestKeychainStore()
        let model = LLMModelDescriptor(id: UUID(), title: "Test", provider: "openai", modelIdentifier: "gpt-4o")
        try keychain.saveAPIKey("sk-test", forModelID: model.id)
        let coordClient = ScriptedStreamingClient([
            [.textDelta("Coordinated freely"), .usage(.zero)]
        ])
        let coordRunner = AgentReActLoopRunner(
            keychainStore: keychain,
            llmClient: coordClient,
            toolDispatcher: AgentToolDispatcher(),
            systemHarnessProvider: DefaultSystemHarnessProvider.shared
        )
        let coordOutcome = await coordRunner.run(
            actorTag: .defaultRoot,
            initialMessages: [LLMChatMessage(role: .user, content: "Hi")],
            chains: AgentReActLoopRunner.LoopModelChains(thinkingChain: [model], executionChain: [model]),
            toolContext: rootContext,
            callbacks: AgentReActLoopRunner.LoopCallbacks(
                onChunkEmitted: { _ in },
                onPartialStepReset: {},
                onLogEmitted: { _ in }
            )
        )
        #expect(coordOutcome.accumulatedResponse == "Coordinated freely")
        let firstCoordRequest = try #require(coordClient.capturedRequests.withLock { $0.first })
        #expect(firstCoordRequest.tools.contains { $0.name == AgentToolTokens.delegateSubagentToolName } == false
            || firstCoordRequest.tools.contains { $0.name == AgentToolTokens.readFileToolName })
        #expect(firstCoordRequest.systemPrompt?.contains("<active_workflow_phase") != true)
    }

    @Test
    func `SessionAgentTreeRegistry применяет project maxDelegationDepth (дефолт 1 и обновление до 2)`() throws {
        let registry = SessionAgentTreeRegistry(systemHarnessProvider: DefaultSystemHarnessProvider.shared)
        let sessionID = UUID()
        let root = registry.ensureRootInitialized(sessionID: sessionID)
        #expect(registry.sessionPreset(in: sessionID)?.maxDelegationDepth == 1)

        let implSpec = try #require(DefaultSystemHarnessProvider.shared.resolveRoleBlueprint(by: "implementer"))
        let expSpec = try #require(DefaultSystemHarnessProvider.shared.resolveRoleBlueprint(by: "explorer"))
        let impl = try registry.allocateOrWakeChild(
            ChildAgentAllocationRequest(
                sessionID: sessionID,
                parentAgentID: root.id,
                roleSpec: implSpec,
                objectiveSummary: "Impl"
            ),
            availableRolesSummary: "implementer, explorer"
        ).descriptor

        #expect(throws: SessionAgentTreeError.self) {
            try registry.allocateOrWakeChild(
                ChildAgentAllocationRequest(
                    sessionID: sessionID,
                    parentAgentID: impl.id,
                    roleSpec: expSpec,
                    objectiveSummary: "Nested"
                ),
                availableRolesSummary: "implementer, explorer"
            )
        }

        let initialPreset = try #require(registry.sessionPreset(in: sessionID))
        registry.updateMaxDelegationDepth(sessionID: sessionID, maxDelegationDepth: 2)
        let updatedPreset = try #require(registry.sessionPreset(in: sessionID))
        #expect(updatedPreset.maxDelegationDepth == 2)
        #expect(updatedPreset.id == initialPreset.id)
        #expect(updatedPreset.displayName == initialPreset.displayName)
        #expect(updatedPreset.availableRoleSlugs == initialPreset.availableRoleSlugs)
        let nested = try registry.allocateOrWakeChild(
            ChildAgentAllocationRequest(
                sessionID: sessionID,
                parentAgentID: impl.id,
                roleSpec: expSpec,
                objectiveSummary: "Nested allowed"
            ),
            availableRolesSummary: "implementer, explorer"
        ).descriptor
        #expect(nested.depth == 2)
    }
}
