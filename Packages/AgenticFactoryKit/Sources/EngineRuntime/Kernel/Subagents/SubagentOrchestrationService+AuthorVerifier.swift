// ABOUTME: EngineRuntime/Kernel/Subagents/SubagentOrchestrationService+AuthorVerifier.swift
// ROLE: Исполнение прямого подграфа Author ⇄ Verifier и сторожевого цикла runSubagentLoop для дочерних агентов.
// BOUNDARIES: Nonisolated-расширение SubagentOrchestrationService; запрещены @MainActor, SwiftUI и пробуждение родителя до завершения цикла.
// CONTEXT: Изолирует цикл ревью AuthorVerifierSubgraphRunner и интеграцию со SquadStallWatchdog в рамках лимита размера файла.

import CommonFoundation
import Domain
import Foundation
import SystemHarness

extension SubagentOrchestrationService {
    func executeAuthorVerifierDelegation(
        command: SubagentDelegationCommand,
        authorRoleSpec: SystemHarnessAgentRoleSpec,
        rawVerifierIdentifier: String
    ) async -> AuthorVerifierSubgraphOutcome {
        let rootRoleSlug = systemHarnessProvider.defaultSessionPreset.rootRoleSlug
        guard let verifierRoleSpec = systemHarnessProvider.resolveRoleBlueprint(by: rawVerifierIdentifier),
              verifierRoleSpec.roleSlug.caseInsensitiveCompare(rootRoleSlug) != .orderedSame else {
            return AuthorVerifierSubgraphOutcome(
                finalToolResult: makeUnknownSubagentResult(callID: command.callID, trimmedAgent: rawVerifierIdentifier),
                finalStatus: .architecturalBlocker,
                verificationRoundsExecuted: 0,
                authorHandoffIDs: [],
                verifierHandoffIDs: [],
                modifiedRelativePaths: []
            )
        }

        let authorIDBox = MutexBox<AgentInstanceID?>(
            command.explicitAgentID ?? AgentInstanceID.parse(command.rawAgentIdentifier)
        )
        let verifierIDBox = MutexBox<AgentInstanceID?>(AgentInstanceID.parse(rawVerifierIdentifier))
        let runner = AuthorVerifierSubgraphRunner(maxVerificationRounds: maxVerificationRounds)
        let bridge = makeAuthorVerifierBridge(
            command: command,
            authorRoleSpec: authorRoleSpec,
            verifierRoleSpec: verifierRoleSpec,
            authorIDBox: authorIDBox,
            verifierIDBox: verifierIDBox
        )
        return await runner.run(
            callID: command.callID,
            initialObjective: command.objective,
            initialInboundHandoffs: command.inputHandoffIDs,
            initialResetContext: command.resetContext,
            bridge: bridge
        )
    }

    private func makeAuthorVerifierBridge(
        command: SubagentDelegationCommand,
        authorRoleSpec: SystemHarnessAgentRoleSpec,
        verifierRoleSpec: SystemHarnessAgentRoleSpec,
        authorIDBox: MutexBox<AgentInstanceID?>,
        verifierIDBox: MutexBox<AgentInstanceID?>
    ) -> AuthorVerifierRoundBridge {
        AuthorVerifierRoundBridge(
            executeAuthorRound: makeAuthorRoundExecutor(
                command: command,
                authorRoleSpec: authorRoleSpec,
                authorIDBox: authorIDBox
            ),
            executeVerifierRound: makeVerifierRoundExecutor(
                command: command,
                verifierRoleSpec: verifierRoleSpec,
                verifierIDBox: verifierIDBox
            ),
            publishMaxRoundsBlockerEnvelope: { authorEnvelope, verifierEnvelope, maxRounds in
                let sessionID = command.parentContext.sessionID
                let turnSequence = await self.kernel.currentUserTurnSequence(sessionID: sessionID)
                return await HandoffPassByPointerService().publishMaxRoundsEscalationEnvelope(
                    MaxRoundsEscalationRequest(
                        sessionID: sessionID,
                        parentAgentID: command.parentContext.actorTag,
                        authorEnvelope: authorEnvelope,
                        verifierEnvelope: verifierEnvelope,
                        maxRounds: maxRounds,
                        turnSequence: turnSequence
                    ),
                    kernel: self.kernel,
                    agentTreeRegistry: self.agentTreeRegistry
                )
            },
            onLessonCandidateProposed: { [
                eventBus = self.kernel.eventBus,
                sessionID = command.parentContext.sessionID
            ] candidate in
                eventBus.publishDomainEvent(.lessonCandidateProposed(sessionID: sessionID, candidate: candidate))
            }
        )
    }

