// ABOUTME: AppComposition/LiveChatAndComposerPorts+SpeculativeRace.swift
// ROLE: Оркестрация живого хода в спекулятивном режиме Race 2x на изолированных APFS CoW-клонах с оценкой EvalJudgeGrader.
// BOUNDARIES: Запрещены публичные объявления (public), SwiftUI-вёрстка и мутация живого воркспейса до applyWinner.
// CONTEXT: Расширение LiveChatAndComposerPorts, запускающее SpeculativeRaceOrchestrator для проектных сессий.

import DesignSystem
import Domain
import EngineRuntime
import Foundation
import PresentationState

extension LiveChatAndComposerPorts {
    private enum RaceJudgeTokens {
        static let blockedByHookReason = "Blocked by hook"
        static let caseIDPrefix = "race-"
        static let criterionScopeID = "scoped_diff"
        static let criterionScopeTitle = "Actionable changes"
        static let criterionScopeQuestion = "Did the candidate produce meaningful, non-empty workspace changes?"
        static let criterionQualityID = "clean_execution"
        static let criterionQualityTitle = "Clean execution"
        static let criterionQualityQuestion = "Are the modified paths free of obvious mistakes or unrelated churn?"
        static let rubricCriteria: [EvalRubricCriterion] = [
            EvalRubricCriterion(
                id: criterionScopeID,
                title: criterionScopeTitle,
                question: criterionScopeQuestion,
                required: true
            ),
            EvalRubricCriterion(
                id: criterionQualityID,
                title: criterionQualityTitle,
                question: criterionQualityQuestion,
                required: false
            )
        ]
    }

    static func executeSpeculativeRaceTurn(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        context: TurnInputBuildContext
    ) async throws -> ChatTimelineSnapshot {
        let sessionID = context.manifest.sessionID
        let actorTag = context.submission.actorTag
        let turnInput = try await buildTurnOrchestrationInput(services: services, context: context)
        try await validateAndSubmitRacePrompt(services: services, context: context, turnInput: turnInput)

        var initialActivity = PipelineLiveActivityState(isMainAgentWorking: true)
        initialActivity.setActiveModule(.thinking, for: actorTag)
        coordinator.workbench?.orchestration.applyLiveActivity(initialActivity, for: sessionID)
        defer {
            coordinator.workbench?.orchestration.resetLiveActivity(for: sessionID)
        }

        let baseAuthority = context.manifest.authority
        let judgeScorer = await makeSpeculativeJudgeScorer(services: services, turnInput: turnInput)
        let hooks = SpeculativeRaceRunHooks(
            candidateRunner: { _, shadowRootURL in
                try await services.turnOrchestrator.executeSpeculativeCandidateTurn(
                    input: turnInput,
                    shadowRootURL: shadowRootURL,
                    baseAuthority: baseAuthority,
                    activeShadowRootsProvider: { [orchestrator = services.speculativeRaceOrchestrator] sid in
                        await orchestrator.activeCloneRootPaths(for: sid)
                    }
                )
            },
            verificationRunner: nil,
            judgeScorer: judgeScorer
        )
        _ = try await services.speculativeRaceOrchestrator.startRace(
            sessionID: sessionID,
            liveWorkspaceRootURL: baseAuthority.rootDirectoryURL,
            promptSummary: turnInput.prompt,
            hooks: hooks
        )

        return try await buildTimelineSnapshot(
            services: services,
            coordinator: coordinator,
            sessionID: sessionID,
            actorTag: actorTag
        )
    }

    private static func validateAndSubmitRacePrompt(
        services: RuntimeServiceGraph,
        context: TurnInputBuildContext,
        turnInput: RuntimeTurnOrchestrationInput
    ) async throws {
        let actorTag = context.submission.actorTag
        let thinkingChain = turnInput.modelCatalog.resolvedActiveChain(for: actorTag, module: .thinking)
        guard !thinkingChain.isEmpty else {
            throw LiveCompositionError.turnFailed(
                AppStrings.diagnosticMessage(.llmNoModelConfigured, manager: services.languageManager)
            )
        }
        let promptResult = try await services.kernel.submitUserPrompt(
            turnInput.prompt,
            sessionID: context.manifest.sessionID,
            eventID: context.submission.id,
            attachments: turnInput.attachments,
            mentions: turnInput.mentions,
            slashCommandSlug: context.parsedSlash.explicitDescriptor?.slug,
            actorTag: actorTag,
            activeHookTileIDs: turnInput.activeHookTileIDs,
            customHooks: turnInput.customHooks,
            emitOfflineAcknowledgementLog: false
        )
        guard promptResult.decisions.allSatisfy(\.isAllowed) else {
            let reason = promptResult.decisions.first(where: { !$0.isAllowed })?.reason
                ?? RaceJudgeTokens.blockedByHookReason
            throw LiveCompositionError.turnFailed(reason)
        }
    }

