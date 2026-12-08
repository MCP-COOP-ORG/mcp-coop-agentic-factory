// ABOUTME: EngineRuntime/Kernel/AgentKernel.swift
// ROLE: Центральный актор headless-ядра рантайма: конечный автомат состояний, активация сессий, контур хуков и реестр манифестов.
// BOUNDARIES: Изолированный actor; запрещены @MainActor, SwiftUI, AppKit, @Observable и AppStrings; диагностика строго через RuntimeDiagnosticCode.
// CONTEXT: Ядро EngineRuntime, координирующее per-session состояние, раннеры выполнения, JSONL-журналы и публикации событий в AgentEventBus.

package import Domain
package import EngineSandbox
package import Foundation
import SystemHarness

/// Ошибки конечного автомата ядра рантайма `AgentKernel`.
package enum AgentKernelError: DomainErrorDescribable, Equatable {
    case invalidStateTransition(current: String, expected: String)
    case sessionAlreadyInProjectMode(sessionID: UUID)

    package var userFacingCategory: UserFacingErrorCategory {
        switch self {
        case let .invalidStateTransition(current, expected):
            .operationFailed(detail: "AgentKernel state conflict: \(current) (expected \(expected))")
        case .sessionAlreadyInProjectMode:
            .operationFailed(detail: "Session is already bound to a project workspace")
        }
    }

    package var technicalErrorDetail: String? {
        switch self {
        case let .invalidStateTransition(current, expected):
            "invalidStateTransition(current: \(current), expected: \(expected))"
        case let .sessionAlreadyInProjectMode(sessionID):
            "sessionAlreadyInProjectMode(\(sessionID.uuidString))"
        }
    }
}

