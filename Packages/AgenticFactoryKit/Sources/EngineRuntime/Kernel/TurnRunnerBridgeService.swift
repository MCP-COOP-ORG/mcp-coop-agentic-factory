// ABOUTME: EngineRuntime/Kernel/TurnRunnerBridgeService.swift
// ROLE: Чистые вспомогательные функции моста онлайн-раннеров, маршрутизации колбэков, телеметрии и фильтрации изменённых путей.
// BOUNDARIES: Запрещены @MainActor, SwiftUI, @Observable и AppStrings; работает только с Domain, EngineSandbox и SystemHarness.
// CONTEXT: Разгружает AgentKernel+TurnRunnerBridge от чистой логики сборки конфигураций и трансформации дельт.

import Domain
import EngineSandbox
import Foundation
import SystemHarness

struct RunnerDispatchCallbacks: Sendable {
    let onActiveModuleChanged: @Sendable (AgentModelModuleKind) async -> Void
    let onChunkEmitted: @Sendable (String) async -> Void
    let onPartialStepReset: @Sendable () async -> Void
    let onStepStarted: @Sendable (ConversationAgentStepItem) async -> Void
    let onStepCompleted: @Sendable (ConversationAgentStepItem) async -> Void
}

struct AttributedModifiedFilePath: Sendable {
    let directoryPath: String
    let fileName: String
}

/// Чистый неизолированный сервис сборки конфигураций и адаптации колбэков онлайн-раннеров `AgentKernel`.
struct TurnRunnerBridgeService: Sendable {
    init() {}

    /// Оборачивает `AgentKernelTurnCallbacks`, транслируя живые дельты в `AgentEventBus` и пересылая их исходным
    /// колбэкам.
    func bridgingTurnCallbacks(
        _ callbacks: AgentKernelTurnCallbacks,
        sessionID: UUID,
        eventBus: AgentEventBus
    ) -> AgentKernelTurnCallbacks {
        AgentKernelTurnCallbacks(
            onActiveModuleChanged: { actorTag, moduleKind in
                eventBus.publishTurnDelta(
                    sessionID: sessionID,
                    delta: .activeModuleChanged(actorTag: actorTag, moduleKind: moduleKind)
                )
                await callbacks.onActiveModuleChanged(actorTag, moduleKind)
            },
            onChunkEmitted: { actorTag, text in
                eventBus.publishTurnDelta(sessionID: sessionID, delta: .chunkEmitted(actorTag: actorTag, text: text))
                await callbacks.onChunkEmitted(actorTag, text)
            },
            onPartialStepReset: { actorTag in
                eventBus.publishTurnDelta(sessionID: sessionID, delta: .partialStepReset(actorTag: actorTag))
                await callbacks.onPartialStepReset(actorTag)
            },
            onStepStarted: { actorTag, step in
                eventBus.publishTurnDelta(sessionID: sessionID, delta: .stepStarted(actorTag: actorTag, step: step))
                await callbacks.onStepStarted(actorTag, step)
            },
            onStepCompleted: { actorTag, step in
                eventBus.publishTurnDelta(sessionID: sessionID, delta: .stepCompleted(actorTag: actorTag, step: step))
                await callbacks.onStepCompleted(actorTag, step)
            },
            onTelemetryUpdated: { summary in
                eventBus.publishTurnDelta(sessionID: sessionID, delta: .telemetryUpdated(summary: summary))
                await callbacks.onTelemetryUpdated(summary)
            }
        )
    }

    func makeRunnerDispatchCallbacks(
        actorTag: AgentActorTag,
        callbacks: AgentKernelTurnCallbacks
    ) -> RunnerDispatchCallbacks {
        RunnerDispatchCallbacks(
            onActiveModuleChanged: { await callbacks.onActiveModuleChanged(actorTag, $0) },
            onChunkEmitted: { await callbacks.onChunkEmitted(actorTag, $0) },
            onPartialStepReset: { await callbacks.onPartialStepReset(actorTag) },
            onStepStarted: { await callbacks.onStepStarted(actorTag, $0) },
            onStepCompleted: { await callbacks.onStepCompleted(actorTag, $0) }
        )
    }