    @concurrent
    private static func loadJudgeAPIKeyOffMainActor(
        keychainStore: any LLMKeychainStoring,
        modelID: UUID
    ) async -> String? {
        try? keychainStore.loadAPIKey(forModelID: modelID)?.trimmedNonEmpty
    }

    private static func makeSpeculativeJudgeScorer(
        services: RuntimeServiceGraph,
        turnInput: RuntimeTurnOrchestrationInput
    ) async -> SpeculativeRaceOrchestrator.JudgeScorer? {
        let thinkingModel = turnInput.modelCatalog
            .resolvedActiveChain(for: turnInput.actorTag, module: .thinking)
            .first
        let decisionModel = turnInput.modelCatalog
            .resolvedActiveChain(for: turnInput.actorTag, module: .decision)
            .first
        let grader = EvalJudgeGrader()
        guard let candidateModelID = thinkingModel?.modelIdentifier,
              let judgeModel = decisionModel,
              (try? grader.validateJudgeSelection(
                  candidateModel: candidateModelID,
                  judgeModel: judgeModel.modelIdentifier,
                  allowSelfJudge: false
              )) != nil,
              let apiKey = await loadJudgeAPIKeyOffMainActor(
                  keychainStore: services.llmKeychainStore,
                  modelID: judgeModel.id
              )
        else {
            return nil
        }

        let llmClient = services.turnOrchestrator.llmClient
        let promptSummary = turnInput.prompt
        return { label, delta, verificationStatus in
            await scoreCandidateWithJudge(
                label: label,
                delta: delta,
                verificationStatus: verificationStatus,
                context: JudgeScoringContext(
                    grader: grader,
                    llmClient: llmClient,
                    judgeModel: judgeModel,
                    apiKey: apiKey,
                    promptSummary: promptSummary
                )
            )
        }
    }

    private struct JudgeScoringContext: Sendable {
        let grader: EvalJudgeGrader
        let llmClient: any LLMStreamingClientProtocol
        let judgeModel: LLMModelDescriptor
        let apiKey: String
        let promptSummary: String
    }

    private static func scoreCandidateWithJudge(
        label: String,
        delta: ShadowExecutionDelta,
        verificationStatus: SpeculativeRaceVerificationStatus,
        context: JudgeScoringContext
    ) async -> Double? {
        let traceSummary = [
            "Candidate \(label)",
            "Verification: \(verificationStatus.rawValue)",
            "Created: \(delta.createdRelativePaths.joined(separator: ", "))",
            "Modified: \(delta.modifiedRelativePaths.joined(separator: ", "))",
            "Deleted: \(delta.deletedRelativePaths.joined(separator: ", "))"
        ].joined(separator: "\n")
        let rubricPrompt = context.grader.buildBinaryRubricPrompt(
            casePrompt: context.promptSummary,
            traceSummary: traceSummary,
            criteria: RaceJudgeTokens.rubricCriteria
        )
        let request = LLMChatRequest(
            model: context.judgeModel,
            apiKey: context.apiKey,
            messages: [LLMChatMessage(role: .user, content: rubricPrompt)]
        )
        var rawResponse = ""
        do {
            for try await chunk in context.llmClient.streamChat(request: request) {
                rawResponse.append(chunk)
            }
            let verdict = try context.grader.gradeOffline(
                caseID: "\(RaceJudgeTokens.caseIDPrefix)\(label)",
                judgeModelIdentifier: context.judgeModel.modelIdentifier,
                criteria: RaceJudgeTokens.rubricCriteria,
                rawJSON: rawResponse
            )
            return verdict.rubricScore
        } catch {
            return nil
        }
    }
}
