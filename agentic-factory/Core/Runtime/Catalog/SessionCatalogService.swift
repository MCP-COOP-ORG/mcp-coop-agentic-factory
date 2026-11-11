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
    public let snapshotService: any WorkspaceSnapshotting

    public init(
        projectConfigStore: any ProjectConfigStoring = ProjectConfigStore(),
        sessionStore: any SessionEventStoring = JSONLSessionEventStore(),
        scratchProvider: any ScratchWorkspaceProviding = ScratchWorkspaceProvider(),
        snapshotService: any WorkspaceSnapshotting = WorkspaceSnapshotService()
    ) {
        self.projectConfigStore = projectConfigStore
        self.sessionStore = sessionStore
        self.scratchProvider = scratchProvider
        self.snapshotService = snapshotService
    }

    /// Обогащает паспорт проектной сессии актуальными метаданными Git-ветки и режима изоляции (`AC-2`, `AC-3`).
    public func enrichAuthorityWithCheckoutMetadata(_ authority: WorkspaceAuthority) -> WorkspaceAuthority {
        guard !authority.mode.isScratch else {
            return authority
        }
        var updatedAuthority = authority
        let projectRootURL = authority.projectRootDirectoryURL.resolvingSymlinksInPath().standardizedFileURL
        let metadata = snapshotService.detectCheckoutMetadata(for: projectRootURL)

        let existingContext = authority.checkoutContext
        var isolationMode = existingContext?.isolationMode ?? .directCheckout
        var isolatedDirectoryPath = existingContext?.isolatedDirectoryPath

        if isolationMode == .isolatedSnapshot {
            if let candidateIsolatedPath = isolatedDirectoryPath,
               FileManager.default.fileExists(atPath: candidateIsolatedPath) {
                updatedAuthority.rootDirectoryPath = candidateIsolatedPath
            } else {
                isolationMode = .directCheckout
                isolatedDirectoryPath = nil
                updatedAuthority.rootDirectoryPath = projectRootURL.path
            }
        } else {
            isolatedDirectoryPath = nil
            updatedAuthority.rootDirectoryPath = projectRootURL.path
        }

        updatedAuthority.checkoutContext = WorkspaceCheckoutContext(
            projectRootDirectoryPath: projectRootURL.path,
            baseBranchName: metadata.branchName ?? existingContext?.baseBranchName,
            isGitRepository: metadata.isGitRepository,
            isolationMode: isolationMode,
            isolatedDirectoryPath: isolatedDirectoryPath
        )
        return updatedAuthority
    }

    // MARK: - Управление проектами в ~/.mcp-coop/config/projects/ (AC-2)

    /// Загружает все зарегистрированные паспорта проектов, отсортированные по `updatedAt` (новые сверху).
    public func loadAllProjects() throws -> [ProjectResourceConfig] {
        try projectConfigStore.loadAllProjectConfigs()
    }

    /// Регистрирует новую папку проекта (с `isTrusted = false` по умолчанию — `AC-13`) или обновляет `updatedAt` существующего паспорта, сохраняя уже выданный `existing.isTrusted` (`AC-2`, `AC-13`).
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
            capabilities: capabilities,
            isTrusted: false
        )
        try projectConfigStore.saveProjectConfig(created)
        return created
    }

    /// Обновляет статус доверия репозиторию (`isTrusted`) и метку `updatedAt` паспорта проекта в `~/.mcp-coop/config/projects/<id>.json` (`AC-13`).
    @discardableResult
    public func setProjectTrust(
        projectID: UUID,
        isTrusted: Bool
    ) throws -> ProjectResourceConfig? {
        guard var existing = try projectConfigStore.loadProjectConfig(id: projectID) else {
            return nil
        }
        existing.isTrusted = isTrusted
        existing.updatedAt = Date()
        try projectConfigStore.saveProjectConfig(existing)
        return existing
    }

    /// Добавляет нормализованный исходящий домен в белый список паспорта проекта `~/.mcp-coop/config/projects/<id>.json` (`con-runtime-local-permissions AC-7`).
    @discardableResult
    public func addAllowedNetworkDomain(
        _ domain: String,
        projectID: UUID
    ) throws -> ProjectResourceConfig? {
        let normalized = LocalPermissionTokens.normalizeDomain(domain)
        guard !normalized.isEmpty,
              var existing = try projectConfigStore.loadProjectConfig(id: projectID) else {
            return try projectConfigStore.loadProjectConfig(id: projectID)
        }
        if !existing.allowedNetworkDomains.contains(normalized) {
            existing.allowedNetworkDomains = LocalPermissionTokens.normalizeDomainList(
                existing.allowedNetworkDomains + [normalized]
            )
            existing.updatedAt = Date()
            try projectConfigStore.saveProjectConfig(existing)
        }
        return existing
    }

    /// Удаляет домен из белого списка паспорта проекта `~/.mcp-coop/config/projects/<id>.json` (`con-runtime-local-permissions AC-7`, `AC-8`).
    @discardableResult
    public func removeAllowedNetworkDomain(
        _ domain: String,
        projectID: UUID
    ) throws -> ProjectResourceConfig? {
        let normalized = LocalPermissionTokens.normalizeDomain(domain)
        guard !normalized.isEmpty,
              var existing = try projectConfigStore.loadProjectConfig(id: projectID) else {
            return try projectConfigStore.loadProjectConfig(id: projectID)
        }
        let filtered = existing.allowedNetworkDomains.filter { $0 != normalized }
        if filtered != existing.allowedNetworkDomains {
            existing.allowedNetworkDomains = filtered
            existing.updatedAt = Date()
            try projectConfigStore.saveProjectConfig(existing)
        }
        return existing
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
            manifest.authority = enrichAuthorityWithCheckoutMetadata(promotedAuthority)
                .updatingWorkspaceTrust(targetProject.isTrusted)
        } else {
            manifest.authority = enrichAuthorityWithCheckoutMetadata(manifest.authority)
                .updatingWorkspaceTrust(targetProject.isTrusted)
        }
        manifest.projectID = targetProject.id
        manifest.updatedAt = Date()
        try await sessionStore.saveManifest(manifest)
        return manifest
    }

    // MARK: - Детерминированный Replay истории диалогов и логов из JSONL (AC-5)

    /// Реконструирует историю сообщений `ConversationMessage` по каждому агенту из `events-<agentCode>.jsonl` с подгрузкой блобов `> 64 KB`, шагов инструментов и внешних хуков (`AC-4`, `AC-5`, `AC-6`, `AC-8`).
    public func loadConversationHistory(
        sessionID: UUID,
        agents: [AgentActorTag] = DefaultSystemHarnessProvider.shared.declaredSquadAgents
    ) async throws -> [AgentActorTag: [ConversationMessage]] {
        var messagesByAgent: [AgentActorTag: [ConversationMessage]] = [:]

        for agent in agents {
            let allEvents = try await sessionStore.loadEvents(sessionID: sessionID, actorTag: agent)
            let events = Self.sliceEventsAfterSubagentReset(allEvents, actorTag: agent)
            var agentMessages: [ConversationMessage] = []
            var pendingExternalHookSteps: [ConversationAgentStepItem] = []

            for event in events {
                switch event.payload {
                case let .hookExecuted(decision, durationMs):
                    if decision.shouldDisplayInChatTimeline {
                        let step = ConversationAgentStepItem(
                            id: event.id,
                            kind: .externalHook(decision.eventKind),
                            title: decision.hookID,
                            durationMilliseconds: durationMs,
                            status: decision.isAllowed ? .succeeded : .failed,
                            detailContent: decision.contextSummary ?? decision.reason
                        )
                        pendingExternalHookSteps.append(step)
                    }

                case let .userPromptSubmitted(preview, blobRef, attachments, slashCommandSlug, mentions):
                    let resolvedText = await resolvePayloadText(
                        preview: preview,
                        blobReference: blobRef,
                        sessionID: sessionID
                    )
                    let userMsg = ConversationMessage(
                        id: event.id,
                        role: .user,
                        text: resolvedText,
                        isStreaming: false,
                        timestamp: event.timestamp,
                        attachments: attachments,
                        mentions: mentions,
                        invokedSlashCommandSlug: slashCommandSlug
                    )
                    agentMessages.append(userMsg)

                case let .agentResponseEmitted(preview, blobRef, steps, totalDuration, hasFileChanges, grillQuestion, hasActionablePlan):
                    let resolvedText = await resolvePayloadText(
                        preview: preview,
                        blobReference: blobRef,
                        sessionID: sessionID
                    )

                    var resolvedSteps: [ConversationAgentStepItem] = []
                    for var step in steps {
                        if let stepBlobRef = step.blobReference,
                           let fullDetail = try? await sessionStore.loadBlobText(reference: stepBlobRef, sessionID: sessionID) {
                            step.detailContent = fullDetail
                        }
                        resolvedSteps.append(step)
                    }

                    let messageText: String
                    let executionSteps: [ConversationAgentStepItem]

                    if resolvedSteps.isEmpty && resolvedText.contains(AgentToolTokens.inlineChatToolPrefix) {
                        let (cleanedText, extractedSteps) = ConversationContentParser.extractLegacyInlineToolSteps(from: resolvedText)
                        messageText = cleanedText
                        executionSteps = extractedSteps
                    } else {
                        messageText = resolvedText
                        executionSteps = resolvedSteps
                    }

                    let agentMsg = ConversationMessage(
                        id: event.id,
                        role: .agent,
                        text: messageText,
                        isStreaming: false,
                        timestamp: event.timestamp,
                        attachments: [],
                        externalHookSteps: pendingExternalHookSteps,
                        executionSteps: executionSteps,
                        totalWorkedDurationMilliseconds: totalDuration,
                        hasFileChangesInTurn: hasFileChanges,
                        grillQuestionPayload: grillQuestion,
                        hasActionablePlanArtifact: hasActionablePlan
                    )
                    pendingExternalHookSteps.removeAll()
                    agentMessages.append(agentMsg)

                case let .contextCompacted(summary):
                    let compactionMessage = ConversationMessage(
                        id: event.id,
                        role: .agent,
                        text: "",
                        isStreaming: false,
                        timestamp: event.timestamp,
                        compactionSummary: summary
                    )
                    agentMessages.append(compactionMessage)

                case .sessionStarted, .subagentSpawned, .subagentStateChanged, .logEmitted, .fileChanged, .artifactProduced, .artifactRemoved, .cognitiveBranchTurnRecorded:
                    break
                }
            }

            if !pendingExternalHookSteps.isEmpty, !agentMessages.isEmpty {
                let hookOnlyAgentMessage = ConversationMessage(
                    role: .agent,
                    text: "",
                    isStreaming: false,
                    externalHookSteps: pendingExternalHookSteps
                )
                agentMessages.append(hookOnlyAgentMessage)
                pendingExternalHookSteps.removeAll()
            }

            messagesByAgent[agent] = agentMessages
        }

        return messagesByAgent
    }

    /// Загружает упорядоченную историю диагностических записей лога сессии для вкладки `Inspector -> Logs` (`AC-5`).
    public func loadSessionLogRecords(
        sessionID: UUID,
        agents: [AgentActorTag] = DefaultSystemHarnessProvider.shared.declaredSquadAgents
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

    /// Реконструирует детерминированный список изменённых файлов сессии из событий `.fileChanged` в `events-<agentCode>.jsonl` (`AC-6`).
    public func loadSessionChangedFiles(
        sessionID: UUID,
        agents: [AgentActorTag] = DefaultSystemHarnessProvider.shared.declaredSquadAgents,
        workspaceRootPath: String? = nil
    ) async throws -> [AgentChangedFileItem] {
        var chronologicalEvents: [AgentSessionEvent] = []
        for agent in agents {
            let events = try await sessionStore.loadEvents(sessionID: sessionID, actorTag: agent)
            for event in events {
                if case .fileChanged = event.payload {
                    chronologicalEvents.append(event)
                }
            }
        }
        chronologicalEvents.sort { $0.timestamp < $1.timestamp }

        var latestByRelativePath: [String: AgentChangedFileItem] = [:]
        for event in chronologicalEvents {
            guard case let .fileChanged(directoryPath, fileName, kind, addedLines, deletedLines) = event.payload else {
                continue
            }
            let item = AgentChangedFileItem(
                id: event.id,
                directoryPath: directoryPath,
                fileName: fileName,
                kind: kind,
                addedLines: addedLines,
                deletedLines: deletedLines,
                timestamp: event.timestamp,
                actorTag: event.actorTag,
                workspaceRootPath: workspaceRootPath
            )
            latestByRelativePath[item.relativePath] = item
        }

        return AgentChangedFileItem.sortDeterministically(Array(latestByRelativePath.values))
    }

    /// Реконструирует детерминированный список артефактов сессии из событий `.artifactProduced` и `.artifactRemoved` в `events-<agentCode>.jsonl` (`AC-6`, `AC-7`, `AC-8`).
    public func loadSessionArtifacts(
        sessionID: UUID,
        agents: [AgentActorTag] = DefaultSystemHarnessProvider.shared.declaredSquadAgents
    ) async throws -> [AgentArtifactItem] {
        var chronologicalEvents: [AgentSessionEvent] = []
        for agent in agents {
            let events = try await sessionStore.loadEvents(sessionID: sessionID, actorTag: agent)
            for event in events {
                switch event.payload {
                case .artifactProduced, .artifactRemoved:
                    chronologicalEvents.append(event)
                default:
                    break
                }
            }
        }
        chronologicalEvents.sort { $0.timestamp < $1.timestamp }

        var latestByIdentityKey: [String: AgentArtifactItem] = [:]
        for event in chronologicalEvents {
            switch event.payload {
            case let .artifactProduced(fileName, kind, artifactFilePath, byteCount, sha256Hex):
                let item = AgentArtifactItem(
                    id: event.id,
                    fileName: fileName,
                    kind: kind,
                    timestamp: event.timestamp,
                    actorTag: event.actorTag,
                    artifactFilePath: artifactFilePath,
                    byteCount: byteCount,
                    sha256Hex: sha256Hex
                )
                latestByIdentityKey[item.runtimeIdentityKey] = item

            case let .artifactRemoved(fileName, kind):
                let key = AgentArtifactItem.runtimeIdentityKey(kind: kind, fileName: fileName)
                latestByIdentityKey.removeValue(forKey: key)

            default:
                break
            }
        }

        return AgentArtifactItem.sortDeterministically(Array(latestByIdentityKey.values))
    }

    /// Собирает активный диалоговый контекст для вызова LLM с учётом последнего маркера сброса саб-агента (`resetMemory: true` — `AC-6`) и чекпоинта `/compact` (`AC-10`).
    ///
    /// **Why & How:**
    /// 1. Для резидентных саб-агентов (`actorTag.isSubAgent`) отсекаются все события до последнего `.subagentStateChanged(_, resetMemory: true)`,
    ///    обеспечивая чистый старт памяти после `reset_context: true` или ручного `Sleep (Reset Memory)` (`AC-6`).
    /// 2. Если в оставшемся окне был выполнен `/compact`, рантайм передает в LLM сводку сжатого контекста
    ///    в виде строгой пары `[user, agent]` (для совместимости с Gemini / Anthropic / OpenAI),
    ///    а затем только последующие сообщения диалога после индекса чекпоинта.
    public func loadActiveLLMConversationMessages(
        sessionID: UUID,
        actorTag: AgentActorTag,
        artifactStore: any SessionArtifactStoring
    ) async throws -> [LLMChatMessage] {
        let allEvents = try await sessionStore.loadEvents(sessionID: sessionID, actorTag: actorTag)
        let events = Array(Self.sliceEventsAfterSubagentReset(allEvents, actorTag: actorTag))
        guard !events.isEmpty else {
            return []
        }

        let lastCompactionIndex = events.lastIndex(where: {
            if case .contextCompacted = $0.payload { return true }
            return false
        })

        var result: [LLMChatMessage] = []

        let relevantEvents: ArraySlice<AgentSessionEvent>
        if let lastCompactionIndex {
            guard case let .contextCompacted(summary) = events[lastCompactionIndex].payload else {
                return []
            }
            result.append(
                LLMChatMessage(
                    role: .user,
                    content: SlashCommandTokens.compactedSummaryUserHeader + summary.summaryMarkdown
                )
            )
            result.append(
                LLMChatMessage(
                    role: .agent,
                    content: SlashCommandTokens.compactedSummaryAgentAck
                )
            )
            relevantEvents = events[(lastCompactionIndex + 1)...]
        } else {
            relevantEvents = events[...]
        }

        for event in relevantEvents {
            switch event.payload {
            case let .userPromptSubmitted(preview, blobRef, attachments, _, _):
                let resolvedText = await resolvePayloadText(
                    preview: preview,
                    blobReference: blobRef,
                    sessionID: sessionID
                )
                let images = artifactStore.loadImageAttachments(for: attachments)
                result.append(
                    LLMChatMessage(
                        role: .user,
                        content: resolvedText,
                        imageAttachments: images
                    )
                )

            case let .agentResponseEmitted(preview, blobRef, _, _, _, _, _):
                let resolvedText = await resolvePayloadText(
                    preview: preview,
                    blobReference: blobRef,
                    sessionID: sessionID
                )
                if !resolvedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    result.append(
                        LLMChatMessage(
                            role: .agent,
                            content: resolvedText
                        )
                    )
                }

            default:
                break
            }
        }

        return result
    }

    /// Реконструирует изолированные ветки диалоговой памяти (`[DEC]` и `[EXC]`) агента из событий `.cognitiveBranchTurnRecorded` в `events-<agentCode>.jsonl` (`SDD AC-5, AC-6, AC-10`).
    /// Собирает ходы веток ТОЛЬКО после последнего сброса саб-агента и события `.contextCompacted`, обеспечивая чистый старт после сжатия и синхронный откат `Undo`.
    public func loadCognitiveBranchHistories(
        sessionID: UUID,
        actorTag: AgentActorTag
    ) async throws -> [AgentModelModuleKind: [LLMChatMessage]] {
        let allEvents = try await sessionStore.loadEvents(sessionID: sessionID, actorTag: actorTag)
        let events = Array(Self.sliceEventsAfterSubagentReset(allEvents, actorTag: actorTag))
        var histories: [AgentModelModuleKind: [LLMChatMessage]] = [
            .decision: [],
            .execution: []
        ]

        let lastCompactionIndex = events.lastIndex(where: {
            if case .contextCompacted = $0.payload { return true }
            return false
        })
        let relevantEvents: ArraySlice<AgentSessionEvent> = if let lastCompactionIndex {
            events[(lastCompactionIndex + 1)...]
        } else {
            events[...]
        }

        for event in relevantEvents {
            guard case let .cognitiveBranchTurnRecorded(module, reqPreview, reqBlobRef, respPreview, respBlobRef) = event.payload else {
                continue
            }
            let resolvedRequest = await resolvePayloadText(
                preview: reqPreview,
                blobReference: reqBlobRef,
                sessionID: sessionID
            )
            let resolvedResponse = await resolvePayloadText(
                preview: respPreview,
                blobReference: respBlobRef,
                sessionID: sessionID
            )
            histories[module, default: []].append(LLMChatMessage(role: .user, content: resolvedRequest))
            histories[module, default: []].append(LLMChatMessage(role: .agent, content: resolvedResponse))
        }

        return histories
    }

    /// Персистентно сохраняет выбранный пользователем вариант интерактивной карточки `/grill-me` в `JSONL` (`AC-6`).
    public func updateSelectedGrillOption(
        sessionID: UUID,
        actorTag: AgentActorTag,
        messageID: UUID,
        selectedOptionID: String
    ) async throws {
        let events = try await sessionStore.loadEvents(sessionID: sessionID, actorTag: actorTag)
        guard let matchingEvent = events.first(where: { $0.id == messageID }) else {
            return
        }
        guard case let .agentResponseEmitted(
            responsePreview,
            blobReference,
            steps,
            totalDurationMilliseconds,
            hasFileChangesInTurn,
            grillQuestion,
            hasActionablePlan
        ) = matchingEvent.payload else {
            return
        }

        var updatedGrillQuestion = grillQuestion
        updatedGrillQuestion?.selectedOptionID = selectedOptionID

        let updatedPayload = AgentSessionEventPayload.agentResponseEmitted(
            responsePreview: responsePreview,
            blobReference: blobReference,
            steps: steps,
            totalDurationMilliseconds: totalDurationMilliseconds,
            hasFileChangesInTurn: hasFileChangesInTurn,
            grillQuestion: updatedGrillQuestion,
            hasActionablePlan: hasActionablePlan
        )
        let updatedEvent = AgentSessionEvent(
            id: matchingEvent.id,
            sessionID: matchingEvent.sessionID,
            actorTag: matchingEvent.actorTag,
            timestamp: matchingEvent.timestamp,
            payload: updatedPayload
        )
        try await sessionStore.upsertEvent(updatedEvent)
    }

    /// Отсекает события резидентного саб-агента, предшествующие последнему маркеру `.subagentStateChanged(_, resetMemory: true)` (`AC-6`).
    public static func sliceEventsAfterSubagentReset(
        _ events: [AgentSessionEvent],
        actorTag: AgentActorTag
    ) -> ArraySlice<AgentSessionEvent> {
        guard actorTag.isSubAgent, !events.isEmpty else {
            return events[...]
        }
        guard let lastResetIndex = events.lastIndex(where: { event in
            if case let .subagentStateChanged(_, resetMemory) = event.payload {
                return resetMemory
            }
            return false
        }) else {
            return events[...]
        }
        let nextIndex = lastResetIndex + 1
        guard nextIndex < events.count else {
            return ArraySlice()
        }
        return events[nextIndex...]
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
