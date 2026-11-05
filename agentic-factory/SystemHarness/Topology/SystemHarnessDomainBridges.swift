//
//  SystemHarnessDomainBridges.swift
//  MCP Coop: Agentic Factory
//  SystemHarness/Topology
//  Мосты обратной совместимости между доменными сущностями и встроенным провайдером системного харнеса (SDD AC-1, AC-2, AC-6, AC-7 / DIP / SRP / Sendable)
//

import Foundation

// MARK: - Интеграция AgentToolKind со схемами системного харнеса (AC-2, AC-7)

nonisolated public extension AgentToolKind {
    /// Декларативная схема инструмента по умолчанию из датасета системного харнеса (`AC-2`, `AC-7`).
    var defaultDefinition: AgentToolDefinition {
        DefaultSystemHarnessProvider.shared.toolDefinition(for: self)
    }
}

// MARK: - Интеграция AgentHarnessCommandKind со сводками системного харнеса (AC-7)

nonisolated public extension AgentHarnessCommandKind {
    /// Краткое техническое описание назначения команды харнеса из системного датасета (`100% DRY` с `AgentToolKind`).
    var defaultSummary: String {
        DefaultSystemHarnessProvider.shared.commandSummary(for: self)
    }
}

// MARK: - Интеграция AgentManifestDescriptor с дефолтами системного харнеса (AC-2, AC-6)

nonisolated public extension AgentManifestDescriptor {
    /// Дефолтное описание роли оркестратора `[MA]` из системного харнеса.
    static var defaultOrchestratorDescription: String {
        DefaultSystemHarnessProvider.shared.defaultRoleDescription(for: .mainAgent)
    }

    /// Дефолтное описание роли саб-агента `[SA]` из системного харнеса.
    static var defaultSubAgentDescription: String {
        DefaultSystemHarnessProvider.shared.defaultRoleDescription(
            for: .subAgent(index: SystemHarnessTokens.defaultFirstSubAgentIndex)
        )
    }

    /// Дефолтный системный промпт для главного агента-оркестратора `[MA]` из системного харнеса.
    static var defaultOrchestratorSystemPrompt: String {
        DefaultSystemHarnessProvider.shared.defaultSystemPrompt(for: .mainAgent)
    }

    /// Фабрика дефолтного минимального манифеста для указанной роли агента на основе провайдера системного харнеса (`AC-6`).
    static func defaultManifest(
        for actorTag: AgentActorTag,
        using harnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        updatedAt: Date = Date(timeIntervalSince1970: 0)
    ) -> AgentManifestDescriptor {
        AgentManifestDescriptor(
            id: actorTag.id,
            actorTag: actorTag,
            name: actorTag.defaultRoleTitle,
            version: defaultSchemaVersion,
            description: harnessProvider.defaultRoleDescription(for: actorTag),
            systemPrompt: harnessProvider.defaultSystemPrompt(for: actorTag),
            isCustomSystemPrompt: false,
            capabilities: AgentCapabilityFlags(),
            boundSkills: [],
            boundRules: [],
            boundMCPServers: [],
            boundHooks: [],
            disabledHarnessIDs: [],
            harnessCommands: [],
            updatedAt: updatedAt
        )
    }
}
