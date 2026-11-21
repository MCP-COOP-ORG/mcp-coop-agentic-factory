// ABOUTME: EngineRuntime/Kernel/AgentKernel+CheckoutAndUndo.swift
// ROLE: Изоляция git worktree / APFS CoW, промоушен Scratch -> Project, файловые чекпоинты, откат Undo и сканирование изменений/артефактов.
// BOUNDARIES: Запрещены @MainActor, SwiftUI, AppKit и AppStrings; системные сообщения формируются через RuntimeDiagnosticCode.
// CONTEXT: Модуль EngineRuntime (Kernel) пакета AgenticFactoryKit.

package import Domain
package import Foundation
import EngineSandbox

package extension AgentKernel {
    /// Повышает текущую активную `Scratch`-сессию до полноценной проектной директории.
    @discardableResult
    func promoteCurrentScratchSession(
        to targetProjectURL: URL,
        bookmarkData: Data? = nil
    ) async throws -> WorkspaceAuthority {
        guard let currentAuthority = state.activeAuthority else {
            throw AgentKernelError.invalidStateTransition(current: state.label, expected: State.readyLabel)
        }
        guard currentAuthority.mode.isScratch else {
            throw AgentKernelError.sessionAlreadyInProjectMode(sessionID: currentAuthority.sessionID)
        }

        let rawPromotedAuthority = try scratchProvider.promoteScratchToProject(
            authority: currentAuthority,
            targetProjectURL: targetProjectURL,
            bookmarkData: bookmarkData
        )
        var promotedAuthority = catalogService.enrichAuthorityWithCheckoutMetadata(rawPromotedAuthority)
        _ = scratchProvider.cleanupEmptyScratchDirectoryIfNeeded(for: currentAuthority)
        let persistedProject = persistProjectConfigIfNeeded(for: promotedAuthority)
        promotedAuthority = promotedAuthority.updatingWorkspaceTrust(persistedProject?.isTrusted ?? false)
        state = .ready(promotedAuthority)

        if var manifest = currentManifest {
            manifest.authority = promotedAuthority
            manifest.projectID = persistedProject?.id
            manifest.updatedAt = Date()
            try await sessionStore.saveManifest(manifest)
            currentManifest = manifest
        }

        try await recordAndPublish(
            sessionID: promotedAuthority.sessionID,
            actorTag: .mainAgent,
            payload: .sessionStarted(authority: promotedAuthority)
        )
        return promotedAuthority
    }

    /// Перемещает `Scratch`-сессию (активную или фоновую) в указанный проект.
    @discardableResult
    func promoteSessionToProject(
        sessionID: UUID,
        targetProject: ProjectResourceConfig
    ) async throws -> AgentSessionManifest? {
        if state.activeAuthority?.sessionID == sessionID,
           state.activeAuthority?.mode.isScratch == true {
            let targetProjectURL = URL(fileURLWithPath: targetProject.rootDirectoryPath, isDirectory: true)
            let promotedAuthority = try await promoteCurrentScratchSession(to: targetProjectURL)
                .updatingWorkspaceTrust(targetProject.isTrusted)
            state = .ready(promotedAuthority)
            return try await updateSessionManifest(sessionID: sessionID) { manifest in
                manifest.authority = promotedAuthority
                manifest.projectID = targetProject.id
                manifest.updatedAt = Date()
            }
        }
        let promoted = try await catalogService.promoteStoredSessionToProject(
            sessionID: sessionID,
            targetProject: targetProject
        )
        if let promoted, currentManifest?.sessionID == sessionID {
            currentManifest = promoted
        }
        return promoted
    }

    /// Переключает режим изоляции активной проектной сессии между `.directCheckout` и `.isolatedSnapshot` (`git
    /// worktree` / APFS CoW).
    @discardableResult
    func setSessionIsolationMode(_ mode: WorkspaceIsolationMode) async throws -> WorkspaceAuthority {
        guard case let .ready(currentAuthority) = state, !currentAuthority.mode.isScratch else {
            throw AgentKernelError.invalidStateTransition(current: state.label, expected: State.readyLabel)
        }

        let projectRootURL = currentAuthority.projectRootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let metadata = snapshotService.detectCheckoutMetadata(for: projectRootURL)
        let resolvedBranch = metadata.branchName ?? currentAuthority.checkoutContext?.baseBranchName

        var updatedAuthority = currentAuthority
        switch mode {
        case .isolatedSnapshot:
            var baseProjectAuthority = currentAuthority
            baseProjectAuthority.rootDirectoryPath = projectRootURL.path
            let snapshot = try await snapshotService.createSnapshot(for: .mainAgent, authority: baseProjectAuthority)
            activeSnapshotsByAgent[.mainAgent] = snapshot
            updatedAuthority.rootDirectoryPath = snapshot.snapshotDirectoryPath
            updatedAuthority.checkoutContext = WorkspaceCheckoutContext(
                projectRootDirectoryPath: projectRootURL.path,
                baseBranchName: resolvedBranch,
                isGitRepository: metadata.isGitRepository,
                isolationMode: .isolatedSnapshot,
                isolatedDirectoryPath: snapshot.snapshotDirectoryPath
            )

        case .directCheckout:
            if let existingSnapshot = activeSnapshotsByAgent.removeValue(forKey: .mainAgent) {
                try? await snapshotService.removeSnapshot(existingSnapshot)
            } else if let isolatedPath = currentAuthority.checkoutContext?.isolatedDirectoryPath,
                      !isolatedPath.isEmpty, isolatedPath != projectRootURL.path {
                let fallbackSnapshot = IsolatedWorkspaceSnapshot(
                    sessionID: currentAuthority.sessionID,
                    actorTag: .mainAgent,
                    snapshotDirectoryURL: URL(fileURLWithPath: isolatedPath, isDirectory: true),
                    mechanism: metadata.isGitRepository ? .gitWorktree : .apfsCopyOnWrite
                )
                try? await snapshotService.removeSnapshot(fallbackSnapshot)
            }
            updatedAuthority.rootDirectoryPath = projectRootURL.path
            updatedAuthority.checkoutContext = WorkspaceCheckoutContext(
                projectRootDirectoryPath: projectRootURL.path,
                baseBranchName: resolvedBranch,
                isGitRepository: metadata.isGitRepository,
                isolationMode: .directCheckout,
                isolatedDirectoryPath: nil
            )
        }

        state = .ready(updatedAuthority)
        if var manifest = currentManifest {
            manifest.authority = updatedAuthority
            manifest.updatedAt = Date()
            try await sessionStore.saveManifest(manifest)
            currentManifest = manifest
        }

        let diagnostic: RuntimeDiagnosticCode = mode == .isolatedSnapshot
            ? .worktreeIsolationActivated(path: updatedAuthority.rootDirectoryPath)
            : .directCheckoutRestored(path: updatedAuthority.rootDirectoryPath)
        try await emitRuntimeLog(level: .info, actorTag: .mainAgent, message: diagnostic.defaultTechnicalMessage)
        return updatedAuthority
    }

    /// Фиксирует исходное состояние файла до его первой модификации инструментами в рамках текущего хода пользователя.
    func captureFileCheckpointIfNeeded(forTurnUserEventID userEventID: UUID, relativePath: String) async throws {
        guard let authority = state.activeAuthority else { return }
        let rootURL = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let normalizedPath = Self.normalizeCheckpointRelativePath(relativePath, rootURL: rootURL)
        guard !normalizedPath.isEmpty, turnFileCheckpoints[userEventID]?[normalizedPath] == nil else { return }

        let fileURL = rootURL.appendingPathComponent(normalizedPath).standardizedFileURL
        let exists = FileManager.default.fileExists(atPath: fileURL.path)
        let entry = TurnFileBackupEntry(
            relativePath: normalizedPath,
            existedBeforeTurn: exists,
            originalData: exists ? (try? Data(contentsOf: fileURL)) : nil
        )
        turnFileCheckpoints[userEventID, default: [:]][normalizedPath] = entry

        let turnCheckpointsDir = sessionStore.sessionDirectoryURL(for: authority.sessionID)
            .appendingPathComponent(SandboxTokens.checkpointsFolderName, isDirectory: true)
            .appendingPathComponent(userEventID.uuidString, isDirectory: true)
        try? SandboxTokens.ensureOwnerOnlyDirectory(at: turnCheckpointsDir)
        let manifestURL = turnCheckpointsDir.appendingPathComponent(
            SandboxTokens.checkpointsManifestFileName,
            isDirectory: false
        )
        if let allEntries = turnFileCheckpoints[userEventID] {
            let data = try? JSONEncoder().encode(Array(allEntries.values))
            try? data?.write(to: manifestURL, options: .atomic)
        }
    }

    /// Нормализует относительный путь файла относительно корня воркспейса без ведущих `./` и `/`.
    nonisolated static func normalizeCheckpointRelativePath(_ rawPath: String, rootURL: URL?) -> String {
        var trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if let rootURL, trimmed.hasPrefix(SandboxTokens.pathSeparator) {
            let resolvedRootPath = rootURL.resolvingSymlinksInPath().standardizedFileURL.path
            let candidateURL = URL(fileURLWithPath: trimmed).resolvingSymlinksInPath().standardizedFileURL
            let rootPrefix = resolvedRootPath + SandboxTokens.pathSeparator
            if candidateURL.path.hasPrefix(rootPrefix) {
                trimmed = String(candidateURL.path.dropFirst(rootPrefix.count))
            }
        }
        while trimmed.hasPrefix(AgentCacheTokens.dotSlashPrefix) || trimmed.hasPrefix(AgentCacheTokens.slashPrefix) {
            if trimmed.hasPrefix(AgentCacheTokens.dotSlashPrefix) {
                trimmed = String(trimmed.dropFirst(AgentCacheTokens.dotSlashPrefix.count))
            } else if trimmed.hasPrefix(AgentCacheTokens.slashPrefix) {
                trimmed = String(trimmed.dropFirst(AgentCacheTokens.slashPrefix.count))
            }
        }
        return trimmed
    }

    /// Откатывает сессию до указанного хода пользователя, усекая журнал событий, телеметрию и опционально
    /// восстанавливая файлы из чекпоинтов.
    func rollbackToUserPrompt(
        eventID: UUID,
        actorTag: AgentActorTag = .mainAgent,
        revertFileChanges: Bool
    ) async throws {
        guard let authority = state.activeAuthority else {
            throw AgentKernelError.invalidStateTransition(current: state.label, expected: State.readyLabel)
        }

        let removedEvents = try await sessionStore.truncateEventsFrom(
            eventID: eventID,
            sessionID: authority.sessionID,
            actorTag: actorTag
        )

        var rolledBackTurnIDs: [UUID] = [eventID]
        for event in removedEvents {
            if case .userPromptSubmitted = event.payload, !rolledBackTurnIDs.contains(event.id) {
                rolledBackTurnIDs.append(event.id)
            }
        }

        if actorTag == .mainAgent {
            await rollbackSpawnedSubagentEventsIfNeeded(
                fromRemovedParentEvents: removedEvents,
                sessionID: authority.sessionID
            )
        }

        try? await telemetryStore.truncateStepRecords(
            sessionID: authority.sessionID,
            agentActor: actorTag,
            removingTurnIDs: Set(rolledBackTurnIDs)
        )
        promptCacheCoordinator.invalidateSession(authority.sessionID)
        readCacheStore.invalidateSession(authority.sessionID)

        if revertFileChanges {
            let rootURL = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
            let checkpointsBaseDir = sessionStore.sessionDirectoryURL(for: authority.sessionID)
                .appendingPathComponent(SandboxTokens.checkpointsFolderName, isDirectory: true)

            var earliestByPath: [String: TurnFileBackupEntry] = [:]
            for turnID in rolledBackTurnIDs {
                var entries = turnFileCheckpoints[turnID]
                if entries == nil {
                    let manifestURL = checkpointsBaseDir
                        .appendingPathComponent(turnID.uuidString, isDirectory: true)
                        .appendingPathComponent(SandboxTokens.checkpointsManifestFileName, isDirectory: false)
                    if let data = try? Data(contentsOf: manifestURL),
                       let diskEntries = try? JSONDecoder().decode([TurnFileBackupEntry].self, from: data) {
                        entries = Dictionary(uniqueKeysWithValues: diskEntries.map { ($0.relativePath, $0) })
                    }
                }
                if let entries {
                    for (path, entry) in entries where earliestByPath[path] == nil {
                        earliestByPath[path] = entry
                    }
                }
            }

            for (path, entry) in earliestByPath {
                let fileURL = rootURL.appendingPathComponent(path).standardizedFileURL
                if entry.existedBeforeTurn, let data = entry.originalData {
                    try? FileManager.default.createDirectory(
                        at: fileURL.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )
                    try? data.write(to: fileURL, options: .atomic)
                } else if FileManager.default.fileExists(atPath: fileURL.path) {
                    try? FileManager.default.removeItem(at: fileURL)
                }
            }

            for turnID in rolledBackTurnIDs {
                _ = turnFileCheckpoints.removeValue(forKey: turnID)
                try? FileManager.default.removeItem(at: checkpointsBaseDir.appendingPathComponent(
                    turnID.uuidString,
                    isDirectory: true
                ))
            }
        }

        activeExecutingAgents.removeAll()
        state = .ready(authority)
        try await touchSessionManifestTimestamp(sessionID: authority.sessionID)
    }

    /// Записывает событие изменения файла `.fileChanged` в `events-<agentCode>.jsonl` и транслирует его в
    /// `AgentEventBus`.
    func recordFileChange(
        directoryPath: String, fileName: String, kind: AgentChangeKind,
        addedLines: Int = 0, deletedLines: Int = 0, actorTag: AgentActorTag = .mainAgent
    ) async throws {
        guard let authority = state.activeAuthority else { return }
        try await recordAndPublish(
            sessionID: authority.sessionID, actorTag: actorTag,
            payload: .fileChanged(
                directoryPath: directoryPath, fileName: fileName, kind: kind,
                addedLines: max(0, addedLines), deletedLines: max(0, deletedLines)
            )
        )
    }

    /// Записывает событие создания артефакта `.artifactProduced` в `events-<agentCode>.jsonl`.
    func recordArtifact(_ item: AgentArtifactItem, actorTag: AgentActorTag = .mainAgent) async throws {
        guard let authority = state.activeAuthority else { return }
        try await recordAndPublish(
            sessionID: authority.sessionID, actorTag: actorTag,
            payload: .artifactProduced(
                fileName: item.fileName, kind: item.kind, artifactFilePath: item.artifactFilePath,
                byteCount: item.byteCount, sha256Hex: item.sha256Hex
            )
        )
    }

    /// Копирует внешние файлы в карантин `SessionArtifactStore` и фиксирует `.artifactProduced`.
    func attachContextFiles(_ fileURLs: [URL],
                            actorTag: AgentActorTag = .mainAgent) async throws -> SessionArtifactIngestResult {
        let authority: WorkspaceAuthority = if let active = state.activeAuthority {
            active
        } else {
            try await bootstrapSession()
        }
        let ingestResult = artifactStore.ingestExternalFiles(
            fileURLs,
            sessionID: authority.sessionID,
            actorTag: actorTag
        )
        for item in ingestResult.acceptedArtifacts {
            try await recordArtifact(item, actorTag: actorTag)
        }
        return ingestResult
    }

    /// Удаляет прикреплённый артефакт из карантина сессии и фиксирует `.artifactRemoved` в `JSONL`.
    @discardableResult
    func removeAttachedArtifact(fileName: String, kind: AgentArtifactKind,
                                actorTag: AgentActorTag = .mainAgent) async throws -> Bool {
        guard let authority = state.activeAuthority else { return false }
        let removedFromDisk = artifactStore.removeArtifact(
            fileName: fileName,
            kind: kind,
            sessionID: authority.sessionID
        )
        try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: actorTag,
            payload: .artifactRemoved(fileName: fileName, kind: kind)
        )
        return removedFromDisk
    }

    /// Извлекает выходные артефакты (`Plans`, `Walkthroughs`) из ответа модели, сохраняет в карантин и фиксирует
    /// `.artifactProduced`.
    @discardableResult
    func extractAndRecordResponseArtifacts(from responseText: String,
                                           actorTag: AgentActorTag = .mainAgent) async throws -> [AgentArtifactItem] {
        guard let authority = state.activeAuthority else { return [] }
        let extracted = artifactStore.extractAndStoreResponseArtifacts(
            from: responseText,
            sessionID: authority.sessionID,
            actorTag: actorTag
        )
        for item in extracted {
            try await recordArtifact(item, actorTag: actorTag)
        }
        return extracted
    }

    /// Сканирует актуальные файловые изменения и непушнутые коммиты активной рабочей области.
    func scanActiveWorkspaceChanges(using scanner: any WorkspaceChangesScanning = WorkspaceChangesScanner()) async
        -> WorkspaceChangesScanResult {
        guard let authority = state.activeAuthority else { return WorkspaceChangesScanResult() }
        return await scanner.scanChanges(for: authority)
    }

    /// Сканирует карантинные артефакты активной сессии без побочных мутаций состояния UI.
    func scanActiveSessionArtifacts(actorTag: AgentActorTag = .mainAgent) -> SessionArtifactIngestResult {
        guard let authority = state.activeAuthority else { return SessionArtifactIngestResult() }
        return artifactStore.scanSessionArtifacts(
            sessionID: authority.sessionID,
            workspaceAuthority: authority,
            actorTag: actorTag
        )
    }
}
