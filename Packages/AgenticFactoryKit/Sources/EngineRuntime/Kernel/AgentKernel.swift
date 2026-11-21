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
    // periphery:ignore
    let sandboxExecutor: any SandboxExecuting
    let hookDispatcher: any AgentHookDispatching
    let sessionStore: any SessionEventStoring
    // periphery:ignore
    let projectConfigStore: any ProjectConfigStoring
    let systemHarnessProvider: any SystemHarnessProviding

    package nonisolated let artifactStore: any SessionArtifactStoring
    package nonisolated let telemetryStore: any SessionTelemetryStoring
    package nonisolated let promptCacheCoordinator: BranchPromptCacheCoordinator
    package nonisolated let readCacheStore: ToolOutputReadCacheStore
    package nonisolated let rateLimitCoordinator: LLMRateLimitThrottleCoordinator
    package nonisolated let catalogService: SessionCatalogService
    package nonisolated let eventBus: AgentEventBus

    package internal(set) var state: State = .uninitialized
    package internal(set) var activeExecutingAgents: Set<AgentActorTag> = []
    package internal(set) var currentManifest: AgentSessionManifest?
    package internal(set) var activeSnapshotsByAgent: [AgentActorTag: IsolatedWorkspaceSnapshot] = [:]
    package internal(set) var lastSubmittedUserPromptEventID: UUID?
    var turnFileCheckpoints: [UUID: [String: TurnFileBackupEntry]] = [:]

    package init(
        scratchProvider: any ScratchWorkspaceProviding = ScratchWorkspaceProvider(),
        snapshotService: any WorkspaceSnapshotting = WorkspaceSnapshotService(),
        sandboxExecutor: any SandboxExecuting = SandboxProcessRunner(),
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
        self.sandboxExecutor = sandboxExecutor
        self.hookDispatcher = hookDispatcher
        self.sessionStore = sessionStore
        self.projectConfigStore = projectConfigStore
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
        let previousAuthority = state.activeAuthority
        switch state {
        case .bootstrappingSession, .executingTurn, .terminated:
            throw AgentKernelError.invalidStateTransition(current: state.label, expected: State.uninitializedLabel)
        case .uninitialized, .ready:
            break
        }

        let targetSessionID = authority?.sessionID ?? sessionID
        if autoCleanPreviousEmptyScratch,
           let previousAuthority,
           previousAuthority.sessionID != targetSessionID {
            await cleanupEmptySessionIfUnused(authority: previousAuthority)
        }
        activeExecutingAgents.removeAll()
        state = .bootstrappingSession(targetSessionID)

        do {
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
            try await sessionStore.saveManifest(manifest)
            currentManifest = manifest

            try await recordAndPublish(
                sessionID: bootstrap.authority.sessionID,
                actorTag: .mainAgent,
                payload: .sessionStarted(authority: bootstrap.authority)
            )
            _ = try await dispatchAndRecordHooks(
                eventKind: .sessionStart,
                authority: bootstrap.authority,
                actorTag: .mainAgent,
                activeHookTileIDs: activeHookTileIDs,
                customHooks: customHooks
            )

            state = .ready(bootstrap.authority)
            return bootstrap.authority
        } catch {
            state = .uninitialized
            throw error
        }
    }

    /// Прогоняет контур хуков `Stop` для завершения хода или сессии активного агента.
    @discardableResult
    package func dispatchStopHooks(
        actorTag: AgentActorTag = .mainAgent,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async throws -> [AgentHookDecision] {
        guard let authority = state.activeAuthority else { return [] }
        return try await dispatchAndRecordHooks(
            eventKind: .stop,
            authority: authority,
            actorTag: actorTag,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks
        )
    }

    /// Завершает работу актора, инвалидирует кэши и удаляет временные снапшоты рабочих деревьев.
    // periphery:ignore
    package func shutdown(autoCleanEmptyScratch: Bool = true) async {
        let currentAuthority = state.activeAuthority
        activeExecutingAgents.removeAll()
        promptCacheCoordinator.invalidateAll()
        readCacheStore.invalidateAll()
        for snapshot in activeSnapshotsByAgent.values {
            try? await snapshotService.removeSnapshot(snapshot)
        }
        activeSnapshotsByAgent.removeAll()
        if autoCleanEmptyScratch, let currentAuthority {
            await cleanupEmptySessionIfUnused(authority: currentAuthority)
        }
        state = .terminated
    }

    /// Атомарно обновляет метаданные сессии через `catalogService` и синхронизирует `currentManifest`.
    @discardableResult
    package func updateSessionManifest(
        sessionID: UUID,
        mutate: @Sendable (inout AgentSessionManifest) -> Void
    ) async throws -> AgentSessionManifest? {
        let updated = try await catalogService.updateSessionManifest(sessionID: sessionID, mutate: mutate)
        if let updated, currentManifest?.sessionID == sessionID {
            currentManifest = updated
        }
        return updated
    }

    /// Полностью удаляет сессию с диска и сбрасывает состояние актора, если удалена активная сессия.
    package func deleteSession(sessionID: UUID) async throws {
        promptCacheCoordinator.invalidateSession(sessionID)
        readCacheStore.invalidateSession(sessionID)
        try await catalogService.deleteSessionFromDisk(sessionID: sessionID)
        if currentManifest?.sessionID == sessionID {
            activeExecutingAgents.removeAll()
            currentManifest = nil
            state = .uninitialized
        }
    }

    /// Синхронизирует флаг доверия рабочей области (`isWorkspaceTrusted`) для активной сессии в памяти и в
    /// `manifest.json`.
    @discardableResult
    package func setActiveWorkspaceTrust(_ isTrusted: Bool) async throws -> WorkspaceAuthority? {
        guard let currentAuthority = state.activeAuthority else { return nil }
        let updatedAuthority = currentAuthority.updatingWorkspaceTrust(isTrusted)
        switch state {
        case .ready: state = .ready(updatedAuthority)
        case .executingTurn: state = .executingTurn(updatedAuthority)
        case .uninitialized, .bootstrappingSession, .terminated: return nil
        }

        if var manifest = currentManifest {
            manifest.authority = updatedAuthority
            manifest.updatedAt = Date()
            try await sessionStore.saveManifest(manifest)
            currentManifest = manifest
        } else {
            _ = try? await updateSessionManifest(sessionID: updatedAuthority.sessionID) { manifest in
                manifest.authority = updatedAuthority
                manifest.updatedAt = Date()
            }
        }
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

    func touchSessionManifestTimestamp(sessionID: UUID, autoTitleFromPrompt prompt: String? = nil) async throws {
        let fallbackManifest = try? await sessionStore.loadManifest(sessionID: sessionID)
        guard var manifest = currentManifest ?? fallbackManifest else { return }
        manifest.updatedAt = Date()
        if let prompt, !manifest.isCustomTitle, let autoTitle = makeAutoTitle(from: prompt) {
            manifest.title = autoTitle
            manifest.isCustomTitle = true
        }
        try await sessionStore.saveManifest(manifest)
        currentManifest = manifest
    }

    func makeAutoTitle(from prompt: String) -> String? {
        guard let firstLine = prompt
            .components(separatedBy: .newlines)
            .map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) })
            .first(where: { !$0.isEmpty }) else { return nil }
        guard firstLine.count > SandboxTokens.sessionAutoTitleMaxCharacters else { return firstLine }
        return String(firstLine.prefix(SandboxTokens.sessionAutoTitleMaxCharacters))
            .trimmingCharacters(in: .whitespacesAndNewlines)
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
