// ABOUTME: Domain/Contracts/SlashCommandRuntimeContracts.swift
// ROLE: Чистые контракты каталога Slash-команд, записи результатов `/learn` и сжатия истории `/compact`.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, прямое чтение с диска и обращение к AppStrings.
// CONTEXT: .context/entities/modules/mod-domain.md

package import Foundation

// MARK: - Контракт объединённого каталога Slash-команд

/// Каталог доступных в инпуте команд `/`: встроенные команды харнеса плюс активные пользовательские навыки.
package protocol SlashCommandCatalogProviding: Sendable {
    func availableCommands(
        harnessCatalog: HarnessCatalogSnapshot,
        disabledHarnessIDs: Set<String>
    ) -> [SlashCommandDescriptor]
}

// MARK: - Контракт безопасной хост-записи результата /learn

/// Результат атомарного сохранения подтверждённого пользователем навыка или правила.
package struct HarnessLearnWriteResult: Sendable, Equatable {
    package let writtenFileURL: URL
    // periphery:ignore
    package let scope: HarnessScope
    // periphery:ignore
    package let kind: HarnessLearnArtifactKind
    package let slug: String

    package init(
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

/// Абстракция безопасной записи подтверждённого черновика `/learn` на стороне хост-приложения.
package protocol HarnessLearningWriting: Sendable {
    func persistProposal(
        _ proposal: HarnessLearnProposal,
        targetScope: HarnessScope,
        workspaceAuthority: WorkspaceAuthority?,
        homeDirectoryURL: URL
    ) throws -> HarnessLearnWriteResult
}

// MARK: - Контракт семантического сжатия контекста сессии /compact

/// Входные параметры выполнения команды `/compact` для суммаризации накопленной истории сессии.
package struct SessionContextCompactionRequest: Sendable, Equatable {
    // periphery:ignore
    package let sessionID: UUID
    // periphery:ignore
    package let actorTag: AgentActorTag
    package let focusInstruction: String?
    package let conversationMessages: [LLMChatMessage]
    package let compactedTurnCount: Int
    package let compactionPromptTemplate: String
    package let candidateModels: [LLMModelDescriptor]
    package let apiKeysByModelID: [UUID: String]
    package let rateLimitMode: AgentAPIRateLimitMode

    package init(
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

/// Контракт сервиса семантического сжатия истории диалога (`/compact`).
package protocol SessionContextCompacting: Sendable {
    func compactSessionContext(
        request: SessionContextCompactionRequest
    ) async throws -> ContextCompactionSummaryMetadata
}
