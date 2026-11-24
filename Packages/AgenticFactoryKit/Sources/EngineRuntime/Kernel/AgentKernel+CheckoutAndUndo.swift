// ABOUTME: EngineRuntime/Kernel/AgentKernel+CheckoutAndUndo.swift
// ROLE: Изоляция git worktree / APFS CoW, промоушен Scratch -> Project, файловые чекпоинты, откат Undo и сканирование изменений/артефактов.
// BOUNDARIES: Запрещены @MainActor, SwiftUI, AppKit и AppStrings; системные сообщения формируются через RuntimeDiagnosticCode.
// CONTEXT: Модуль EngineRuntime (Kernel) пакета AgenticFactoryKit.

package import Domain
package import Foundation
import EngineSandbox

package extension AgentKernel {
    /// Повышает указанную `Scratch`-сессию до полноценной проектной директории.
    @discardableResult
    func promoteCurrentScratchSession(
        sessionID: UUID,
        to targetProjectURL: URL,
        bookmarkData: Data? = nil
    ) async throws -> WorkspaceAuthority {
        let currentAuthority = try requireAuthority(for: sessionID)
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
        sessions[sessionID]?.state = .ready(promotedAuthority)

        if var manifest = sessions[sessionID]?.manifest {
            manifest.authority = promotedAuthority
            manifest.projectID = persistedProject?.id
            manifest.updatedAt = Date()
            try await sessionStore.saveManifest(manifest)
            sessions[sessionID]?.manifest = manifest
        }

        try await recordAndPublish(
            sessionID: promotedAuthority.sessionID,
            actorTag: .mainAgent,
            payload: .sessionStarted(authority: promotedAuthority)
        )
        return promotedAuthority
    }

    /// Перемещает `Scratch`-сессию (активную в ядре или фоновую на диске) в указанный проект.
    @discardableResult
    func promoteSessionToProject(
        sessionID: UUID,
        targetProject: ProjectResourceConfig
    ) async throws -> AgentSessionManifest? {
        if let activeAuthority = authority(for: sessionID),
           activeAuthority.mode.isScratch {
            let targetProjectURL = URL(fileURLWithPath: targetProject.rootDirectoryPath, isDirectory: true)
            let promotedAuthority = try await promoteCurrentScratchSession(
                sessionID: sessionID,
                to: targetProjectURL
            ).updatingWorkspaceTrust(targetProject.isTrusted)
            sessions[sessionID]?.state = .ready(promotedAuthority)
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
        if let promoted, sessions[sessionID] != nil {
            sessions[sessionID]?.manifest = promoted
        }
        return promoted
    }

    /// Автоматически переводит сессию в `.isolatedSnapshot`, если в том же `projectRootDirectoryPath` уже идёт
    /// активный ход другой сессии в режиме `.directCheckout`.
    @discardableResult
    func ensureIsolatedSnapshotIfProjectCheckoutBusy(sessionID: UUID) async throws -> AgentSessionManifest? {
        guard case let .ready(currentAuthority) = state(for: sessionID),
              !currentAuthority.mode.isScratch,
              (currentAuthority.checkoutContext?.isolationMode ?? .directCheckout) == .directCheckout else {
            return nil
        }
        let targetRootPath = currentAuthority.projectRootDirectoryURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
        let isReservedByOther = reservedDirectCheckoutSessionsByRootPath[targetRootPath]
            .map { $0 != sessionID } ?? false
        let hasBusyDirectCheckout = isReservedByOther || sessions.contains { otherID, otherSession in
            guard otherID != sessionID,
                  case let .executingTurn(otherAuthority) = otherSession.state,
                  !otherAuthority.mode.isScratch,
                  (otherAuthority.checkoutContext?.isolationMode ?? .directCheckout) == .directCheckout else {
                return false
            }
            let otherRootPath = otherAuthority.projectRootDirectoryURL
                .resolvingSymlinksInPath()
                .standardizedFileURL
                .path
            return otherRootPath == targetRootPath
        }
        guard hasBusyDirectCheckout else {
            reservedDirectCheckoutSessionsByRootPath[targetRootPath] = sessionID
            return nil
        }
        _ = try await setSessionIsolationMode(.isolatedSnapshot, sessionID: sessionID)
        return sessions[sessionID]?.manifest
    }

    func releaseDirectCheckoutReservation(for sessionID: UUID) {
        let keysToRemove = reservedDirectCheckoutSessionsByRootPath
            .filter { $0.value == sessionID }
            .map(\.key)
        for key in keysToRemove {
            reservedDirectCheckoutSessionsByRootPath.removeValue(forKey: key)
        }
    }

    /// Переключает режим изоляции проектной сессии между `.directCheckout` и `.isolatedSnapshot` (`git worktree` / APFS
    /// CoW).
    @discardableResult
    func setSessionIsolationMode(_ mode: WorkspaceIsolationMode, sessionID: UUID) async throws -> WorkspaceAuthority {
        guard case let .ready(currentAuthority) = state(for: sessionID), !currentAuthority.mode.isScratch else {
            throw AgentKernelError.invalidStateTransition(
                current: state(for: sessionID).label,
                expected: State.readyLabel
            )
        }

        let updatedAuthority = try await applyIsolationModeTransition(
            mode: mode,
            sessionID: sessionID,
            currentAuthority: currentAuthority
        )

        sessions[sessionID]?.state = .ready(updatedAuthority)
        if var manifest = sessions[sessionID]?.manifest {
            manifest.authority = updatedAuthority
            manifest.updatedAt = Date()
            try await sessionStore.saveManifest(manifest)
            sessions[sessionID]?.manifest = manifest
        }

        let diagnostic: RuntimeDiagnosticCode = mode == .isolatedSnapshot
            ? .worktreeIsolationActivated(path: updatedAuthority.rootDirectoryPath)
            : .directCheckoutRestored(path: updatedAuthority.rootDirectoryPath)
        try await emitRuntimeLog(
            sessionID: sessionID,
            level: .info,
            actorTag: .mainAgent,
            message: diagnostic.defaultTechnicalMessage
        )
        return updatedAuthority
    }

    private func applyIsolationModeTransition(
        mode: WorkspaceIsolationMode,
        sessionID: UUID,
        currentAuthority: WorkspaceAuthority
    ) async throws -> WorkspaceAuthority {
        let projectRootURL = currentAuthority.projectRootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let metadata = snapshotService.detectCheckoutMetadata(for: projectRootURL)
        let resolvedBranch = metadata.branchName ?? currentAuthority.checkoutContext?.baseBranchName
        var updatedAuthority = currentAuthority

        switch mode {
        case .isolatedSnapshot:
            var baseProjectAuthority = currentAuthority
            baseProjectAuthority.rootDirectoryPath = projectRootURL.path
            let snapshot = try await snapshotService.createSnapshot(for: .mainAgent, authority: baseProjectAuthority)
            sessions[sessionID]?.activeSnapshotsByAgent[.mainAgent] = snapshot
            updatedAuthority.rootDirectoryPath = snapshot.snapshotDirectoryPath
            updatedAuthority.checkoutContext = WorkspaceCheckoutContext(
                projectRootDirectoryPath: projectRootURL.path,
                baseBranchName: resolvedBranch,
                isGitRepository: metadata.isGitRepository,
                isolationMode: .isolatedSnapshot,
                isolatedDirectoryPath: snapshot.snapshotDirectoryPath
            )

        case .directCheckout:
            if let existingSnapshot = sessions[sessionID]?.activeSnapshotsByAgent.removeValue(forKey: .mainAgent) {
                try? await snapshotService.removeSnapshot(existingSnapshot)
            } else if let isolatedPath = currentAuthority.checkoutContext?.isolatedDirectoryPath,
                      !isolatedPath.isEmpty, isolatedPath != projectRootURL.path {
                let fallbackSnapshot = IsolatedWorkspaceSnapshot(
                    sessionID: currentAuthority.sessionID,
                    actorTag: .mainAgent,
                    snapshotDirectoryURL: URL(fileURLWithPath: isolatedPath, isDirectory: true),
                    mechanism: metadata.isGitRepository ? .gitWorktree : .apfsCopyOnWrite,
                    sourceProjectRootURL: projectRootURL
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
        return updatedAuthority
    }

    /// Фиксирует исходное состояние файла до его первой модификации инструментами в рамках текущего хода пользователя.
    // swiftlint:disable async_without_await
    func captureFileCheckpointIfNeeded(
        sessionID: UUID,
        forTurnUserEventID userEventID: UUID,
        relativePath: String
    ) async throws {
        // swiftlint:enable async_without_await
        guard let authority = authority(for: sessionID) else { return }
        let rootURL = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let normalizedPath = Self.normalizeCheckpointRelativePath(relativePath, rootURL: rootURL)
        guard !normalizedPath.isEmpty,
              sessions[sessionID]?.turnFileCheckpoints[userEventID]?[normalizedPath] == nil else { return }

        let fileURL = rootURL.appendingPathComponent(normalizedPath).standardizedFileURL
        let exists = FileManager.default.fileExists(atPath: fileURL.path)
        let entry = TurnFileBackupEntry(
            relativePath: normalizedPath,
            existedBeforeTurn: exists,
            originalData: exists ? (try? Data(contentsOf: fileURL)) : nil
        )
        sessions[sessionID]?.turnFileCheckpoints[userEventID, default: [:]][normalizedPath] = entry

        let turnCheckpointsDir = sessionStore.sessionDirectoryURL(for: authority.sessionID)
            .appendingPathComponent(SandboxTokens.checkpointsFolderName, isDirectory: true)
            .appendingPathComponent(userEventID.uuidString, isDirectory: true)
        try? SandboxTokens.ensureOwnerOnlyDirectory(at: turnCheckpointsDir)
        let manifestURL = turnCheckpointsDir.appendingPathComponent(
            SandboxTokens.checkpointsManifestFileName,
            isDirectory: false
        )
        if let allEntries = sessions[sessionID]?.turnFileCheckpoints[userEventID] {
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
        sessionID: UUID,
        eventID: UUID,
        actorTag: AgentActorTag = .mainAgent,
        revertFileChanges: Bool
    ) async throws {
        let authority = try requireAuthority(for: sessionID)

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
            restoreFileCheckpoints(forTurnIDs: rolledBackTurnIDs, authority: authority)
        }

        sessions[sessionID]?.activeExecutingAgents.removeAll()
        sessions[sessionID]?.state = .ready(authority)
        try await touchSessionManifestTimestamp(sessionID: authority.sessionID)
    }

    private func restoreFileCheckpoints(forTurnIDs turnIDs: [UUID], authority: WorkspaceAuthority) {
        let sessionID = authority.sessionID
        let rootURL = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let checkpointsBaseDir = sessionStore.sessionDirectoryURL(for: sessionID)
            .appendingPathComponent(SandboxTokens.checkpointsFolderName, isDirectory: true)

        let earliestByPath = collectEarliestCheckpoints(
            sessionID: sessionID,
            forTurnIDs: turnIDs,
            checkpointsBaseDir: checkpointsBaseDir
        )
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

        for turnID in turnIDs {
            _ = sessions[sessionID]?.turnFileCheckpoints.removeValue(forKey: turnID)
            try? FileManager.default.removeItem(at: checkpointsBaseDir.appendingPathComponent(
                turnID.uuidString,
                isDirectory: true
            ))
        }
    }

    private func collectEarliestCheckpoints(
        sessionID: UUID,
        forTurnIDs turnIDs: [UUID],
        checkpointsBaseDir: URL
    ) -> [String: TurnFileBackupEntry] {
        var earliestByPath: [String: TurnFileBackupEntry] = [:]
        for turnID in turnIDs {
            let entries = loadCheckpointEntries(
                sessionID: sessionID,
                forTurnID: turnID,
                checkpointsBaseDir: checkpointsBaseDir
            )
            for (path, entry) in entries where earliestByPath[path] == nil {
                earliestByPath[path] = entry
            }
        }
        return earliestByPath
    }

    private func loadCheckpointEntries(
        sessionID: UUID,
        forTurnID turnID: UUID,
        checkpointsBaseDir: URL
    ) -> [String: TurnFileBackupEntry] {
        if let inMemory = sessions[sessionID]?.turnFileCheckpoints[turnID] {
            return inMemory
        }
        let manifestURL = checkpointsBaseDir
            .appendingPathComponent(turnID.uuidString, isDirectory: true)
            .appendingPathComponent(SandboxTokens.checkpointsManifestFileName, isDirectory: false)
        guard let data = try? Data(contentsOf: manifestURL),
              let diskEntries = try? JSONDecoder().decode([TurnFileBackupEntry].self, from: data) else {
            return [:]
        }
        return Dictionary(uniqueKeysWithValues: diskEntries.map { ($0.relativePath, $0) })
    }

    /// Записывает событие изменения файла `.fileChanged` в `events-<agentCode>.jsonl` и транслирует его в
    /// `AgentEventBus`.
    func recordFileChange(
        sessionID: UUID,
        directoryPath: String, fileName: String, kind: AgentChangeKind,
        addedLines: Int = 0, deletedLines: Int = 0, actorTag: AgentActorTag = .mainAgent
    ) async throws {
        guard authority(for: sessionID) != nil else { return }
        try await recordAndPublish(
            sessionID: sessionID, actorTag: actorTag,
            payload: .fileChanged(
                directoryPath: directoryPath, fileName: fileName, kind: kind,
                addedLines: max(0, addedLines), deletedLines: max(0, deletedLines)
            )
        )
    }

    /// Записывает событие создания артефакта `.artifactProduced` в `events-<agentCode>.jsonl`.
    func recordArtifact(
        _ item: AgentArtifactItem,
        sessionID: UUID,
        actorTag: AgentActorTag = .mainAgent
    ) async throws {
        guard authority(for: sessionID) != nil else { return }
        try await recordAndPublish(
            sessionID: sessionID, actorTag: actorTag,
            payload: .artifactProduced(
                fileName: item.fileName, kind: item.kind, artifactFilePath: item.artifactFilePath,
                byteCount: item.byteCount, sha256Hex: item.sha256Hex
            )
        )
    }

    /// Копирует внешние файлы в карантин `SessionArtifactStore` и фиксирует `.artifactProduced`.
    func attachContextFiles(
        _ fileURLs: [URL],
        sessionID: UUID,
        actorTag: AgentActorTag = .mainAgent
    ) async throws -> SessionArtifactIngestResult {
        let resolvedAuthority: WorkspaceAuthority = if let existing = authority(for: sessionID) {
            existing
        } else {
            try await bootstrapSession(sessionID: sessionID)
        }
        let ingestResult = artifactStore.ingestExternalFiles(
            fileURLs,
            sessionID: resolvedAuthority.sessionID,
            actorTag: actorTag
        )
        for item in ingestResult.acceptedArtifacts {
            try await recordArtifact(item, sessionID: resolvedAuthority.sessionID, actorTag: actorTag)
        }
        return ingestResult
    }

    /// Удаляет прикреплённый артефакт из карантина сессии и фиксирует `.artifactRemoved` в `JSONL`.
    @discardableResult
    func removeAttachedArtifact(
        sessionID: UUID,
        fileName: String,
        kind: AgentArtifactKind,
        actorTag: AgentActorTag = .mainAgent
    ) async throws -> Bool {
        let removedFromDisk = artifactStore.removeArtifact(
            fileName: fileName,
            kind: kind,
            sessionID: sessionID
        )
        if authority(for: sessionID) != nil {
            try await recordAndPublish(
                sessionID: sessionID,
                actorTag: actorTag,
                payload: .artifactRemoved(fileName: fileName, kind: kind)
            )
        }
        return removedFromDisk
    }

    /// Извлекает выходные артефакты (`Plans`, `Walkthroughs`) из ответа модели, сохраняет в карантин и фиксирует
    /// `.artifactProduced`.
    @discardableResult
    func extractAndRecordResponseArtifacts(
        from responseText: String,
        sessionID: UUID,
        actorTag: AgentActorTag = .mainAgent
    ) async throws -> [AgentArtifactItem] {
        guard authority(for: sessionID) != nil else { return [] }
        let extracted = artifactStore.extractAndStoreResponseArtifacts(
            from: responseText,
            sessionID: sessionID,
            actorTag: actorTag
        )
        for item in extracted {
            try await recordArtifact(item, sessionID: sessionID, actorTag: actorTag)
        }
        return extracted
    }
}
