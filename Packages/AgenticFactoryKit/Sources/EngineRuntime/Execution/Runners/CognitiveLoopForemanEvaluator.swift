// ABOUTME: EngineRuntime/Execution/Runners/CognitiveLoopForemanEvaluator.swift
// ROLE: Единый Sendable-гейт прерывания регрессионных циклов ошибок (Foreman) поверх Decisions API для Graph Execute и Loop.
// BOUNDARIES: Nonisolated-структура; запрещены генеративные текстовые запросы, прямое изменение истории чата и UI-зависимости (@MainActor, AppStrings).
// CONTEXT: Интегрирован в AgentReActLoopRunner+ToolExecution и CognitiveExecutionNodeRunner для раннего останова зацикленных ошибок инструментов.

package import Domain
import Foundation

/// Типизированные лимиты и маркеры аудитора регрессионных петель `Foreman` (`Zero-Hardcode`).
package enum ForemanEvaluatorTokens: Sendable {
    package static let maxRecentErrorSnippets = 2
    package static let maxSnippetCharacters = 600
    package static let toolErrorSeparator = " | "

    package static let maxObjectiveCharacters = 1000
    package static let unspecifiedObjectivePlaceholder = "(unspecified objective)"
    package static let noTouchedFilesPlaceholder = "(none)"
    package static let fileListSeparator = HarnessTokens.commaSeparator
    package static let newline = AgentToolTokens.newlineString

    package static let objectiveHeader = "OBJECTIVE: "
    package static let touchedFilesHeader = "TOUCHED_FILES: "
    package static let consecutiveErrorsHeader = "CONSECUTIVE_ERRORS:"
    package static let numberedBulletSeparator = ". "

    package static let progressInstructions = "The agent's recent tool calls are making measurable progress toward resolving the underlying problem rather than repeating a failing trajectory."
    package static let progressTrueDescription = "Each step narrowed down or fixed a distinct error."
    package static let progressFalseDescription = "The agent is stuck repeating failing edits or commands without resolving the root cause."

    package static let actionInstructions = "Select whether the agent should continue local fixing or abort the current trajectory to replan."
    package static let continueFixingCriterion = "Errors are localized and converging toward a working solution."
    package static let abortAndReplanCriterion = "Trajectory is regressing or looping on repeated errors and requires a strategy reset or architectural replan."

    package static let foremanStepTargetLabel = "Foreman Loop Gate"
    package static let defaultNeutralProbability = 1.0

    package static let abortReasonPrefix = "Regression loop detected by Decide Foreman (action="
    package static let abortReasonConfidenceMid = ", confidence="
    package static let abortReasonProgressMid = ", progress_probability="
    package static let abortReasonSuffix = ")."

    package static let loopResetPrefix = "\n\n[DEC Foreman — Strategy Reset Required]: "
    package static let loopResetSuffix = " Stop repeating the failing command/edit and reformulate your approach or inspect the root cause first."
    package static let lessonTitlePrefix = "Foreman loop abort: "
    package static let lessonRulePrefix = "Avoid repeating failing loop: "
}

/// Состояние трекера последовательных ошибок и затронутых файлов внутри итеративного контура (`Graph Execute` или
/// `Loop`).
struct ForemanTrackerState: Sendable, Equatable {
    private(set) var consecutiveErrorIterations: Int = 0
    private(set) var recentErrorSnippets: [String] = []
    private(set) var touchedFilePaths: [String] = []

    /// Фиксирует результаты инструментов за завершённую итерацию и сбрасывает счётчик при отсутствии ошибок.
    mutating func recordIterationToolResults(_ toolResults: [AgentToolResult]) {
        guard !toolResults.isEmpty else { return }

        for result in toolResults {
            for path in result.modifiedRelativePaths where !touchedFilePaths.contains(path) {
                touchedFilePaths.append(path)
            }
        }

        let failingResults = toolResults.filter(\.isError)
        guard !failingResults.isEmpty else {
            consecutiveErrorIterations = 0
            recentErrorSnippets.removeAll()
            return
        }

        consecutiveErrorIterations += 1
        let combinedErrorText = failingResults.map { result in
            "[\(result.toolName)] \(result.content.trimmingCharacters(in: .whitespacesAndNewlines))"
        }.joined(separator: ForemanEvaluatorTokens.toolErrorSeparator)
        let boundedSnippet = String(combinedErrorText.prefix(ForemanEvaluatorTokens.maxSnippetCharacters))
        recentErrorSnippets.append(boundedSnippet)
        if recentErrorSnippets.count > ForemanEvaluatorTokens.maxRecentErrorSnippets {
            recentErrorSnippets.removeFirst(recentErrorSnippets.count - ForemanEvaluatorTokens.maxRecentErrorSnippets)
        }
    }

