//
//  WorkspaceViewModel+SlashCommands.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/ViewModels
//  Расширение WorkspaceViewModel для оркестрации подсистемы Slash-команд (/), липкого режима Sticky Read-Only, интерактивного интервью /grill-me, кнопки Proceed для /plan, чекпоинтов сжатия /compact и подтверждения /learn (SDD AC-1..AC-11 / SRP / DRY / Zero Magic)
//

import Foundation

// MARK: - Расширение WorkspaceViewModel для поддержки Slash-команд (AC-1 .. AC-11)

extension WorkspaceViewModel {
    /// Показывает, разрешено ли сохранение предложенного навыка или правила локально в `.agents/`
    /// (в Scratch-режиме локальное сохранение запрещено, разрешён только Global скоуп `~/.mcp-coop/` — `AC-9`).
    public var canSaveLearnProposalLocally: Bool {
        activeWorkspaceAuthority.map { !$0.mode.isScratch } ?? false
    }

    /// Синхронно пересчитывает список доступных Slash-команд для всех зарегистрированных сессий агентов
    /// на основе текущего каталога харнеса и индивидуально отключённых для каждого агента сущностей (`AC-1, AC-2`).
    public func refreshAvailableSlashCommandsForAllAgents() {
        for agent in availableAgents {
            let disabledIDs = disabledHarnessIDs(for: agent)
            let commands = slashCommandCatalogProvider.availableCommands(
                harnessCatalog: harnessCatalog,
                disabledHarnessIDs: disabledIDs
            )
            sessionsByAgent[agent]?.promptComposerViewModel.availableSlashCommands = commands
        }
    }

    /// Применяет предрассчитанный словарь Slash-команд по агентам (например, при получении из рантайм-координатора).
    public func applyAvailableSlashCommands(_ commandsByAgent: [AgentActorTag: [SlashCommandDescriptor]]) {
        for (agent, commands) in commandsByAgent {
            sessionsByAgent[agent]?.promptComposerViewModel.availableSlashCommands = commands
        }
    }

    /// Восстанавливает активные липкие режимы `Sticky Read-Only` для сессий агентов из слепка или рантайма (`AC-5`).
    public func applyActiveStickyModes(_ modesByAgentCode: [String: SessionStickySlashMode]) {
        activeStickyModeByAgent = modesByAgentCode
        for agent in availableAgents {
            sessionsByAgent[agent]?.promptComposerViewModel.activeStickySlashMode = modesByAgentCode[agent.code]
        }
    }

    /// Устанавливает или сбрасывает активный неблокирующий черновик `/learn` для отображения баннера подтверждения хоста (`AC-9`).
    public func applyPendingLearnProposal(_ proposal: HarnessLearnProposal?) {
        pendingLearnProposal = proposal
    }

    /// Применяет структурированные метаданные Slash-команд (`/grill-me`, `/plan`) к завершённому ходу агента (`AC-6, AC-7`).
    public func applyCompletedTurnSlashMetadata(
        for actorTag: AgentActorTag,
        eventID: UUID,
        cleanedText: String,
        grillQuestion: InteractiveGrillQuestionPayload?,
        hasActionablePlan: Bool
    ) {
        sessionsByAgent[actorTag]?.outputViewModel.applyCompletedTurnMetadata(
            eventID: eventID,
            cleanedText: cleanedText,
            grillQuestion: grillQuestion,
            hasActionablePlan: hasActionablePlan
        )
    }

    /// Добавляет сообщение семантического чекпоинта сжатия контекста (`/compact`) в ленту вывода агента (`AC-10`).
    public func appendCompactionCheckpoint(_ message: ConversationMessage, for actorTag: AgentActorTag) {
        sessionsByAgent[actorTag]?.outputViewModel.appendCompactionCheckpoint(message)
    }

    /// Подтверждает сохранение предложенного выученного навыка или правила `/learn` в выбранный скоуп (`AC-9`).
    public func confirmLearnProposal(scope: HarnessScope) {
        let agent = selectedAgent
        pendingLearnProposal = nil
        onConfirmLearnProposal?(scope, agent)
    }

    /// Отклоняет предложение `/learn` без сохранения на диск хоста (`AC-9`).
    public func dismissLearnProposal() {
        pendingLearnProposal = nil
        onDismissLearnProposal?()
    }
}
