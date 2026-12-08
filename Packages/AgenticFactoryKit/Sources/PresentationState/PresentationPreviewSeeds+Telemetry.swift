// ABOUTME: PresentationState/PresentationPreviewSeeds+Telemetry.swift
// ROLE: Детерминированные демо-данные телеметрии ходов и шагов для превью OrchestrationStore.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit/Engine*, файловый ввод-вывод и случайные идентификаторы.
// CONTEXT: Расширение PresentationPreviewSeeds, разгружающее PresentationPreviewSeeds+OrchestrationAndInspector.

package import Domain
package import Foundation

package extension PresentationPreviewSeeds {
    private enum TelemetryPreviewTokens {
        static let projectName = "agentic-factory"
        static let promptOne = "Design isolated @Observable stores for Phase 3A."
        static let promptTwo = "Add Swift Charts stacked bars and model rings"
        static let promptThree = "Verify unit tests and audit DAG"
        static let opusModelID = "anthropic/claude-opus-4.5"
        static let opusModelTitle = "Claude Opus 4.5"
        static let gptModelID = "openai/gpt-4.1"
        static let gptModelTitle = "GPT-4.1"
        static let deepseekModelID = "deepseek/deepseek-chat"
        static let deepseekModelTitle = "DeepSeek V3"
        static let prefixHash = "sha256:9f86d081884c7d65"
        static let turnOneID = UUID(uuidString: "55555555-5555-4555-8555-555555555501") ?? UUID()
        static let turnTwoID = UUID(uuidString: "55555555-5555-4555-8555-555555555511") ?? UUID()
        static let turnThreeID = UUID(uuidString: "55555555-5555-4555-8555-555555555512") ?? UUID()
        static let stepOneID = UUID(uuidString: "55555555-5555-4555-8555-555555555502") ?? UUID()
        static let stepTwoID = UUID(uuidString: "55555555-5555-4555-8555-555555555503") ?? UUID()
        static let stepThreeID = UUID(uuidString: "55555555-5555-4555-8555-555555555504") ?? UUID()
        static let subagentStepID = UUID(uuidString: "55555555-5555-4555-8555-555555555505") ?? UUID()
    }

    private enum TelemetryPreviewMetrics {
        static let turnThreeIndex = 3
        static let systemPromptTokens = 520
        static let declaredToolCount = 8
        static let branchIsolatedSavedTokens = 420
        static let progressiveDisclosureSavedTokens = 960
        static let readCacheSavedTokens = 310
        static let compactedMessagesCount = 4
        static let compactionSavedTokens = 540
        static let stepOneInput = 2400
        static let stepOneOutput = 640
        static let stepOneCached = 1800
        static let stepOneReasoning = 220
        static let stepOneTTFT = 310
        static let stepOneDuration = 1420
        static let stepTwoInput = 4800
        static let stepTwoOutput = 920
        static let stepTwoCached = 3600
        static let stepTwoReasoning = 180
        static let stepTwoTTFT = 240
        static let stepTwoDuration = 1850
        static let stepTwoToolDuration = 340
        static let stepThreeInput = 6200
        static let stepThreeOutput = 1150
        static let stepThreeCached = 5100
        static let stepThreeTTFT = 190
        static let stepThreeDuration = 1640
        static let stepThreeToolDuration = 420
        static let subagentInput = 3100
        static let subagentOutput = 780
        static let subagentCached = 2400
        static let subagentTTFT = 210
        static let subagentDuration = 1180
        static let subagentToolDuration = 260
    }

    private struct TelemetryStepSeedSpec {
        let id: UUID
        let turnID: UUID
        let turnIndex: Int
        let stepIndex: Int
        let prompt: String
        let actor: AgentActorTag
        let module: AgentModelModuleKind
        let modelID: String
        let modelName: String
        let input: Int
        let output: Int
        let cached: Int
        let reasoning: Int
        let ttft: Int
        let duration: Int
        let toolDuration: Int
        let toolFailures: Int
        let bust: AgentCacheBustReason
    }

    static let sampleSessionTelemetry: AgentSessionTelemetrySnapshot = sampleTelemetryByAgent[.defaultRoot] ?? .empty(
        sessionID: projectSessionID,
        agentActor: .defaultRoot
    )

    static let sampleTelemetryByAgent: [AgentActorTag: AgentSessionTelemetrySnapshot] = buildSampleTelemetryByAgent()

    private static func buildSampleTelemetryByAgent() -> [AgentActorTag: AgentSessionTelemetrySnapshot] {
        let mainSteps = buildMainAgentTelemetrySteps()
        let subagentSteps = buildSubagentTelemetrySteps()
        return [
            .defaultRoot: AgentSessionTelemetrySnapshot.rebuilding(
                sessionID: projectSessionID,
                agentActor: .defaultRoot,
                from: mainSteps
            ),
            AgentInstanceID(roleSlug: "explorer"): AgentSessionTelemetrySnapshot.rebuilding(
                sessionID: projectSessionID,
                agentActor: AgentInstanceID(roleSlug: "explorer"),
                from: subagentSteps
            )
        ]
    }

    private static func buildMainAgentTelemetrySteps() -> [AgentTelemetryStepRecord] {
        [makeMainStepOne(), makeMainStepTwo(), makeMainStepThree()]
    }

    private static func makeMainStepOne() -> AgentTelemetryStepRecord {
        makeTelemetryStep(
            TelemetryStepSeedSpec(
                id: TelemetryPreviewTokens.stepOneID,
                turnID: TelemetryPreviewTokens.turnOneID,
                turnIndex: 1,
                stepIndex: 1,
                prompt: TelemetryPreviewTokens.promptOne,
                actor: .defaultRoot,
                module: .thinking,
                modelID: TelemetryPreviewTokens.opusModelID,
                modelName: TelemetryPreviewTokens.opusModelTitle,
                input: TelemetryPreviewMetrics.stepOneInput,
                output: TelemetryPreviewMetrics.stepOneOutput,
                cached: TelemetryPreviewMetrics.stepOneCached,
                reasoning: TelemetryPreviewMetrics.stepOneReasoning,
                ttft: TelemetryPreviewMetrics.stepOneTTFT,
                duration: TelemetryPreviewMetrics.stepOneDuration,
                toolDuration: 0,
                toolFailures: 0,
                bust: .coldStart
            )
        )
    }

    private static func makeMainStepTwo() -> AgentTelemetryStepRecord {
        makeTelemetryStep(
            TelemetryStepSeedSpec(
                id: TelemetryPreviewTokens.stepTwoID,
                turnID: TelemetryPreviewTokens.turnTwoID,
                turnIndex: 2,
                stepIndex: 1,
                prompt: TelemetryPreviewTokens.promptTwo,
                actor: .defaultRoot,
                module: .decision,
                modelID: TelemetryPreviewTokens.gptModelID,
                modelName: TelemetryPreviewTokens.gptModelTitle,
                input: TelemetryPreviewMetrics.stepTwoInput,
                output: TelemetryPreviewMetrics.stepTwoOutput,
                cached: TelemetryPreviewMetrics.stepTwoCached,
                reasoning: TelemetryPreviewMetrics.stepTwoReasoning,
                ttft: TelemetryPreviewMetrics.stepTwoTTFT,
                duration: TelemetryPreviewMetrics.stepTwoDuration,
                toolDuration: TelemetryPreviewMetrics.stepTwoToolDuration,
                toolFailures: 0,
                bust: .none
            )
        )
    }

    private static func makeMainStepThree() -> AgentTelemetryStepRecord {
        makeTelemetryStep(
            TelemetryStepSeedSpec(
                id: TelemetryPreviewTokens.stepThreeID,
                turnID: TelemetryPreviewTokens.turnThreeID,
                turnIndex: TelemetryPreviewMetrics.turnThreeIndex,
                stepIndex: 1,
                prompt: TelemetryPreviewTokens.promptThree,
                actor: .defaultRoot,
                module: .execution,
                modelID: TelemetryPreviewTokens.deepseekModelID,
                modelName: TelemetryPreviewTokens.deepseekModelTitle,
                input: TelemetryPreviewMetrics.stepThreeInput,
                output: TelemetryPreviewMetrics.stepThreeOutput,
                cached: TelemetryPreviewMetrics.stepThreeCached,
                reasoning: 0,
                ttft: TelemetryPreviewMetrics.stepThreeTTFT,
                duration: TelemetryPreviewMetrics.stepThreeDuration,
                toolDuration: TelemetryPreviewMetrics.stepThreeToolDuration,
                toolFailures: 1,
                bust: .none
            )
        )
    }

    private static func buildSubagentTelemetrySteps() -> [AgentTelemetryStepRecord] {
        [
            makeTelemetryStep(
                TelemetryStepSeedSpec(
                    id: TelemetryPreviewTokens.subagentStepID,
                    turnID: TelemetryPreviewTokens.turnTwoID,
                    turnIndex: 2,
                    stepIndex: 1,
                    prompt: TelemetryPreviewTokens.promptTwo,
                    actor: AgentInstanceID(roleSlug: "explorer"),
                    module: .execution,
                    modelID: TelemetryPreviewTokens.deepseekModelID,
                    modelName: TelemetryPreviewTokens.deepseekModelTitle,
                    input: TelemetryPreviewMetrics.subagentInput,
                    output: TelemetryPreviewMetrics.subagentOutput,
                    cached: TelemetryPreviewMetrics.subagentCached,
                    reasoning: 0,
                    ttft: TelemetryPreviewMetrics.subagentTTFT,
                    duration: TelemetryPreviewMetrics.subagentDuration,
                    toolDuration: TelemetryPreviewMetrics.subagentToolDuration,
                    toolFailures: 0,
                    bust: .none
                )
            )
        ]
    }

    private static func makeTelemetryStep(_ spec: TelemetryStepSeedSpec) -> AgentTelemetryStepRecord {
        let isCompacted = spec.turnIndex >= TelemetryPreviewMetrics.turnThreeIndex
        return AgentTelemetryStepRecord(
            id: spec.id,
            timestamp: referenceTimestamp,
            projectID: primaryProjectID,
            projectName: TelemetryPreviewTokens.projectName,
            sessionID: projectSessionID,
            turnID: spec.turnID,
            turnIndex: spec.turnIndex,
            promptPreview: spec.prompt,
            stepIndex: spec.stepIndex,
            agentActor: spec.actor,
            engineeringMode: .graph,
            moduleKind: spec.module,
            providerKind: LLMProviderPreset.openRouter.rawValue,
            modelID: spec.modelID,
            modelDisplayName: spec.modelName,
            usage: LLMTokenUsage(
                inputTokens: spec.input,
                outputTokens: spec.output,
                cacheReadInputTokens: spec.cached,
                reasoningOutputTokens: spec.reasoning
            ),
            systemPromptTokens: TelemetryPreviewMetrics.systemPromptTokens,
            declaredToolCount: TelemetryPreviewMetrics.declaredToolCount,
            toolCallsEmittedCount: spec.toolDuration > 0 ? 2 : 0,
            ttftMilliseconds: spec.ttft,
            durationMilliseconds: spec.duration,
            finishStatus: .completed,
            cacheAnalytics: AgentStepCacheAnalytics(
                windowState: spec.bust == .coldStart ? .coldExpired : .hot,
                cacheBustReason: spec.bust,
                prefixHash: TelemetryPreviewTokens.prefixHash,
                isSystemPromptPinned: true,
                branchIsolatedSavedTokens: TelemetryPreviewMetrics.branchIsolatedSavedTokens,
                progressiveDisclosureSavedTokens: TelemetryPreviewMetrics.progressiveDisclosureSavedTokens,
                readCacheHitsCount: 2,
                readCacheSavedTokens: TelemetryPreviewMetrics.readCacheSavedTokens,
                compactionApplied: isCompacted,
                compactedMessagesCount: isCompacted ? TelemetryPreviewMetrics.compactedMessagesCount : 0,
                compactionSavedTokens: isCompacted ? TelemetryPreviewMetrics.compactionSavedTokens : 0
            ),
            toolExecutionDurationMilliseconds: spec.toolDuration,
            toolFailuresCount: spec.toolFailures,
            wasFailoverAttempt: false
        )
    }
}
