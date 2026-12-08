// ABOUTME: EngineRuntime/Kernel/AgentKernel+CheckoutAndUndo.swift
// ROLE: Изоляция git worktree / APFS CoW, промоушен Scratch -> Project, файловые чекпоинты, откат Undo и сканирование изменений и артефактов.
// BOUNDARIES: Расширение актора AgentKernel; запрещены @MainActor, SwiftUI, AppKit и AppStrings; сообщения формируются через RuntimeDiagnosticCode.
// CONTEXT: Делегирует низкоуровневое резервное копирование и откат в CheckoutUndoService, синхронизируя состояние рабочей области и песочницы.

package import Domain
package import Foundation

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
            try await saveManifestPreservingWorkspaceSnapshot(manifest)
        }

        try await recordAndPublish(
            sessionID: promotedAuthority.sessionID,
            actorTag: .defaultRoot,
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
            try await saveManifestPreservingWorkspaceSnapshot(manifest)
        }

        let diagnostic: RuntimeDiagnosticCode = mode == .isolatedSnapshot
            ? .worktreeIsolationActivated(path: updatedAuthority.rootDirectoryPath)
            : .directCheckoutRestored(path: updatedAuthority.rootDirectoryPath)
        try await emitRuntimeLog(
            sessionID: sessionID,
            level: .info,
            actorTag: .defaultRoot,
            message: diagnostic.defaultTechnicalMessage
        )
        return updatedAuthority
    }

    private func applyIsolationModeTransition(
        mode: WorkspaceIsolationMode,
        sessionID: UUID,
        currentAuthority: WorkspaceAuthority
    ) async throws -> WorkspaceAuthority {
        let hasActiveSnapshot = sessions[sessionID]?.activeSnapshotsByAgent[.defaultRoot] != nil
        let outcome = try await CheckoutUndoService().transitionIsolationMode(
            to: mode,
            currentAuthority: currentAuthority,
            hasActiveSnapshot: hasActiveSnapshot,
            snapshotService: snapshotService
        )
        if let createdSnapshot = outcome.createdSnapshot {
            sessions[sessionID]?.activeSnapshotsByAgent[.defaultRoot] = createdSnapshot
        }
        if outcome.shouldRemoveActiveSnapshot,
           let existingSnapshot = sessions[sessionID]?.activeSnapshotsByAgent.removeValue(forKey: .defaultRoot) {
            try? await snapshotService.removeSnapshot(existingSnapshot)
        } else if let fallbackSnapshot = outcome.fallbackSnapshotToRemove {
            try? await snapshotService.removeSnapshot(fallbackSnapshot)
        }
        return outcome.updatedAuthority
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

        touchSessionAccess(sessionID)
        let metadata = CheckoutUndoService().captureFileCheckpoint(
            authority: authority,
            userEventID: userEventID,
            normalizedPath: normalizedPath,
            sessionDirectoryURL: sessionStore.sessionDirectoryURL(for: authority.sessionID)
        )
        sessions[sessionID]?.turnFileCheckpoints[userEventID, default: [:]][normalizedPath] = metadata
    }

    /// Нормализует относительный путь файла относительно корня воркспейса без ведущих `./` и `/`.
    nonisolated static func normalizeCheckpointRelativePath(_ rawPath: String, rootURL: URL?) -> String {
        CheckoutUndoService.normalizeCheckpointRelativePath(rawPath, rootURL: rootURL)
    }

    /// Откатывает сессию до указанного хода пользователя, усекая журнал событий, телеметрию и опционально
    /// восстанавливая файлы из чекпоинтов.
    func rollbackToUserPrompt(
        sessionID: UUID,
        eventID: UUID,
        actorTag: AgentActorTag = .defaultRoot,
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

        if actorTag.isDefaultRoot {
            let removedDescendantEvents = await rollbackSpawnedSubagentEventsIfNeeded(
                fromRemovedParentEvents: removedEvents,
                sessionID: authority.sessionID
            )
            await truncateRolledBackHandoffs(
                sessionID: authority.sessionID,
                actorTag: actorTag,
                removedEvents: removedEvents + removedDescendantEvents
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
            CheckoutUndoService().restoreFileCheckpoints(
                forTurnIDs: rolledBackTurnIDs,
                authority: authority,
                sessionDirectoryURL: sessionStore.sessionDirectoryURL(for: authority.sessionID)
            )
            for turnID in rolledBackTurnIDs {
                _ = sessions[sessionID]?.turnFileCheckpoints.removeValue(forKey: turnID)
            }
        }

        sessions[sessionID]?.activeExecutingAgents.removeAll()
        sessions[sessionID]?.state = .ready(authority)
        try await touchSessionManifestTimestamp(sessionID: authority.sessionID)
    }

    /// Записывает событие изменения файла `.fileChanged` в `events-<agentCode>.jsonl` и транслирует его в
    /// `AgentEventBus`.
    func recordFileChange(
        sessionID: UUID,
        directoryPath: String, fileName: String, kind: AgentChangeKind,
        addedLines: Int = 0, deletedLines: Int = 0, actorTag: AgentActorTag = .defaultRoot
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
        actorTag: AgentActorTag = .defaultRoot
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
        actorTag: AgentActorTag = .defaultRoot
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
        actorTag: AgentActorTag = .defaultRoot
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
        actorTag: AgentActorTag = .defaultRoot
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

    private func truncateRolledBackHandoffs(
        sessionID: UUID,
        actorTag: AgentActorTag,
        removedEvents: [AgentSessionEvent]
    ) async {
        let retainedEvents = await (try? sessionStore.loadEvents(
            sessionID: sessionID,
            actorTag: actorTag
        )) ?? []
        let retainedUserTurnCount = retainedEvents.count { event in
            if case .userPromptSubmitted = event.payload {
                return true
            }
            return false
        }
        await CheckoutUndoService().truncateHandoffsForUndo(
            sessionID: sessionID,
            removedEvents: removedEvents,
            retainedUserTurnCount: retainedUserTurnCount,
            blackboard: handoffBlackboard
        )
    }
}
