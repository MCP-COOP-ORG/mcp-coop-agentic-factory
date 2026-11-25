// ABOUTME: AppComposition/LiveChatAndComposerPorts+ExecutionHelpers.swift
// ROLE: Вспомогательные функции синхронизации активности харнесса, slash-команд и потоковых шагов чата.
// BOUNDARIES: Запрещены публичные объявления (public), вёрстка SwiftUI и прямые мутации состояния вне @MainActor.
// CONTEXT: Выделяет вспомогательные методы обработки событий шагов и slash-инвокаций из LiveChatAndComposerPorts+Execution.

import DesignSystem
import Domain
import EngineRuntime
import Foundation
import PresentationState

extension LiveChatAndComposerPorts {
    static func syncHarnessActivity(
        from steps: [ConversationAgentStepItem],
        into orchestration: OrchestrationStore,
        sessionID: UUID
    ) {
        let runningSteps = steps.filter { $0.status == .running }
        var activity = orchestration.liveActivity(for: sessionID)
        var categories: Set<PipelineHarnessActivityCategory> = []
        for step in runningSteps {
            switch step.kind {
            case .externalHook:
                categories.insert(.hooks)
            case .custom:
                categories.insert(.mcp)
            default:
                break
            }
        }
        activity.activeHarnessCategories = categories
        activity.activeStepTitle = runningSteps.last.map { $0.targetLabel ?? $0.title }
        orchestration.applyLiveActivity(activity, for: sessionID)
    }

    struct TurnUISnapshot: Sendable {
        let harnessCatalog: HarnessCatalogSnapshot?
        let disabledHarnessIDs: [String]
        let activeStickyMode: SessionStickySlashMode?
        let localPermissionMode: AgentLocalPermissionMode?
        let contextGraph: ContextGraphSnapshot?
        let mcpSnapshots: [MCPServerSessionSnapshot]
        let changedFiles: [AgentChangedFileItem]
        let fallbackProjects: [ProjectResourceConfig]
    }

    static func captureTurnUISnapshot(
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID
    ) -> TurnUISnapshot {
        let workbench = coordinator.workbench
        let isSelected = workbench?.projects.selectedSessionID == sessionID
        let fallbackProjects = workbench?.projects.projects ?? []
        guard isSelected, let workbench else {
            return TurnUISnapshot(
                harnessCatalog: nil,
                disabledHarnessIDs: [],
                activeStickyMode: nil,
                localPermissionMode: nil,
                contextGraph: nil,
                mcpSnapshots: [],
                changedFiles: [],
                fallbackProjects: fallbackProjects
            )
        }
        return TurnUISnapshot(
            harnessCatalog: workbench.orchestration.harnessCatalog,
            disabledHarnessIDs: workbench.orchestration.disabledHarnessIDs.sorted(),
            activeStickyMode: workbench.chatSession.activeStickyMode,
            localPermissionMode: workbench.promptComposer.localPermissionMode,
            contextGraph: workbench.orchestration.contextGraph,
            mcpSnapshots: Array(workbench.orchestration.mcpSnapshotsByServerID.values),
            changedFiles: workbench.sourceControl.changedFiles,
            fallbackProjects: fallbackProjects
        )
    }

    static func resolveSlashInvocation(
        services: RuntimeServiceGraph,
        submission: PromptTurnSubmission,
        harnessCatalog: HarnessCatalogSnapshot,
        uiSnapshot: TurnUISnapshot
    ) -> ParsedSlashCommandInvocation {
        if let explicit = submission.invokedSlashCommand {
            return explicit
        }
        return services.slashAndMentionService.parseSlashInput(
            prompt: submission.prompt,
            harnessCatalog: harnessCatalog,
            disabledHarnessIDs: Set(uiSnapshot.disabledHarnessIDs),
            activeStickyMode: uiSnapshot.activeStickyMode
        )
    }

    struct TurnCallbacksContext {
        let services: RuntimeServiceGraph
        let coordinator: WorkbenchCoordinatorBox
        let sessionID: UUID
        let turnToken: UUID?
    }

    static func makeTurnCallbacks(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        targetActor _: AgentActorTag = .mainAgent
    ) -> AgentKernelTurnCallbacks {
        makeTurnCallbacks(
            TurnCallbacksContext(
                services: services,
                coordinator: coordinator,
                sessionID: sessionID,
                turnToken: nil
            )
        )
    }

    static func makeTurnCallbacks(_ context: TurnCallbacksContext) -> AgentKernelTurnCallbacks {
        let services = context.services
        let coordinator = context.coordinator
        let sessionID = context.sessionID
        let turnToken = context.turnToken
        return AgentKernelTurnCallbacks(
            onActiveModuleChanged: { @Sendable [weak coordinator] actor, moduleKind in
                await handleActiveModuleChanged(ActiveModuleChangeRequest(
                    coordinator: coordinator, actor: actor, moduleKind: moduleKind,
                    sessionID: sessionID, turnToken: turnToken
                ))
            },
            onChunkEmitted: { @Sendable [weak coordinator] actor, chunk in
                await MainActor.run {
                    guard let chatSession = coordinator?.workbench?.chatSession,
                          chatSession.isTurnTokenActive(turnToken, for: sessionID) else { return }
                    chatSession.appendStreamingChunk(chunk, actorTag: actor, sessionID: sessionID)
                }
            },
            onPartialStepReset: { @Sendable [weak coordinator] actor in
                await MainActor.run {
                    guard let chatSession = coordinator?.workbench?.chatSession,
                          chatSession.isTurnTokenActive(turnToken, for: sessionID) else { return }
                    chatSession.resetActorPartialStreaming(for: actor, sessionID: sessionID)
                }
            },
            onStepStarted: makeStepCallback(context, isStart: true),
            onStepCompleted: makeStepCallback(context, isStart: false),
            onTelemetryUpdated: { @Sendable [weak coordinator, services] _ in
                let snapshots = await services.kernel.loadSessionTelemetrySnapshots(sessionID: sessionID)
                await MainActor.run {
                    for snapshot in snapshots.values {
                        coordinator?.workbench?.orchestration.applyTelemetry(snapshot, for: sessionID)
                    }
                }
            }
        )
    }