/// Центральный актор автономного рантайма агента (`uninitialized -> bootstrappingSession -> ready <-> executingTurn ->
/// terminated`).
package actor AgentKernel {
    package nonisolated enum State: Sendable, Equatable {
        package static let uninitializedLabel = "uninitialized"
        package static let bootstrappingLabel = "bootstrappingSession"
        package static let readyLabel = "ready"
        package static let executingTurnLabel = "executingTurn"
        package static let terminatedLabel = "terminated"

        case uninitialized
        case bootstrappingSession(UUID)
        case ready(WorkspaceAuthority)
        case executingTurn(WorkspaceAuthority)
        case terminated

        package var activeAuthority: WorkspaceAuthority? {
            switch self {
            case let .ready(authority), let .executingTurn(authority): authority
            case .uninitialized, .bootstrappingSession, .terminated: nil
            }
        }

        package var isExecutingTurn: Bool {
            if case .executingTurn = self {
                return true
            }
            return false
        }

        package var label: String {
            switch self {
            case .uninitialized: Self.uninitializedLabel
            case .bootstrappingSession: Self.bootstrappingLabel
            case .ready: Self.readyLabel
            case .executingTurn: Self.executingTurnLabel
            case .terminated: Self.terminatedLabel
            }
        }
    }

    let scratchProvider: ScratchWorkspaceProvider
    let snapshotService: WorkspaceSnapshotService
    let hookDispatcher: any AgentHookDispatching
    let sessionStore: JSONLSessionEventStore
    let systemHarnessProvider: any SystemHarnessProviding

    package nonisolated let artifactStore: any SessionArtifactStoring
    package nonisolated let telemetryStore: JSONLTelemetryStore
    package nonisolated let promptCacheCoordinator: BranchPromptCacheCoordinator
    package nonisolated let readCacheStore: ToolOutputReadCacheStore
    package nonisolated let rateLimitCoordinator: LLMRateLimitThrottleCoordinator
    package nonisolated let handoffBlackboard: SessionHandoffBlackboard
    package nonisolated let catalogService: SessionCatalogService
    package nonisolated let eventBus: AgentEventBus

    let maxIdleLoadedSessions: Int
    package internal(set) var sessions: [UUID: SessionRuntimeState] = [:]
    var lastBootstrappedSessionID: UUID?
    var sessionAccessSequenceByID: [UUID: UInt64] = [:]
    var nextSessionAccessSequence: UInt64 = 0
    var lastCleanedEmptyScratchSessionID: UUID?
    var bootstrappingSessionIDs: Set<UUID> = []
    var bootstrappingTasks: [UUID: Task<WorkspaceAuthority, any Error>] = [:]
    var reservedDirectCheckoutSessionsByRootPath: [String: UUID] = [:]
    var isTerminated: Bool = false

    package init(
        scratchProvider: ScratchWorkspaceProvider = ScratchWorkspaceProvider(),
        snapshotService: WorkspaceSnapshotService = WorkspaceSnapshotService(),
        hookDispatcher: any AgentHookDispatching = HookPipelineDispatcher(),
        sessionStore: JSONLSessionEventStore = JSONLSessionEventStore(),
        projectConfigStore: ProjectConfigStore = ProjectConfigStore(),
        artifactStore: any SessionArtifactStoring? = nil,
        telemetryStore: JSONLTelemetryStore = JSONLTelemetryStore(),
        promptCacheCoordinator: BranchPromptCacheCoordinator = BranchPromptCacheCoordinator(),
        readCacheStore: ToolOutputReadCacheStore = ToolOutputReadCacheStore(),
        rateLimitCoordinator: LLMRateLimitThrottleCoordinator = LLMRateLimitThrottleCoordinator(),
        handoffBlackboard: SessionHandoffBlackboard? = nil,
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        eventBus: AgentEventBus = AgentEventBus(),
        catalogService: SessionCatalogService? = nil,
        maxIdleLoadedSessions: Int = AgentCacheTokens.maxIdleLoadedKernelSessions
    ) {
        self.scratchProvider = scratchProvider
        self.snapshotService = snapshotService
        self.hookDispatcher = hookDispatcher
        self.sessionStore = sessionStore
        self.systemHarnessProvider = systemHarnessProvider
        self.artifactStore = artifactStore ?? SessionArtifactStore(sessionsRootURL: sessionStore.sessionsRootURL)
        self.telemetryStore = telemetryStore
        self.promptCacheCoordinator = promptCacheCoordinator
        self.readCacheStore = readCacheStore
        self.rateLimitCoordinator = rateLimitCoordinator
        let resolvedBlackboard = handoffBlackboard ?? SessionHandoffBlackboard(
            ledgerStore: JSONLHandoffLedgerStore(sessionsRootURL: sessionStore.sessionsRootURL)
        )
        self.handoffBlackboard = resolvedBlackboard
        self.catalogService = catalogService ?? SessionCatalogService(
            projectConfigStore: projectConfigStore,
            sessionStore: sessionStore,
            scratchProvider: scratchProvider,
            snapshotService: snapshotService,
            handoffLedgerStore: resolvedBlackboard.ledgerStore
        )
        self.eventBus = eventBus
        self.maxIdleLoadedSessions = max(0, maxIdleLoadedSessions)
    }

    /// Восстанавливает последнюю активную сессию по `preferredSessionID` из `manifest.json`, либо создаёт новую
    /// `Scratch`-сессию.
    @discardableResult
    package func restoreOrBootstrapSession(
        preferredSessionID: UUID?,
        title: String? = nil,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = [],
        autoCleanPreviousEmptyScratch: Bool = true
    ) async throws -> WorkspaceAuthority {
        if let preferredSessionID,
           let savedManifest = try? await sessionStore.loadManifest(sessionID: preferredSessionID) {
            if savedManifest.authority.mode.isScratch,
               !FileManager.default.fileExists(atPath: savedManifest.authority.rootDirectoryURL.path) {
                try? SandboxTokens.ensureOwnerOnlyDirectory(at: savedManifest.authority.rootDirectoryURL)
            }
            let rootExists = FileManager.default.fileExists(atPath: savedManifest.authority.rootDirectoryURL.path)
            let projectRootExists = !savedManifest.authority.mode.isScratch
                && FileManager.default.fileExists(atPath: savedManifest.authority.projectRootDirectoryURL.path)
            if rootExists || projectRootExists {
                return try await bootstrapSession(
                    sessionID: savedManifest.sessionID,
                    title: savedManifest.title,
                    authority: savedManifest.authority,
                    projectID: savedManifest.projectID,
                    activeHookTileIDs: activeHookTileIDs,
                    customHooks: customHooks,
                    autoCleanPreviousEmptyScratch: autoCleanPreviousEmptyScratch
                )
            }
        }
        return try await bootstrapSession(
            sessionID: preferredSessionID ?? UUID(),
            title: title,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks,
            autoCleanPreviousEmptyScratch: autoCleanPreviousEmptyScratch
        )
    }

    /// Запускает новую или восстанавливает существующую сессию агента, прогоняя контур хуков `SessionStart`.
    @discardableResult
    package func bootstrapSession(
        sessionID: UUID = UUID(),
        title: String? = nil,
        authority: WorkspaceAuthority? = nil,
        projectID: UUID? = nil,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = [],
        autoCleanPreviousEmptyScratch: Bool = true
    ) async throws -> WorkspaceAuthority {
        guard !isTerminated else {
            throw AgentKernelError.invalidStateTransition(
                current: State.terminatedLabel,
                expected: State.uninitializedLabel
            )
        }
        let targetSessionID = authority?.sessionID ?? sessionID
        if let existingBootstrap = bootstrappingTasks[targetSessionID] {
            return try await existingBootstrap.value
        }
        let currentState = state(for: targetSessionID)
        switch currentState {
        case .bootstrappingSession, .executingTurn, .terminated:
            throw AgentKernelError.invalidStateTransition(
                current: currentState.label,
                expected: State.uninitializedLabel
            )
        case .uninitialized, .ready:
            break
        }

        let request = SessionBootstrapRequest(
            targetSessionID: targetSessionID,
            title: title,
            authority: authority,
            projectID: projectID,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks,
            autoCleanPreviousEmptyScratch: autoCleanPreviousEmptyScratch
        )
        let bootstrapTask = Task<WorkspaceAuthority, any Error> {
            try await self.performSessionBootstrap(request)
        }
        bootstrappingSessionIDs.insert(targetSessionID)
        bootstrappingTasks[targetSessionID] = bootstrapTask
        defer {
            bootstrappingSessionIDs.remove(targetSessionID)
            bootstrappingTasks.removeValue(forKey: targetSessionID)
        }
        return try await bootstrapTask.value
    }

    private struct SessionBootstrapRequest: Sendable {
        let targetSessionID: UUID
        let title: String?
        let authority: WorkspaceAuthority?
        let projectID: UUID?
        let activeHookTileIDs: [String]
        let customHooks: [AgentHookDescriptor]
        let autoCleanPreviousEmptyScratch: Bool
    }

    private func performSessionBootstrap(_ request: SessionBootstrapRequest) async throws -> WorkspaceAuthority {
        lastCleanedEmptyScratchSessionID = nil
        if request.autoCleanPreviousEmptyScratch {
            await cleanupPreviousEmptyScratchIfNeeded(excluding: request.targetSessionID)
        }

        let bootstrap = try await resolveBootstrapAuthority(
            authority: request.authority,
            targetSessionID: request.targetSessionID,
            projectID: request.projectID
        )
        let manifest = makeBootstrapManifest(
            resolvedAuthority: bootstrap.authority,
            existingManifest: bootstrap.existingManifest,
            persistedProjectID: bootstrap.persistedProjectID,
            title: request.title,
            projectID: request.projectID
        )
        return try await commitBootstrappedSession(
            targetSessionID: request.targetSessionID,
            authority: bootstrap.authority,
            manifest: manifest,
            activeHookTileIDs: request.activeHookTileIDs,
            customHooks: request.customHooks
        )
    }

    private func cleanupPreviousEmptyScratchIfNeeded(excluding targetSessionID: UUID) async {
        guard let previousSessionID = lastBootstrappedSessionID,
              previousSessionID != targetSessionID,
              let previousSession = sessions[previousSessionID],
              previousSession.activeExecutingAgents.isEmpty,
              let previousAuthority = previousSession.state.activeAuthority else {
            return
        }
        await cleanupEmptySessionIfUnused(authority: previousAuthority)
        if await (try? sessionStore.loadManifest(sessionID: previousSessionID)) == nil {
            sessions.removeValue(forKey: previousSessionID)
            sessionAccessSequenceByID.removeValue(forKey: previousSessionID)
            handoffBlackboard.evictSession(previousSessionID)
            lastCleanedEmptyScratchSessionID = previousSessionID
        }
    }

    private func commitBootstrappedSession(
        targetSessionID: UUID,
        authority: WorkspaceAuthority,
        manifest: AgentSessionManifest,
        activeHookTileIDs: [String],
        customHooks: [AgentHookDescriptor]
    ) async throws -> WorkspaceAuthority {
        try await sessionStore.saveManifest(manifest)
        let existingSession = sessions[targetSessionID]
        var nextSession = SessionRuntimeState(
            state: .ready(authority),
            manifest: manifest,
            activeExecutingAgents: [],
            activeSnapshotsByAgent: existingSession?.activeSnapshotsByAgent ?? [:],
            lastSubmittedUserPromptEventID: existingSession?.lastSubmittedUserPromptEventID
        )
        nextSession.turnFileCheckpoints = existingSession?.turnFileCheckpoints ?? [:]
        sessions[targetSessionID] = nextSession
        touchSessionAccess(targetSessionID)
        evictIdleSessionsIfNeeded(preserving: targetSessionID)
        if !handoffBlackboard.isSessionLoaded(targetSessionID) {
            _ = try? await handoffBlackboard.replaySession(targetSessionID)
        }
        lastBootstrappedSessionID = targetSessionID

        try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: .defaultRoot,
            payload: .sessionStarted(authority: authority)
        )
        _ = try await dispatchAndRecordHooks(
            eventKind: .sessionStart,
            authority: authority,
            actorTag: .defaultRoot,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks
        )
        return authority
    }

    /// Прогоняет контур хуков `Stop` для завершения хода или сессии активного агента.
    @discardableResult
    package func dispatchStopHooks(
        sessionID: UUID,
        actorTag: AgentActorTag = .defaultRoot,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async throws -> [AgentHookDecision] {
        guard let authority = authority(for: sessionID) else { return [] }
        return try await dispatchAndRecordHooks(
            eventKind: .stop,
            authority: authority,
            actorTag: actorTag,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks
        )
    }

    /// Завершает работу актора, инвалидирует кэши и удаляет временные снапшоты рабочих деревьев.
    package func shutdown(autoCleanEmptyScratch: Bool = true) async {
        let allSessions = Array(sessions.values)
        sessions.removeAll()
        sessionAccessSequenceByID.removeAll()
        lastCleanedEmptyScratchSessionID = nil
        lastBootstrappedSessionID = nil
        bootstrappingSessionIDs.removeAll()
        for task in bootstrappingTasks.values {
            task.cancel()
        }
        bootstrappingTasks.removeAll()
        reservedDirectCheckoutSessionsByRootPath.removeAll()
        promptCacheCoordinator.invalidateAll()
        readCacheStore.invalidateAll()
        handoffBlackboard.evictAll()
        for session in allSessions {
            for snapshot in session.activeSnapshotsByAgent.values {
                try? await snapshotService.removeSnapshot(snapshot)
            }
            if autoCleanEmptyScratch, let authority = session.state.activeAuthority {
                await cleanupEmptySessionIfUnused(authority: authority)
            }
        }
        isTerminated = true
    }

    /// Атомарно обновляет метаданные сессии через `catalogService` и синхронизирует кэш `sessions[sessionID]`.
    @discardableResult
    package func updateSessionManifest(
        sessionID: UUID,
        mutate: @Sendable (inout AgentSessionManifest) -> Void
    ) async throws -> AgentSessionManifest? {
        let updated = try await catalogService.updateSessionManifest(sessionID: sessionID, mutate: mutate)
        if let updated, sessions[sessionID] != nil {
            sessions[sessionID]?.manifest = updated
        }
        return updated
    }

    /// Полностью удаляет сессию с диска и сбрасывает её изолированное состояние в `AgentKernel`.
    package func deleteSession(sessionID: UUID) async throws {
        promptCacheCoordinator.invalidateSession(sessionID)
        readCacheStore.invalidateSession(sessionID)
        handoffBlackboard.evictSession(sessionID)
        if let snapshots = sessions[sessionID]?.activeSnapshotsByAgent.values {
            for snapshot in snapshots {
                try? await snapshotService.removeSnapshot(snapshot)
            }
        }
        try await catalogService.deleteSessionFromDisk(sessionID: sessionID)
        sessions.removeValue(forKey: sessionID)
        sessionAccessSequenceByID.removeValue(forKey: sessionID)
        releaseDirectCheckoutReservation(for: sessionID)
        if lastBootstrappedSessionID == sessionID {
            lastBootstrappedSessionID = nil
        }
    }

    /// Синхронизирует флаг доверия рабочей области (`isWorkspaceTrusted`) для указанной сессии в памяти и в
    /// `manifest.json`.
    @discardableResult
    package func setWorkspaceTrust(_ isTrusted: Bool, sessionID: UUID) async throws -> WorkspaceAuthority? {
        guard var session = sessions[sessionID],
              let currentAuthority = session.state.activeAuthority else {
            let updated = try? await updateSessionManifest(sessionID: sessionID) { manifest in
                manifest.authority = manifest.authority.updatingWorkspaceTrust(isTrusted)
                manifest.updatedAt = Date()
            }
            return updated?.authority
        }
        let updatedAuthority = currentAuthority.updatingWorkspaceTrust(isTrusted)
        switch session.state {
        case .ready: session.state = .ready(updatedAuthority)
        case .executingTurn: session.state = .executingTurn(updatedAuthority)
        case .uninitialized, .bootstrappingSession, .terminated: return nil
        }
        session.manifest.authority = updatedAuthority
        session.manifest.updatedAt = Date()
        sessions[sessionID] = session
        try await saveManifestPreservingWorkspaceSnapshot(session.manifest)
        return updatedAuthority
    }

    private func resolveBootstrapAuthority(
        authority: WorkspaceAuthority?,
        targetSessionID: UUID,
        projectID: UUID?
    ) async throws
        -> (authority: WorkspaceAuthority, existingManifest: AgentSessionManifest?, persistedProjectID: UUID?) {
        let rawAuthority = try authority ?? scratchProvider.provisionScratchWorkspace(sessionID: targetSessionID)
        var resolvedAuthority = catalogService.enrichAuthorityWithCheckoutMetadata(rawAuthority)
        let existingManifest = try? await sessionStore.loadManifest(sessionID: resolvedAuthority.sessionID)
        let persistedProject = persistProjectConfigIfNeeded(
            for: resolvedAuthority,
            preferredProjectID: projectID ?? existingManifest?.projectID
        )
        if let persistedProject {
            resolvedAuthority = resolvedAuthority.updatingWorkspaceTrust(persistedProject.isTrusted)
        }
        return (resolvedAuthority, existingManifest, persistedProject?.id)
    }

    private func makeBootstrapManifest(
        resolvedAuthority: WorkspaceAuthority,
        existingManifest: AgentSessionManifest?,
        persistedProjectID: UUID?,
        title: String?,
        projectID: UUID?
    ) -> AgentSessionManifest {
        let resolvedTitle = title
            ?? existingManifest?.title
            ?? RuntimeDiagnosticCode.defaultUntitledSessionTitle.defaultTechnicalMessage
        let now = Date()
        let defaultSquadCodes = systemHarnessProvider.declaredSquadAgents.map(\.code)
        return AgentSessionManifest(
            sessionID: resolvedAuthority.sessionID,
            title: resolvedTitle,
            createdAt: existingManifest?.createdAt ?? now,
            updatedAt: now,
            authority: resolvedAuthority,
            activeAgentCodes: existingManifest?.activeAgentCodes ?? defaultSquadCodes,
            projectID: projectID ?? existingManifest?.projectID ?? persistedProjectID,
            isPinned: existingManifest?.isPinned ?? false,
            isArchived: existingManifest?.isArchived ?? false,
            isUnread: existingManifest?.isUnread ?? false,
            isCustomTitle: existingManifest?.isCustomTitle ?? false,
            workspaceSnapshot: existingManifest?.workspaceSnapshot,
            inspectorSnapshot: existingManifest?.inspectorSnapshot,
            logsClearedAt: existingManifest?.logsClearedAt,
            securityAuditClearedAt: existingManifest?.securityAuditClearedAt
        )
    }
}