    func makeCognitiveGraphConfig(input: OnlineTurnRunnerInput) -> CognitiveGraphTurnConfiguration {
        CognitiveGraphTurnConfiguration(
            thinkingSystemPrompt: input.thinkingSystemPrompt,
            decisionSystemPrompt: input.decisionSystemPrompt,
            executionSystemPrompt: input.executionSystemPrompt,
            thinkingChain: input.request.thinkingChain,
            decisionChain: input.request.decisionChain,
            executionChain: input.executionChain,
            mcpThinkingTools: input.thinkingTools,
            mcpExecutionTools: input.executionTools
        )
    }

    func makeTelemetryStepRecord(
        input: OnlineTurnRunnerInput,
        stepIndex: Int,
        report: CognitiveStepTelemetryReport
    ) -> AgentTelemetryStepRecord {
        let request = input.request
        return AgentTelemetryStepRecord(
            projectID: request.projectID, projectName: request.projectName, sessionID: input.sessionID,
            turnID: input.turnID, turnIndex: input.turnIndex, promptPreview: request.fallbackPromptText,
            stepIndex: stepIndex, agentActor: report.actorTag, engineeringMode: request.engineeringMode,
            moduleKind: report.moduleKind, providerKind: report.providerKind, modelID: report.modelID,
            modelDisplayName: report.modelDisplayName, usage: report.usage,
            systemPromptTokens: report.systemPromptTokens, declaredToolCount: report.declaredToolCount,
            toolCallsEmittedCount: report.toolCallsEmittedCount, ttftMilliseconds: report.ttftMilliseconds,
            durationMilliseconds: report.durationMilliseconds, finishStatus: report.finishStatus,
            cacheAnalytics: report.cacheAnalytics,
            toolExecutionDurationMilliseconds: report.toolExecutionDurationMilliseconds,
            toolFailuresCount: report.toolFailuresCount, wasFailoverAttempt: report.wasFailoverAttempt
        )
    }

    func shouldAutoExitGrillMode(
        request: AgentKernelOnlineTurnRequest,
        extracted: SlashCommandExtractedOutput
    ) -> Bool {
        guard request.actorTag == .mainAgent,
              extracted.grillQuestion == nil,
              extracted.cleanedMarkdownText.trimmedNonEmpty != nil else {
            return false
        }
        let explicitKind = request.parsedInvocation?.explicitDescriptor?.source.builtInKind
        let effectiveKind: BuiltInSlashCommandKind? = switch explicitKind {
        case .plan, .grillMe:
            explicitKind
        case .goal:
            nil
        default:
            request.activeStickyMode?.commandKind
        }
        return effectiveKind == .grillMe
    }

    func filterAttributedModifiedPaths(
        _ modifiedPaths: [String],
        actorTag: AgentActorTag,
        steps: [ConversationAgentStepItem],
        existingChangedFiles: [AgentChangedFileItem]
    ) -> [AttributedModifiedFilePath] {
        modifiedPaths.compactMap { relativePath in
            let nsPath = relativePath as NSString
            let fileName = nsPath.lastPathComponent
            let attributedToSubagent = (actorTag == .mainAgent)
                && existingChangedFiles.contains { $0.relativePath == relativePath && $0.actorTag.isSubAgent }
                && !steps.contains { isWriteOrEditStep($0, relativePath: relativePath, fileName: fileName) }
            guard !attributedToSubagent else { return nil }
            let dir = InspectorFileSyntaxTokens.normalizeDirectoryPath(nsPath.deletingLastPathComponent)
            return AttributedModifiedFilePath(directoryPath: dir, fileName: fileName)
        }
    }

    private func isWriteOrEditStep(
        _ step: ConversationAgentStepItem,
        relativePath: String,
        fileName: String
    ) -> Bool {
        switch step.kind {
        case .tool(.writeFile), .tool(.editFile):
            step.filePath == relativePath || step.targetLabel == fileName
        default:
            false
        }
    }
}
