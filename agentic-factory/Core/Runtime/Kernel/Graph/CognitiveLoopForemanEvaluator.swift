//
//  CognitiveLoopForemanEvaluator.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel/Graph
//  Единый Sendable-гейт прерывания регрессионных циклов ошибок (Foreman) поверх Decisions API для Graph [EXC] и Loop (SDD con-runtime-decisions-api AC-7 / 100% DRY / SRP / Sendable / Zero Magic)
//

import Foundation

/// Значимое состояние трекера последовательных ошибок и затронутых файлов внутри итеративного контура (`Graph [EXC]` или `Loop` — `AC-7`).
nonisolated public struct ForemanTrackerState: Sendable, Equatable {
    private enum Limits {
        static let maxRecentErrorSnippets = 2
        static let maxSnippetCharacters = 600
        static let toolErrorSeparator = " | "
    }

    public private(set) var consecutiveErrorIterations: Int = 0
    public private(set) var recentErrorSnippets: [String] = []
    public private(set) var touchedFilePaths: [String] = []

    public init() {}

    /// Фиксирует результаты инструментов за завершённую итерацию:
    /// сбрасывает `consecutiveErrorIterations = 0`, если ни один инструмент не вернул `isError == true`.
    public mutating func recordIterationToolResults(_ toolResults: [AgentToolResult]) {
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
        }.joined(separator: Limits.toolErrorSeparator)
        let boundedSnippet = String(combinedErrorText.prefix(Limits.maxSnippetCharacters))
        recentErrorSnippets.append(boundedSnippet)
        if recentErrorSnippets.count > Limits.maxRecentErrorSnippets {
            recentErrorSnippets.removeFirst(recentErrorSnippets.count - Limits.maxRecentErrorSnippets)
        }
    }

    /// Сбрасывает счётчик последовательных ошибок после срабатывания проверки `Foreman` (`AC-7`).
    public mutating func resetConsecutiveErrorCounter() {
        consecutiveErrorIterations = 0
    }
}

/// Директива `CognitiveLoopForemanEvaluator` по итогам оценки регрессионной петли ошибок (`AC-7`).
nonisolated public enum ForemanEvaluationDirective: Sendable, Equatable {
    case continueExecution
    case abortTrajectory(reason: String, completedStep: ConversationAgentStepItem?)
}

