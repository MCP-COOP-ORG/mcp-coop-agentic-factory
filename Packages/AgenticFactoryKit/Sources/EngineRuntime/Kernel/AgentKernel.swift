// ABOUTME: EngineRuntime/Kernel/AgentKernel.swift
// ROLE: Центральный актор headless-ядра рантайма: конечный автомат состояний, активация сессий, контур хуков и реестр манифестов.
// BOUNDARIES: Запрещены @MainActor, SwiftUI, AppKit, @Observable и AppStrings; диагностика строго через RuntimeDiagnosticCode.
// CONTEXT: Модуль EngineRuntime (Kernel) пакета AgenticFactoryKit.

package import Domain
package import EngineSandbox
package import Foundation
import SystemHarness

/// Ошибки конечного автомата ядра рантайма `AgentKernel`.
package enum AgentKernelError: Error, Sendable, Equatable {
    case invalidStateTransition(current: String, expected: String)
    case sessionAlreadyInProjectMode(sessionID: UUID)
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

    struct TurnFileBackupEntry: Sendable, Codable {
        let relativePath: String
        let existedBeforeTurn: Bool
        let originalData: Data?
    }

    let scratchProvider: any ScratchWorkspaceProviding
    let snapshotService: any WorkspaceSnapshotting
    let hookDispatcher: any AgentHookDispatching
    let sessionStore: any SessionEventStoring
    let systemHarnessProvider: any SystemHarnessProviding

    package nonisolated let artifactStore: any SessionArtifactStoring
    package nonisolated let telemetryStore: any SessionTelemetryStoring
    package nonisolated let promptCacheCoordinator: BranchPromptCacheCoordinator
    package nonisolated let readCacheStore: ToolOutputReadCacheStore
    package nonisolated let rateLimitCoordinator: LLMRateLimitThrottleCoordinator
    package nonisolated let catalogService: SessionCatalogService
    package nonisolated let eventBus: AgentEventBus

    package internal(set) var sessions: [UUID: SessionRuntimeState] = [:]
    package internal(set) var lastActivatedSessionID: UUID?
    var bootstrappingSessionIDs: Set<UUID> = []
    var isTerminated: Bool = false

    package init(
        scratchProvider: any ScratchWorkspaceProviding = ScratchWorkspaceProvider(),
        snapshotService: any WorkspaceSnapshotting = WorkspaceSnapshotService(),
        hookDispatcher: any AgentHookDispatching = HookPipelineDispatcher(),
        sessionStore: any SessionEventStoring = JSONLSessionEventStore(),
        projectConfigStore: any ProjectConfigStoring = ProjectConfigStore(),
        artifactStore: any SessionArtifactStoring = SessionArtifactStore(),
        telemetryStore: any SessionTelemetryStoring = JSONLTelemetryStore(),
        promptCacheCoordinator: BranchPromptCacheCoordinator = BranchPromptCacheCoordinator(),
        readCacheStore: ToolOutputReadCacheStore = ToolOutputReadCacheStore(),
        rateLimitCoordinator: LLMRateLimitThrottleCoordinator = LLMRateLimitThrottleCoordinator(),
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        eventBus: AgentEventBus = AgentEventBus()
    ) {
        self.scratchProvider = scratchProvider
        self.snapshotService = snapshotService
        self.hookDispatcher = hookDispatcher
        self.sessionStore = sessionStore
        self.systemHarnessProvider = systemHarnessProvider
        self.artifactStore = artifactStore
        self.telemetryStore = telemetryStore
        self.promptCacheCoordinator = promptCacheCoordinator
        self.readCacheStore = readCacheStore
        self.rateLimitCoordinator = rateLimitCoordinator
        self.catalogService = SessionCatalogService(
            projectConfigStore: projectConfigStore,
            sessionStore: sessionStore,
            scratchProvider: scratchProvider,
            snapshotService: snapshotService
        )
        self.eventBus = eventBus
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

        if autoCleanPreviousEmptyScratch {
            await cleanupPreviousEmptyScratchIfNeeded(excluding: targetSessionID)
        }

        bootstrappingSessionIDs.insert(targetSessionID)
        defer { bootstrappingSessionIDs.remove(targetSessionID) }

        let bootstrap = try await resolveBootstrapAuthority(
            authority: authority,
            targetSessionID: targetSessionID,
            projectID: projectID
        )
        let manifest = makeBootstrapManifest(
            resolvedAuthority: bootstrap.authority,
            existingManifest: bootstrap.existingManifest,
            persistedProjectID: bootstrap.persistedProjectID,
            title: title,
            projectID: projectID
        )
        return try await commitBootstrappedSession(
            targetSessionID: targetSessionID,
            authority: bootstrap.authority,
            manifest: manifest,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks
        )
    }

    private func cleanupPreviousEmptyScratchIfNeeded(excluding targetSessionID: UUID) async {
        guard let previousSessionID = lastActivatedSessionID,
              previousSessionID != targetSessionID,
              let previousSession = sessions[previousSessionID],
              previousSession.activeExecutingAgents.isEmpty,
              let previousAuthority = previousSession.state.activeAuthority else {
            return
        }
        await cleanupEmptySessionIfUnused(authority: previousAuthority)
        if await (try? sessionStore.loadManifest(sessionID: previousSessionID)) == nil {
            sessions.removeValue(forKey: previousSessionID)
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
        lastActivatedSessionID = targetSessionID

        try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            payload: .sessionStarted(authority: authority)
        )
        _ = try await dispatchAndRecordHooks(
            eventKind: .sessionStart,
            authority: authority,
            actorTag: .mainAgent,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks
        )
        return authority
    }

    /// Прогоняет контур хуков `Stop` для завершения хода или сессии активного агента.
    @discardableResult
    package func dispatchStopHooks(
        sessionID: UUID,
        actorTag: AgentActorTag = .mainAgent,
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
        lastActivatedSessionID = nil
        bootstrappingSessionIDs.removeAll()
        promptCacheCoordinator.invalidateAll()
        readCacheStore.invalidateAll()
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
        if let snapshots = sessions[sessionID]?.activeSnapshotsByAgent.values {
            for snapshot in snapshots {
                try? await snapshotService.removeSnapshot(snapshot)
            }
        }
        try await catalogService.deleteSessionFromDisk(sessionID: sessionID)
        sessions.removeValue(forKey: sessionID)
        if lastActivatedSessionID == sessionID {
            lastActivatedSessionID = nil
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
        try await sessionStore.saveManifest(session.manifest)
        sessions[sessionID] = session
        return updatedAuthority
    }

    @discardableResult
    func persistProjectConfigIfNeeded(
        for authority: WorkspaceAuthority,
        preferredProjectID: UUID? = nil
    ) -> ProjectResourceConfig? {
        guard !authority.mode.isScratch else { return nil }
        return try? catalogService.registerOrUpdateProject(
            at: authority.projectRootDirectoryURL,
            preferredID: preferredProjectID ?? authority.sessionID,
            capabilities: authority.capabilities
        )
    }

    /// Проверяет, является ли сессия неиспользованной и пустой (без пользовательских промптов, флагов и кастомного
    /// состояния).
    package func isSessionUnusedAndEmpty(sessionID: UUID) async -> Bool {
        if let manifest = try? await sessionStore.loadManifest(sessionID: sessionID),
           manifest.isArchived || manifest.isPinned || manifest.isCustomTitle || manifest
               .hasCustomWorkspaceOrInspectorState {
            return false
        }
        let events = await (try? sessionStore.loadEvents(sessionID: sessionID, actorTag: .mainAgent)) ?? []
        let hasUserPrompts = events.contains {
            if case .userPromptSubmitted = $0.payload {
                return true
            }
            return false
        }
        return !hasUserPrompts
    }

    func cleanupEmptySessionIfUnused(authority: WorkspaceAuthority) async {
        guard await isSessionUnusedAndEmpty(sessionID: authority.sessionID) else { return }
        if authority.mode.isScratch,
           !scratchProvider.cleanupEmptyScratchDirectoryIfNeeded(for: authority) {
            return
        }
        try? await sessionStore.deleteSession(sessionID: authority.sessionID)
    }

    func dispatchAndRecordHooks(
        eventKind: AgentHookEventKind,
        authority: WorkspaceAuthority,
        actorTag: AgentActorTag,
        activeHookTileIDs: [String],
        userPrompt: String? = nil,
        customHooks: [AgentHookDescriptor]
    ) async throws -> [AgentHookDecision] {
        let payload = AgentHookPayload(
            sessionID: authority.sessionID,
            actorTag: actorTag,
            eventKind: eventKind,
            workspaceAuthority: authority,
            activeHookTileIDs: activeHookTileIDs,
            userPrompt: userPrompt
        )
        let clock = ContinuousClock()
        let startInstant = clock.now
        let decisions = try await hookDispatcher.dispatch(
            payload: payload,
            authority: authority,
            customHooks: customHooks
        )
        let durationMs = SandboxTokens.elapsedMilliseconds(from: startInstant, to: clock.now)

        for decision in decisions {
            try await recordAndPublish(
                sessionID: authority.sessionID,
                actorTag: actorTag,
                payload: .hookExecuted(decision: decision, durationMilliseconds: durationMs)
            )
            for logRecord in decision.emittedLogs {
                try await recordAndPublish(
                    sessionID: authority.sessionID,
                    actorTag: logRecord.actorTag,
                    payload: .logEmitted(record: logRecord)
                )
            }
        }
        return decisions
    }

    func offloadTextIfNeeded(_ text: String,
                             sessionID: UUID) async throws -> (preview: String, blobReference: SessionBlobReference?) {
        guard text.utf8.count > SandboxTokens.inlineBlobThresholdBytes else { return (text, nil) }
        let blobRef = try await sessionStore.offloadBlobIfNeeded(text: text, sessionID: sessionID)
        return (String(text.prefix(SandboxTokens.previewMaxCharacters)), blobRef)
    }

    @discardableResult
    func recordAndPublish(
        sessionID: UUID,
        actorTag: AgentActorTag,
        payload: AgentSessionEventPayload
    ) async throws -> AgentSessionEvent {
        let event = AgentSessionEvent(sessionID: sessionID, actorTag: actorTag, payload: payload)
        try await sessionStore.appendEvent(event)
        await eventBus.publish(event)
        return event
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
            logsClearedAt: existingManifest?.logsClearedAt
        )
    }
}