    private func makeAuthorRoundExecutor(
        command: SubagentDelegationCommand,
        authorRoleSpec: SystemHarnessAgentRoleSpec,
        authorIDBox: MutexBox<AgentInstanceID?>
    ) -> @Sendable (String, [HandoffID], Bool) async -> AuthorVerifierTurnStep {
        { objective, inboundIDs, resetContext in
            let authorCommand = SubagentDelegationCommand(
                callID: command.callID,
                rawAgentIdentifier: authorRoleSpec.roleSlug,
                explicitAgentID: authorIDBox.value,
                objective: objective,
                targetContextNodeIDs: command.targetContextNodeIDs,
                allowedRelativePaths: command.allowedRelativePaths,
                inputHandoffIDs: inboundIDs,
                workspaceMode: command.workspaceMode,
                skillParameters: command.skillParameters,
                resetContext: resetContext,
                parentContext: command.parentContext
            )
            let step = await self.executeSingleAgentDelegationStep(command: authorCommand, roleSpec: authorRoleSpec)
            if let authorID = step.envelope?.authorAgentID {
                authorIDBox.withLock { $0 = authorID }
            }
            return step
        }
    }

    private func makeVerifierRoundExecutor(
        command: SubagentDelegationCommand,
        verifierRoleSpec: SystemHarnessAgentRoleSpec,
        verifierIDBox: MutexBox<AgentInstanceID?>
    ) -> @Sendable (String, HandoffEnvelope, Int) async -> AuthorVerifierTurnStep {
        { verificationBrief, authorEnvelope, roundIndex in
            let verifierCommand = SubagentDelegationCommand(
                callID: "\(command.callID)-verify-\(roundIndex)",
                rawAgentIdentifier: verifierRoleSpec.roleSlug,
                explicitAgentID: verifierIDBox.value,
                objective: verificationBrief,
                targetContextNodeIDs: command.targetContextNodeIDs,
                allowedRelativePaths: [],
                inputHandoffIDs: [authorEnvelope.id],
                workspaceMode: .sharedDisjointPaths,
                skillParameters: command.skillParameters,
                resetContext: roundIndex == 1 ? command.resetContext : false,
                parentContext: command.parentContext
            )
            let step = await self.executeSingleAgentDelegationStep(
                command: verifierCommand,
                roleSpec: verifierRoleSpec
            )
            if let verifierID = step.envelope?.authorAgentID {
                verifierIDBox.withLock { $0 = verifierID }
            }
            return step
        }
    }

    func runSubagentLoop(
        _ input: SubagentLoopInput
    ) async -> (outcome: AgentReActLoopOutcome, wasCancelled: Bool, watchdogEnvelope: HandoffEnvelope?) {
        let prepared = input.prepared
        let targetAgent = input.targetAgent
        let loopRunner = makeSubagentLoopRunner(input)
        let callbacks = makeSubagentLoopCallbacks(input)
        let watchdogTarget = SquadWatchdogTarget(
            sessionID: input.sessionID,
            agentID: targetAgent,
            parentAgentID: input.parentAgentID,
            turnSequence: input.turnSequence
        )

        let monitored = await stallWatchdog.runMonitoredTurn(
            target: watchdogTarget,
            operation: { [cancellationRegistry] in
                await cancellationRegistry.runInterruptibleTurn(
                    sessionID: input.sessionID,
                    actorTag: targetAgent,
                    operation: {
                        await loopRunner.run(
                            actorTag: targetAgent,
                            initialMessages: prepared.chatMessages,
                            chains: AgentReActLoopRunner.LoopModelChains(
                                thinkingChain: prepared.sessionSnapshot.executionChain,
                                executionChain: prepared.sessionSnapshot.executionChain,
                                decisionChain: prepared.sessionSnapshot.decisionChain,
                                systemPrompt: prepared.promptOutput.systemPrompt.trimmedNonEmpty
                            ),
                            toolContext: prepared.subagentToolContext,
                            mcpToolsByModule: [
                                .thinking: prepared.mcpDisclosure.tools,
                                .execution: prepared.mcpDisclosure.tools
                            ],
                            callbacks: callbacks
                        )
                    },
                    onCancelledFallback: {
                        .failed(errorMessage: AgentToolTokens.subagentStoppedByUserNotice)
                    }
                )
            },
            onStalledFallback: { envelope in
                (
                    value: .failed(
                        errorMessage: "\(envelope.id.displayTag): \(envelope.headline) — \(envelope.summary)"
                    ),
                    wasCancelled: false,
                    wasCascadedFromMain: false
                )
            }
        )
        let wasUserCancelled = monitored.value.wasCancelled && (monitored.diagnosticEnvelope == nil)
        return (monitored.value.value, wasUserCancelled, monitored.diagnosticEnvelope)
    }

    private func makeSubagentLoopRunner(_ input: SubagentLoopInput) -> AgentReActLoopRunner {
        AgentReActLoopRunner(
            keychainStore: keychainStore,
            llmClient: llmClient,
            decisionsClient: decisionsClient,
            toolDispatcher: input.prepared.subagentDispatcher,
            systemHarnessProvider: systemHarnessProvider,
            promptCacheCoordinator: kernel.promptCacheCoordinator,
            readCacheStore: kernel.readCacheStore,
            rateLimitCoordinator: kernel.rateLimitCoordinator,
            rateLimitMode: input.prepared.sessionSnapshot.rateLimitMode,
            maxIterations: input.roleSpec.maxReActIterations
        )
    }
}
