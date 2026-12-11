// ABOUTME: EngineRuntime/Kernel/AgentKernel+SessionState.swift
// ROLE: Изолированное per-session состояние AgentKernel (SessionRuntimeState) и хелперы доступа по sessionID.
// BOUNDARIES: Запрещены @MainActor, SwiftUI, AppKit, @Observable и AppStrings; доступ только внутри модуля EngineRuntime.
// CONTEXT: Обеспечивает физическую изоляцию состояния, манифестов и чекпоинтов нескольких параллельных чат-сессий.

package import Domain
package import Foundation
import EngineSandbox

/// Метаданные файлового чекпоинта в оперативной памяти (сырые байты хранятся только на диске).
package struct TurnFileCheckpointMetadata: Sendable, Codable, Equatable {
    package let relativePath: String
    package let existedBeforeTurn: Bool
    package let originalSHA256Hex: String?
    package let byteCount: Int
}

/// Изолированный срез рантайм-состояния одной чат-сессии внутри `AgentKernel`.
package struct SessionRuntimeState: Sendable {
    package var state: AgentKernel.State
    package var manifest: AgentSessionManifest
    package var activeExecutingAgents: Set<AgentActorTag>
    package var activeSnapshotsByAgent: [AgentActorTag: IsolatedWorkspaceSnapshot]
    package var lastSubmittedUserPromptEventID: UUID?
    package var turnFileCheckpoints: [UUID: [String: TurnFileCheckpointMetadata]]

    package init(
        state: AgentKernel.State,
        manifest: AgentSessionManifest,
        activeExecutingAgents: Set<AgentActorTag> = [],
        activeSnapshotsByAgent: [AgentActorTag: IsolatedWorkspaceSnapshot] = [:],
        lastSubmittedUserPromptEventID: UUID? = nil
    ) {
        self.state = state
        self.manifest = manifest
        self.activeExecutingAgents = activeExecutingAgents
        self.activeSnapshotsByAgent = activeSnapshotsByAgent
        self.lastSubmittedUserPromptEventID = lastSubmittedUserPromptEventID
        self.turnFileCheckpoints = [:]
    }
}

package extension AgentKernel {
    /// Возвращает текущее состояние конечного автомата для указанной сессии (`.uninitialized`, если не загружена).
    func state(for sessionID: UUID) -> State {
        if bootstrappingSessionIDs.contains(sessionID) {
            return .bootstrappingSession(sessionID)
        }
        return sessions[sessionID]?.state ?? .uninitialized
    }

    /// Возвращает `WorkspaceAuthority` активной сессии, если она находится в состоянии `.ready` или `.executingTurn`.
    func authority(for sessionID: UUID) -> WorkspaceAuthority? {
        sessions[sessionID]?.state.activeAuthority
    }

    /// Возвращает `WorkspaceAuthority` для сессии или выбрасывает `AgentKernelError.invalidStateTransition`.
    func requireAuthority(for sessionID: UUID) throws(AgentKernelError) -> WorkspaceAuthority {
        guard let authority = sessions[sessionID]?.state.activeAuthority else {
            throw AgentKernelError.invalidStateTransition(
                current: state(for: sessionID).label,
                expected: State.readyLabel
            )
        }
        return authority
    }

    /// Возвращает множество активных исполняющихся агентов (`[MA]`, `[SA-N]`) строго для указанной сессии.
    func activeExecutingAgents(for sessionID: UUID) -> Set<AgentActorTag> {
        sessions[sessionID]?.activeExecutingAgents ?? []
    }

    /// Возвращает кэшированный манифест указанной сессии, если он загружен в `AgentKernel`.
    func manifest(for sessionID: UUID) -> AgentSessionManifest? {
        sessions[sessionID]?.manifest
    }

    /// Возвращает `eventID` последнего отправленного пользовательского промпта для указанной сессии.
    func lastSubmittedUserPromptEventID(for sessionID: UUID) -> UUID? {
        sessions[sessionID]?.lastSubmittedUserPromptEventID
    }

    /// Возвращает идентификатор последней автоматически удалённой пустой `Scratch`-сессии и сбрасывает маркер.
    func consumeLastCleanedEmptyScratchSessionID() -> UUID? {
        defer { lastCleanedEmptyScratchSessionID = nil }
        return lastCleanedEmptyScratchSessionID
    }

    /// Возвращает `true`, если хотя бы в одной активной сессии ядра прямо сейчас выполняется ход агента.
    var hasAnyExecutingTurn: Bool {
        sessions.values.contains {
            $0.state.isExecutingTurn || !$0.activeExecutingAgents.isEmpty
        }
    }

    func touchSessionAccess(_ sessionID: UUID) {
        guard sessions[sessionID] != nil else { return }
        nextSessionAccessSequence &+= 1
        sessionAccessSequenceByID[sessionID] = nextSessionAccessSequence
    }
}

