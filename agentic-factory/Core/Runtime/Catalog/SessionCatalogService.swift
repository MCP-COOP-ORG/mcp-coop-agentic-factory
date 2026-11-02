//
//  SessionCatalogService.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Catalog
//  Изолированный Sendable-сервис каталога проектов, манифестов сессий и детерминированного Replay истории JSONL (AC-2, AC-5, AC-7 / SRP / Clean Architecture)
//  Навигация для ИИ (Related Files):
//  - Конечный автомат активной сессии и хуки -> Core/Runtime/Kernel/AgentKernel.swift
//  - Реактивный @MainActor координатор -> Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift
//

import Foundation

/// Чистый `Sendable`-сервис управления каталогом подключённых проектов (`~/.mcp-coop/config/projects/`),
/// метаданными манифестов сессий (`~/.mcp-coop/sessions/*/manifest.json`) и реконструкцией истории диалогов из `JSONL` (`AC-2`, `AC-5`, `AC-7`).
/// Выделен из `AgentKernel` по принципу единой ответственности (`SRP`), чтобы актор ядра отвечал только за конечный автомат активной сессии.
nonisolated public struct SessionCatalogService: Sendable {
    public let projectConfigStore: any ProjectConfigStoring
    public let sessionStore: any SessionEventStoring
    public let scratchProvider: any ScratchWorkspaceProviding

    public init(
        projectConfigStore: any ProjectConfigStoring = ProjectConfigStore(),
        sessionStore: any SessionEventStoring = JSONLSessionEventStore(),
        scratchProvider: any ScratchWorkspaceProviding = ScratchWorkspaceProvider()
    ) {
        self.projectConfigStore = projectConfigStore
        self.sessionStore = sessionStore
        self.scratchProvider = scratchProvider
    }

    // MARK: - Управление проектами в ~/.mcp-coop/config/projects/ (AC-2)

    /// Загружает все зарегистрированные паспорта проектов, отсортированные по `updatedAt` (новые сверху).
    public func loadAllProjects() throws -> [ProjectResourceConfig] {
        try projectConfigStore.loadAllProjectConfigs()
    }

    /// Регистрирует новую папку проекта или обновляет `updatedAt` существующего паспорта при совпадении канонического пути (`AC-2`).
    @discardableResult
    public func registerOrUpdateProject(
        at directoryURL: URL,
        preferredID: UUID? = nil,
        capabilities: WorkspaceCapability = .defaultProjectCapabilities
    ) throws -> ProjectResourceConfig {
        let canonicalURL = directoryURL.resolvingSymlinksInPath().standardizedFileURL
        if var existing = try projectConfigStore.findProjectConfig(matchingRootPath: canonicalURL.path) {
            existing.updatedAt = Date()
            try projectConfigStore.saveProjectConfig(existing)
            return existing
        }
        let created = ProjectResourceConfig(
            id: preferredID ?? UUID(),
            rootDirectoryURL: canonicalURL,
            capabilities: capabilities
        )
        try projectConfigStore.saveProjectConfig(created)
        return created
    }

    /// Удаляет паспорт проекта `<id>.json` без удаления пользовательских файлов на диске (`AC-2`).
    public func deleteProjectConfig(id: UUID) throws {
        try projectConfigStore.deleteProjectConfig(id: id)
    }

    // MARK: - Управление каталогом сессий и метаданными manifest.json (AC-5, AC-7)

    /// Загружает все манифесты сессий из `~/.mcp-coop/sessions/`, отсортированные по закреплению (`isPinned`) и времени обновления (`updatedAt`).
    public func loadAllSessionManifests() async throws -> [AgentSessionManifest] {
        try await sessionStore.loadAllManifests()
    }

    /// Атомарно обновляет метаданные сессии (`title`, `isPinned`, `isArchived`, `isUnread`, `projectID`) в `manifest.json`.
    @discardableResult
    public func updateSessionManifest(
        sessionID: UUID,
        mutate: @Sendable (inout AgentSessionManifest) -> Void
    ) async throws -> AgentSessionManifest? {
        guard var manifest = try await sessionStore.loadManifest(sessionID: sessionID) else {
            return nil
        }
        mutate(&manifest)
        try await sessionStore.saveManifest(manifest)
        return manifest
    }

    /// Полностью удаляет сессию (`manifest.json`, `events-*.jsonl`, `blobs/`) и её эфемерную `Scratch`-папку (никогда не удаляя папку проекта пользователя).
    public func deleteSessionFromDisk(sessionID: UUID) async throws {
        if let manifest = try await sessionStore.loadManifest(sessionID: sessionID),
           manifest.authority.mode.isScratch,
           FileManager.default.fileExists(atPath: manifest.authority.rootDirectoryURL.path) {
            try? FileManager.default.removeItem(at: manifest.authority.rootDirectoryURL)
        }
        try await sessionStore.deleteSession(sessionID: sessionID)
    }

    /// Перемещает фоновую `Scratch`-сессию на диске в выбранную папку проекта (`Move to Project` — `AC-7`).
    @discardableResult
    public func promoteStoredSessionToProject(
        sessionID: UUID,
        targetProject: ProjectResourceConfig
    ) async throws -> AgentSessionManifest? {
        guard var manifest = try await sessionStore.loadManifest(sessionID: sessionID) else {
            return nil
        }
        let targetProjectURL = URL(fileURLWithPath: targetProject.rootDirectoryPath, isDirectory: true)
        if manifest.authority.mode.isScratch {
            let promotedAuthority = try scratchProvider.promoteScratchToProject(
                authority: manifest.authority,
                targetProjectURL: targetProjectURL,
                bookmarkData: nil
            )
            _ = scratchProvider.cleanupEmptyScratchDirectoryIfNeeded(for: manifest.authority)
            manifest.authority = promotedAuthority
        }
        manifest.projectID = targetProject.id
        manifest.updatedAt = Date()
        try await sessionStore.saveManifest(manifest)
        return manifest
    }

    // MARK: - Детерминированный Replay истории диалогов и логов из JSONL (AC-5)

    /// Реконструирует историю сообщений `ConversationMessage` по каждому агенту из `events-<agentCode>.jsonl` с подгрузкой блобов `> 64 KB` (`AC-5`).
    public func loadConversationHistory(
        sessionID: UUID,
        agents: [AgentActorTag] = AgentActorTag.defaultWorkspaceAgents
    ) async throws -> [AgentActorTag: [ConversationMessage]] {
        var rawEntriesByAgent: [AgentActorTag: [(id: UUID, role: ConversationMessageRole, text: String)]] = [:]
        for agent in agents {
            let events = try await sessionStore.loadEvents(sessionID: sessionID, actorTag: agent)
            var agentEntries: [(id: UUID, role: ConversationMessageRole, text: String)] = []
            for event in events {
                switch event.payload {
                case let .userPromptSubmitted(preview, blobRef):
                    let resolvedText = await resolvePayloadText(
                        preview: preview,
                        blobReference: blobRef,
                        sessionID: sessionID
                    )
                    agentEntries.append((id: event.id, role: .user, text: resolvedText))

                case let .agentResponseEmitted(preview, blobRef):
                    let resolvedText = await resolvePayloadText(
                        preview: preview,
                        blobReference: blobRef,
                        sessionID: sessionID
                    )
                    agentEntries.append((id: event.id, role: .agent, text: resolvedText))

                case .sessionStarted, .hookExecuted, .subagentSpawned, .logEmitted, .fileChanged, .artifactProduced:
                    break
                }
            }
            rawEntriesByAgent[agent] = agentEntries
        }

        let frozenEntriesByAgent = rawEntriesByAgent
        return await MainActor.run {
            var history: [AgentActorTag: [ConversationMessage]] = [:]
            for (agent, entries) in frozenEntriesByAgent {
                history[agent] = entries.map { entry in
                    ConversationMessage(id: entry.id, role: entry.role, text: entry.text)
                }
            }
            return history
        }
    }

    /// Загружает упорядоченную историю диагностических записей лога сессии для вкладки `Inspector -> Logs` (`AC-5`).
    public func loadSessionLogRecords(
        sessionID: UUID,
        agents: [AgentActorTag] = AgentActorTag.defaultWorkspaceAgents
    ) async throws -> [AgentRuntimeLogRecord] {
        var records: [AgentRuntimeLogRecord] = []
        for agent in agents {
            let events = try await sessionStore.loadEvents(sessionID: sessionID, actorTag: agent)
            for event in events {
                if case let .logEmitted(record) = event.payload {
                    records.append(record)
                }
            }
        }
        return records.sorted { $0.timestamp < $1.timestamp }
    }

    private func resolvePayloadText(
        preview: String,
        blobReference: SessionBlobReference?,
        sessionID: UUID
    ) async -> String {
        if let blobReference,
           let fullText = try? await sessionStore.loadBlobText(reference: blobReference, sessionID: sessionID) {
            return fullText
        }
        return preview
    }
}
