//
//  WorkspaceRuntimeCoordinator.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel
//  Реактивный @MainActor координатор между актором AgentKernel, шиной AgentEventBus и представлением рабочей сцены без прямой зависимости Core от Features (AC-8, AC-9, AC-10 / Clean Architecture / DIP / @Observable)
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
    private let profileStore: any AppProfileStoring
    private let telemetrySinkID: String

    /// Текущий активный паспорт полномочий рабочей области (`Scratch 0o700` или `Project Folder`).
    public private(set) var activeAuthority: WorkspaceAuthority?

    /// Накопленные за время жизни координатора записи логов рантайма.
    public private(set) var emittedLogRecords: [AgentRuntimeLogRecord] = []

    /// Последние решения цепочки хуков (`SessionStart` / `UserPromptSubmit`).
    public private(set) var lastHookDecisions: [AgentHookDecision] = []

    /// Колбэк доставки новой записи лога рантайма в UI инспектора (`Inspector -> Logs`).
    public var onLogRecordEmitted: ((AgentRuntimeLogRecord) -> Void)?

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

    // MARK: - Команды жизненного цикла сессии и промптов (AC-1, AC-9, AC-10)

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
        return resolvedAuthority
    }

    /// Запускает новую сессию (`Scratch 0o700` по умолчанию или `Project Folder`), прогоняет `SessionStart`
    /// и синхронно доставляет диагностические логи в `onLogRecordEmitted`.
    @discardableResult
    public func startNewSession(
        sessionID: UUID = UUID(),
        title: String? = nil,
        authority: WorkspaceAuthority? = nil,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async throws -> WorkspaceAuthority {
        let shouldCleanEmpty = profileStore.autoCleanEmptyScratchSessions
        let resolvedAuthority = try await kernel.bootstrapSession(
            sessionID: sessionID,
            title: title,
            authority: authority,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks,
            autoCleanPreviousEmptyScratch: shouldCleanEmpty
        )
        activeAuthority = resolvedAuthority
        profileStore.lastActiveSessionID = resolvedAuthority.sessionID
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
        return decisions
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
