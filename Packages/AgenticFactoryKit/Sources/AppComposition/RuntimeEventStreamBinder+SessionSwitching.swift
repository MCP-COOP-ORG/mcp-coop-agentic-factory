// ABOUTME: AppComposition/RuntimeEventStreamBinder+SessionSwitching.swift
// ROLE: Frame-0 синхронное переключение сессий с LRU-кэшированием, 3-фазной гидратацией (SWR) и фоновой синхронизацией MCP.
// BOUNDARIES: Расширение RuntimeEventStreamBinder на @MainActor; запрещены синхронный дисковый I/O и сетевые вызовы на MainActor.
// CONTEXT: Обеспечивает мгновенное переключение чатов и проектов без хвостов от предыдущей сессии и авто-подключение MCP проекта.

package import Domain
package import Foundation
import PresentationState

package extension RuntimeEventStreamBinder {
    /// Канонизирует URL директории проекта с разрешением симлинков и стандартизацией пути.
    nonisolated static func canonicalWorkspaceRootPath(for directoryURL: URL) -> String {
        directoryURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
    }

    /// Канонизирует строковый путь директории проекта для ключей кэша и сопоставления рабочей области.
    nonisolated static func canonicalWorkspaceRootPath(forDirectoryPath path: String) -> String {
        canonicalWorkspaceRootPath(for: URL(fileURLWithPath: path, isDirectory: true))
    }

    /// Вычисляет канонический путь корня проекта для `WorkspaceCache` (`nil` для Scratch-сессий).
    nonisolated static func canonicalWorkspaceRootPath(for authority: WorkspaceAuthority?) -> String? {
        guard let authority, !authority.mode.isScratch else {
            return nil
        }
        return canonicalWorkspaceRootPath(for: authority.projectRootDirectoryURL)
    }

    /// Запускает мгновенное Frame-0 переключение сторов и 3-фазную фоновую гидратацию целевой сессии.
    func handleSessionSelectionChanged(_ sessionID: UUID?) {
        services.profileStore.lastActiveSessionID = sessionID
        guard let workbench else { return }
        workbench.context.selectSession(
            sessionID,
            projectID: workbench.projects.pendingNewChatProjectID ?? workbench.projects.activeProjectID
        )
        sessionReloadTask?.cancel()
        contextGraphRefreshTask?.cancel()
        contextGraphRefreshTask = nil
        mcpSyncTask?.cancel()
        mcpSyncTask = nil

        let previousSessionID = workbench.promptComposer.activeSessionID ?? workbench.chatSession.activeSessionID
        let selectedSession = workbench.projects.sessions.first(where: { $0.sessionID == sessionID })
        let defaultPermissionMode = selectedSession?.workspaceSnapshot?.localPermissionMode ?? .defaultValue
        let workspaceRootPath = Self.canonicalWorkspaceRootPath(for: selectedSession?.authority)
        let isProjectWorkspace: Bool = if let selectedSession {
            !selectedSession.authority.mode.isScratch
        } else {
            (workbench.projects.pendingNewChatProjectID ?? workbench.projects.activeProjectID) != nil
        }
        workbench.promptComposer.setProjectWorkspaceActive(isProjectWorkspace)
        workbench.promptComposer.switchSession(
            from: previousSessionID,
            to: sessionID,
            defaultPermissionMode: defaultPermissionMode
        )

        guard let sessionID else {
            workbench.chatSession.prepareForSessionSwitch(nil)
            workbench.orchestration.prepareForSessionSwitch(nil, workspaceRootPath: nil)
            workbench.sourceControl.prepareForSessionSwitch(nil, workspaceRootPath: nil)
            workbench.diagnostics.prepareForSessionSwitch(nil)
            workbench.browserSession.clearActiveSession()
            scheduleIdleCatalogHydration()
            return
        }

        // Frame 0: мгновенный сброс или восстановление из LRU-кэша без хвостов старой сессии.
        workbench.chatSession.prepareForSessionSwitch(sessionID)
        workbench.orchestration.prepareForSessionSwitch(sessionID, workspaceRootPath: workspaceRootPath)
        workbench.diagnostics.prepareForSessionSwitch(sessionID)
        workbench.sourceControl.prepareForSessionSwitch(sessionID, workspaceRootPath: workspaceRootPath)

        sessionReloadTask = Task { [weak self] in
            await self?.reloadSessionNow(sessionID)
        }
    }

    /// Запускает фоновую предзагрузку глобальной оркестрации и автодополнения при отсутствии активных сессий.
    func scheduleIdleCatalogHydration() {
        sessionReloadTask?.cancel()
        mcpSyncTask?.cancel()
        mcpSyncTask = nil
        sessionReloadTask = Task { [weak self] in
            guard let workbench = self?.workbench else { return }
            await workbench.orchestration.loadOrchestration(for: nil)
            guard !Task.isCancelled else { return }
            await workbench.orchestration.refreshProjectLessons()
            guard !Task.isCancelled else { return }
            await workbench.promptComposer.loadAutocompleteCatalogs(for: nil)
        }
    }

    /// Дожидается завершения текущей фоновой задачи гидратации сессии.
    func waitForPendingSessionReload() async {
        await sessionReloadTask?.value
    }

    /// Выполняет 3-фазную фоновую гидратацию (SWR):
    /// Фаза 1 — таймлайн и оркестрация/харнес; Фаза 2 — диагностика, Git, уроки и автодополнение;
    /// Фаза 3 — неблокирующая синхронизация живых MCP-сессий новой рабочей области.
    func reloadSessionNow(_ sessionID: UUID) async {
        guard let workbench else { return }
        if let manifest = await services.resolveManifest(
            for: sessionID,
            fallbackSessions: workbench.projects.sessions
        ) {
            guard !Task.isCancelled else { return }
            workbench.promptComposer.setProjectWorkspaceActive(!manifest.authority.mode.isScratch)
            if let cleanedPreviousSessionID = await services.ensureSessionBootstrapped(manifest) {
                workbench.projects.removeCleanedEmptySession(id: cleanedPreviousSessionID)
            }
        }
        guard !Task.isCancelled else { return }

        async let timelineLoad: Void = workbench.chatSession.loadTimeline(sessionID: sessionID)
        async let orchestrationLoad: Void = workbench.orchestration.loadOrchestration(for: sessionID)
        async let diagnosticsLoad: Void = workbench.diagnostics.loadDiagnostics(sessionID: sessionID)
        async let sourceControlLoad: Void = workbench.sourceControl.scanChanges(sessionID: sessionID)

        _ = await (timelineLoad, orchestrationLoad, diagnosticsLoad, sourceControlLoad)
        guard !Task.isCancelled, workbench.orchestration.activeSessionID == sessionID else { return }

        await workbench.orchestration.refreshProjectLessons()
        guard !Task.isCancelled, workbench.orchestration.activeSessionID == sessionID else { return }

        workbench.browserSession.activateSession(
            sessionID,
            hostFacts: services.browserSessionRegistry.hostFacts(for: sessionID)
        )
        await workbench.promptComposer.loadAutocompleteCatalogs(for: sessionID)
        guard !Task.isCancelled, workbench.orchestration.activeSessionID == sessionID else { return }

        scheduleBackgroundMCPSync(for: sessionID)
    }

    /// Фоново синхронизирует MCP-серверы и `MCP Roots` новой сессии без блокировки UI.
    private func scheduleBackgroundMCPSync(for sessionID: UUID) {
        mcpSyncTask?.cancel()
        mcpSyncTask = Task { [weak self] in
            guard let self,
                  let workbench = self.workbench,
                  !Task.isCancelled,
                  workbench.orchestration.activeSessionID == sessionID else {
                return
            }
            await workbench.orchestration.syncMCPServers()
        }
    }
}
