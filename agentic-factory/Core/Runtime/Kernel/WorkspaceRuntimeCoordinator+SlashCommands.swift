//
//  WorkspaceRuntimeCoordinator+SlashCommands.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Kernel
//  Расширение координатора рантайма: сервисные действия Slash-команд (/compact, /learn, /grill-me, Proceed) и управление Sticky Read-Only режимом (SDD AC-4..AC-11 / SRP / Clean Architecture)
//

import Foundation

extension WorkspaceRuntimeCoordinator {

    // MARK: - Выполнение сервисного хода сжатия истории /compact (AC-10)

    /// Выполняет прямое действие ядра `/compact`: суммаризирует накопленную историю диалога через модель `[THK]`,
    /// записывает чекпоинт `.contextCompacted` в `events-<agentCode>.jsonl` и инвалидирует серверный кэш веток.
    func executeSlashCompactionTurn(
        actorTag: AgentActorTag,
        parsedInvocation: ParsedSlashCommandInvocation
    ) async {
        guard let sessionID = activeSessionID else {
            return
        }

        var activeMessages = (try? await catalogService.loadActiveLLMConversationMessages(
            sessionID: sessionID,
            actorTag: actorTag,
            artifactStore: kernel.artifactStore
        )) ?? []
        if activeMessages.last?.role == .user,
           activeMessages.last?.content == parsedInvocation.visibleUserPrompt {
            activeMessages.removeLast()
        }

        guard !activeMessages.isEmpty else {
            let infoMsg = AppStrings.runtimeSlashCompactionNothingToCompactLog
            try? await kernel.emitRuntimeLog(level: .info, actorTag: actorTag, message: infoMsg)
            onStreamingStateChanged?(actorTag, false, nil)
            onStreamingFinished?(actorTag, nil)
            return
        }

        let activeChain = modelCatalogConfiguration.resolvedActiveChain(for: actorTag, module: .thinking)
        guard !activeChain.isEmpty else {
            let noModelMsg = AppStrings.runtimeLLMNoModelConfigured
            try? await kernel.emitRuntimeLog(level: .warning, actorTag: actorTag, message: noModelMsg)
            onStreamingStateChanged?(actorTag, false, .warning)
            onStreamingFinished?(actorTag, noModelMsg)
            return
        }

        var apiKeysByModelID: [UUID: String] = [:]
        for model in activeChain {
            if let key = try? keychainStore.loadAPIKey(forModelID: model.id),
               let trimmed = key.trimmedNonEmpty {
                apiKeysByModelID[model.id] = trimmed
            }
        }

        onStreamingStateChanged?(actorTag, true, nil)
        let stepID = UUID()
        let compactStep = ConversationAgentStepItem(
            id: stepID,
            kind: .custom(SlashCommandTokens.processStepCompact),
            title: AppStrings.slashProcessStepActivated(BuiltInSlashCommandKind.compact.displayCommandText),
            status: .running
        )
        onAgentStepStarted?(actorTag, compactStep)

        let template = systemHarnessProvider.slashCommandTemplate(for: .compact)
        let request = SessionContextCompactionRequest(
            sessionID: sessionID,
            actorTag: actorTag,
            focusInstruction: parsedInvocation.rawArguments.trimmedNonEmpty,
            conversationMessages: activeMessages,
            compactedTurnCount: activeMessages.count,
            compactionPromptTemplate: template,
            candidateModels: activeChain,
            apiKeysByModelID: apiKeysByModelID,
            rateLimitMode: profileStore.apiRateLimitMode
        )

        do {
            let summary = try await compactionService.compactSessionContext(request: request)

            var succeededStep = compactStep
            succeededStep.status = .succeeded
            onAgentStepCompleted?(actorTag, succeededStep)

            let event = try await kernel.recordContextCompaction(summary, actorTag: actorTag)

            let logMsg = AppStrings.runtimeSlashCompactionCompletedLog(
                beforeTokens: summary.estimatedTokensBefore,
                afterTokens: summary.estimatedTokensAfter
            )
            try? await kernel.emitRuntimeLog(level: .success, actorTag: actorTag, message: logMsg)

            let compactionMessage = ConversationMessage(
                id: event.id,
                role: .agent,
                text: "",
                isStreaming: false,
                timestamp: event.timestamp,
                compactionSummary: summary
            )
            onStreamingStateChanged?(actorTag, false, nil)
            onStreamingFinished?(actorTag, nil)
            onCompactionCheckpointRecorded?(actorTag, compactionMessage)
        } catch {
            var failedStep = compactStep
            failedStep.status = .failed
            failedStep.detailContent = error.localizedDescription
            onAgentStepCompleted?(actorTag, failedStep)

            let errorDescription = error.localizedDescription
            try? await kernel.emitRuntimeLog(level: .error, actorTag: actorTag, message: errorDescription)
            onStreamingStateChanged?(actorTag, false, .error)
            onStreamingFinished?(actorTag, errorDescription)
        }
    }

