//
//  AgentKernel.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel
//  Изолированный актор оффлайн-ядра рантайма агента (AgentKernel): детерминированный конечный автомат состояний, инициализация Scratch/Project сессии, прогон двойного контура хуков (SessionStart / UserPromptSubmit), запись в Append-Only JSONL и публикация телеметрии в AgentEventBus (AC-1..AC-10 / Clean Architecture / Swift 6 Actor)
//  Навигация для ИИ (Related Files):
//  - Каталог проектов, манифестов сессий и JSONL Replay -> Core/Runtime/Catalog/SessionCatalogService.swift
//  - Координация с @MainActor UI -> Core/Runtime/Kernel/WorkspaceRuntimeCoordinator.swift
//

import Foundation

/// Ошибки конечного автомата ядра рантайма `AgentKernel` (`AC-10`).
nonisolated public enum AgentKernelError: Error, Sendable, Equatable {
    case invalidStateTransition(current: String, expected: String)
    case sessionAlreadyInProjectMode(sessionID: UUID)
}

/// Центральный актор оффлайн-рантайма агента (`AC-1 .. AC-10`).
/// Координирует жизненный цикл сессии без единой зависимости от `SwiftUI` или `AppKit`:
/// 1. Управляет конечным автоматом состояний (`uninitialized -> bootstrappingSession -> ready <-> executingTurn -> terminated`) с защитой от гонок при `await` (`Actor Reentrancy Guard`).
/// 2. При старте сессии без папки создаёт изолированную `Scratch`-директорию (`0o700` — `AC-1`).
/// 3. Прогоняет цепочку хуков `SessionStart` и `UserPromptSubmit` через `AgentHookDispatching` (`AC-9`).
/// 4. Персистентно записывает события в `SessionEventStoring` (`events-<agentCode>.jsonl` + `blobs/<sha256>.blob` — `AC-7`) и транслирует их в `AgentEventBus` (`AC-8`, `AC-10`).
public actor AgentKernel {
    nonisolated public enum State: Sendable, Equatable {
        public static let uninitializedLabel = "uninitialized"
        public static let bootstrappingLabel = "bootstrappingSession"
        public static let readyLabel = "ready"
        public static let executingTurnLabel = "executingTurn"
        public static let terminatedLabel = "terminated"

        case uninitialized
        case bootstrappingSession(UUID)
        case ready(WorkspaceAuthority)
        case executingTurn(WorkspaceAuthority)
        case terminated

        public var activeAuthority: WorkspaceAuthority? {
            switch self {
            case let .ready(authority), let .executingTurn(authority): return authority
            case .uninitialized, .bootstrappingSession, .terminated: return nil
            }
        }

        public var label: String {
            switch self {
            case .uninitialized: return Self.uninitializedLabel
            case .bootstrappingSession: return Self.bootstrappingLabel
            case .ready: return Self.readyLabel
            case .executingTurn: return Self.executingTurnLabel
            case .terminated: return Self.terminatedLabel
            }
        }
    }

    private let scratchProvider: any ScratchWorkspaceProviding
    private let snapshotService: any WorkspaceSnapshotting
    private let sandboxExecutor: any SandboxExecuting
    private let hookDispatcher: any AgentHookDispatching
    let sessionStore: any SessionEventStoring
    private let projectConfigStore: any ProjectConfigStoring
    public nonisolated let artifactStore: any SessionArtifactStoring
    public nonisolated let telemetryStore: any SessionTelemetryStoring
    public nonisolated let promptCacheCoordinator: BranchPromptCacheCoordinator
    public nonisolated let readCacheStore: ToolOutputReadCacheStore
    public nonisolated let rateLimitCoordinator: LLMRateLimitThrottleCoordinator
    public nonisolated let catalogService: SessionCatalogService
    public nonisolated let eventBus: AgentEventBus

    public internal(set) var state: State = .uninitialized
    public internal(set) var activeExecutingAgents: Set<AgentActorTag> = []
    public private(set) var currentManifest: AgentSessionManifest?
    public private(set) var activeSnapshotsByAgent: [AgentActorTag: IsolatedWorkspaceSnapshot] = [:]
    /// Идентификатор события последнего отправленного пользователем промпта для привязки чекпоинтов хода (AC-3).
    public private(set) var lastSubmittedUserPromptEventID: UUID?

    /// Легковесные резервные копии исходного состояния файлов по идентификатору хода пользователя (AC-3).
    private struct TurnFileBackupEntry: Sendable, Codable {
        let relativePath: String
        let existedBeforeTurn: Bool
        let originalData: Data?
    }

    private var turnFileCheckpoints: [UUID: [String: TurnFileBackupEntry]] = [:]

    public init(
        scratchProvider: any ScratchWorkspaceProviding = ScratchWorkspaceProvider(),
        snapshotService: any WorkspaceSnapshotting = WorkspaceSnapshotService(),
        sandboxExecutor: any SandboxExecuting = SandboxProcessRunner(),
        hookDispatcher: any AgentHookDispatching = HookPipelineDispatcher(),
        sessionStore: any SessionEventStoring = JSONLSessionEventStore(),
        projectConfigStore: any ProjectConfigStoring = ProjectConfigStore(),
        artifactStore: any SessionArtifactStoring = SessionArtifactStore(),
        telemetryStore: any SessionTelemetryStoring = JSONLTelemetryStore(),
        promptCacheCoordinator: BranchPromptCacheCoordinator = BranchPromptCacheCoordinator(),
        readCacheStore: ToolOutputReadCacheStore = ToolOutputReadCacheStore(),
        rateLimitCoordinator: LLMRateLimitThrottleCoordinator = LLMRateLimitThrottleCoordinator(),
        eventBus: AgentEventBus = AgentEventBus()
    ) {
        self.scratchProvider = scratchProvider
        self.snapshotService = snapshotService
        self.sandboxExecutor = sandboxExecutor
        self.hookDispatcher = hookDispatcher
        self.sessionStore = sessionStore
        self.projectConfigStore = projectConfigStore
        self.artifactStore = artifactStore
        self.telemetryStore = telemetryStore
        self.promptCacheCoordinator = promptCacheCoordinator
        self.readCacheStore = readCacheStore
        self.rateLimitCoordinator = rateLimitCoordinator
        self.catalogService = SessionCatalogService(
            projectConfigStore: projectConfigStore,
            sessionStore: sessionStore,
            scratchProvider: scratchProvider,
            snapshotService: snapshotService
        )
        self.eventBus = eventBus
    }

    // MARK: - Инициализация сессии и прогон SessionStart (AC-1, AC-7, AC-9, AC-10)

    /// Восстанавливает последнюю активную сессию по `preferredSessionID` из `manifest.json` (если она существует на диске),
    /// либо инициализирует новую `Scratch`-сессию.
    @discardableResult
    public func restoreOrBootstrapSession(
        preferredSessionID: UUID?,
        title: String? = nil,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async throws -> WorkspaceAuthority {
        if let preferredSessionID,
           let savedManifest = try? await sessionStore.loadManifest(sessionID: preferredSessionID) {
            if savedManifest.authority.mode.isScratch,
               !FileManager.default.fileExists(atPath: savedManifest.authority.rootDirectoryURL.path) {
                try? SandboxTokens.ensureOwnerOnlyDirectory(at: savedManifest.authority.rootDirectoryURL)
            }
            let rootExists = FileManager.default.fileExists(atPath: savedManifest.authority.rootDirectoryURL.path)
            let projectRootExists = !savedManifest.authority.mode.isScratch
                && FileManager.default.fileExists(atPath: savedManifest.authority.projectRootDirectoryURL.path)
            if rootExists || projectRootExists {
                return try await bootstrapSession(
                    sessionID: savedManifest.sessionID,
                    title: savedManifest.title,
                    authority: savedManifest.authority,
                    projectID: savedManifest.projectID,
                    activeHookTileIDs: activeHookTileIDs,
                    customHooks: customHooks
                )
            }
        }
        return try await bootstrapSession(
            sessionID: preferredSessionID ?? UUID(),
            title: title,
            activeHookTileIDs: activeHookTileIDs,
            customHooks: customHooks
        )
    }

    /// Запускает новую или восстанавливает существующую сессию агента, прогоняя контур хуков `SessionStart`.
    @discardableResult
    public func bootstrapSession(
        sessionID: UUID = UUID(),
        title: String? = nil,
        authority: WorkspaceAuthority? = nil,
        projectID: UUID? = nil,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = [],
        autoCleanPreviousEmptyScratch: Bool = true
    ) async throws -> WorkspaceAuthority {
        let previousAuthority = state.activeAuthority
        switch state {
        case .bootstrappingSession, .executingTurn, .terminated:
            throw AgentKernelError.invalidStateTransition(current: state.label, expected: State.uninitializedLabel)
        case .uninitialized, .ready:
            break
        }

        let targetSessionID = authority?.sessionID ?? sessionID
        if autoCleanPreviousEmptyScratch,
           let previousAuthority,
           previousAuthority.sessionID != targetSessionID {
            await cleanupEmptyScratchSessionIfUnused(authority: previousAuthority)
        }
        activeExecutingAgents.removeAll()
        state = .bootstrappingSession(targetSessionID)

        do {
            let rawAuthority = try authority ?? scratchProvider.provisionScratchWorkspace(sessionID: targetSessionID)
            var resolvedAuthority = catalogService.enrichAuthorityWithCheckoutMetadata(rawAuthority)
            let existingManifest = try? await sessionStore.loadManifest(sessionID: resolvedAuthority.sessionID)
            let persistedProject = persistProjectConfigIfNeeded(
                for: resolvedAuthority,
                preferredProjectID: projectID ?? existingManifest?.projectID
            )
            if let persistedProject {
                resolvedAuthority = resolvedAuthority.updatingWorkspaceTrust(persistedProject.isTrusted)
            }
            let resolvedProjectID = persistedProject?.id
            let resolvedTitle: String
            if let title {
                resolvedTitle = title
            } else if let existingTitle = existingManifest?.title {
                resolvedTitle = existingTitle
            } else {
                resolvedTitle = await MainActor.run { AppStrings.newConversationTitle }
            }
            let now = Date()
            let defaultSquadCodes = DefaultSystemHarnessProvider.shared.declaredSquadAgents.map(\.code)
            let manifest = AgentSessionManifest(
                sessionID: resolvedAuthority.sessionID,
                title: resolvedTitle,
                createdAt: existingManifest?.createdAt ?? now,
                updatedAt: now,
                authority: resolvedAuthority,
                activeAgentCodes: existingManifest?.activeAgentCodes ?? defaultSquadCodes,
                projectID: projectID ?? existingManifest?.projectID ?? resolvedProjectID,
                isPinned: existingManifest?.isPinned ?? false,
                isArchived: existingManifest?.isArchived ?? false,
                isUnread: existingManifest?.isUnread ?? false,
                isCustomTitle: existingManifest?.isCustomTitle ?? false,
                workspaceSnapshot: existingManifest?.workspaceSnapshot,
                inspectorSnapshot: existingManifest?.inspectorSnapshot
            )
            try await sessionStore.saveManifest(manifest)
            currentManifest = manifest

            try await recordAndPublish(
                sessionID: resolvedAuthority.sessionID,
                actorTag: .mainAgent,
                payload: .sessionStarted(authority: resolvedAuthority)
            )

            _ = try await dispatchAndRecordHooks(
                eventKind: .sessionStart,
                authority: resolvedAuthority,
                actorTag: .mainAgent,
                activeHookTileIDs: activeHookTileIDs,
                customHooks: customHooks
            )

            state = .ready(resolvedAuthority)
            return resolvedAuthority
        } catch {
            state = .uninitialized
            throw error
        }
    }

    // MARK: - Обработка пользовательского промпта в оффлайн-ядре (AC-7, AC-9, AC-10)

    /// Принимает пользовательский промпт, прогоняет контур `UserPromptSubmit`, выносит крупные блобы (`> 64 KB`)
    /// и сохраняет события в `events-<agentCode>.jsonl` с трансляцией в `Inspector -> Logs` (AC-3, AC-8).
    @discardableResult
    public func submitUserPrompt(
        _ prompt: String,
        attachments: [AgentArtifactItem] = [],
        mentions: [AtMentionAttachment] = [],
        slashCommandSlug: String? = nil,
        actorTag: AgentActorTag = .mainAgent,
        activeHookTileIDs: [String] = [],
        customHooks: [AgentHookDescriptor] = []
    ) async throws -> (eventID: UUID?, decisions: [AgentHookDecision]) {
        let authority: WorkspaceAuthority
        switch state {
        case .uninitialized:
            authority = try await bootstrapSession(activeHookTileIDs: activeHookTileIDs, customHooks: customHooks)
        case let .ready(activeAuthority):
            authority = activeAuthority
        case let .executingTurn(activeAuthority) where actorTag.isSubAgent && !activeExecutingAgents.contains(actorTag):
            authority = activeAuthority
        case .bootstrappingSession, .executingTurn, .terminated:
            throw AgentKernelError.invalidStateTransition(current: state.label, expected: State.readyLabel)
        }

        activeExecutingAgents.insert(actorTag)
        state = .executingTurn(authority)
        defer {
            activeExecutingAgents.remove(actorTag)
            if activeExecutingAgents.isEmpty, case .executingTurn = state {
                state = .ready(authority)
            }
        }

        let decisions = try await dispatchAndRecordHooks(
            eventKind: .userPromptSubmit,
            authority: authority,
            actorTag: actorTag,
            activeHookTileIDs: activeHookTileIDs,
            userPrompt: prompt,
            customHooks: customHooks
        )
        guard decisions.allSatisfy(\.isAllowed) else { return (nil, decisions) }

        // Стандарт Claude Code / Codex (AC-8): промпты пользователя всегда сохраняются в JSONL на 100% без обрезки
        let event = try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: actorTag,
            payload: .userPromptSubmitted(
                promptPreview: prompt,
                blobReference: nil,
                attachments: attachments,
                slashCommandSlug: slashCommandSlug,
                mentions: mentions
            )
        )
        if !actorTag.isSubAgent {
            self.lastSubmittedUserPromptEventID = event.id
        }

        try await touchSessionManifestTimestamp(sessionID: authority.sessionID, autoTitleFromPrompt: prompt)

        let offlineLogMessage = await MainActor.run { AppStrings.runtimeOfflinePromptAcknowledged }
        let logRecord = AgentRuntimeLogRecord(level: .info, actorTag: actorTag, message: offlineLogMessage)
        try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: actorTag,
            payload: .logEmitted(record: logRecord)
        )
        return (event.id, decisions)
    }

    // MARK: - Персистентная фиксация ответа модели и телеметрии LLM (AC-4, AC-7, AC-8)

    /// Инкрементально или финально сохраняет сгенерированный ответ модели в `events-<agentCode>.jsonl` на 100% целиком без усечения текста (`AC-8`),
    /// вынося во внешние `blobs/<sha256>.blob` только гигантские выводы инструментов (`step.detailContent > 64 KB`, стандарт `Claude Code`),
    /// обновляет `updatedAt` манифеста сессии и публикует событие в `AgentEventBus`.
    public func recordAgentResponse(
        _ responseText: String,
        eventID: UUID = UUID(),
        steps: [ConversationAgentStepItem] = [],
        totalDurationMilliseconds: Int? = nil,
        hasFileChangesInTurn: Bool = false,
        grillQuestion: InteractiveGrillQuestionPayload? = nil,
        hasActionablePlan: Bool = false,
        actorTag: AgentActorTag = .mainAgent
    ) async throws {
        guard let authority = state.activeAuthority else {
            throw AgentKernelError.invalidStateTransition(current: state.label, expected: State.readyLabel)
        }

        var offloadedSteps: [ConversationAgentStepItem] = []
        for var step in steps {
            if let detail = step.detailContent {
                let offloaded = try await offloadTextIfNeeded(detail, sessionID: authority.sessionID)
                step.blobReference = offloaded.blobReference
                step.detailContent = offloaded.preview
            }
            offloadedSteps.append(step)
        }

        let event = AgentSessionEvent(
            id: eventID,
            sessionID: authority.sessionID,
            actorTag: actorTag,
            payload: .agentResponseEmitted(
                responsePreview: responseText,
                blobReference: nil,
                steps: offloadedSteps,
                totalDurationMilliseconds: totalDurationMilliseconds,
                hasFileChangesInTurn: hasFileChangesInTurn,
                grillQuestion: grillQuestion,
                hasActionablePlan: hasActionablePlan
            )
        )
        try await sessionStore.upsertEvent(event)
        await eventBus.publish(event)

        try await touchSessionManifestTimestamp(sessionID: authority.sessionID)
    }

    /// Персистентно записывает семантический чекпоинт сжатия сессии `/compact` в `events-<agentCode>.jsonl`
    /// и инвалидирует серверные префиксы кэша для чистого старта (`AC-10`).
    @discardableResult
    public func recordContextCompaction(
        _ summary: ContextCompactionSummaryMetadata,
        actorTag: AgentActorTag = .mainAgent
    ) async throws -> AgentSessionEvent {
        guard let authority = state.activeAuthority else {
            throw AgentKernelError.invalidStateTransition(current: state.label, expected: State.readyLabel)
        }

        promptCacheCoordinator.invalidateSession(authority.sessionID)
        readCacheStore.invalidateSession(authority.sessionID)

        let event = try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: actorTag,
            payload: .contextCompacted(summary: summary)
        )
        try await touchSessionManifestTimestamp(sessionID: authority.sessionID)
        return event
    }

    /// Персистентно записывает обмен внутри изолированной когнитивной ветки (`[DEC]` или `[EXC]`) в `events-<agentCode>.jsonl`
    /// с автоматическим выносом крупных блобов (`> 64 KB`), обеспечивая сохранение памяти узла между ходами и синхронный откат `Undo` (`SDD AC-5, AC-6`).
    public func recordCognitiveBranchTurn(
        module: AgentModelModuleKind,
        requestText: String,
        responseText: String,
        actorTag: AgentActorTag = .mainAgent
    ) async throws {
        guard let authority = state.activeAuthority else {
            return
        }

        let offloadedRequest = try await offloadTextIfNeeded(requestText, sessionID: authority.sessionID)
        let offloadedResponse = try await offloadTextIfNeeded(responseText, sessionID: authority.sessionID)

        try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: actorTag,
            payload: .cognitiveBranchTurnRecorded(
                module: module,
                requestPreview: offloadedRequest.preview,
                requestBlobReference: offloadedRequest.blobReference,
                responsePreview: offloadedResponse.preview,
                responseBlobReference: offloadedResponse.blobReference
            )
        )
    }

    /// Единый хелпер выгрузки текста свыше `64 KB` во внешний `blobs/<sha256>.blob` с формированием превью (`100% DRY`).
    func offloadTextIfNeeded(
        _ text: String,
        sessionID: UUID
    ) async throws -> (preview: String, blobReference: SessionBlobReference?) {
        guard text.utf8.count > SandboxTokens.inlineBlobThresholdBytes else {
            return (text, nil)
        }
        let blobRef = try await sessionStore.offloadBlobIfNeeded(text: text, sessionID: sessionID)
        let preview = String(text.prefix(SandboxTokens.previewMaxCharacters))
        return (preview, blobRef)
    }

    /// Записывает диагностическое событие рантайма (`info`, `warning`, `success`, `error`) в `events-<agentCode>.jsonl`
    /// и транслирует его через `AgentEventBus` во вкладку `Inspector -> Logs` (`AC-8`).
    public func emitRuntimeLog(
        level: AgentLogLevel,
        actorTag: AgentActorTag,
        message: String
    ) async throws {
        guard let authority = state.activeAuthority else {
            return
        }
        let logRecord = AgentRuntimeLogRecord(level: level, actorTag: actorTag, message: message)
        try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: actorTag,
            payload: .logEmitted(record: logRecord)
        )
    }

    /// Записывает событие изменения файла `.fileChanged` в `events-<agentCode>.jsonl` и транслирует его через `AgentEventBus` во вкладку `Inspector -> Changes` (`AC-6`).
    public func recordFileChange(
        directoryPath: String,
        fileName: String,
        kind: AgentChangeKind,
        addedLines: Int = 0,
        deletedLines: Int = 0,
        actorTag: AgentActorTag = .mainAgent
    ) async throws {
        guard let authority = state.activeAuthority else {
            return
        }
        try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: actorTag,
            payload: .fileChanged(
                directoryPath: directoryPath,
                fileName: fileName,
                kind: kind,
                addedLines: max(0, addedLines),
                deletedLines: max(0, deletedLines)
            )
        )
    }

    // MARK: - Управление артефактами сессии и карантином + Add Context (AC-3, AC-4, AC-6, AC-7, AC-8)

    /// Записывает событие создания/прикрепления артефакта `.artifactProduced` в `events-<agentCode>.jsonl` и транслирует его через `AgentEventBus` (`AC-6`, `AC-7`, `AC-8`).
    public func recordArtifact(
        _ item: AgentArtifactItem,
        actorTag: AgentActorTag = .mainAgent
    ) async throws {
        guard let authority = state.activeAuthority else {
            return
        }
        try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: actorTag,
            payload: .artifactProduced(
                fileName: item.fileName,
                kind: item.kind,
                artifactFilePath: item.artifactFilePath,
                byteCount: item.byteCount,
                sha256Hex: item.sha256Hex
            )
        )
    }

    /// Проверяет и копирует выбранные через `+ Add Context` файлы в карантин `SessionArtifactStore` (`0o700`/`0o600`),
    /// записывает `.artifactProduced` в `JSONL` и возвращает принятые артефакты и предупреждения безопасности (`AC-3`, `AC-4`, `AC-6`).
    public func attachContextFiles(
        _ fileURLs: [URL],
        actorTag: AgentActorTag = .mainAgent
    ) async throws -> SessionArtifactIngestResult {
        let authority: WorkspaceAuthority
        if let active = state.activeAuthority {
            authority = active
        } else {
            authority = try await bootstrapSession()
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

    /// Удаляет черновой прикреплённый артефакт (при нажатии `×` на чипсе в композере до отправки промпта) из карантина сессии и записывает `.artifactRemoved` в `JSONL` (`AC-6`, `AC-8`).
    @discardableResult
    public func removeAttachedArtifact(
        fileName: String,
        kind: AgentArtifactKind,
        actorTag: AgentActorTag = .mainAgent
    ) async throws -> Bool {
        guard let authority = state.activeAuthority else {
            return false
        }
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

    /// Автоматически извлекает выходные артефакты (`Plans`, `Walkthroughs`) из ответа агента, сохраняет их в карантин `artifacts/` и фиксирует `.artifactProduced` (`AC-7`).
    @discardableResult
    public func extractAndRecordResponseArtifacts(
        from responseText: String,
        actorTag: AgentActorTag = .mainAgent
    ) async throws -> [AgentArtifactItem] {
        guard let authority = state.activeAuthority else {
            return []
        }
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

    func touchSessionManifestTimestamp(
        sessionID: UUID,
        autoTitleFromPrompt prompt: String? = nil
    ) async throws {
        let fallbackManifest = try? await sessionStore.loadManifest(sessionID: sessionID)
        guard var manifest = currentManifest ?? fallbackManifest else {
            return
        }
        manifest.updatedAt = Date()
        if let prompt, !manifest.isCustomTitle, let autoTitle = makeAutoTitle(from: prompt) {
            manifest.title = autoTitle
            manifest.isCustomTitle = true
        }
        try await sessionStore.saveManifest(manifest)
        currentManifest = manifest
    }

    // MARK: - Изоляция контекста и файлового снапшота для Саб-Агента (AC-4, AC-8)

    /// Создаёт изолированный срез контекста `SubagentContextSlice` (без истории чата родителя) и опциональный файловый снапшот (`git worktree` / `APFS CoW`).
    public func spawnSubagentSlice(
        targetSubagentTag: AgentActorTag,
        taskGoal: String,
        allowedRelativePaths: [String] = [],
        targetContextNodeIDs: [String] = [],
        resetContext: Bool = false,
        createIsolatedSnapshot: Bool = true
    ) async throws -> SubagentContextSlice {
        guard let authority = state.activeAuthority else {
            throw AgentKernelError.invalidStateTransition(current: state.label, expected: State.readyLabel)
        }

        var snapshotPath: String?
        if createIsolatedSnapshot {
            let snapshot = try await snapshotService.createSnapshot(for: targetSubagentTag, authority: authority)
            activeSnapshotsByAgent[targetSubagentTag] = snapshot
            snapshotPath = snapshot.snapshotDirectoryPath
        }

        let parentSpawnEventID = UUID()
        let contextSlice = SubagentContextSlice(
            parentSessionID: authority.sessionID,
            parentEventID: parentSpawnEventID,
            parentActorTag: .mainAgent,
            targetSubagentTag: targetSubagentTag,
            taskGoal: taskGoal,
            allowedRelativePaths: allowedRelativePaths,
            isolatedWorktreePath: snapshotPath,
            targetContextNodeIDs: targetContextNodeIDs,
            resetContext: resetContext
        )

        let parentEvent = AgentSessionEvent(
            id: parentSpawnEventID,
            sessionID: authority.sessionID,
            actorTag: .mainAgent,
            payload: .subagentSpawned(contextSlice: contextSlice)
        )
        try await sessionStore.appendEvent(parentEvent)
        await eventBus.publish(parentEvent)

        try await recordAndPublish(
            sessionID: authority.sessionID,
            actorTag: targetSubagentTag,
            payload: .subagentSpawned(contextSlice: contextSlice)
        )
        return contextSlice
    }

    // MARK: - Повышение Scratch-сессии до проектной папки (AC-1)

    @discardableResult
    public func promoteCurrentScratchSession(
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
        let resolvedProjectID = persistedProject?.id
        state = .ready(promotedAuthority)

        if var manifest = currentManifest {
            manifest.authority = promotedAuthority
            manifest.projectID = resolvedProjectID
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

    // MARK: - Переключение режима изоляции чекаута (Direct Checkout vs Work in a New Worktree — AC-2, AC-3)

    /// Переключает режим изоляции активной проектной сессии между прямым чекаутом (`.directCheckout`)
    /// и изолированным `git worktree` / APFS CoW-снапшотом (`.isolatedSnapshot`), сохраняя обновлённый паспорт в `manifest.json` (`AC-3`).
    @discardableResult
    public func setSessionIsolationMode(
        _ mode: WorkspaceIsolationMode
    ) async throws -> WorkspaceAuthority {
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
            let snapshot = try await snapshotService.createSnapshot(
                for: .mainAgent,
                authority: baseProjectAuthority
            )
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
                      !isolatedPath.isEmpty,
                      isolatedPath != projectRootURL.path {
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

        let activeRootPath = updatedAuthority.rootDirectoryPath
        let logMessage: String
        switch mode {
        case .isolatedSnapshot:
            logMessage = await MainActor.run {
                AppStrings.runtimeWorktreeIsolationActivated(path: activeRootPath)
            }
        case .directCheckout:
            logMessage = await MainActor.run {
                AppStrings.runtimeDirectCheckoutRestored(path: activeRootPath)
            }
        }
        try await emitRuntimeLog(level: .info, actorTag: .mainAgent, message: logMessage)
        return updatedAuthority
    }

    public func shutdown(autoCleanEmptyScratch: Bool = true) async {
        let currentAuthority = state.activeAuthority
        activeExecutingAgents.removeAll()
        promptCacheCoordinator.invalidateAll()
        readCacheStore.invalidateAll()
        for snapshot in activeSnapshotsByAgent.values {
            try? await snapshotService.removeSnapshot(snapshot)
        }
        activeSnapshotsByAgent.removeAll()
        if autoCleanEmptyScratch, let currentAuthority {
            await cleanupEmptyScratchSessionIfUnused(authority: currentAuthority)
        }
        state = .terminated
    }

    // MARK: - Синхронизация состояния активной сессии с SessionCatalogService (AC-5, AC-7)

    /// Атомарно обновляет метаданные сессии через `catalogService` и синхронизирует `currentManifest`, если изменена активная сессия.
    @discardableResult
    public func updateSessionManifest(
        sessionID: UUID,
        mutate: @Sendable (inout AgentSessionManifest) -> Void
    ) async throws -> AgentSessionManifest? {
        let updated = try await catalogService.updateSessionManifest(sessionID: sessionID, mutate: mutate)
        if let updated, currentManifest?.sessionID == sessionID {
            currentManifest = updated
        }
        return updated
    }

    /// Полностью удаляет сессию с диска через `catalogService` и сбрасывает состояние актора, если удалена активная сессия.
    public func deleteSession(sessionID: UUID) async throws {
        promptCacheCoordinator.invalidateSession(sessionID)
        readCacheStore.invalidateSession(sessionID)
        try await catalogService.deleteSessionFromDisk(sessionID: sessionID)
        if currentManifest?.sessionID == sessionID {
            activeExecutingAgents.removeAll()
            currentManifest = nil
            state = .uninitialized
        }
    }

    /// Синхронизирует флаг доверия рабочей области (`isWorkspaceTrusted` — `AC-13`) для активной сессии в состоянии актора и в `manifest.json` на диске.
    @discardableResult
    public func setActiveWorkspaceTrust(
        _ isTrusted: Bool
    ) async throws -> WorkspaceAuthority? {
        guard let currentAuthority = state.activeAuthority else {
            return nil
        }
        let updatedAuthority = currentAuthority.updatingWorkspaceTrust(isTrusted)
        switch state {
        case .ready:
            state = .ready(updatedAuthority)
        case .executingTurn:
            state = .executingTurn(updatedAuthority)
        case .uninitialized, .bootstrappingSession, .terminated:
            return nil
        }

        if var manifest = currentManifest {
            manifest.authority = updatedAuthority
            manifest.updatedAt = Date()
            try await sessionStore.saveManifest(manifest)
            currentManifest = manifest
        } else {
            _ = try? await updateSessionManifest(sessionID: updatedAuthority.sessionID) { manifest in
                manifest.authority = updatedAuthority
                manifest.updatedAt = Date()
            }
        }
        return updatedAuthority
    }

    /// Перемещает `Scratch`-сессию (активную или фоновую) в выбранный проект (`Move to Project` — `AC-7`, `AC-13`).
    @discardableResult
    public func promoteSessionToProject(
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

    @discardableResult
    private func persistProjectConfigIfNeeded(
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

    private func cleanupEmptyScratchSessionIfUnused(authority: WorkspaceAuthority) async {
        guard authority.mode.isScratch else { return }
        if let manifest = try? await sessionStore.loadManifest(sessionID: authority.sessionID),
           manifest.isArchived || manifest.isPinned || manifest.isCustomTitle || manifest.hasCustomWorkspaceOrInspectorState {
            return
        }
        let events = (try? await sessionStore.loadEvents(sessionID: authority.sessionID, actorTag: .mainAgent)) ?? []
        let hasUserPrompts = events.contains { event in
            if case .userPromptSubmitted = event.payload { return true }
            return false
        }
        guard !hasUserPrompts else { return }
        let didCleanDirectory = scratchProvider.cleanupEmptyScratchDirectoryIfNeeded(for: authority)
        if didCleanDirectory {
            try? await sessionStore.deleteSession(sessionID: authority.sessionID)
        }
    }

    private func makeAutoTitle(from prompt: String) -> String? {
        let firstNonEmptyLine = prompt
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
        guard let firstNonEmptyLine else {
            return nil
        }
        if firstNonEmptyLine.count <= SandboxTokens.sessionAutoTitleMaxCharacters {
            return firstNonEmptyLine
        }
        return String(firstNonEmptyLine.prefix(SandboxTokens.sessionAutoTitleMaxCharacters))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func dispatchAndRecordHooks(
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
        let decisions = try await hookDispatcher.dispatch(payload: payload, authority: authority, customHooks: customHooks)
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

    // MARK: - Легковесные файловые чекпоинты и откат хода (AC-3)

    /// Фиксирует исходное состояние файла до его первой модификации инструментами в рамках текущего хода (AC-3, AC-8).
    public func captureFileCheckpointIfNeeded(
        forTurnUserEventID userEventID: UUID,
        relativePath: String
    ) async throws {
        guard let authority = state.activeAuthority else { return }
        let rootURL = authority.rootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let normalizedRelativePath = Self.normalizeCheckpointRelativePath(relativePath, rootURL: rootURL)
        guard !normalizedRelativePath.isEmpty else { return }
        if turnFileCheckpoints[userEventID]?[normalizedRelativePath] != nil {
            return
        }

        let fileURL = rootURL.appendingPathComponent(normalizedRelativePath).standardizedFileURL

        let exists = FileManager.default.fileExists(atPath: fileURL.path)
        let originalData = exists ? (try? Data(contentsOf: fileURL)) : nil

        let entry = TurnFileBackupEntry(
            relativePath: normalizedRelativePath,
            existedBeforeTurn: exists,
            originalData: originalData
        )

        if turnFileCheckpoints[userEventID] == nil {
            turnFileCheckpoints[userEventID] = [:]
        }
        turnFileCheckpoints[userEventID]?[normalizedRelativePath] = entry

        let sessionDir = sessionStore.sessionDirectoryURL(for: authority.sessionID)
        let turnCheckpointsDir = sessionDir
            .appendingPathComponent(SandboxTokens.checkpointsFolderName, isDirectory: true)
            .appendingPathComponent(userEventID.uuidString, isDirectory: true)
        try? SandboxTokens.ensureOwnerOnlyDirectory(at: turnCheckpointsDir)
        let manifestURL = turnCheckpointsDir.appendingPathComponent(SandboxTokens.checkpointsManifestFileName, isDirectory: false)
        if let allEntries = turnFileCheckpoints[userEventID] {
            let data = try? JSONEncoder().encode(Array(allEntries.values))
            try? data?.write(to: manifestURL, options: .atomic)
        }
    }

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

    /// Откатывает сессию до указанного хода пользователя: усекает журнал событий и (опционально) возвращает файлы в исходное состояние (AC-3, AC-8).
    public func rollbackToUserPrompt(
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
            if case .userPromptSubmitted = event.payload {
                if !rolledBackTurnIDs.contains(event.id) {
                    rolledBackTurnIDs.append(event.id)
                }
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
            let sessionDir = sessionStore.sessionDirectoryURL(for: authority.sessionID)
            let checkpointsBaseDir = sessionDir.appendingPathComponent(SandboxTokens.checkpointsFolderName, isDirectory: true)

            var earliestCheckpointsByPath: [String: TurnFileBackupEntry] = [:]

            for turnID in rolledBackTurnIDs {
                var entries = turnFileCheckpoints[turnID]
                if entries == nil {
                    let manifestURL = checkpointsBaseDir
                        .appendingPathComponent(turnID.uuidString, isDirectory: true)
                        .appendingPathComponent(SandboxTokens.checkpointsManifestFileName, isDirectory: false)
                    if let data = try? Data(contentsOf: manifestURL),
                       let diskEntries = try? JSONDecoder().decode([TurnFileBackupEntry].self, from: data) {
                        var map: [String: TurnFileBackupEntry] = [:]
                        for e in diskEntries { map[e.relativePath] = e }
                        entries = map
                    }
                }

                if let entries {
                    for (path, entry) in entries {
                        if earliestCheckpointsByPath[path] == nil {
                            earliestCheckpointsByPath[path] = entry
                        }
                    }
                }
            }

            for (path, entry) in earliestCheckpointsByPath {
                let fileURL = rootURL.appendingPathComponent(path).standardizedFileURL
                if entry.existedBeforeTurn, let data = entry.originalData {
                    let dirURL = fileURL.deletingLastPathComponent()
                    try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
                    try? data.write(to: fileURL, options: .atomic)
                } else {
                    if FileManager.default.fileExists(atPath: fileURL.path) {
                        try? FileManager.default.removeItem(at: fileURL)
                    }
                }
            }

            for turnID in rolledBackTurnIDs {
                turnFileCheckpoints.removeValue(forKey: turnID)
                let turnDir = checkpointsBaseDir.appendingPathComponent(turnID.uuidString, isDirectory: true)
                try? FileManager.default.removeItem(at: turnDir)
            }
        }

        activeExecutingAgents.removeAll()
        state = .ready(authority)
        try await touchSessionManifestTimestamp(sessionID: authority.sessionID)
    }

    // MARK: - Персистентная телеметрия расхода токенов (SDD AC-5, AC-6)

    /// Персистентно сохраняет запись шага телеметрии в `telemetry-<agentCode>.jsonl` и глобальный `token-ledger.jsonl` (`AC-5`).
    public func recordTelemetryStep(_ record: AgentTelemetryStepRecord) async throws {
        try await telemetryStore.appendStepRecord(record)
    }

    /// Загружает сохранённые снимки телеметрии по всем агентам указанной сессии (`AC-6`, `AC-10`),
    /// учитывая последний маркер сброса памяти `resetMemory: true` для резидентных саб-агентов (`Telemetry (0)` в состоянии `.sleeping`).
    public func loadSessionTelemetrySnapshots(
        sessionID: UUID,
        agents: [AgentActorTag] = DefaultSystemHarnessProvider.shared.declaredSquadAgents
    ) async -> [AgentActorTag: AgentSessionTelemetrySnapshot] {
        var result: [AgentActorTag: AgentSessionTelemetrySnapshot] = [:]
        for agent in agents {
            let allRecords = (try? await telemetryStore.loadStepRecords(sessionID: sessionID, agentActor: agent)) ?? []
            let activeRecords: [AgentTelemetryStepRecord]
            if agent.isSubAgent, !allRecords.isEmpty {
                let events = (try? await sessionStore.loadEvents(sessionID: sessionID, actorTag: agent)) ?? []
                let hasMemoryResetMarker = events.contains { event in
                    if case let .subagentStateChanged(_, resetMemory) = event.payload {
                        return resetMemory
                    }
                    return false
                }
                if hasMemoryResetMarker {
                    let activeEvents = SessionCatalogService.sliceEventsAfterSubagentReset(events, actorTag: agent)
                    var activeTurnIDs = Set<UUID>()
                    for event in activeEvents {
                        if case .userPromptSubmitted = event.payload {
                            activeTurnIDs.insert(event.id)
                        }
                    }
                    activeRecords = allRecords.filter { activeTurnIDs.contains($0.turnID) }
                } else {
                    activeRecords = allRecords
                }
            } else {
                activeRecords = allRecords
            }
            result[agent] = AgentSessionTelemetrySnapshot.rebuilding(
                sessionID: sessionID,
                agentActor: agent,
                from: activeRecords
            )
        }
        return result
    }

    @discardableResult
    func recordAndPublish(
        sessionID: UUID,
        actorTag: AgentActorTag,
        payload: AgentSessionEventPayload
    ) async throws -> AgentSessionEvent {
        let event = AgentSessionEvent(sessionID: sessionID, actorTag: actorTag, payload: payload)
        try await sessionStore.appendEvent(event)
        await eventBus.publish(event)
        return event
    }
}