extension AgentKernel {
    func evictIdleSessionsIfNeeded(preserving pinnedSessionID: UUID? = nil) {
        let idleIDs = sessions.compactMap { sessionID, runtimeState -> UUID? in
            guard sessionID != pinnedSessionID,
                  !bootstrappingSessionIDs.contains(sessionID),
                  runtimeState.activeExecutingAgents.isEmpty,
                  !runtimeState.state.isExecutingTurn else {
                return nil
            }
            return sessionID
        }
        guard idleIDs.count > maxIdleLoadedSessions else { return }
        let sortedOldestFirst = idleIDs.sorted {
            (sessionAccessSequenceByID[$0] ?? 0) < (sessionAccessSequenceByID[$1] ?? 0)
        }
        let excessCount = idleIDs.count - maxIdleLoadedSessions
        for evictedID in sortedOldestFirst.prefix(excessCount) {
            sessions.removeValue(forKey: evictedID)
            sessionAccessSequenceByID.removeValue(forKey: evictedID)
            handoffBlackboard.evictSession(evictedID)
            releaseDirectCheckoutReservation(for: evictedID)
            if lastBootstrappedSessionID == evictedID {
                lastBootstrappedSessionID = nil
            }
        }
    }

    /// Синхронизирует `workspaceSnapshot` активной сессии в памяти ядра после фоновых мутаций `manifest.json`.
    package func syncSessionWorkspaceSnapshot(
        _ workspaceSnapshot: SessionWorkspaceSnapshot?,
        sessionID: UUID
    ) {
        guard sessions[sessionID] != nil else { return }
        sessions[sessionID]?.manifest.workspaceSnapshot = workspaceSnapshot
    }

    /// Сохраняет манифест сессии, предварительно подтягивая актуальный `workspaceSnapshot` с диска (SSOT).
    @discardableResult
    func saveManifestPreservingWorkspaceSnapshot(
        _ manifest: AgentSessionManifest,
        preloadedDiskManifest: AgentSessionManifest? = nil
    ) async throws -> AgentSessionManifest {
        var merged = manifest
        let diskManifest: AgentSessionManifest? = if let preloadedDiskManifest {
            preloadedDiskManifest
        } else {
            try? await sessionStore.loadManifest(sessionID: manifest.sessionID)
        }
        if let latestWorkspace = diskManifest?.workspaceSnapshot {
            merged.workspaceSnapshot = latestWorkspace
        }
        try await sessionStore.saveManifest(merged)
        if sessions[merged.sessionID] != nil {
            sessions[merged.sessionID]?.manifest = merged
        }
        return merged
    }

    func touchSessionManifestTimestamp(sessionID: UUID, autoTitleFromPrompt prompt: String? = nil) async throws {
        touchSessionAccess(sessionID)
        let diskManifest = try? await sessionStore.loadManifest(sessionID: sessionID)
        let cachedManifest = sessions[sessionID]?.manifest
        guard var manifest = cachedManifest ?? diskManifest else { return }
        manifest.updatedAt = Date()
        if let prompt, !manifest.isCustomTitle, let autoTitle = makeAutoTitle(from: prompt) {
            manifest.title = autoTitle
            manifest.isCustomTitle = true
        }
        try await saveManifestPreservingWorkspaceSnapshot(manifest, preloadedDiskManifest: diskManifest)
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
}
