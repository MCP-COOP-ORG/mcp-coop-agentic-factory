// ABOUTME: EngineRuntime/Kernel/Orchestration/RuntimeSlashAndMentionService.swift
// ROLE: Чистый nonisolated фасад парсинга Slash-команд, исполнения /compact и /learn, резолвинга @-меншенов и прогрева Read-Cache.
// BOUNDARIES: Запрещены @MainActor, @Observable, SwiftUI и AppStrings; возвращает строго типизированные Sendable-результаты.
// CONTEXT: Объединяет SlashCommandInputParser, SessionContextCompactionService, HarnessLearningWriter и AtMentionContextResolver для AppComposition.

package import Domain
package import Foundation
import SystemHarness

/// Результат выполнения сервисного хода сжатия истории `/compact`.
package enum RuntimeCompactionOutcome: Sendable, Equatable {
    case nothingToCompact
    case noModelConfigured(diagnostic: RuntimeDiagnosticCode)
    case compacted(
        event: AgentSessionEvent,
        summary: ContextCompactionSummaryMetadata,
        checkpointMessage: ConversationMessage
    )
    case failed(reason: String)
}

/// Результат сохранения предложения `/learn` на диске хоста.
package struct RuntimeLearnPersistOutcome: Sendable, Equatable {
    package let writeResult: HarnessLearnWriteResult
    package let updatedHarnessCatalog: HarnessCatalogSnapshot

    package init(
        writeResult: HarnessLearnWriteResult,
        updatedHarnessCatalog: HarnessCatalogSnapshot
    ) {
        self.writeResult = writeResult
        self.updatedHarnessCatalog = updatedHarnessCatalog
    }
}

/// Результат резолвинга `@`-меншенов, прогрева `ToolOutputReadCacheStore` и сборки пользовательского дополнения
/// контекста.
package struct RuntimeMentionPreparationResult: Sendable, Equatable {
    package let combinedContextSupplement: String
    package let warmedReadCacheEntryCount: Int

    package init(
        combinedContextSupplement: String,
        warmedReadCacheEntryCount: Int
    ) {
        self.combinedContextSupplement = combinedContextSupplement
        self.warmedReadCacheEntryCount = warmedReadCacheEntryCount
    }
}

