//
//  WorkspaceRuntimeCoordinator.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel
//  Реактивный @MainActor координатор между актором AgentKernel, сервисом каталога SessionCatalogService, шиной AgentEventBus и представлением рабочей сцены без прямой зависимости Core от Features (AC-8, AC-9, AC-10 / Clean Architecture / DIP / @Observable)
//  Навигация для ИИ (Related Files):
//  - Конечный автомат рантайма сессии -> Core/Runtime/Kernel/AgentKernel.swift
//  - Каталог проектов, манифестов и JSONL Replay -> Core/Runtime/Catalog/SessionCatalogService.swift
//

import Foundation
import Observation

/// Реактивный координатор уровня `@MainActor`, связывающий оффлайн-ядро `AgentKernel` и шину `AgentEventBus`
/// с UI-слоем (`Workspace`, `Sidebar`, `Inspector -> Logs`) через чистые доменные колбэки (`AC-10`).
/// Строго соблюдает границы слоёв (`Core` не зависит от `Features`):
/// принимает замыкание `onLogRecordEmitted` для прямой доставки записей `AgentRuntimeLogRecord` в `AgentLogsViewModel`.
@Observable
@MainActor
public final class WorkspaceRuntimeCoordinator {
    private static let telemetrySinkIDPrefix = "runtime.coordinator.telemetry."

    public let kernel: AgentKernel
    public var catalogService: SessionCatalogService { kernel.catalogService }
    private let profileStore: any AppProfileStoring
    private let telemetrySinkID: String

    /// Текущий активный паспорт полномочий рабочей области (`Scratch 0o700` или `Project Folder`).
    public private(set) var activeAuthority: WorkspaceAuthority?

    /// Идентификатор текущей активной сессии разговора.
    public var activeSessionID: UUID? {
        activeAuthority?.sessionID
    }

    /// Зарегистрированные проекты из `~/.mcp-coop/config/projects/`.
    public private(set) var projects: [ProjectResourceConfig] = []

    /// Манифесты всех сессий из `~/.mcp-coop/sessions/`.
    public private(set) var sessionManifests: [AgentSessionManifest] = []

    /// Накопленные за время жизни координатора записи логов рантайма.
    public private(set) var emittedLogRecords: [AgentRuntimeLogRecord] = []

    /// Последние решения цепочки хуков (`SessionStart` / `UserPromptSubmit`).
    public private(set) var lastHookDecisions: [AgentHookDecision] = []

    /// Колбэк доставки новой записи лога рантайма в UI инспектора (`Inspector -> Logs`).
    public var onLogRecordEmitted: ((AgentRuntimeLogRecord) -> Void)?

    /// Колбэк доставки реконструированной истории сообщений по каждому агенту при переключении или восстановлении сессии (`AC-5`).
    public var onConversationHistoryLoaded: (([AgentActorTag: [ConversationMessage]]) -> Void)?

    /// Колбэк полной замены списка логов инспектора при переключении сессии (`AC-5`).
    public var onSessionLogsReplaced: (([AgentRuntimeLogRecord]) -> Void)?

    /// Колбэк синхронизации каталога проектов, манифестов сессий и `activeSessionID` с `SidebarViewModel`.
    public var onSidebarCatalogDidChange: (([ProjectResourceConfig], [AgentSessionManifest], UUID?) -> Void)?

    private var processedEventIDs: Set<UUID> = []

    public init(
        kernel: AgentKernel = AgentKernel(),
        profileStore: (any AppProfileStoring)? = nil,
        onLogRecordEmitted: ((AgentRuntimeLogRecord) -> Void)? = nil
    ) {
        self.kernel = kernel
        self.profileStore = profileStore ?? AppProfileStore.shared
        self.onLogRecordEmitted = onLogRecordEmitted
        self.telemetrySinkID = "\(Self.telemetrySinkIDPrefix)\(UUID().uuidString)"

        let mainActorHandler: @MainActor @Sendable (AgentSessionEvent) -> Void = { [weak self] event in
            self?.handleSessionEvent(event)
        }
        let sink = KnowledgeBaseIndexingSink(id: telemetrySinkID) { event in
            await mainActorHandler(event)
        }
        kernel.eventBus.registerKnowledgeBaseSink(sink)
    }

    // MARK: - Синхронизация каталога Sidebar (Projects & Conversations)

    /// Перезагружает список проектов и манифестов сессий через `SessionCatalogService` и уведомляет `SidebarViewModel`.
    public func refreshSidebarCatalog() async {
        projects = (try? catalogService.loadAllProjects()) ?? []
        sessionManifests = (try? await catalogService.loadAllSessionManifests()) ?? []
        onSidebarCatalogDidChange?(projects, sessionManifests, activeSessionID)
    }

    // MARK: - Команды жизненного цикла сессии и промптов (AC-1, AC-5, AC-9, AC-10)

