//
//  SlashCommandRuntimeContracts.swift
//  MCP Coop: Agentic Factory
//  Domain/Contracts
//  Чистые доменные контракты подсистемы Slash-команд: провайдер объединённого каталога (`[SYS]` + активные `[SKILL]`), хост-сервис безопасной записи `/learn` вне песочницы агента и сервис семантического сжатия истории `/compact` (SDD AC-1, AC-2, AC-9, AC-10 / Clean Architecture / DIP / Sendable)
//

import Foundation

// MARK: - Контракт объединённого каталога Slash-команд (AC-1, AC-2)

/// Собирает единый упорядоченный каталог доступных в `PromptComposer` команд `/`:
/// 5 встроенных команд `SystemHarness` (`[SYS]`) + активные пользовательские навыки `SKILL.md` (`[SKILL]`, где `isUserInvocable == true`).
nonisolated public protocol SlashCommandCatalogProviding: Sendable {
    func availableCommands(
        harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String>
    ) -> [SlashCommandDescriptor]
}

// MARK: - Контракт контролируемой хост-записи результата /learn (Zero-Trust — AC-9)

/// Результат атомарного сохранения подтверждённого пользователем навыка (`SKILL.md`) или правила (`Rule .md`).
nonisolated public struct HarnessLearnWriteResult: Sendable, Equatable {
    public let writtenFileURL: URL
    public let scope: HarnessScope
    public let kind: HarnessLearnArtifactKind
    public let slug: String

    public init(
        writtenFileURL: URL,
        scope: HarnessScope,
        kind: HarnessLearnArtifactKind,
        slug: String
    ) {
        self.writtenFileURL = writtenFileURL
        self.scope = scope
        self.kind = kind
        self.slug = slug
    }
}

/// Абстракция безопасной записи подтверждённого черновика `/learn` на стороне хост-приложения,
/// сохраняющая запрет прямой мутации `.agents/` и `~/.mcp-coop/config/` для инструментов агента (`AC-9`).
nonisolated public protocol HarnessLearningWriting: Sendable {
    func persistProposal(
        _ proposal: HarnessLearnProposal,
        targetScope: HarnessScope,
        workspaceAuthority: WorkspaceAuthority?,
        homeDirectoryURL: URL
    ) throws -> HarnessLearnWriteResult
}

// MARK: - Контракт семантического сжатия контекста сессии /compact (AC-10)

/// Входные параметры выполнения команды `/compact` для суммаризации накопленной истории сессии через активную модель `[THK]`.
nonisolated public struct SessionContextCompactionRequest: Sendable, Equatable {
    public let sessionID: UUID
    public let actorTag: AgentActorTag
    public let focusInstruction: String?
    public let conversationMessages: [LLMChatMessage]
    public let compactedTurnCount: Int
    public let compactionPromptTemplate: String
    public let candidateModels: [LLMModelDescriptor]
    public let apiKeysByModelID: [UUID: String]
    public let rateLimitMode: AgentAPIRateLimitMode

    public init(
        sessionID: UUID,
        actorTag: AgentActorTag,
        focusInstruction: String?,
        conversationMessages: [LLMChatMessage],
        compactedTurnCount: Int,
        compactionPromptTemplate: String,
        candidateModels: [LLMModelDescriptor],
        apiKeysByModelID: [UUID: String],
        rateLimitMode: AgentAPIRateLimitMode = .unlimited
    ) {
        self.sessionID = sessionID
        self.actorTag = actorTag
        self.focusInstruction = focusInstruction?.trimmedNonEmpty
        self.conversationMessages = conversationMessages
        self.compactedTurnCount = max(0, compactedTurnCount)
        self.compactionPromptTemplate = compactionPromptTemplate
        self.candidateModels = candidateModels
        self.apiKeysByModelID = apiKeysByModelID
        self.rateLimitMode = rateLimitMode
    }
}

/// Контракт сервиса семантического сжатия истории диалога (`/compact` — `AC-10`).
nonisolated public protocol SessionContextCompacting: Sendable {
    func compactSessionContext(
        request: SessionContextCompactionRequest
    ) async throws -> ContextCompactionSummaryMetadata
}