    private static func makeStepCallback(
        _ context: TurnCallbacksContext,
        isStart: Bool
    ) -> @Sendable (AgentActorTag, ConversationAgentStepItem) async -> Void {
        let coordinator = context.coordinator
        let sessionID = context.sessionID
        let turnToken = context.turnToken
        return { @Sendable [weak coordinator] actor, step in
            await handleStepEvent(StepEventContext(
                coordinator: coordinator, actor: actor, step: step,
                isStart: isStart, sessionID: sessionID, turnToken: turnToken
            ))
        }
    }

    struct ActiveModuleChangeRequest {
        let coordinator: WorkbenchCoordinatorBox?
        let actor: AgentActorTag
        let moduleKind: AgentModelModuleKind
        let sessionID: UUID
        let turnToken: UUID?
    }

    struct StepEventContext {
        let coordinator: WorkbenchCoordinatorBox?
        let actor: AgentActorTag
        let step: ConversationAgentStepItem
        let isStart: Bool
        let sessionID: UUID
        let turnToken: UUID?
    }

    static func handleActiveModuleChanged(_ request: ActiveModuleChangeRequest) async {
        await MainActor.run {
            guard let workbench = request.coordinator?.workbench,
                  workbench.chatSession.isTurnTokenActive(request.turnToken, for: request.sessionID) else {
                return
            }
            if request.actor == .mainAgent {
                workbench.chatSession.setActiveModuleSlot(request.moduleKind, sessionID: request.sessionID)
            }
            let liveState = workbench.chatSession.liveStateBySessionID[request.sessionID]
            let hasRunningStep = liveState?.liveStreamingSteps.contains {
                $0.actorTag == request.actor && $0.status == .running
            } == true
            let hasNonEmptyStream = liveState?.streamingResponsesByActorCode[request.actor.code]?
                .text.trimmedNonEmpty != nil
            if !hasRunningStep, !hasNonEmptyStream {
                workbench.chatSession.setActorThinking(
                    actorTag: request.actor,
                    moduleSlot: request.moduleKind,
                    sessionID: request.sessionID
                )
            }
            var activity = workbench.orchestration.liveActivity(for: request.sessionID)
            activity.isMainAgentWorking = true
            activity.setActiveModule(request.moduleKind, for: request.actor)
            workbench.orchestration.applyLiveActivity(activity, for: request.sessionID)
        }
    }

    static func handleStepEvent(_ context: StepEventContext) async {
        var stamped = context.step
        stamped.actorTag = context.actor
        if context.isStart {
            if stamped.startedAt == nil {
                stamped.startedAt = Date()
            }
        } else if stamped.completedAt == nil {
            stamped.completedAt = Date()
        }
        let finalStep = stamped
        let sessionID = context.sessionID
        let actor = context.actor
        let isStart = context.isStart
        await MainActor.run {
            guard let workbench = context.coordinator?.workbench,
                  workbench.chatSession.isTurnTokenActive(context.turnToken, for: sessionID) else {
                return
            }
            if isStart {
                workbench.chatSession.clearActorThinking(for: actor, sessionID: sessionID)
            }
            workbench.chatSession.upsertLiveStreamingStep(finalStep, sessionID: sessionID)
            let liveState = workbench.chatSession.liveStateBySessionID[sessionID]
            let steps = liveState?.liveStreamingSteps ?? []
            let hasRunningStepForActor = steps.contains { $0.actorTag == actor && $0.status == .running }
            let hasNonEmptyStreamForActor = liveState?.streamingResponsesByActorCode[actor.code]?
                .text.trimmedNonEmpty != nil
            if !isStart,
               let liveState,
               liveState.isTurnInFlight,
               !hasRunningStepForActor,
               !hasNonEmptyStreamForActor {
                workbench.chatSession.setActorThinking(
                    actorTag: actor,
                    moduleSlot: .thinking,
                    sessionID: sessionID
                )
            }
            syncHarnessActivity(
                from: steps,
                into: workbench.orchestration,
                sessionID: sessionID
            )
        }
    }

    @concurrent
    static func persistTurnFailureOffMainActor(
        sessionEventStore: any SessionEventStoring,
        sessionID: UUID,
        userEventID: UUID?,
        error: ConversationTurnErrorInfo
    ) async {
        let event = AgentSessionEvent(
            sessionID: sessionID,
            actorTag: error.actorTag,
            payload: .turnFailedOrCancelled(userEventID: userEventID, error: error)
        )
        try? await sessionEventStore.appendEvent(event)
    }
}
