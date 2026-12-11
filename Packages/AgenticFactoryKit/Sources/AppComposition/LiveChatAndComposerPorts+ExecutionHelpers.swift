// ABOUTME: AppComposition/LiveChatAndComposerPorts+ExecutionHelpers.swift
// ROLE: Вспомогательные функции синхронизации активности харнесса, slash-команд и потоковых шагов чата.
// BOUNDARIES: Запрещены публичные объявления (public), вёрстка SwiftUI и прямые мутации состояния вне @MainActor.
// CONTEXT: Синхронизирует потоковые шаги выполнения, результаты слэш-команд и активность харнеса с UI-сторами.

import DesignSystem
import Domain
import EngineRuntime
import EngineSandbox
import Foundation
import PresentationState

extension LiveChatAndComposerPorts {
    struct TurnUISnapshot: Sendable {
        let harnessCatalog: HarnessCatalogSnapshot?
        let disabledHarnessIDs: [String]
        let activeStickyMode: SessionStickySlashMode?
        let localPermissionMode: AgentLocalPermissionMode?
        let contextGraph: ContextGraphSnapshot?
        let mcpSnapshots: [MCPServerSessionSnapshot]
        let changedFiles: [AgentChangedFileItem]
        let fallbackProjects: [ProjectResourceConfig]
        let steeringScope: ContextSteeringScope
        let isLearnedGuardrailsInjectionEnabled: Bool
    }

    static func captureTurnUISnapshot(
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID
    ) -> TurnUISnapshot {
        let workbench = coordinator.workbench
        let isSelected = workbench?.projects.selectedSessionID == sessionID
        let fallbackProjects = workbench?.projects.projects ?? []
        let steeringScope = workbench?.context.steeringScope(for: sessionID) ?? .empty
        let isLearnedGuardrailsInjectionEnabled = workbench?.orchestration.harnessState
            .isLearnedGuardrailsInjectionEnabled ?? true
        guard isSelected, let workbench else {
            return TurnUISnapshot(
                harnessCatalog: nil,
                disabledHarnessIDs: [],
                activeStickyMode: nil,
                localPermissionMode: nil,
                contextGraph: nil,
                mcpSnapshots: [],
                changedFiles: [],
                fallbackProjects: fallbackProjects,
                steeringScope: steeringScope,
                isLearnedGuardrailsInjectionEnabled: isLearnedGuardrailsInjectionEnabled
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
            fallbackProjects: fallbackProjects,
            steeringScope: steeringScope,
            isLearnedGuardrailsInjectionEnabled: isLearnedGuardrailsInjectionEnabled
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

    static func resolveHarnessCatalog(
        cached: HarnessCatalogSnapshot?,
        services: RuntimeServiceGraph,
        authority: WorkspaceAuthority
    ) async -> HarnessCatalogSnapshot {
        if let cached {
            return cached
        }
        return await scanHarnessOffMainActor(
            harnessScanner: services.harnessScanner,
            workspaceAuthority: authority,
            homeDirectoryURL: services.homeDirectoryURL
        )
    }

    @concurrent
    static func persistTurnFailureOffMainActor(
        sessionEventStore: JSONLSessionEventStore,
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