    /// Сбрасывает счётчик последовательных ошибок после запуска проверки `Foreman`.
    mutating func resetConsecutiveErrorCounter() {
        consecutiveErrorIterations = 0
    }
}

/// Директива `CognitiveLoopForemanEvaluator` по итогам оценки регрессионной петли ошибок.
enum ForemanEvaluationDirective: Sendable, Equatable {
    case continueExecution
    case abortTrajectory(reason: String, completedStep: ConversationAgentStepItem?)
}

/// Единый `Sendable`-аудитор регрессионных циклов (`Foreman`), разделяемый между `CognitiveExecutionNodeRunner` и
/// `AgentReActLoopRunner` (`100% DRY`).
struct CognitiveLoopForemanEvaluator: Sendable {
    private let decisionsExecutor: DecisionsChainExecutor

    init(decisionsExecutor: DecisionsChainExecutor) {
        self.decisionsExecutor = decisionsExecutor
    }

    /// Проверяет порог последовательных ошибок и при необходимости выполняет оценку траектории через
    /// `DecisionsChainExecutor`.
    func evaluateIfNeeded(
        sessionID: UUID = UUID(),
        actorTag: AgentActorTag,
        returnModule: AgentModelModuleKind,
        objectiveSummary: String,
        decisionChain: [LLMModelDescriptor],
        state: inout ForemanTrackerState,
        onActiveModuleChanged: (@Sendable (AgentModelModuleKind) async -> Void)? = nil,
        onStepStarted: (@Sendable (ConversationAgentStepItem) async -> Void)? = nil,
        onStepCompleted: (@Sendable (ConversationAgentStepItem) async -> Void)? = nil,
        onLogEmitted: (@Sendable (AgentRuntimeLogRecord) async -> Void)? = nil,
        onStepTelemetryEmitted: (@Sendable (CognitiveStepTelemetryReport) async -> Void)? = nil
    ) async -> ForemanEvaluationDirective {
        guard state.consecutiveErrorIterations >= DecisionsAPITokens.foremanConsecutiveErrorTriggerCount,
              !decisionChain.isEmpty else {
            return .continueExecution
        }

        let capturedErrors = state.recentErrorSnippets
        let capturedFiles = state.touchedFilePaths
        state.resetConsecutiveErrorCounter()

        let inputText = Self.buildForemanInputState(
            objectiveSummary: objectiveSummary,
            touchedFiles: capturedFiles,
            errorSnippets: capturedErrors
        )

        await onActiveModuleChanged?(.decision)
        let outcome = await decisionsExecutor.evaluateWithFallback(
            sessionID: sessionID,
            actorTag: actorTag,
            moduleKind: .decision,
            chain: decisionChain,
            inputText: inputText,
            questions: Self.foremanQuestions(),
            onLogEmitted: onLogEmitted,
            onStepTelemetryEmitted: onStepTelemetryEmitted
        )
        await onActiveModuleChanged?(returnModule)

        guard case let .success(response, _, durationMilliseconds) = outcome,
              let reason = Self.evaluateAbortReason(from: response) else {
            return .continueExecution
        }

        let completedStep = ConversationAgentStepItem.makeCognitiveNodeStep(
            id: UUID(),
            module: .decision,
            targetLabel: ForemanEvaluatorTokens.foremanStepTargetLabel,
            durationMilliseconds: durationMilliseconds,
            status: .warning,
            detailContent: "\(inputText)\(AgentToolTokens.cognitiveStepDetailSeparator)\(reason)"
        )
        await onStepStarted?(completedStep)
        await onStepCompleted?(completedStep)

        return .abortTrajectory(reason: reason, completedStep: completedStep)
    }

    private static func foremanQuestions() -> [String: LLMDecisionQuestionPayload] {
        [
            DecisionsAPITokens.foremanProgressQuestionKey: .noul(
                instructions: ForemanEvaluatorTokens.progressInstructions,
                trueDescription: ForemanEvaluatorTokens.progressTrueDescription,
                falseDescription: ForemanEvaluatorTokens.progressFalseDescription
            ),
            DecisionsAPITokens.foremanActionQuestionKey: .choice(
                instructions: ForemanEvaluatorTokens.actionInstructions,
                criteria: [
                    DecisionsAPITokens.foremanOptionContinueFixing: ForemanEvaluatorTokens.continueFixingCriterion,
                    DecisionsAPITokens.foremanOptionAbortAndReplan: ForemanEvaluatorTokens.abortAndReplanCriterion
                ]
            )
        ]
    }

