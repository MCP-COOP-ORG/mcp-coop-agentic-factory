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

    static func handleStepEvent(
        coordinator: WorkbenchCoordinatorBox?,
        actor: AgentActorTag,
        step: ConversationAgentStepItem,
        isStart: Bool,
        sessionID: UUID
    ) async {
        var stamped = step
        stamped.actorTag = actor
        if isStart {
            if stamped.startedAt == nil {
                stamped.startedAt = Date()
            }
        } else if stamped.completedAt == nil {
            stamped.completedAt = Date()
        }
        let finalStep = stamped
        await MainActor.run {
            coordinator?.workbench?.chatSession.upsertLiveStreamingStep(finalStep, sessionID: sessionID)
            if let workbench = coordinator?.workbench {
                let steps = workbench.chatSession.liveStateBySessionID[sessionID]?.liveStreamingSteps ?? []
                syncHarnessActivity(
                    from: steps,
                    into: workbench.orchestration,
                    sessionID: sessionID
                )
            }
        }
    }
}