/// Единый `Sendable`-аудитор регрессионных циклов (`Foreman`), разделяемый между `CognitiveExecutionNodeRunner` и `AgentReActLoopRunner` (`AC-7`, `100% DRY`).
///
/// **Why & How:**
/// Когда агент получает `>= 2` итераций с ошибками подряд и в сессии активна цепочка `[DEC]`, `Foreman` отправляет компактный срез
/// (`OBJECTIVE`, `TOUCHED_FILES`, `CONSECUTIVE_ERRORS`) в `Decisions API` (`0` выходных токенов).
/// При деградации прогресса (`is_making_progress < 0.30`) или уверенном решении `abort_and_replan` (`confidence >= 0.60`)
/// возвращает `.abortTrajectory`, позволяя в `Graph` вернуть `.architecturalBlocker` в `[THK]`, а в `Loop` дописать
/// директиву смены стратегии в последний `tool_result` с `100%` сохранением серверного префиксного KV-кэша.
nonisolated public struct CognitiveLoopForemanEvaluator: Sendable {
    private enum Tokens {
        static let maxObjectiveCharacters = 1_000
        static let unspecifiedObjectivePlaceholder = "(unspecified objective)"
        static let noTouchedFilesPlaceholder = "(none)"
        static let fileListSeparator = ", "
        static let newline = "\n"

        static let objectiveHeader = "OBJECTIVE: "
        static let touchedFilesHeader = "TOUCHED_FILES: "
        static let consecutiveErrorsHeader = "CONSECUTIVE_ERRORS:"
        static let numberedBulletSeparator = ". "

        static let progressInstructions = "The agent's recent tool calls are making measurable progress toward resolving the underlying problem rather than repeating a failing trajectory."
        static let progressTrueDescription = "Each step narrowed down or fixed a distinct error."
        static let progressFalseDescription = "The agent is stuck repeating failing edits or commands without resolving the root cause."

        static let actionInstructions = "Select whether the agent should continue local fixing or abort the current trajectory to replan."
        static let continueFixingCriterion = "Errors are localized and converging toward a working solution."
        static let abortAndReplanCriterion = "Trajectory is regressing or looping on repeated errors and requires a strategy reset or architectural replan."

        static let foremanStepTargetLabel = "Foreman Loop Gate"
        static let defaultNeutralProbability = 1.0

        static let abortReasonPrefix = "Regression loop detected by [DEC] Foreman (action="
        static let abortReasonConfidenceMid = ", confidence="
        static let abortReasonProgressMid = ", progress_probability="
        static let abortReasonSuffix = ")."

        static let loopResetPrefix = "\n\n[DEC Foreman — Strategy Reset Required]: "
        static let loopResetSuffix = " Stop repeating the failing command/edit and reformulate your approach or inspect the root cause first."
    }

    private let decisionsExecutor: DecisionsChainExecutor

    public init(decisionsExecutor: DecisionsChainExecutor) {
        self.decisionsExecutor = decisionsExecutor
    }

    /// Проверяет порог последовательных ошибок и при необходимости выполняет оценку траектории через `DecisionsChainExecutor` (`AC-7`).
    public func evaluateIfNeeded(
        sessionID: UUID = UUID(),
        actorTag: AgentActorTag,
        returnModule: AgentModelModuleKind,
        objectiveSummary: String,
        decisionChain: [LLMModelDescriptor],
        state: inout ForemanTrackerState,
        onActiveModuleChanged: (@MainActor @Sendable (AgentModelModuleKind) -> Void)? = nil,
        onStepStarted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)? = nil,
        onStepCompleted: (@MainActor @Sendable (ConversationAgentStepItem) -> Void)? = nil,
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
        let questions: [String: LLMDecisionQuestionPayload] = [
            DecisionsAPITokens.foremanProgressQuestionKey: .noul(
                instructions: Tokens.progressInstructions,
                trueDescription: Tokens.progressTrueDescription,
                falseDescription: Tokens.progressFalseDescription
            ),
            DecisionsAPITokens.foremanActionQuestionKey: .choice(
                instructions: Tokens.actionInstructions,
                criteria: [
                    DecisionsAPITokens.foremanOptionContinueFixing: Tokens.continueFixingCriterion,
                    DecisionsAPITokens.foremanOptionAbortAndReplan: Tokens.abortAndReplanCriterion
                ]
            )
        ]

        await onActiveModuleChanged?(.decision)
        let outcome = await decisionsExecutor.evaluateWithFallback(
            sessionID: sessionID,
            actorTag: actorTag,
            moduleKind: .decision,
            chain: decisionChain,
            inputText: inputText,
            questions: questions,
            onLogEmitted: onLogEmitted,
            onStepTelemetryEmitted: onStepTelemetryEmitted
        )
        await onActiveModuleChanged?(returnModule)

        guard case let .success(response, _, durationMilliseconds) = outcome else {
            return .continueExecution
        }

        let progressProbability: Double = if case let .noul(prob, _) = response.answers[DecisionsAPITokens.foremanProgressQuestionKey] {
            prob
        } else {
            Tokens.defaultNeutralProbability
        }

        let (selectedAction, actionConfidence): (String, Double) = if case let .choice(selected, _, confidence) = response.answers[DecisionsAPITokens.foremanActionQuestionKey] {
            (selected.trimmingCharacters(in: .whitespacesAndNewlines), confidence)
        } else {
            (DecisionsAPITokens.foremanOptionContinueFixing, 0.0)
        }

        let shouldAbort = (selectedAction == DecisionsAPITokens.foremanOptionAbortAndReplan
            && actionConfidence >= DecisionsAPITokens.foremanAbortActionConfidenceThreshold)
            || (progressProbability < DecisionsAPITokens.foremanMinProgressProbabilityThreshold)

        guard shouldAbort else {
            return .continueExecution
        }

        let reason = "\(Tokens.abortReasonPrefix)\(selectedAction)\(Tokens.abortReasonConfidenceMid)\(DecisionsAPITokens.formatProbability(actionConfidence))\(Tokens.abortReasonProgressMid)\(DecisionsAPITokens.formatProbability(progressProbability))\(Tokens.abortReasonSuffix)"
        let completedStep = ConversationAgentStepItem.cognitiveNodeStep(
            id: UUID(),
            module: .decision,
            targetLabel: Tokens.foremanStepTargetLabel,
            durationMilliseconds: durationMilliseconds,
            status: .warning,
            detailContent: "\(inputText)\(AgentToolTokens.cognitiveStepDetailSeparator)\(reason)"
        )
        await onStepStarted?(completedStep)
        await onStepCompleted?(completedStep)

        return .abortTrajectory(reason: reason, completedStep: completedStep)
    }

    /// Формирует детерминированную директиву сброса стратегии для дозаписи в завершающий `tool_result` линейного цикла `Loop` (`100%` KV-cache safe — `AC-7`).
    public static func formatLoopStrategyResetDirective(reason: String) -> String {
        "\(Tokens.loopResetPrefix)\(reason)\(Tokens.loopResetSuffix)"
    }

    private static func buildForemanInputState(
        objectiveSummary: String,
        touchedFiles: [String],
        errorSnippets: [String]
    ) -> String {
        let trimmedObjective = objectiveSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        let boundedObjective = trimmedObjective.isEmpty
            ? Tokens.unspecifiedObjectivePlaceholder
            : String(trimmedObjective.prefix(Tokens.maxObjectiveCharacters))
        let filesSummary = touchedFiles.isEmpty
            ? Tokens.noTouchedFilesPlaceholder
            : touchedFiles.joined(separator: Tokens.fileListSeparator)

        var lines: [String] = [
            "\(Tokens.objectiveHeader)\(boundedObjective)",
            "\(Tokens.touchedFilesHeader)\(filesSummary)",
            Tokens.consecutiveErrorsHeader
        ]
        for (index, snippet) in errorSnippets.enumerated() {
            lines.append("\(index + 1)\(Tokens.numberedBulletSeparator)\(snippet)")
        }
        return lines.joined(separator: Tokens.newline)
    }
}