    /// Восстанавливает последнюю активную сессию из `AppProfileStore.lastActiveSessionID` (если она сохранена на диске),
    /// либо запускает новую `Scratch`-сессию.
    @discardableResult
    public func restoreLastOrStartSession(
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async throws -> WorkspaceAuthority {
        let preferredID = profileStore.lastActiveSessionID
        let resolvedAuthority = try await kernel.restoreOrBootstrapSession(
            preferredSessionID: preferredID,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks
        )
        activeAuthority = resolvedAuthority
        profileStore.lastActiveSessionID = resolvedAuthority.sessionID
        await replaySessionStateAndRefreshCatalog(for: resolvedAuthority.sessionID)
        return resolvedAuthority
    }

    /// Запускает новую сессию (`Scratch 0o700` по умолчанию или `Project Folder`), прогоняет `SessionStart`
    /// и синхронно доставляет диагностические логи в `onLogRecordEmitted`.
    @discardableResult
    public func startNewSession(
        sessionID: UUID = UUID(),
        title: String? = nil,
        authority: WorkspaceAuthority? = nil,
        projectID: UUID? = nil,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async throws -> WorkspaceAuthority {
        let shouldCleanEmpty = profileStore.autoCleanEmptyScratchSessions
        let resolvedAuthority = try await kernel.bootstrapSession(
            sessionID: sessionID,
            title: title,
            authority: authority,
            projectID: projectID,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks,
            autoCleanPreviousEmptyScratch: shouldCleanEmpty
        )
        activeAuthority = resolvedAuthority
        profileStore.lastActiveSessionID = resolvedAuthority.sessionID
        await replaySessionStateAndRefreshCatalog(for: resolvedAuthority.sessionID)
        return resolvedAuthority
    }

    /// Передаёт пользовательский промпт в `AgentKernel`, прогоняя контур `UserPromptSubmit` и записывая событие в `JSONL`.
    @discardableResult
    public func submitPrompt(
        _ prompt: String,
        actorTag: AgentActorTag = .mainAgent,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async throws -> [AgentHookDecision] {
        let decisions = try await kernel.submitUserPrompt(
            prompt,
            actorTag: actorTag,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks
        )
        lastHookDecisions = decisions
        if activeAuthority == nil {
            activeAuthority = await kernel.state.activeAuthority
        }
        await refreshSidebarCatalog()
        return decisions
    }

    // MARK: - Управление проектами и сессиями из Sidebar (AC-2, AC-4, AC-5, AC-7, AC-8)

    /// Регистрирует или обновляет проект по выбранному `URL` папки и обновляет каталог `Sidebar` (`AC-2`).
    @discardableResult
    public func registerProjectFolder(at url: URL) async throws -> ProjectResourceConfig {
        let config = try catalogService.registerOrUpdateProject(at: url)
        await refreshSidebarCatalog()
        return config
    }

    /// Удаляет паспорт проекта из конфигурации без удаления пользовательских файлов на диске (`AC-2`, `AC-8`).
    public func removeProject(id: UUID) async throws {
        try catalogService.deleteProjectConfig(id: id)
        await refreshSidebarCatalog()
    }

    /// Создаёт новую сессию, привязанную к указанному проекту (`AC-4`).
    @discardableResult
    public func startNewProjectSession(
        for project: ProjectResourceConfig,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async throws -> WorkspaceAuthority {
        let newSessionID = UUID()
        let rootURL = URL(fileURLWithPath: project.rootDirectoryPath, isDirectory: true)
        let projectAuthority = WorkspaceAuthority(
            sessionID: newSessionID,
            mode: .projectFolder(bookmarkData: nil, displayPath: project.rootDirectoryPath),
            rootDirectoryURL: rootURL,
            capabilities: project.capabilities
        )
        return try await startNewSession(
            sessionID: newSessionID,
            authority: projectAuthority,
            projectID: project.id,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks
        )
    }

    /// Переключает активный контекст на выбранную сессию `sessionID`, снимает флаг `isUnread` и воспроизводит историю `JSONL` (`AC-5`).
    @discardableResult
    public func switchToSession(
        sessionID: UUID,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async throws -> WorkspaceAuthority {
        _ = try? await kernel.updateSessionManifest(sessionID: sessionID) { manifest in
            if manifest.isUnread {
                manifest.isUnread = false
            }
        }
        let resolvedAuthority = try await kernel.restoreOrBootstrapSession(
            preferredSessionID: sessionID,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks
        )
        activeAuthority = resolvedAuthority
        profileStore.lastActiveSessionID = resolvedAuthority.sessionID
        await replaySessionStateAndRefreshCatalog(for: resolvedAuthority.sessionID)
        return resolvedAuthority
    }

    /// Переименовывает сессию и помечает заголовок как пользовательский (`isCustomTitle = true` — `AC-7`).
    public func renameSession(id: UUID, newTitle: String) async {
        guard let trimmed = newTitle.trimmedNonEmpty else {
            return
        }
        _ = try? await kernel.updateSessionManifest(sessionID: id) { manifest in
            manifest.title = trimmed
            manifest.isCustomTitle = true
            manifest.updatedAt = Date()
        }
        await refreshSidebarCatalog()
    }

    /// Переключает закрепление (`Pin / Unpin`) сессии (`AC-6`, `AC-7`).
    public func togglePinSession(id: UUID) async {
        _ = try? await kernel.updateSessionManifest(sessionID: id) { manifest in
            manifest.isPinned.toggle()
        }
        await refreshSidebarCatalog()
    }

    /// Переключает архивный статус (`Archive / Unarchive`) сессии (`AC-6`, `AC-7`).
    /// Если архивируется текущая активная сессия, переключается на следующую неархивную сессию или создаёт новую `Scratch`-сессию.
    public func toggleArchiveSession(id: UUID, activeHookTileIDs: [String] = []) async {
        let updated = try? await kernel.updateSessionManifest(sessionID: id) { manifest in
            manifest.isArchived.toggle()
            manifest.updatedAt = Date()
        }
        if updated?.isArchived == true, activeSessionID == id {
            let allManifests = (try? await catalogService.loadAllSessionManifests()) ?? []
            if let nextActive = allManifests.first(where: { !$0.isArchived && $0.sessionID != id }) {
                _ = try? await switchToSession(
                    sessionID: nextActive.sessionID,
                    activeHookTileIDs: activeHookTileIDs
                )
            } else {
                _ = try? await startNewSession(activeHookTileIDs: activeHookTileIDs)
            }
        } else {
            await refreshSidebarCatalog()
        }
    }

    /// Переключает статус непрочитанности (`Mark Unread / Read`) сессии (`AC-7`).
    public func toggleUnreadSession(id: UUID) async {
        _ = try? await kernel.updateSessionManifest(sessionID: id) { manifest in
            manifest.isUnread.toggle()
        }
        await refreshSidebarCatalog()
    }

    /// Удаляет сессию; если удалена текущая активная сессия, переключается на следующую неархивную сессию или создаёт новую `Scratch`-сессию (`AC-7`).
    public func deleteSession(id: UUID, activeHookTileIDs: [String] = []) async {
        let wasActiveSession = (activeSessionID == id)
        try? await kernel.deleteSession(sessionID: id)
        if wasActiveSession {
            let remainingManifests = (try? await catalogService.loadAllSessionManifests()) ?? []
            if let nextManifest = remainingManifests.first(where: { !$0.isArchived }) ?? remainingManifests.first {
                _ = try? await switchToSession(
                    sessionID: nextManifest.sessionID,
                    activeHookTileIDs: activeHookTileIDs
                )
            } else {
                _ = try? await startNewSession(activeHookTileIDs: activeHookTileIDs)
            }
        } else {
            await refreshSidebarCatalog()
        }
    }

    /// Перемещает `Scratch`-сессию в выбранный проект (`Move to Project` — `AC-7`).
    public func promoteScratchSession(
        id: UUID,
        to project: ProjectResourceConfig,
        activeHookTileIDs: [String] = []
    ) async {
        if let updatedManifest = try? await kernel.promoteSessionToProject(
            sessionID: id,
            targetProject: project
        ) {
            if activeSessionID == id {
                activeAuthority = updatedManifest.authority
            }
        }
        await refreshSidebarCatalog()
    }

    // MARK: - Приватные помощники синхронизации состояния

    private func replaySessionStateAndRefreshCatalog(for sessionID: UUID) async {
        let history = (try? await catalogService.loadConversationHistory(sessionID: sessionID)) ?? [:]
        onConversationHistoryLoaded?(history)

        let logRecords = (try? await catalogService.loadSessionLogRecords(sessionID: sessionID)) ?? []
        emittedLogRecords = logRecords
        onSessionLogsReplaced?(logRecords)

        await refreshSidebarCatalog()
    }

    // MARK: - Обработка событий из AgentEventBus

    /// Идемпотентно обрабатывает событие из `AgentEventBus` на `@MainActor`.
    public func handleSessionEvent(_ event: AgentSessionEvent) {
        guard processedEventIDs.insert(event.id).inserted else {
            return
        }

        switch event.payload {
        case let .sessionStarted(authority):
            activeAuthority = authority

        case let .hookExecuted(decision, _):
            lastHookDecisions.append(decision)

        case let .logEmitted(record):
            emittedLogRecords.append(record)
            onLogRecordEmitted?(record)

        case .userPromptSubmitted, .agentResponseEmitted, .subagentSpawned, .fileChanged, .artifactProduced:
            break
        }
    }
}