    // MARK: - Интерактивные действия пользователя (AC-5, AC-6, AC-7, AC-9)

    /// Снимает липкий режим `Sticky Read-Only` для указанного агента и сохраняет обновлённое состояние (`AC-5`).
    public func dismissStickySlashMode(for actorTag: AgentActorTag = .mainAgent) {
        activeStickyModeByAgent.removeValue(forKey: actorTag.code)
        persistActiveStickyModesSnapshot()
        onActiveStickyModesDidChange?(activeStickyModeByAgent)
    }

    /// Обрабатывает выбор варианта ответа в интерактивной карточке `/grill-me`, сохраняет выбор в `JSONL` и отправляет промпт (`AC-6`).
    public func selectGrillQuestionOption(
        _ option: InteractiveGrillOption,
        forMessageID messageID: UUID,
        actorTag: AgentActorTag = .mainAgent,
        activeHookTileIDs: [String] = []
    ) async {
        if let sessionID = activeSessionID {
            try? await catalogService.updateSelectedGrillOption(
                sessionID: sessionID,
                actorTag: actorTag,
                messageID: messageID,
                selectedOptionID: option.id
            )
        }
        _ = try? await submitPrompt(
            option.title,
            actorTag: actorTag,
            activeHookTileIDs: activeHookTileIDs
        )
    }

    /// Снимает липкий режим `Read-Only` и инициирует выполнение утверждённого плана по кнопке «Реализовать план» (`Proceed`) (`AC-7`).
    public func proceedWithApprovedPlan(
        for actorTag: AgentActorTag = .mainAgent,
        activeHookTileIDs: [String] = []
    ) async {
        dismissStickySlashMode(for: actorTag)
        _ = try? await submitPrompt(
            AppStrings.slashPlanProceedPromptText,
            actorTag: actorTag,
            activeHookTileIDs: activeHookTileIDs
        )
    }

    /// Подтверждает сохранение предложенного навыка или правила `/learn` на хосте вне песочницы агента (`AC-9`).
    public func confirmPendingLearnProposal(
        targetScope: HarnessScope,
        actorTag: AgentActorTag = .mainAgent
    ) async {
        guard let proposal = pendingLearnProposal else { return }
        do {
            let result = try harnessLearningWriter.persistProposal(
                proposal,
                targetScope: targetScope,
                workspaceAuthority: activeAuthority,
                homeDirectoryURL: homeDirectoryURL
            )
            pendingLearnProposal = nil
            onPendingLearnProposalDidChange?(nil)
            refreshActiveSessionHarness()

            let logMsg = AppStrings.runtimeSlashLearnSavedLog(
                slug: result.slug,
                path: result.writtenFileURL.path
            )
            try? await kernel.emitRuntimeLog(level: .success, actorTag: actorTag, message: logMsg)
        } catch {
            let logMsg = AppStrings.runtimeSlashLearnFailedLog(reason: error.localizedDescription)
            try? await kernel.emitRuntimeLog(level: .error, actorTag: actorTag, message: logMsg)
        }
    }

    /// Отклоняет черновик предложения `/learn` без сохранения на диск (`AC-9`).
    public func dismissPendingLearnProposal() {
        pendingLearnProposal = nil
        onPendingLearnProposalDidChange?(nil)
    }

    /// Пересчитывает активный `Sticky Read-Only` режим по оставшейся истории сообщений после отката `Undo` (`AC-11`).
    public func recomputeStickyModeFromHistory(
        _ messages: [ConversationMessage],
        for actorTag: AgentActorTag = .mainAgent
    ) {
        var resolvedMode: SessionStickySlashMode?
        for msg in messages where msg.role == .user {
            if let slug = msg.invokedSlashCommandSlug {
                if slug == BuiltInSlashCommandKind.plan.rawValue {
                    resolvedMode = SessionStickySlashMode(
                        commandKind: .plan,
                        slug: slug,
                        activatedAtTurnMessageID: msg.id,
                        blocksMutatingTools: true
                    )
                } else if slug == BuiltInSlashCommandKind.grillMe.rawValue {
                    resolvedMode = SessionStickySlashMode(
                        commandKind: .grillMe,
                        slug: slug,
                        activatedAtTurnMessageID: msg.id,
                        blocksMutatingTools: true
                    )
                } else if slug == BuiltInSlashCommandKind.goal.rawValue {
                    resolvedMode = nil
                }
            } else if msg.text == AppStrings.slashPlanProceedPromptText {
                resolvedMode = nil
            }
        }

        if let resolvedMode {
            activeStickyModeByAgent[actorTag.code] = resolvedMode
        } else {
            activeStickyModeByAgent.removeValue(forKey: actorTag.code)
        }
        persistActiveStickyModesSnapshot()
        onActiveStickyModesDidChange?(activeStickyModeByAgent)
    }
}
