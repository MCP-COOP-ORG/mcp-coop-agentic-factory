// ABOUTME: AppComposition/LiveOrchestrationAndInspectorPorts+Inspector.swift
// ROLE: Боевые адаптеры SourceControlActionPort и DiagnosticsActionPort для Git-контроля версий, dry-run дельт и диагностического инспектора.
// BOUNDARIES: Запрещены публичные объявления (public), вёрстка SwiftUI и прямые вызовы UI вне реактивных сторов.
// CONTEXT: Связывает операции инспектора изменений и диагностики с сервисами контроля версий и безопасности.

import Domain
import EngineContext
import EngineRuntime
import EngineSandbox
import Foundation
import PresentationState

extension LiveOrchestrationAndInspectorPorts {
    nonisolated enum ShellTokens {
        static let zshExecutablePath = "/bin/zsh"
        static let commandFlag = "-lc"
        static let artifactDedupeSeparator = ":"
    }

    static func makeSourceControlPort(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> SourceControlActionPort {
        SourceControlActionPort(
            scanChanges: { sessionID in
                let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
                return await buildSourceControlSnapshot(services: services, authority: authority)
            },
            loadFileDiff: makeLoadFileDiffHandler(services: services, coordinator: coordinator),
            revertFile: { try await handleRevertFile(
                services: services,
                coordinator: coordinator,
                sessionID: $0,
                fileItem: $1
            ) },
            revertAllChanges: { try await handleRevertAllChanges(
                services: services,
                coordinator: coordinator,
                sessionID: $0
            ) },
            switchIsolationMode: { try await handleSwitchIsolationMode(
                services: services,
                coordinator: coordinator,
                sessionID: $0,
                mode: $1
            ) },
            switchBranch: { try await handleSwitchBranch(
                services: services,
                coordinator: coordinator,
                sessionID: $0,
                branchName: $1
            ) },
            commitChanges: { try await handleCommitChanges(
                services: services,
                coordinator: coordinator,
                sessionID: $0,
                message: $1
            ) },
            pushCurrentBranch: makePushBranchHandler(services: services, coordinator: coordinator),
            runShadowDryRun: { try await handleRunShadowDryRun(
                services: services,
                coordinator: coordinator,
                sessionID: $0,
                commandLine: $1
            ) },
            applyShadowDryRun: { try await handleApplyShadowDryRun(
                services: services,
                coordinator: coordinator,
                sessionID: $0,
                deltaID: $1
            ) },
            discardShadowDryRun: makeDiscardDryRunHandler(services: services, coordinator: coordinator),
            loadDiffIntentMetadata: makeLoadDiffIntentMetadataHandler(services: services, coordinator: coordinator),
            applyRaceWinner: makeApplyRaceWinnerHandler(services: services, coordinator: coordinator),
            discardRace: makeDiscardRaceHandler(services: services),
            loadRaceCandidateDiff: makeLoadRaceCandidateDiffHandler(services: services)
        )
    }

    private static func makeLoadFileDiffHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (UUID, AgentChangedFileItem) async throws -> AgentFileDiffDocument {
        { sessionID, fileItem in
            let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
            return await buildDiffOffMainActor(
                diffProvider: services.diffProvider,
                fileItem: fileItem,
                authority: authority
            )
        }
    }

    private static func makePushBranchHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (UUID) async throws -> SourceControlSnapshot {
        { sessionID in
            let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
            _ = await services.sandboxPolicyService.pushUnpushedCommits(
                authority: authority,
                kernel: services.kernel
            )
            return await buildSourceControlSnapshot(services: services, authority: authority)
        }
    }

    private static func makeDiscardDryRunHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (UUID, UUID) async -> Void {
        { _, deltaID in
            guard let delta = resolveStagedDelta(deltaID: deltaID, services: services, coordinator: coordinator) else {
                return
            }
            services.stagedShadowDeltasByID.removeValue(forKey: deltaID)
            await services.sandboxPolicyService.discardShadowDelta(delta, kernel: services.kernel)
        }
    }

    private static func makeLoadDiffIntentMetadataHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (UUID, [String]) async -> DiffIntentMetadata {
        { sessionID, relativePaths in
            guard !relativePaths.isEmpty else { return .empty }
            let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
            return await loadDiffIntentMetadataOffMainActor(
                scanner: services.contextGraphScanner,
                handoffBlackboard: services.kernel.handoffBlackboard,
                authority: authority,
                sessionID: sessionID,
                relativePaths: relativePaths
            )
        }
    }

    @concurrent
    private nonisolated static func loadDiffIntentMetadataOffMainActor(
        scanner: WorkspaceContextGraphScanner,
        handoffBlackboard: SessionHandoffBlackboard,
        authority: WorkspaceAuthority?,
        sessionID: UUID,
        relativePaths: [String]
    ) async -> DiffIntentMetadata {
        if !handoffBlackboard.isSessionLoaded(sessionID) {
            _ = try? await handoffBlackboard.replaySession(sessionID)
        }
        let snapshot = scanner.scanContextGraph(workspaceAuthority: authority)
        let impact = ContextGraphDiffImpactAnalyzer().analyze(
            relativePaths: relativePaths,
            in: snapshot
        )
        let envelopes = handoffBlackboard.allEnvelopes(sessionID: sessionID)
        let attributions = SessionHandoffAttributionResolver().resolve(
            relativePaths: relativePaths,
            envelopes: envelopes
        )
        return DiffIntentMetadata(impact: impact, attributionsByPath: attributions)
    }

    static func makeDiagnosticsPort(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> DiagnosticsActionPort {
        var port = DiagnosticsActionPort()
        port.loadDiagnostics = { sessionID in
            let authority = await coordinator.resolveAuthority(using: services, sessionID: sessionID)
            async let loaded = loadDiagnosticsOffMainActor(
                sessionID: sessionID,
                authority: authority,
                catalogService: services.catalogService,
                sessionEventStore: services.sessionEventStore,
                artifactStore: services.artifactStore
            )
            async let auditEvents = loadSecurityAuditEventsConcurrently(
                logger: services.auditLogger,
                sessionEventStore: services.sessionEventStore,
                sessionID: sessionID
            )
            let (diagnosticsPayload, resolvedAuditEvents) = await (loaded, auditEvents)
            return DiagnosticsSnapshot(
                logs: diagnosticsPayload.logs,
                artifacts: diagnosticsPayload.artifacts,
                securityAuditEvents: resolvedAuditEvents
            )
        }
        port.clearLogs = { sessionID in
            let clearedAt = Date()
            _ = try await services.kernel.updateSessionManifest(sessionID: sessionID) { manifest in
                manifest.logsClearedAt = clearedAt
            }
        }
        port.revealArtifactInFinder = { _, artifact in
            guard let path = artifact.artifactFilePath, !path.isEmpty else { return }
            services.workspaceSystem.revealInFinder(url: URL(fileURLWithPath: path))
        }
        port.deleteArtifact = { sessionID, artifact in
            guard let sessionID else { return }
            _ = try? await services.kernel.removeAttachedArtifact(
                sessionID: sessionID,
                fileName: artifact.fileName,
                kind: artifact.kind,
                actorTag: artifact.actorTag
            )
        }
        attachSecurityAuditHandlers(to: &port, services: services)
        port.flagLogAsEvalCase = makeFlagLogAsEvalCaseHandler(services: services, coordinator: coordinator)
        port.loadFullHandoffEnvelope = { sessionID, handoffID in
            try await loadFullHandoffEnvelopeOffMainActor(
                sessionID: sessionID,
                handoffID: handoffID,
                kernel: services.kernel
            )
        }
        return port
    }

    private static func attachSecurityAuditHandlers(
        to port: inout DiagnosticsActionPort,
        services: RuntimeServiceGraph
    ) {
        port.loadSecurityAuditEvents = { sessionID in
            await loadSecurityAuditEventsConcurrently(
                logger: services.auditLogger,
                sessionEventStore: services.sessionEventStore,
                sessionID: sessionID
            )
        }
        port.clearSecurityAuditEvents = { sessionID in
            // Append-only журнал на диске не удаляется; сохраняем watermark очистки в манифесте сессии.
            guard let sessionID else { return }
            let clearedAt = Date()
            _ = try await services.kernel.updateSessionManifest(sessionID: sessionID) { manifest in
                manifest.securityAuditClearedAt = clearedAt
            }
        }
    }

    private static func makeFlagLogAsEvalCaseHandler(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> @MainActor (_ log: AgentRuntimeLogRecord, _ note: String?) async throws -> EvalGoldenCase {
        { log, note in
            let selectedSessionID = coordinator.workbench?.projects.selectedSessionID
            let detailText = log.details ?? log.message
            let candidate = EvalGoldenCase(
                origin: .manual,
                metadata: EvalGoldenCaseMetadata(
                    sessionID: selectedSessionID,
                    turnID: log.turnID,
                    modelIdentifier: nil
                ),
                promptSummary: log.message,
                diagnosticSummary: "[\(log.actorTag.code)] \(detailText)",
                userNote: note
            )
            return try await appendEvalGoldenCaseOffMainActor(
                store: services.evalGoldenCaseStore,
                candidate: candidate
            )
        }
    }

    @concurrent
    private nonisolated static func appendEvalGoldenCaseOffMainActor(
        store: EvalGoldenCaseStore,
        candidate: EvalGoldenCase
    ) async throws -> EvalGoldenCase {
        try await store.append(candidate)
    }

    @concurrent
    private nonisolated static func loadSecurityAuditEventsConcurrently(
        logger: SecurityAuditLedgerStore,
        sessionEventStore: JSONLSessionEventStore,
        sessionID: UUID?
    ) async -> [SecurityAuditEvent] {
        guard let sessionID else { return [] }
        let clearedAfter = await (try? sessionEventStore.loadManifest(sessionID: sessionID))?.securityAuditClearedAt
        return await logger.loadRecentEvents(
            forSessionID: sessionID,
            after: clearedAfter
        )
    }

    private static func handleRevertFile(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        fileItem: AgentChangedFileItem
    ) async throws -> SourceControlSnapshot {
        let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
        _ = await services.sandboxPolicyService.revertChangedFile(
            fileItem,
            authority: authority,
            kernel: services.kernel
        )
        await coordinator.workbench?.orchestration.refreshContextGraph()
        return await buildSourceControlSnapshot(services: services, authority: authority)
    }

    private static func handleRevertAllChanges(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID
    ) async throws -> SourceControlSnapshot {
        let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
        let currentFiles: [AgentChangedFileItem] = if let cached = coordinator.workbench?.sourceControl.changedFiles,
                                                      !cached.isEmpty {
            cached
        } else {
            await (services.changesScanner.scanChanges(for: authority)).changedFiles
        }
        _ = await services.sandboxPolicyService.revertAllChangedFiles(
            currentFiles,
            authority: authority,
            kernel: services.kernel
        )
        await coordinator.workbench?.orchestration.refreshContextGraph()
        return await buildSourceControlSnapshot(services: services, authority: authority)
    }

    private static func handleSwitchIsolationMode(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        mode: WorkspaceIsolationMode
    ) async throws -> SourceControlSnapshot {
        guard let manifest = await coordinator.resolveManifest(using: services, sessionID: sessionID) else {
            throw LiveCompositionError.sessionNotFound(sessionID)
        }
        await services.ensureSessionBootstrapped(manifest)
        let updatedAuthority = try await services.kernel.setSessionIsolationMode(mode, sessionID: sessionID)
        if let refreshed = try? await services.sessionEventStore.loadManifest(sessionID: sessionID) {
            coordinator.workbench?.projects.upsertSessionManifest(refreshed)
        }
        return await buildSourceControlSnapshot(services: services, authority: updatedAuthority)
    }

    private static func handleSwitchBranch(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        branchName: String
    ) async throws -> SourceControlSnapshot {
        let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
        let output = await checkoutBranchOffMainActor(branchName: branchName, authority: authority)
        if !output.isSuccess {
            throw LiveCompositionError.gitOperationFailed(output.stderrUTF8)
        }
        return await buildSourceControlSnapshot(services: services, authority: authority)
    }

    private static func handleCommitChanges(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        message: String
    ) async throws -> SourceControlSnapshot {
        let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
        let output = await commitChangesOffMainActor(message: message, authority: authority)
        if !output.isSuccess {
            throw LiveCompositionError.gitOperationFailed(output.stderrUTF8)
        }
        return await buildSourceControlSnapshot(services: services, authority: authority)
    }

    private static func handleRunShadowDryRun(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        commandLine: String
    ) async throws -> ShadowDryRunOutcome {
        let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
        let commandSpec = SandboxCommandSpec(
            executablePath: ShellTokens.zshExecutablePath,
            arguments: [ShellTokens.commandFlag, commandLine],
            workingDirectoryURL: authority.rootDirectoryURL
        )
        let proxyEndpoint = await services.sandboxPolicyService.ensureEgressProxyEndpoint(for: sessionID)
        let outcome = try await services.shadowDryRunService.executeDryRun(
            command: commandSpec,
            commandLine: commandLine,
            authority: authority,
            sandboxExecutor: services.sandboxRunner,
            egressProxyEndpoint: proxyEndpoint,
            forceManualReview: true
        )
        services.stagedShadowDeltasByID[outcome.delta.id] = outcome.delta
        return outcome
    }

    private static func handleApplyShadowDryRun(
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox,
        sessionID: UUID,
        deltaID: UUID
    ) async throws -> SourceControlSnapshot {
        let authority = try await coordinator.requireAuthority(using: services, sessionID: sessionID)
        guard let delta = resolveStagedDelta(deltaID: deltaID, services: services, coordinator: coordinator) else {
            throw LiveCompositionError.shadowDeltaNotFound(deltaID)
        }
        _ = await services.sandboxPolicyService.applyShadowDelta(
            delta,
            authority: authority,
            kernel: services.kernel
        )
        services.stagedShadowDeltasByID.removeValue(forKey: deltaID)
        return await buildSourceControlSnapshot(services: services, authority: authority)
    }

    private static func resolveStagedDelta(
        deltaID: UUID,
        services: RuntimeServiceGraph,
        coordinator: WorkbenchCoordinatorBox
    ) -> ShadowExecutionDelta? {
        if let staged = services.stagedShadowDeltasByID[deltaID] {
            return staged
        }
        if let activeOutcome = coordinator.workbench?.sourceControl.shadowDryRunOutcome,
           activeOutcome.delta.id == deltaID {
            return activeOutcome.delta
        }
        return nil
    }

    static func buildSourceControlSnapshot(
        services: RuntimeServiceGraph,
        authority: WorkspaceAuthority
    ) async -> SourceControlSnapshot {
        let scan = await scanWorkspaceChangesOffMainActor(scanner: services.changesScanner, authority: authority)
        return SourceControlSnapshot(
            changedFiles: scan.changedFiles,
            unpushedCommits: scan.unpushedCommits,
            branchName: scan.detectedBranchName,
            availableBranches: scan.availableBranches,
            isolationMode: authority.checkoutContext?.isolationMode ?? .directCheckout,
            isGitRepository: scan.isGitRepository
        )
    }
}
