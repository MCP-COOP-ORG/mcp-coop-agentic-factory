// ABOUTME: EngineRuntime/Kernel/TurnRunnerBridgeService.swift
// ROLE: Чистые вспомогательные функции моста онлайн-раннеров, маршрутизации колбэков, телеметрии и фильтрации изменённых путей.
// BOUNDARIES: Запрещены @MainActor, SwiftUI, @Observable и AppStrings; работает только с Domain, EngineSandbox и SystemHarness.
// CONTEXT: Разгружает AgentKernel+TurnRunnerBridge от чистой логики сборки конфигураций и трансформации дельт.

import CommonFoundation
import Domain
import EngineSandbox
import Foundation
import SystemHarness

/// Потокобезопасный рекордер хронологической последовательности текстовых фрагментов и шагов хода агента.
final class TurnTimelineSegmentRecorder: Sendable {
    private let segments: MutexBox<[ConversationTimelineSegment]> = MutexBox([])

    func recordChunk(_ chunk: String) {
        guard !chunk.isEmpty else { return }
        segments.withLock { list in
            if case let .text(id, existing, _) = list.last {
                var updated = existing + chunk
                if existing.trimmedNonEmpty == nil, updated.trimmedNonEmpty != nil {
                    updated = String(updated.drop(while: \.isWhitespace))
                }
                list[list.count - 1] = .text(id: id, content: updated)
            } else {
                let normalized = chunk.trimmedNonEmpty != nil
                    ? String(chunk.drop(while: \.isWhitespace))
                    : chunk
                list.append(.text(id: UUID(), content: normalized))
            }
        }
    }

    func resetTrailingText() {
        segments.withLock { list in
            if case .text = list.last {
                list.removeLast()
            }
        }
    }

    func upsertStep(_ step: ConversationAgentStepItem) {
        segments.withLock { list in
            for idx in list.indices {
                guard case let .steps(id, items) = list[idx],
                      let stepIdx = items.firstIndex(where: { $0.id == step.id }) else { continue }
                var updatedItems = items
                updatedItems[stepIdx] = step
                list[idx] = .steps(id: id, items: updatedItems)
                return
            }
            if case let .steps(id, items) = list.last {
                list[list.count - 1] = .steps(id: id, items: items + [step])
            } else {
                list.append(.steps(id: UUID(), items: [step]))
            }
        }
    }

    /// Возвращает очищенную хронологическую ленту сегментов, синхронизируя финальный текст ответа.
    func finalizedSegments(finalCleanedText: String) -> [ConversationTimelineSegment] {
        let recorded = segments.withLock { $0 }
        var normalized: [ConversationTimelineSegment] = []
        for segment in recorded {
            switch segment {
            case let .text(id, content, _):
                if let trimmed = content.trimmedNonEmpty {
                    normalized.append(.text(id: id, content: trimmed))
                }
            case let .steps(id, items) where !items.isEmpty:
                normalized.append(.steps(id: id, items: items))
            default:
                break
            }
        }
        guard normalized.contains(where: \.isSteps) else {
            return []
        }
        if let cleaned = finalCleanedText.trimmedNonEmpty {
            if case let .text(id, _, _) = normalized.last {
                normalized[normalized.count - 1] = .text(id: id, content: cleaned)
            } else {
                normalized.append(.text(id: UUID(), content: cleaned))
            }
        }
        return normalized
    }
}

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
        eventBus: AgentEventBus,
        segmentRecorder: TurnTimelineSegmentRecorder? = nil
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
                segmentRecorder?.recordChunk(text)
                eventBus.publishTurnDelta(sessionID: sessionID, delta: .chunkEmitted(actorTag: actorTag, text: text))
                await callbacks.onChunkEmitted(actorTag, text)
            },
            onPartialStepReset: { actorTag in
                segmentRecorder?.resetTrailingText()
                eventBus.publishTurnDelta(sessionID: sessionID, delta: .partialStepReset(actorTag: actorTag))
                await callbacks.onPartialStepReset(actorTag)
            },
            onStepStarted: { actorTag, step in
                segmentRecorder?.upsertStep(step)
                eventBus.publishTurnDelta(sessionID: sessionID, delta: .stepStarted(actorTag: actorTag, step: step))
                await callbacks.onStepStarted(actorTag, step)
            },
            onStepCompleted: { actorTag, step in
                segmentRecorder?.upsertStep(step)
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
        guard request.actorTag.isDefaultRoot,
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
            let attributedToSubagent = actorTag.isDefaultRoot
                && existingChangedFiles.contains { $0.relativePath == relativePath && !$0.actorTag.isDefaultRoot }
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