    private static func evaluateAbortReason(from response: LLMDecisionsResponse) -> String? {
        let progressProbability: Double = if case let .noul(prob, _) = response
            .answers[DecisionsAPITokens.foremanProgressQuestionKey] {
            prob
        } else {
            ForemanEvaluatorTokens.defaultNeutralProbability
        }

        let (selectedAction, actionConfidence): (String, Double) = if case let .choice(
            selected,
            _,
            confidence
        ) = response.answers[DecisionsAPITokens.foremanActionQuestionKey] {
            (selected.trimmingCharacters(in: .whitespacesAndNewlines), confidence)
        } else {
            (DecisionsAPITokens.foremanOptionContinueFixing, 0.0)
        }

        let shouldAbort = (selectedAction == DecisionsAPITokens.foremanOptionAbortAndReplan
            && actionConfidence >= DecisionsAPITokens.foremanAbortActionConfidenceThreshold)
            || (progressProbability < DecisionsAPITokens.foremanMinProgressProbabilityThreshold)

        guard shouldAbort else { return nil }
        return "\(ForemanEvaluatorTokens.abortReasonPrefix)\(selectedAction)\(ForemanEvaluatorTokens.abortReasonConfidenceMid)\(DecisionsAPITokens.formatProbability(actionConfidence))\(ForemanEvaluatorTokens.abortReasonProgressMid)\(DecisionsAPITokens.formatProbability(progressProbability))\(ForemanEvaluatorTokens.abortReasonSuffix)"
    }

    /// Формирует директиву сброса стратегии для дозаписи в завершающий `tool_result` линейного цикла `Loop` с
    /// сохранением префиксного KV-кэша.
    static func formatLoopStrategyResetDirective(reason: String) -> String {
        "\(ForemanEvaluatorTokens.loopResetPrefix)\(reason)\(ForemanEvaluatorTokens.loopResetSuffix)"
    }

    /// Формирует кандидата проектного урока из прерванной траектории `Foreman` без выполнения I/O.
    static func makeLessonCandidate(
        objectiveSummary: String,
        reason: String,
        state: ForemanTrackerState
    ) -> ProjectLessonRecord {
        let cleanedObjective = objectiveSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        let titleSubject = cleanedObjective.isEmpty
            ? ForemanEvaluatorTokens.unspecifiedObjectivePlaceholder
            : cleanedObjective
        let symptomText = state.recentErrorSnippets.isEmpty
            ? reason
            : state.recentErrorSnippets.joined(separator: ForemanEvaluatorTokens.toolErrorSeparator)
        let latestError = state.recentErrorSnippets.last ?? reason
        let guardrailRule = "\(ForemanEvaluatorTokens.lessonRulePrefix)\(latestError)"
        return ProjectLessonRecord(
            title: "\(ForemanEvaluatorTokens.lessonTitlePrefix)\(titleSubject)",
            symptom: symptomText,
            guardrailRule: guardrailRule,
            scopedModuleIDs: state.touchedFilePaths,
            source: .foremanAbort,
            status: .pendingReview
        )
    }

    private static func buildForemanInputState(
        objectiveSummary: String,
        touchedFiles: [String],
        errorSnippets: [String]
    ) -> String {
        let trimmedObjective = objectiveSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        let boundedObjective = trimmedObjective.isEmpty
            ? ForemanEvaluatorTokens.unspecifiedObjectivePlaceholder
            : String(trimmedObjective.prefix(ForemanEvaluatorTokens.maxObjectiveCharacters))
        let filesSummary = touchedFiles.isEmpty
            ? ForemanEvaluatorTokens.noTouchedFilesPlaceholder
            : touchedFiles.joined(separator: ForemanEvaluatorTokens.fileListSeparator)

        var lines: [String] = [
            "\(ForemanEvaluatorTokens.objectiveHeader)\(boundedObjective)",
            "\(ForemanEvaluatorTokens.touchedFilesHeader)\(filesSummary)",
            ForemanEvaluatorTokens.consecutiveErrorsHeader
        ]
        for (index, snippet) in errorSnippets.enumerated() {
            lines.append("\(index + 1)\(ForemanEvaluatorTokens.numberedBulletSeparator)\(snippet)")
        }
        return lines.joined(separator: ForemanEvaluatorTokens.newline)
    }
}
