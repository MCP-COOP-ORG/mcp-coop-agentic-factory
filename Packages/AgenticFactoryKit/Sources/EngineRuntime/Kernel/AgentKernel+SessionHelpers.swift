// ABOUTME: EngineRuntime/Kernel/AgentKernel+SessionHelpers.swift
// ROLE: Вспомогательные операции AgentKernel по очистке пустых сессий, публикации событий, оффлоаду блобов и хукам.
// BOUNDARIES: Запрещены импорты UI и прямое управление графом представлений; работает внутри изоляции актора AgentKernel.
// CONTEXT: Разгружает корневой файл AgentKernel.swift, сохраняя SRP и запас до лимита строк.

package import Foundation
import Domain
import EngineSandbox

extension AgentKernel {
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
        let events = await (try? sessionStore.loadEvents(sessionID: sessionID, actorTag: .defaultRoot)) ?? []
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

    func offloadTextIfNeeded(
        _ text: String,
        sessionID: UUID
    ) async throws -> (preview: String, blobReference: SessionBlobReference?) {
        guard text.utf8.count > SandboxTokens.inlineBlobThresholdBytes else { return (text, nil) }
        let blobRef = try await sessionStore.offloadBlobIfNeeded(text: text, sessionID: sessionID)
        return (String(text.prefix(SandboxTokens.previewMaxCharacters)), blobRef)
    }

    @discardableResult
    func recordAndPublish(
        eventID: UUID = UUID(),
        sessionID: UUID,
        actorTag: AgentActorTag,
        payload: AgentSessionEventPayload
    ) async throws -> AgentSessionEvent {
        let event = AgentSessionEvent(id: eventID, sessionID: sessionID, actorTag: actorTag, payload: payload)
        try await sessionStore.appendEvent(event)
        await eventBus.publish(event)
        return event
    }
}