/// Чистый `nonisolated` фасад обработки `/`-команд и `@`-меншенов без зависимости от UI.
package struct RuntimeSlashAndMentionService: Sendable {
    package enum Tokens: Sendable {
        package static let compactionNothingToCompactLog = "[SLASH] /compact skipped: conversation history is empty."
        package static let compactionCompletedPrefix = "[SLASH] /compact completed ("
        package static let compactionArrowInfix = " -> "
        package static let compactionTokensSuffix = " tokens)."
        package static let learnSavedPrefix = "[SLASH] /learn saved '"
        package static let learnSavedInfix = "' at "
        package static let newline = AgentToolTokens.paragraphSeparator
    }

    package let slashCatalogService: SlashCommandCatalogService
    package let slashInputParser: SlashCommandInputParser
    package let compactionService: any SessionContextCompacting
    package let learningWriter: HarnessLearningWriter
    package let atMentionCatalogService: AtMentionCatalogService
    package let atMentionResolver: AtMentionContextResolver
    package let harnessScanner: WorkspaceHarnessScanner
    package let systemHarnessProvider: any SystemHarnessProviding
    package let homeDirectoryURL: URL

    package init(
        slashCatalogService: SlashCommandCatalogService = SlashCommandCatalogService(),
        slashInputParser: SlashCommandInputParser = SlashCommandInputParser(),
        compactionService: any SessionContextCompacting,
        learningWriter: HarnessLearningWriter = HarnessLearningWriter(),
        atMentionCatalogService: AtMentionCatalogService = AtMentionCatalogService(),
        atMentionResolver: AtMentionContextResolver = AtMentionContextResolver(),
        harnessScanner: WorkspaceHarnessScanner = WorkspaceHarnessScanner(),
        systemHarnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        self.slashCatalogService = slashCatalogService
        self.slashInputParser = slashInputParser
        self.compactionService = compactionService
        self.learningWriter = learningWriter
        self.atMentionCatalogService = atMentionCatalogService
        self.atMentionResolver = atMentionResolver
        self.harnessScanner = harnessScanner
        self.systemHarnessProvider = systemHarnessProvider
        self.homeDirectoryURL = homeDirectoryURL
    }

    /// Возвращает доступные `/`-команды для активного снимка Харнеса с учётом отключённых плиток.
    package func availableSlashCommands(
        harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String> = []
    ) -> [SlashCommandDescriptor] {
        slashCatalogService.availableCommands(
            harnessCatalog: harnessCatalog,
            disabledHarnessIDs: disabledHarnessIDs
        )
    }

    /// Разбирает пользовательский ввод на предмет явной `/`-команды или активного `Sticky Read-Only` режима.
    package func parseSlashInput(
        prompt: String,
        harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String> = [],
        activeStickyMode: SessionStickySlashMode? = nil
    ) -> ParsedSlashCommandInvocation {
        let catalog = availableSlashCommands(
            harnessCatalog: harnessCatalog,
            disabledHarnessIDs: disabledHarnessIDs
        )
        return slashInputParser.parse(
            prompt: prompt,
            catalog: catalog,
            harnessProvider: systemHarnessProvider,
            activeStickyMode: activeStickyMode
        )
    }

    /// Вычисляет обновлённый `SessionStickySlashMode` после отправки сообщения пользователем.
    package func updatedStickyMode(
        after invocation: ParsedSlashCommandInvocation,
        turnMessageID: UUID,
        currentStickyMode: SessionStickySlashMode?
    ) -> SessionStickySlashMode? {
        guard let explicit = invocation.explicitDescriptor,
              let builtIn = explicit.source.builtInKind else {
            return currentStickyMode
        }
        switch builtIn {
        case .plan:
            return SessionStickySlashMode(
                commandKind: .plan,
                slug: explicit.slug,
                activatedAtTurnMessageID: turnMessageID,
                blocksMutatingTools: true
            )
        case .grillMe:
            return SessionStickySlashMode(
                commandKind: .grillMe,
                slug: explicit.slug,
                activatedAtTurnMessageID: turnMessageID,
                blocksMutatingTools: true
            )
        case .goal:
            return nil
        default:
            return currentStickyMode
        }
    }

    /// Детерминированно пересчитывает активный `Sticky Read-Only` режим по журналу `events-MA.jsonl` (включая ручной и
    /// автоматический выход и откат `Undo`).
    package func recomputeStickyMode(
        from events: [AgentSessionEvent],
        proceedPromptLiterals: Set<String> = []
    ) -> SessionStickySlashMode? {
        var resolvedMode: SessionStickySlashMode?
        for event in events where event.actorTag.isDefaultRoot {
            switch event.payload {
            case let .userPromptSubmitted(promptPreview, _, _, slashCommandSlug, _):
                resolvedMode = nextStickyModeForUserPrompt(
                    current: resolvedMode,
                    turnMessageID: event.id,
                    promptText: promptPreview,
                    slashCommandSlug: slashCommandSlug,
                    proceedPromptLiterals: proceedPromptLiterals
                )
            case let .agentResponseEmitted(_, _, _, _, _, _, _, _, interactiveOutcome, _):
                if interactiveOutcome == .planConfirmed, resolvedMode?.commandKind == .plan {
                    resolvedMode = nil
                }
            case let .stickyModeChanged(mode):
                resolvedMode = mode
            default:
                break
            }
        }
        return resolvedMode
    }

    private func nextStickyModeForUserPrompt(
        current: SessionStickySlashMode?,
        turnMessageID: UUID,
        promptText: String,
        slashCommandSlug: String?,
        proceedPromptLiterals: Set<String>
    ) -> SessionStickySlashMode? {
        if let slug = slashCommandSlug {
            if slug == BuiltInSlashCommandKind.plan.rawValue {
                return SessionStickySlashMode(
                    commandKind: .plan,
                    slug: slug,
                    activatedAtTurnMessageID: turnMessageID,
                    blocksMutatingTools: true
                )
            }
            if slug == BuiltInSlashCommandKind.grillMe.rawValue {
                return SessionStickySlashMode(
                    commandKind: .grillMe,
                    slug: slug,
                    activatedAtTurnMessageID: turnMessageID,
                    blocksMutatingTools: true
                )
            }
            if slug == BuiltInSlashCommandKind.goal.rawValue {
                return nil
            }
        } else if proceedPromptLiterals.contains(promptText) {
            return nil
        }
        return current
    }

    /// Исполняет сервисное сжатие `/compact` через `SessionContextCompacting`, фиксируя `.contextCompacted` в
    /// `AgentKernel`.
    @concurrent
    package func executeCompaction(
        sessionID: UUID,
        actorTag: AgentActorTag = .defaultRoot,
        parsedInvocation: ParsedSlashCommandInvocation,
        candidateModels: [LLMModelDescriptor],
        keychainStore: any LLMKeychainStoring,
        rateLimitMode: AgentAPIRateLimitMode = .unlimited,
        kernel: AgentKernel
    ) async -> RuntimeCompactionOutcome {
        let activeMessages = await loadActiveMessagesForCompaction(
            sessionID: sessionID,
            actorTag: actorTag,
            visibleUserPrompt: parsedInvocation.visibleUserPrompt,
            kernel: kernel
        )

        guard !activeMessages.isEmpty else {
            try? await kernel.emitRuntimeLog(
                sessionID: sessionID,
                level: .info,
                actorTag: actorTag,
                message: Tokens.compactionNothingToCompactLog
            )
            return .nothingToCompact
        }

        guard !candidateModels.isEmpty else {
            let diagnostic = RuntimeDiagnosticCode.llmNoModelConfigured
            try? await kernel.emitRuntimeLog(
                sessionID: sessionID,
                level: .warning,
                actorTag: actorTag,
                message: diagnostic.defaultTechnicalMessage
            )
            return .noModelConfigured(diagnostic: diagnostic)
        }

        let apiKeysByModelID = collectCompactionAPIKeys(for: candidateModels, keychainStore: keychainStore)
        let template = systemHarnessProvider.slashCommandTemplate(for: .compact)
        let request = SessionContextCompactionRequest(
            sessionID: sessionID,
            actorTag: actorTag,
            focusInstruction: parsedInvocation.rawArguments.trimmedNonEmpty,
            conversationMessages: activeMessages,
            compactedTurnCount: activeMessages.count,
            compactionPromptTemplate: template,
            candidateModels: candidateModels,
            apiKeysByModelID: apiKeysByModelID,
            rateLimitMode: rateLimitMode
        )

        return await performCompactionRequest(
            request: request,
            sessionID: sessionID,
            actorTag: actorTag,
            kernel: kernel
        )
    }

    private func performCompactionRequest(
        request: SessionContextCompactionRequest,
        sessionID: UUID,
        actorTag: AgentActorTag,
        kernel: AgentKernel
    ) async -> RuntimeCompactionOutcome {
        do {
            let summary = try await compactionService.compactSessionContext(request: request)
            let event = try await kernel.recordContextCompaction(summary, sessionID: sessionID, actorTag: actorTag)
            let logMessage = "\(Tokens.compactionCompletedPrefix)\(summary.estimatedTokensBefore)\(Tokens.compactionArrowInfix)\(summary.estimatedTokensAfter)\(Tokens.compactionTokensSuffix)"
            try? await kernel.emitRuntimeLog(
                sessionID: sessionID,
                level: .info,
                actorTag: actorTag,
                message: logMessage
            )

            let message = ConversationMessage(
                id: event.id,
                role: .agent,
                text: "",
                isStreaming: false,
                timestamp: event.timestamp,
                compactionSummary: summary
            )
            return .compacted(event: event, summary: summary, checkpointMessage: message)
        } catch {
            let reason = error.localizedDescription
            try? await kernel.emitRuntimeLog(sessionID: sessionID, level: .error, actorTag: actorTag, message: reason)
            return .failed(reason: reason)
        }
    }

    /// Сохраняет утверждённое пользователем предложение `/learn` на диске через `HarnessLearningWriter` и
    /// пересканирует каталог.
    @concurrent
    package func persistLearnProposal(
        _ proposal: HarnessLearnProposal,
        targetScope: HarnessScope,
        workspaceAuthority: WorkspaceAuthority?,
        actorTag: AgentActorTag = .defaultRoot,
        kernel: AgentKernel? = nil
    ) async throws -> RuntimeLearnPersistOutcome {
        let writeResult = try learningWriter.persistProposal(
            proposal,
            targetScope: targetScope,
            workspaceAuthority: workspaceAuthority,
            homeDirectoryURL: homeDirectoryURL
        )
        let updatedCatalog = harnessScanner.scanHarness(
            workspaceAuthority: workspaceAuthority,
            homeDirectoryURL: homeDirectoryURL
        )
        if let kernel, let sessionID = workspaceAuthority?.sessionID {
            let logMsg = "\(Tokens.learnSavedPrefix)\(writeResult.slug)\(Tokens.learnSavedInfix)\(writeResult.writtenFileURL.path)"
            try? await kernel.emitRuntimeLog(sessionID: sessionID, level: .info, actorTag: actorTag, message: logMsg)
        }
        return RuntimeLearnPersistOutcome(
            writeResult: writeResult,
            updatedHarnessCatalog: updatedCatalog
        )
    }

    /// Собирает снимок каталога `@`-меншенов по 7 контурам фабрики.
    package func buildAtMentionCatalog(input: AtMentionCatalogInput) -> AtMentionCatalogSnapshot {
        atMentionCatalogService.buildCatalogSnapshot(input: input)
    }

    /// Резолвит паспорта `@`-меншенов, прогревает `ToolOutputReadCacheStore` по `SHA-256` и объединяет контекст с
    /// артефактами.
    @concurrent
    package func resolveMentionsAndWarmReadCache(
        request: AtMentionResolutionRequest,
        readCacheStore: ToolOutputReadCacheStore,
        attachments: [AgentArtifactItem] = [],
        artifactStore: any SessionArtifactStoring? = nil
    ) async -> RuntimeMentionPreparationResult {
        let outcome = await atMentionResolver.resolve(request)
        if let sessionID = request.sessionID {
            for entry in outcome.preloadedReadCacheEntries {
                readCacheStore.seedPreloadedRead(
                    sessionID: sessionID,
                    actorTag: request.actorTag,
                    toolName: entry.toolName,
                    targetKey: entry.targetKey,
                    content: entry.outputContent,
                    fileModificationGuardSHA256: entry.sha256Hex
                )
            }
        }

        let artifactSupplement = artifactStore?.buildPromptContextSupplement(for: attachments) ?? ""
        let mentionXML = outcome.renderedMentionedContextXML ?? ""
        let combined: String = if !mentionXML.isEmpty, !artifactSupplement.isEmpty {
            "\(Tokens.newline)\(mentionXML)\(artifactSupplement)"
        } else if !mentionXML.isEmpty {
            "\(Tokens.newline)\(mentionXML)"
        } else {
            artifactSupplement
        }

        return RuntimeMentionPreparationResult(
            combinedContextSupplement: combined,
            warmedReadCacheEntryCount: outcome.preloadedReadCacheEntries.count
        )
    }

    private func loadActiveMessagesForCompaction(
        sessionID: UUID,
        actorTag: AgentActorTag,
        visibleUserPrompt: String,
        kernel: AgentKernel
    ) async -> [LLMChatMessage] {
        var activeMessages = await (try? kernel.catalogService.loadActiveLLMConversationMessages(
            sessionID: sessionID,
            actorTag: actorTag,
            artifactStore: kernel.artifactStore
        )) ?? []
        if activeMessages.last?.role == .user,
           activeMessages.last?.content == visibleUserPrompt {
            _ = activeMessages.removeLast()
        }
        return activeMessages
    }

    private func collectCompactionAPIKeys(
        for candidateModels: [LLMModelDescriptor],
        keychainStore: any LLMKeychainStoring
    ) -> [UUID: String] {
        var apiKeysByModelID: [UUID: String] = [:]
        for model in candidateModels {
            if let key = try? keychainStore.loadAPIKey(forModelID: model.id),
               let trimmed = key.trimmedNonEmpty {
                apiKeysByModelID[model.id] = trimmed
            }
        }
        return apiKeysByModelID
    }
}
