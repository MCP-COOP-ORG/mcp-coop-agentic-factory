// ABOUTME: EngineRuntime/Kernel/Subagents/AuthorVerifierSubgraphRunner.swift
// ROLE: Прямой автономный подграф верификации Author -> #H-A -> Verifier -> (#H-V -> Author) до maxVerificationRounds = 2 без пробуждения родителя.
// BOUNDARIES: Nonisolated Sendable-раннер; запрещены UI-зависимости, @MainActor и лишние пробуждения родителя до completed или architectural_blocker.
// CONTEXT: Исполняет приёмку изменений между пишущим агентом-автором и верификатором через конверты #H-N по ссылкам Pass-by-Pointer.

package import Domain

/// Результат одного шага агента (Author или Verifier) внутри цикла `AuthorVerifierSubgraphRunner`.
package struct AuthorVerifierTurnStep: Sendable, Equatable {
    package let toolResult: AgentToolResult
    package let envelope: HandoffEnvelope?
    package let wasCancelled: Bool

    package init(
        toolResult: AgentToolResult,
        envelope: HandoffEnvelope?,
        wasCancelled: Bool = false
    ) {
        self.toolResult = toolResult
        self.envelope = envelope
        self.wasCancelled = wasCancelled
    }
}

/// Замыкания исполнения шагов автора, верификатора и публикации эскалационного конверта при исчерпании раундов.
package struct AuthorVerifierRoundBridge: Sendable {
    package let executeAuthorRound: @Sendable (
        _ objective: String,
        _ inboundHandoffIDs: [HandoffID],
        _ resetContext: Bool
    ) async -> AuthorVerifierTurnStep

    package let executeVerifierRound: @Sendable (
        _ verificationBrief: String,
        _ authorEnvelope: HandoffEnvelope,
        _ roundIndex: Int
    ) async -> AuthorVerifierTurnStep

    package let publishMaxRoundsBlockerEnvelope: @Sendable (
        _ authorEnvelope: HandoffEnvelope,
        _ verifierEnvelope: HandoffEnvelope,
        _ maxRounds: Int
    ) async -> HandoffEnvelope?

    package init(
        executeAuthorRound: @escaping @Sendable (
            _ objective: String,
            _ inboundHandoffIDs: [HandoffID],
            _ resetContext: Bool
        ) async -> AuthorVerifierTurnStep,
        executeVerifierRound: @escaping @Sendable (
            _ verificationBrief: String,
            _ authorEnvelope: HandoffEnvelope,
            _ roundIndex: Int
        ) async -> AuthorVerifierTurnStep,
        publishMaxRoundsBlockerEnvelope: @escaping @Sendable (
            _ authorEnvelope: HandoffEnvelope,
            _ verifierEnvelope: HandoffEnvelope,
            _ maxRounds: Int
        ) async -> HandoffEnvelope?
    ) {
        self.executeAuthorRound = executeAuthorRound
        self.executeVerifierRound = executeVerifierRound
        self.publishMaxRoundsBlockerEnvelope = publishMaxRoundsBlockerEnvelope
    }
}

/// Итоговый результат работы прямого подграфа `Author ⇄ Verifier`.
package struct AuthorVerifierSubgraphOutcome: Sendable, Equatable {
    package let finalToolResult: AgentToolResult
    package let finalStatus: HandoffOutcomeStatus
    package let verificationRoundsExecuted: Int
    package let authorHandoffIDs: [HandoffID]
    package let verifierHandoffIDs: [HandoffID]
    package let modifiedRelativePaths: [String]

    package init(
        finalToolResult: AgentToolResult,
        finalStatus: HandoffOutcomeStatus,
        verificationRoundsExecuted: Int,
        authorHandoffIDs: [HandoffID],
        verifierHandoffIDs: [HandoffID],
        modifiedRelativePaths: [String]
    ) {
        self.finalToolResult = finalToolResult
        self.finalStatus = finalStatus
        self.verificationRoundsExecuted = verificationRoundsExecuted
        self.authorHandoffIDs = authorHandoffIDs
        self.verifierHandoffIDs = verifierHandoffIDs
        self.modifiedRelativePaths = modifiedRelativePaths
    }
}

