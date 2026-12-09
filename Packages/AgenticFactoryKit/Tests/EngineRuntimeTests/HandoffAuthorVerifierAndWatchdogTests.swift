// ABOUTME: EngineRuntimeTests/HandoffAuthorVerifierAndWatchdogTests.swift
// ROLE: Модульные тесты Pass-by-Pointer #H-N, Author⇄Verifier, фолбэк-конвертов, каскадного Stop/Sleep/Dismiss и SquadStallWatchdog.
// BOUNDARIES: Без сетевых запросов и без GUI; использует временные директории на диске и детерминированные моки.
// CONTEXT: Верифицирует критерии приёмки AC-4.1..AC-7.2 из спецификации единой модели агентов.

import CommonFoundation
import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import SystemHarness
import Testing

@Suite("Pass-by-Pointer #H-N, Author⇄Verifier, Fallback, Cascade Lifecycle & SquadStallWatchdog")
struct HandoffAuthorVerifierAndWatchdogTests {
    private enum Fixtures {
        static let apiKey = "sk-handoff-verifier-test"
        static let provider = LLMProviderPreset.openAI.rawValue
        static let modelID = "gpt-4.1-mini"
        static let modelTitle = "GPT-4.1 Mini"
        static let architectSlug = "architect"
        static let implementerSlug = "implementer"
        static let explorerSlug = "explorer"
        static let reviewerSlug = "reviewer"
        static let callIDOne = "call_hv_1"
        static let callIDTwo = "call_hv_2"
        static let maxRounds = 2
    }

