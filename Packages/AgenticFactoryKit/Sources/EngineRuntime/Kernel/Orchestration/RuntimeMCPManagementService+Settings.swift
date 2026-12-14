// ABOUTME: EngineRuntime/Kernel/Orchestration/RuntimeMCPManagementService+Settings.swift
// ROLE: Разделённые операции чтения и мутации глобальных и проектных (по projectID) конфигураций MCP-серверов.
// BOUNDARIES: Nonisolated расширение RuntimeMCPManagementService; запрещены @MainActor, SwiftUI и AppStrings.
// CONTEXT: Обеспечивает независимую работу экранов Настройки -> Коннекторы (Global) и Настройки -> Проект (Local + read-only Global).

package import Domain
import EngineSandbox
import Foundation

package extension RuntimeMCPManagementService {
    /// Загружает только глобальные MCP-серверы (`~/.mcp-coop/config/mcp_config.json`) и объединяет их с живыми снимками
    /// пула.
    @concurrent
    func loadGlobalServersAndSnapshots() async -> [MCPServerSessionSnapshot] {
        let globalServers = scanGlobalMCPServers()
        let poolSnapshots = await sessionPool.currentSnapshots(forWorkspaceRootPath: nil)
        return globalServers.compactMap { descriptor in
            Self.resolveSnapshot(for: descriptor, from: poolSnapshots, overridesGlobal: false)
        }
    }

    /// Загружает все локальные (`.mcp.json`, `mcp_config.json`, `.agents/`, `.claude/`, `plugins/`)
    /// и унаследованные глобальные MCP-серверы конкретного проекта, включая недоверенные (`isTrusted == false`),
    /// чтобы пользователь мог просматривать и редактировать конфигурацию до выдачи доверия.
    @concurrent
    func loadProjectMCPSettings(
        project: ProjectResourceConfig
    ) async -> ProjectMCPSettingsSnapshot {
        let projectRootURL = Self.canonicalProjectRootURL(for: project)
        let inspectionAuthority = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: projectRootURL.path),
            rootDirectoryURL: projectRootURL,
            isWorkspaceTrusted: true
        )
        let catalog = harnessScanner.scanHarness(
            workspaceAuthority: inspectionAuthority,
            homeDirectoryURL: homeDirectoryURL
        )
        let localServers = catalog.mergedMCPServers(for: .local)
        let globalServers = catalog.mergedMCPServers(for: .global)
        let overriddenKeys = catalog.overriddenGlobalMCPKeys
        let poolSnapshots = await sessionPool.currentSnapshots(forWorkspaceRootPath: projectRootURL.path)
        let mergedSnapshots = Self.mergeProjectSnapshots(
            localServers: localServers,
            globalServers: globalServers,
            overriddenKeys: overriddenKeys,
            poolSnapshots: poolSnapshots
        )

        return ProjectMCPSettingsSnapshot(
            projectID: project.id,
            localServers: localServers,
            globalServers: globalServers,
            overriddenGlobalKeys: overriddenKeys,
            snapshotsByServerID: mergedSnapshots
        )
    }

    /// Выполняет живую проверку здоровья локального MCP-сервера конкретного доверенного проекта.
    /// Для недоверенных проектов (`isTrusted == false`) возвращает `nil` без запуска процессов или сетевых запросов.
    @concurrent
    func checkProjectMCPServerHealth(
        serverID: String,
        project: ProjectResourceConfig
    ) async -> MCPServerSessionSnapshot? {
        guard project.isTrusted else {
            return nil
        }
        let projectRootURL = Self.canonicalProjectRootURL(for: project)
        let projectAuthority = WorkspaceAuthority(
            mode: .projectFolder(bookmarkData: nil, displayPath: projectRootURL.path),
            rootDirectoryURL: projectRootURL,
            isWorkspaceTrusted: true
        )
        let catalog = harnessScanner.scanHarness(
            workspaceAuthority: projectAuthority,
            homeDirectoryURL: homeDirectoryURL
        )
        let normalizedTarget = HarnessCatalogSnapshot.normalizedMCPServerKey(serverID)
        guard let descriptor = catalog.mergedMCPServers(for: .local).first(where: {
            $0.id == serverID
                || HarnessCatalogSnapshot.normalizedMCPServerKey($0.title) == normalizedTarget
        }) else {
            return nil
        }
        let snapshot = await sessionPool.connectOrCheckServer(
            server: descriptor,
            workspaceAuthority: projectAuthority
        )
        let key = HarnessCatalogSnapshot.normalizedMCPServerKey(descriptor.title)
        return snapshot.withOverridesGlobalServer(catalog.overriddenGlobalMCPKeys.contains(key))
    }

    /// Сохраняет локальный MCP-сервер в `<project>/.mcp.json` и пересинхронизирует пул, если проект активен и доверен.
    @concurrent
    func saveProjectServerConfiguration(
        _ draft: MCPServerConfigurationDraft,
        secrets: [String: String] = [:],
        project: ProjectResourceConfig,
        activeSessionAuthority: WorkspaceAuthority?
    ) async throws -> (ProjectMCPSettingsSnapshot, RuntimeMCPSyncOutcome?) {
        let localDraft = draft.withScope(.local)
        let projectRootURL = Self.canonicalProjectRootURL(for: project)
        _ = try configWriter.upsertServer(
            localDraft,
            workspaceRootURL: projectRootURL,
            homeDirectoryURL: homeDirectoryURL
        )

        let parsedLocal = Self.parseLocalMCPServers(at: projectRootURL)
        if let savedDescriptor = parsedLocal.first(where: { $0.title == localDraft.serverKey }) {
            persistSecrets(secrets, for: savedDescriptor.id)
        }

        let syncOutcome = await synchronizeActiveSessionIfMatching(
            project: project,
            projectRootURL: projectRootURL,
            activeSessionAuthority: activeSessionAuthority
        )
        let updatedSettings = await loadProjectMCPSettings(project: project)
        return (updatedSettings, syncOutcome)
    }

    /// Удаляет локальный MCP-сервер из `<project>/.mcp.json`, очищает его секреты и пересинхронизирует активную сессию.
    @concurrent
    func deleteProjectServerConfiguration(
        serverKey: String,
        serverID: String,
        project: ProjectResourceConfig,
        activeSessionAuthority: WorkspaceAuthority?
    ) async throws -> (ProjectMCPSettingsSnapshot, RuntimeMCPSyncOutcome?) {
        await sessionPool.disconnectServer(serverID: serverID)
        let projectRootURL = Self.canonicalProjectRootURL(for: project)
        let existingLocal = Self.parseLocalMCPServers(at: projectRootURL)
        if let descriptor = existingLocal.first(where: { $0.id == serverID || $0.title == serverKey }),
           case let .mcpServer(_, envKeys) = descriptor.payload {
            deleteServerSecrets(serverID: descriptor.id, envKeys: envKeys)
        } else {
            deleteServerSecrets(serverID: serverID, envKeys: [])
        }
        try configWriter.removeServer(
            serverKey: serverKey,
            scope: .local,
            workspaceRootURL: projectRootURL,
            homeDirectoryURL: homeDirectoryURL
        )

        let syncOutcome = await synchronizeActiveSessionIfMatching(
            project: project,
            projectRootURL: projectRootURL,
            activeSessionAuthority: activeSessionAuthority
        )
        let updatedSettings = await loadProjectMCPSettings(project: project)
        return (updatedSettings, syncOutcome)
    }

    private func synchronizeActiveSessionIfMatching(
        project: ProjectResourceConfig,
        projectRootURL: URL,
        activeSessionAuthority: WorkspaceAuthority?
    ) async -> RuntimeMCPSyncOutcome? {
        guard project.isTrusted,
              let authority = activeSessionAuthority,
              !authority.mode.isScratch else {
            return nil
        }
        let activeRootPath = authority.projectRootDirectoryURL
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
        guard activeRootPath == projectRootURL.path else {
            return nil
        }
        return await synchronizeServersAndRoots(workspaceAuthority: authority)
    }

    private static func canonicalProjectRootURL(for project: ProjectResourceConfig) -> URL {
        URL(fileURLWithPath: project.rootDirectoryPath, isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
    }

    private static func parseLocalMCPServers(at projectRootURL: URL) -> [HarnessEntityDescriptor] {
        let dotMCPURL = projectRootURL.appendingPathComponent(
            SandboxTokens.dotMCPConfigFileName,
            isDirectory: false
        )
        return HarnessMCPConfigParser.parseConfigFile(at: dotMCPURL, scope: .local)
    }

    private static func mergeProjectSnapshots(
        localServers: [HarnessEntityDescriptor],
        globalServers: [HarnessEntityDescriptor],
        overriddenKeys: Set<String>,
        poolSnapshots: [String: MCPServerSessionSnapshot]
    ) -> [String: MCPServerSessionSnapshot] {
        var merged: [String: MCPServerSessionSnapshot] = [:]
        merged.reserveCapacity(localServers.count + globalServers.count)
        for descriptor in localServers {
            let key = HarnessCatalogSnapshot.normalizedMCPServerKey(descriptor.title)
            if let snapshot = resolveSnapshot(
                for: descriptor,
                from: poolSnapshots,
                overridesGlobal: overriddenKeys.contains(key)
            ) {
                merged[descriptor.id] = snapshot
            }
        }
        for descriptor in globalServers {
            if let snapshot = resolveSnapshot(
                for: descriptor,
                from: poolSnapshots,
                overridesGlobal: false
            ) {
                merged[descriptor.id] = snapshot
            }
        }
        return merged
    }

    private static func resolveSnapshot(
        for descriptor: HarnessEntityDescriptor,
        from poolSnapshots: [String: MCPServerSessionSnapshot],
        overridesGlobal: Bool
    ) -> MCPServerSessionSnapshot? {
        guard case let .mcpServer(transport, envKeys) = descriptor.payload else {
            return nil
        }
        if let live = poolSnapshots[descriptor.id] {
            return live.withOverridesGlobalServer(overridesGlobal)
        }
        return MCPServerSessionSnapshot(
            serverID: descriptor.id,
            serverTitle: descriptor.title,
            scope: descriptor.scope,
            transport: transport,
            requiredEnvKeys: envKeys,
            status: .disconnected,
            overridesGlobalServer: overridesGlobal
        )
    }
}