/// Прямой раннер подграфа `Author -> #H-A -> Verifier -> (#H-V -> Author)` (до `maxVerificationRounds = 2`).
package struct AuthorVerifierSubgraphRunner: Sendable {
    private enum Tokens {
        static let minVerificationRounds = 1
        static let zeroRounds = 0
        static let verificationBriefHeader = "[Author <-> Verifier Round "
        static let verificationBriefInfix = "]: Audit changes and anchors from author handoff "
        static let verificationBriefInstructions =
            ". Call complete_handoff with status='completed' when 100% clean, status='partial' with actionable findings in summary/open_risks when fixes are required, or status='architectural_blocker' on fundamental design conflicts. Original objective: "
        static let remediationBriefHeader = "[Verifier Remediation Round "
        static let remediationBriefInfix = "]: Address all findings reported by verifier in "
        static let remediationBriefInstructions =
            " (injected via <inbound_handoff>) and publish an updated complete_handoff. Original objective: "
        static let approvedHeaderPrefix = "[AUTHOR_VERIFIER_APPROVED in "
        static let approvedHeaderInfix = " round(s)] Author handoff: "
        static let approvedVerifierInfix = " -> Verifier handoff: "
        static let blockerHeaderPrefix = "ARCHITECTURAL_BLOCKER: [Author <-> Verifier escalated after round "
        static let blockerMaxRoundsPrefix = "ARCHITECTURAL_BLOCKER: [Author <-> Verifier exhausted maxVerificationRounds="
        static let blockerClosingBracket = "] "
        static let colonSpace = ": "
        static let risksSummaryHeader = "\nOpen Risks: "
    }

    private struct SubgraphAccumulator: Sendable {
        let callID: String
        let initialObjective: String
        var currentAuthorStep: AuthorVerifierTurnStep
        var authorHandoffs: [HandoffID] = []
        var verifierHandoffs: [HandoffID] = []
        var accumulatedPaths: [String] = []

        mutating func recordAuthorStep(_ step: AuthorVerifierTurnStep) {
            currentAuthorStep = step
            appendUniquePaths(from: step.toolResult.modifiedRelativePaths)
            if let envelope = step.envelope {
                authorHandoffs.append(envelope.id)
                appendUniquePaths(from: envelope.modifiedRelativePaths)
            }
        }

        mutating func appendUniquePaths(from source: [String]) {
            for path in source where !accumulatedPaths.contains(path) {
                accumulatedPaths.append(path)
            }
        }
    }

    package let maxVerificationRounds: Int

    package init(
        maxVerificationRounds: Int = SquadOrchestrationTokens.defaultMaxVerificationRounds
    ) {
        self.maxVerificationRounds = max(Tokens.minVerificationRounds, maxVerificationRounds)
    }

    /// Выполняет замкнутый цикл `Author ⇄ Verifier`, возвращая управление родителю только при `completed` или
    /// `architectural_blocker`.
    package func run(
        callID: String,
        initialObjective: String,
        initialInboundHandoffs: [HandoffID],
        initialResetContext: Bool,
        bridge: AuthorVerifierRoundBridge
    ) async -> AuthorVerifierSubgraphOutcome {
        let firstStep = await bridge.executeAuthorRound(
            initialObjective,
            initialInboundHandoffs,
            initialResetContext
        )
        var state = SubgraphAccumulator(
            callID: callID,
            initialObjective: initialObjective,
            currentAuthorStep: firstStep
        )
        state.recordAuthorStep(firstStep)

        if let earlyExit = Self.checkEarlyAuthorExit(state: state, roundsExecuted: Tokens.zeroRounds) {
            return earlyExit
        }
        guard var latestAuthorEnvelope = state.currentAuthorStep.envelope else {
            return AuthorVerifierSubgraphOutcome(
                finalToolResult: state.currentAuthorStep.toolResult,
                finalStatus: .completed,
                verificationRoundsExecuted: Tokens.zeroRounds,
                authorHandoffIDs: state.authorHandoffs,
                verifierHandoffIDs: state.verifierHandoffs,
                modifiedRelativePaths: state.accumulatedPaths
            )
        }

        for round in 1 ... maxVerificationRounds {
            let roundDecision = await executeSingleVerificationRound(
                round: round,
                latestAuthorEnvelope: &latestAuthorEnvelope,
                state: &state,
                bridge: bridge
            )
            if let terminalOutcome = roundDecision {
                return terminalOutcome
            }
        }

        return AuthorVerifierSubgraphOutcome(
            finalToolResult: state.currentAuthorStep.toolResult,
            finalStatus: latestAuthorEnvelope.status,
            verificationRoundsExecuted: maxVerificationRounds,
            authorHandoffIDs: state.authorHandoffs,
            verifierHandoffIDs: state.verifierHandoffs,
            modifiedRelativePaths: state.accumulatedPaths
        )
    }

    // MARK: - Исполнение одного раунда проверки и ремедиации

    private func executeSingleVerificationRound(
        round: Int,
        latestAuthorEnvelope: inout HandoffEnvelope,
        state: inout SubgraphAccumulator,
        bridge: AuthorVerifierRoundBridge
    ) async -> AuthorVerifierSubgraphOutcome? {
        let verificationBrief = Self.makeVerificationBrief(
            round: round,
            authorHandoffID: latestAuthorEnvelope.id,
            originalObjective: state.initialObjective
        )
        let verifierStep = await bridge.executeVerifierRound(verificationBrief, latestAuthorEnvelope, round)
        if let verEnv = verifierStep.envelope {
            state.verifierHandoffs.append(verEnv.id)
        }
        if verifierStep.wasCancelled || verifierStep.toolResult.isError {
            return AuthorVerifierSubgraphOutcome(
                finalToolResult: verifierStep.toolResult,
                finalStatus: .architecturalBlocker,
                verificationRoundsExecuted: round,
                authorHandoffIDs: state.authorHandoffs,
                verifierHandoffIDs: state.verifierHandoffs,
                modifiedRelativePaths: state.accumulatedPaths
            )
        }
        guard let verifierEnvelope = verifierStep.envelope else {
            return Self.makeApprovedOutcome(
                round: round,
                authorEnvelope: latestAuthorEnvelope,
                verifierEnvelope: nil,
                state: state
            )
        }
        return await resolveVerifierVerdict(
            round: round,
            verifierEnvelope: verifierEnvelope,
            latestAuthorEnvelope: &latestAuthorEnvelope,
            state: &state,
            bridge: bridge
        )
    }

    private func resolveVerifierVerdict(
        round: Int,
        verifierEnvelope: HandoffEnvelope,
        latestAuthorEnvelope: inout HandoffEnvelope,
        state: inout SubgraphAccumulator,
        bridge: AuthorVerifierRoundBridge
    ) async -> AuthorVerifierSubgraphOutcome? {
        switch verifierEnvelope.status {
        case .completed:
            return Self.makeApprovedOutcome(
                round: round,
                authorEnvelope: latestAuthorEnvelope,
                verifierEnvelope: verifierEnvelope,
                state: state
            )
        case .architecturalBlocker:
            return Self.makeBlockerOutcome(
                round: round,
                isMaxRoundsExhausted: false,
                activeEnvelope: verifierEnvelope,
                state: state
            )
        case .partial:
            if round >= maxVerificationRounds {
                let escalationEnv = await bridge.publishMaxRoundsBlockerEnvelope(
                    latestAuthorEnvelope,
                    verifierEnvelope,
                    maxVerificationRounds
                )
                if let escalationEnv {
                    state.verifierHandoffs.append(escalationEnv.id)
                }
                return Self.makeBlockerOutcome(
                    round: round,
                    isMaxRoundsExhausted: true,
                    activeEnvelope: escalationEnv ?? verifierEnvelope,
                    state: state
                )
            }
            let remediationBrief = Self.makeRemediationBrief(
                nextRound: round + 1,
                verifierHandoffID: verifierEnvelope.id,
                originalObjective: state.initialObjective
            )
            let updatedAuthorStep = await bridge.executeAuthorRound(
                remediationBrief,
                [verifierEnvelope.id],
                false
            )
            state.recordAuthorStep(updatedAuthorStep)
            if let updatedEnv = updatedAuthorStep.envelope {
                latestAuthorEnvelope = updatedEnv
            }
            return Self.checkEarlyAuthorExit(state: state, roundsExecuted: round)
        }
    }

    // MARK: - Форматирование брифов и итоговых отчётов приёмки

    private static func checkEarlyAuthorExit(
        state: SubgraphAccumulator,
        roundsExecuted: Int
    ) -> AuthorVerifierSubgraphOutcome? {
        let step = state.currentAuthorStep
        if step.wasCancelled || step.toolResult.isError {
            return AuthorVerifierSubgraphOutcome(
                finalToolResult: step.toolResult,
                finalStatus: .architecturalBlocker,
                verificationRoundsExecuted: roundsExecuted,
                authorHandoffIDs: state.authorHandoffs,
                verifierHandoffIDs: state.verifierHandoffs,
                modifiedRelativePaths: state.accumulatedPaths
            )
        }
        if step.envelope?.status == .architecturalBlocker {
            let blockerResult = AgentToolResult(
                toolCallID: step.toolResult.toolCallID,
                toolName: step.toolResult.toolName,
                content: step.toolResult.content,
                isError: true,
                modifiedRelativePaths: state.accumulatedPaths
            )
            return AuthorVerifierSubgraphOutcome(
                finalToolResult: blockerResult,
                finalStatus: .architecturalBlocker,
                verificationRoundsExecuted: roundsExecuted,
                authorHandoffIDs: state.authorHandoffs,
                verifierHandoffIDs: state.verifierHandoffs,
                modifiedRelativePaths: state.accumulatedPaths
            )
        }
        return nil
    }

    private static func makeVerificationBrief(
        round: Int,
        authorHandoffID: HandoffID,
        originalObjective: String
    ) -> String {
        "\(Tokens.verificationBriefHeader)\(round)\(Tokens.verificationBriefInfix)"
            + "\(authorHandoffID.displayTag)\(Tokens.verificationBriefInstructions)\(originalObjective)"
    }

    private static func makeRemediationBrief(
        nextRound: Int,
        verifierHandoffID: HandoffID,
        originalObjective: String
    ) -> String {
        "\(Tokens.remediationBriefHeader)\(nextRound)\(Tokens.remediationBriefInfix)"
            + "\(verifierHandoffID.displayTag)\(Tokens.remediationBriefInstructions)\(originalObjective)"
    }

    private static func makeApprovedOutcome(
        round: Int,
        authorEnvelope: HandoffEnvelope,
        verifierEnvelope: HandoffEnvelope?,
        state: SubgraphAccumulator
    ) -> AuthorVerifierSubgraphOutcome {
        let verifierSegment = verifierEnvelope.map {
            "\(Tokens.approvedVerifierInfix)\($0.id.displayTag) (\($0.headline))"
        } ?? ""
        let header = "\(Tokens.approvedHeaderPrefix)\(round)\(Tokens.approvedHeaderInfix)"
            + "\(authorEnvelope.id.displayTag)\(verifierSegment)"
        let combinedContent = "\(header)\(AgentToolTokens.paragraphSeparator)\(state.currentAuthorStep.toolResult.content)"
        let approvedResult = AgentToolResult(
            toolCallID: state.callID,
            toolName: AgentToolTokens.delegateSubagentToolName,
            content: combinedContent,
            isError: false,
            modifiedRelativePaths: state.accumulatedPaths
        )
        return AuthorVerifierSubgraphOutcome(
            finalToolResult: approvedResult,
            finalStatus: .completed,
            verificationRoundsExecuted: round,
            authorHandoffIDs: state.authorHandoffs,
            verifierHandoffIDs: state.verifierHandoffs,
            modifiedRelativePaths: state.accumulatedPaths
        )
    }

    private static func makeBlockerOutcome(
        round: Int,
        isMaxRoundsExhausted: Bool,
        activeEnvelope: HandoffEnvelope,
        state: SubgraphAccumulator
    ) -> AuthorVerifierSubgraphOutcome {
        let prefix = isMaxRoundsExhausted
            ? "\(Tokens.blockerMaxRoundsPrefix)\(round)\(Tokens.blockerClosingBracket)"
            : "\(Tokens.blockerHeaderPrefix)\(round)\(Tokens.blockerClosingBracket)"
        let risksSuffix = activeEnvelope.openRisks.isEmpty
            ? ""
            : "\(Tokens.risksSummaryHeader)\(activeEnvelope.openRisks.joined(separator: HarnessTokens.commaSeparator))"
        let content = "\(prefix)\(activeEnvelope.id.displayTag)\(Tokens.colonSpace)\(activeEnvelope.headline)"
            + "\(AgentToolTokens.newlineString)\(activeEnvelope.summary)\(risksSuffix)"
        let blockerResult = AgentToolResult(
            toolCallID: state.callID,
            toolName: AgentToolTokens.delegateSubagentToolName,
            content: content,
            isError: true,
            modifiedRelativePaths: state.accumulatedPaths
        )
        return AuthorVerifierSubgraphOutcome(
            finalToolResult: blockerResult,
            finalStatus: .architecturalBlocker,
            verificationRoundsExecuted: round,
            authorHandoffIDs: state.authorHandoffs,
            verifierHandoffIDs: state.verifierHandoffs,
            modifiedRelativePaths: state.accumulatedPaths
        )
    }
}