    @Test
    func `Pass-by-Pointer инжектирует <inbound_handoff> и <skill_parameters> и отвергает несуществующий #H-99`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }
        let authority = try await env.kernel.bootstrapSession()
        let service = try makeService(harness: env, maxDelegationDepthOverride: 2)

        let published = try await env.kernel.handoffBlackboard.publishAndPersist(
            HandoffPublishRequest(
                sessionID: authority.sessionID,
                authorAgentID: AgentInstanceID(roleSlug: Fixtures.architectSlug, ordinal: 1),
                authorRoleSlug: Fixtures.architectSlug,
                recipientAgentID: .defaultRoot,
                status: .completed,
                headline: "Kernel API blueprint",
                summary: "Use package visibility for internal services.",
                exactAnchors: [HandoffExactAnchor(relativePath: "Sources/Kernel.swift", startLine: 10, endLine: 24)],
                turnSequence: 1
            )
        )

        enqueueImplementerWorkflowScript(into: env.llmClient)

        let parentContext = AgentToolExecutionContext(
            sessionID: authority.sessionID,
            actorTag: .defaultRoot,
            workspaceAuthority: authority
        )
        let successResult = await service.executeDelegation(
            SubagentDelegationCommand(
                callID: Fixtures.callIDOne,
                rawAgentIdentifier: Fixtures.implementerSlug,
                objective: "Implement feature",
                inputHandoffIDs: [published.id],
                skillParameters: ["strict_mode": "true"],
                parentContext: parentContext
            )
        )
        #expect(successResult.isError == false)

        let sentPrompt = try #require(env.llmClient.capturedRequests.first?.messages.first?.content)
        #expect(sentPrompt.contains(#"<inbound_handoff id="H-1""#))
        #expect(sentPrompt.contains("Use package visibility for internal services."))
        #expect(sentPrompt.contains("<skill_parameters>"))
        #expect(sentPrompt.contains("strict_mode=true"))
        let preActionMessages = env.llmClient.capturedRequests.first?.messages.map(\.content) ?? []
        #expect(preActionMessages.contains { $0.contains("H-1") && $0.contains("load_inbound_handoffs") })

        let missingResult = await service.executeDelegation(
            SubagentDelegationCommand(
                callID: Fixtures.callIDTwo,
                rawAgentIdentifier: Fixtures.implementerSlug,
                objective: "Consume missing",
                inputHandoffIDs: [HandoffID(sequenceNumber: 99)],
                parentContext: parentContext
            )
        )
        #expect(missingResult.isError == true)
        #expect(missingResult.content.contains("#H-99"))
    }

    private struct FreeformRoleHarnessProvider: SystemHarnessProviding {
        let base = DefaultSystemHarnessProvider.shared
        let extraRole: SystemHarnessAgentRoleSpec

        var declaredSquadSpecs: [SystemHarnessAgentRoleSpec] {
            base.declaredSquadSpecs + [extraRole]
        }

        var skillsCatalogIntroInstruction: String {
            base.skillsCatalogIntroInstruction
        }

        var toolUseGuidelinesText: String {
            base.toolUseGuidelinesText
        }

        var maxReActIterationsReachedNotice: String {
            base.maxReActIterationsReachedNotice
        }

        func blueprint(for actorTag: AgentInstanceID) -> any SystemHarnessBlueprintProtocol {
            base
                .blueprint(for: actorTag)
        }

        func defaultRoleDescription(for actorTag: AgentInstanceID) -> String {
            base
                .defaultRoleDescription(for: actorTag)
        }

        func defaultSystemPrompt(for actorTag: AgentInstanceID) -> String {
            base.defaultSystemPrompt(for: actorTag)
        }

        func toolDefinition(for kind: AgentToolKind) -> AgentToolDefinition {
            base.toolDefinition(for: kind)
        }

        func commandSummary(for kind: AgentHarnessCommandKind) -> String {
            base.commandSummary(for: kind)
        }

        func workflowDefinition(for workflowID: AgentWorkflowID) -> AgentWorkflowDefinition? {
            base.workflowDefinition(for: workflowID)
        }
    }

    @Test
    func `Детерминированный фолбэк HandoffEnvelope синтезируется для роли без детерминированного воркфлоу`(
    ) async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }
        let authority = try await env.kernel.bootstrapSession()
        let customRole = SystemHarnessAgentRoleSpec(
            id: "system.harness.role.custom_helper",
            roleSlug: "custom_helper",
            displayName: "Custom Helper",
            department: .researchAndDiscovery,
            summary: "Freeform helper without workflow phases",
            promptTemplateName: "system-harness-explorer-prompt",
            allowedToolKinds: [.readFile, .completeHandoff],
            workflowID: nil
        )
        let customProvider = FreeformRoleHarnessProvider(extraRole: customRole)
        let service = try makeService(
            harness: env,
            systemHarnessProvider: customProvider,
            maxDelegationDepthOverride: 2
        )

        env.llmClient.enqueueEvents([
            .textDelta("Refactored service cleanly without calling complete_handoff."),
            .usage(LLMTokenUsage(inputTokens: 30, outputTokens: 12))
        ])
        let parentContext = AgentToolExecutionContext(
            sessionID: authority.sessionID,
            actorTag: .defaultRoot,
            workspaceAuthority: authority
        )
        let result = await service.executeDelegation(
            SubagentDelegationCommand(
                callID: Fixtures.callIDOne,
                rawAgentIdentifier: customRole.roleSlug,
                objective: "Inspect module",
                parentContext: parentContext
            )
        )
        #expect(result.isError == false)
        #expect(result.content.contains("#H-1"))

        let envelopes = env.kernel.handoffBlackboard.allEnvelopes(sessionID: authority.sessionID)
        #expect(envelopes.count == 1)
        #expect(envelopes.first?.status == .completed)
        #expect(envelopes.first?.summary.contains("Refactored service cleanly") == true)
    }

    @Test
    func `Author <-> Verifier: 1st-round pass, 2nd-round fix+pass и max-round architectural_blocker`() async {
        let authorID = AgentInstanceID(roleSlug: Fixtures.implementerSlug, ordinal: 1)
        let verifierID = AgentInstanceID(roleSlug: Fixtures.reviewerSlug, ordinal: 1)
        let runner = AuthorVerifierSubgraphRunner(maxVerificationRounds: Fixtures.maxRounds)

        let passRound1 = await runner.run(
            callID: Fixtures.callIDOne,
            initialObjective: "Add feature",
            initialInboundHandoffs: [],
            initialResetContext: true,
            bridge: AuthorVerifierRoundBridge(
                executeAuthorRound: { _, _, _ in
                    makeStep(id: 1, author: authorID, status: .completed, summary: "Done", paths: ["A.swift"])
                },
                executeVerifierRound: { _, _, _ in
                    makeStep(id: 2, author: verifierID, status: .completed, summary: "Approved")
                },
                publishMaxRoundsBlockerEnvelope: { _, _, _ in nil }
            )
        )
        #expect(passRound1.finalStatus == .completed)
        #expect(passRound1.verificationRoundsExecuted == 1)
        #expect(passRound1.modifiedRelativePaths == ["A.swift"])

        let authorCounter = AtomicCounter(0)
        let verifierCounter = AtomicCounter(0)
        let passRound2 = await runner.run(
            callID: Fixtures.callIDOne,
            initialObjective: "Fix lint",
            initialInboundHandoffs: [],
            initialResetContext: true,
            bridge: AuthorVerifierRoundBridge(
                executeAuthorRound: { _, inbound, _ in
                    let attempt = authorCounter.increment()
                    if attempt == 2 {
                        #expect(inbound == [HandoffID(sequenceNumber: 2)])
                    }
                    return makeStep(
                        id: attempt * 2 - 1,
                        author: authorID,
                        status: .completed,
                        summary: "Attempt \(attempt)"
                    )
                },
                executeVerifierRound: { _, _, round in
                    let attempt = verifierCounter.increment()
                    let status: HandoffOutcomeStatus = (round == 1) ? .partial : .completed
                    return makeStep(id: attempt * 2, author: verifierID, status: status, summary: "Review \(round)")
                },
                publishMaxRoundsBlockerEnvelope: { _, _, _ in nil }
            )
        )
        #expect(passRound2.finalStatus == .completed)
        #expect(passRound2.verificationRoundsExecuted == 2)
    }

    @Test
    func `Author <-> Verifier: исчерпание maxRounds приводит к architectural_blocker`() async {
        let authorID = AgentInstanceID(roleSlug: Fixtures.implementerSlug, ordinal: 1)
        let verifierID = AgentInstanceID(roleSlug: Fixtures.reviewerSlug, ordinal: 1)
        let runner = AuthorVerifierSubgraphRunner(maxVerificationRounds: Fixtures.maxRounds)

        let blocker = await runner.run(
            callID: Fixtures.callIDTwo,
            initialObjective: "Unresolved conflict",
            initialInboundHandoffs: [],
            initialResetContext: true,
            bridge: AuthorVerifierRoundBridge(
                executeAuthorRound: { _, _, _ in
                    makeStep(id: 1, author: authorID, status: .completed, summary: "Attempt")
                },
                executeVerifierRound: { _, _, round in
                    makeStep(id: round + 1, author: verifierID, status: .partial, summary: "Still broken \(round)")
                },
                publishMaxRoundsBlockerEnvelope: { _, verifierEnv, maxRounds in
                    HandoffEnvelope(
                        id: HandoffID(sequenceNumber: 99),
                        sessionID: UUID(),
                        authorAgentID: verifierEnv.authorAgentID,
                        authorRoleSlug: Fixtures.reviewerSlug,
                        recipientAgentID: .defaultRoot,
                        status: .architecturalBlocker,
                        headline: "Exhausted \(maxRounds)",
                        summary: "Escalated"
                    )
                }
            )
        )
        #expect(blocker.finalStatus == .architecturalBlocker)
        #expect(blocker.verificationRoundsExecuted == Fixtures.maxRounds)
        #expect(blocker.finalToolResult.isError == true)
        #expect(blocker.finalToolResult.content.contains("ARCHITECTURAL_BLOCKER"))
    }

    @Test
    func `Каскадный Stop, Sleep и Dismiss по поддереву сохраняют выпущенные конверты #H-N`() async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }
        let authority = try await env.kernel.bootstrapSession()
        let service = try makeService(harness: env, maxDelegationDepthOverride: 2)
        let registry = service.agentTreeRegistry
        let root = registry.ensureRootInitialized(sessionID: authority.sessionID)

        let archSpec = try #require(DefaultSystemHarnessProvider.shared
            .resolveRoleBlueprint(by: Fixtures.architectSlug))
        let expSpec = try #require(DefaultSystemHarnessProvider.shared.resolveRoleBlueprint(by: Fixtures.explorerSlug))
        let arch = try registry.allocateOrWakeChild(
            ChildAgentAllocationRequest(
                sessionID: authority.sessionID,
                parentAgentID: root.id,
                roleSpec: archSpec,
                objectiveSummary: "Arch"
            ),
            availableRolesSummary: "architect, explorer"
        ).descriptor
        let exp = try registry.allocateOrWakeChild(
            ChildAgentAllocationRequest(
                sessionID: authority.sessionID,
                parentAgentID: arch.id,
                roleSpec: expSpec,
                objectiveSummary: "Exp"
            ),
            availableRolesSummary: "architect, explorer"
        ).descriptor

        let handoff = env.kernel.handoffBlackboard.publish(
            HandoffPublishRequest(
                sessionID: authority.sessionID,
                authorAgentID: exp.id,
                authorRoleSlug: Fixtures.explorerSlug,
                recipientAgentID: arch.id,
                headline: "Explorer findings",
                summary: "Preserved across lifecycle transitions",
                turnSequence: 1
            )
        )

        await service.stopAgent(sessionID: authority.sessionID, actorTag: arch.id)
        #expect(registry.descriptor(sessionID: authority.sessionID, agentID: arch.id)?.lifecycleState == .standby)
        #expect(registry.descriptor(sessionID: authority.sessionID, agentID: exp.id)?.lifecycleState == .standby)
        #expect(env.kernel.handoffBlackboard.envelope(sessionID: authority.sessionID, handoffID: handoff.id) != nil)

        await service.sleepAgent(sessionID: authority.sessionID, actorTag: arch.id)
        #expect(env.tracker.lifecycleState(sessionID: authority.sessionID, actorTag: exp.id) == .sleeping)
        #expect(env.kernel.handoffBlackboard.envelope(sessionID: authority.sessionID, handoffID: handoff.id) != nil)

        let dismissed = await service.dismissAgent(sessionID: authority.sessionID, actorTag: arch.id)
        #expect(Set(dismissed) == Set([exp.id, arch.id]))
        #expect(registry.descriptor(sessionID: authority.sessionID, agentID: arch.id)?.lifecycleState == .dismissed)
        #expect(registry.descriptor(sessionID: authority.sessionID, agentID: exp.id)?.lifecycleState == .dismissed)
        #expect(env.kernel.handoffBlackboard.envelope(sessionID: authority.sessionID, handoffID: handoff.id) != nil)
    }

    @Test
    func `SquadStallWatchdog фиксирует stall timeout и HTTP 429/503 в диагностическом #H-N`() async throws {
        let env = try SubagentTestEnvironment.make()
        defer { env.cleanup() }
        let authority = try await env.kernel.bootstrapSession()
        let stalledAgents = MutexBox<[AgentInstanceID]>([])

        let watchdog = SquadStallWatchdog(
            dependencies: SquadStallWatchdogDependencies(
                handoffBlackboard: env.kernel.handoffBlackboard,
                eventBus: env.kernel.eventBus,
                cancellationRegistry: env.cancellationRegistry,
                onAgentStalled: { _, agentID, _ in
                    stalledAgents.withLock { $0.append(agentID) }
                }
            ),
            stallTimeout: .milliseconds(40),
            sleepProvider: { duration in try await Task.sleep(for: duration) }
        )

        let workerID = AgentInstanceID(roleSlug: Fixtures.implementerSlug, ordinal: 1)
        let target = SquadWatchdogTarget(
            sessionID: authority.sessionID,
            agentID: workerID,
            parentAgentID: .defaultRoot,
            turnSequence: 1
        )
        let monitored = await watchdog.runMonitoredTurn(
            target: target,
            operation: {
                try? await Task.sleep(for: .seconds(2))
                return "never"
            },
            onStalledFallback: { envelope in
                "stalled-\(envelope.id.displayTag)"
            }
        )
        #expect(monitored.diagnosticEnvelope?.status == .architecturalBlocker)
        #expect(monitored.value == "stalled-#H-1")
        #expect(stalledAgents.value == [workerID])

        let rateLimitEnvelope = await watchdog.inspectErrorAndReportIfDegraded(
            target: target,
            errorMessage: "Upstream HTTP status 429 rate limit exceeded"
        )
        #expect(rateLimitEnvelope?.status == .architecturalBlocker)
        #expect(rateLimitEnvelope?.headline.contains("429") == true)
    }

    private func makeStep(
        id: Int,
        author: AgentInstanceID,
        status: HandoffOutcomeStatus,
        summary: String,
        paths: [String] = []
    ) -> AuthorVerifierTurnStep {
        let envelope = HandoffEnvelope(
            id: HandoffID(sequenceNumber: id),
            sessionID: UUID(),
            authorAgentID: author,
            authorRoleSlug: author.roleSlug,
            recipientAgentID: .defaultRoot,
            status: status,
            headline: summary,
            summary: summary,
            modifiedRelativePaths: paths
        )
        return AuthorVerifierTurnStep(
            toolResult: AgentToolResult(
                toolCallID: Fixtures.callIDOne,
                toolName: AgentToolTokens.delegateSubagentToolName,
                content: summary,
                modifiedRelativePaths: paths
            ),
            envelope: envelope
        )
    }

    private func makeService(
        harness: SubagentTestEnvironment,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        maxDelegationDepthOverride: Int? = nil
    ) throws -> SubagentOrchestrationService {
        let model = LLMModelDescriptor(
            title: Fixtures.modelTitle,
            provider: Fixtures.provider,
            modelIdentifier: Fixtures.modelID,
            recommendedTag: .execution,
            isDefault: true
        )
        try harness.keychain.saveAPIKey(Fixtures.apiKey, forModelID: model.id)
        let bridge = SubagentRuntimeUIBridge(
            readSessionSnapshot: { targetAgent in
                let manifest = AgentManifestDescriptor.defaultManifest(
                    for: targetAgent,
                    using: systemHarnessProvider,
                    updatedAt: Date()
                )
                return SubagentRuntimeSessionSnapshot(
                    manifest: manifest,
                    executionChain: [model],
                    projectName: "HandoffVerifierTest"
                )
            }
        )
        return SubagentOrchestrationService(
            kernel: harness.kernel,
            keychainStore: harness.keychain,
            llmClient: harness.llmClient,
            systemHarnessProvider: systemHarnessProvider,
            mcpSessionPool: StubMCPSessionPool(),
            cancellationRegistry: harness.cancellationRegistry,
            workingContextTracker: harness.tracker,
            uiBridge: bridge,
            maxDelegationDepthOverride: maxDelegationDepthOverride
        )
    }

    private func enqueueImplementerWorkflowScript(into llmClient: ScriptedTestLLMClient) {
        llmClient.enqueueEvents([
            .toolCall(AgentToolCall(
                id: "imp-adv-1",
                toolName: AgentToolTokens.advancePhaseToolName,
                argumentsJSON: #"{"target_phase":"mutate","reason":"Grounded"}"#
            )),
            .usage(LLMTokenUsage(inputTokens: 40, outputTokens: 10))
        ])
        llmClient.enqueueEvents([
            .toolCall(AgentToolCall(
                id: "imp-adv-2",
                toolName: AgentToolTokens.advancePhaseToolName,
                argumentsJSON: #"{"target_phase":"verify","reason":"Mutated"}"#
            )),
            .usage(LLMTokenUsage(inputTokens: 45, outputTokens: 10))
        ])
        llmClient.enqueueEvents([
            .toolCall(AgentToolCall(
                id: "imp-adv-3",
                toolName: AgentToolTokens.advancePhaseToolName,
                argumentsJSON: #"{"target_phase":"handoff","reason":"No command required"}"#
            )),
            .usage(LLMTokenUsage(inputTokens: 50, outputTokens: 10))
        ])
        llmClient.enqueueEvents([
            .textDelta("Implemented using #H-1."),
            .toolCall(AgentToolCall(
                id: "imp-hof-1",
                toolName: AgentToolTokens.completeHandoffToolName,
                argumentsJSON: #"{"status":"completed","headline":"Implemented using #H-1.","summary":"Implemented using #H-1. Verification passed (exit 0).","exact_anchors":[{"path":"Sources/Kernel.swift","start_line":10,"end_line":24}]}"#
            )),
            .usage(LLMTokenUsage(inputTokens: 60, outputTokens: 20))
        ])
    }
}
