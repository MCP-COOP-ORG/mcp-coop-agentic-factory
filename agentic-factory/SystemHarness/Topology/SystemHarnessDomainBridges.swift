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

// MARK: - Интеграция AgentManifestDescriptor с дефолтами системного харнеса (AC-1, AC-2, AC-6)

nonisolated public extension AgentManifestDescriptor {
    /// Дефолтное описание роли оркестратора `[MA]` из системного харнеса.
    static var defaultOrchestratorDescription: String {
        DefaultSystemHarnessProvider.shared.defaultRoleDescription(for: .mainAgent)
    }

    /// Дефолтное описание первой резидентной роли саб-агента `[SA-1]` из системного харнеса.
    static var defaultSubAgentDescription: String {
        DefaultSystemHarnessProvider.shared.defaultRoleDescription(
            for: .subAgent(index: SystemHarnessTokens.defaultFirstSubAgentIndex)
        )
    }

    /// Дефолтный системный промпт для главного агента-оркестратора `[MA]` из системного харнеса.
    static var defaultOrchestratorSystemPrompt: String {
        DefaultSystemHarnessProvider.shared.defaultSystemPrompt(for: .mainAgent)
    }

    /// Формирует локализованный тултип кнопки `i` на плитке агента, инжектируя заголовок встроенных слэш-команд вне слоя `Domain` (`Clean Architecture`, `AC-4`).
    func formattedInfoTooltip(commandsHeader: String = Self.defaultCommandsTooltipHeader) -> String {
        formattedInfoTooltip(
            commandsHeader: commandsHeader,
            builtInSlashHeader: AppStrings.agentPassportBuiltInSlashHeader
        )
    }

    /// Фабрика дефолтного манифеста агента, заполняющая `name`, `description`, `systemPrompt`, `capabilities` и `harnessCommands` напрямую из `roleSpec(for:)` (`AC-1`, `AC-6`, `100% DRY`).
    static func defaultManifest(
        for actorTag: AgentActorTag,
        using harnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared,
        updatedAt: Date = Date(timeIntervalSince1970: 0)
    ) -> AgentManifestDescriptor {
        let spec = harnessProvider.roleSpec(for: actorTag)
        return AgentManifestDescriptor(
            id: actorTag.id,
            actorTag: actorTag,
            name: spec.displayName,
            version: defaultSchemaVersion,
            description: harnessProvider.defaultRoleDescription(for: actorTag),
            systemPrompt: harnessProvider.defaultSystemPrompt(for: actorTag),
            isCustomSystemPrompt: false,
            capabilities: spec.capabilityFlags,
            boundSkills: [],
            boundRules: [],
            boundMCPServers: [],
            boundHooks: [],
            disabledHarnessIDs: [],
            harnessCommands: spec.makeCommandDescriptors(using: harnessProvider),
            updatedAt: updatedAt
        )
    }
}

// MARK: - Мосты удобства AgentCatalogConfiguration с DefaultSystemHarnessProvider вне Domain (Clean Architecture / DIP)

nonisolated public extension AgentCatalogConfiguration {
    /// Конфигурация по умолчанию для одного `[MA] Orchestrator` через встроенный `DefaultSystemHarnessProvider.shared`.
    static func defaultOrchestratorConfiguration() -> AgentCatalogConfiguration {
        defaultOrchestratorConfiguration(using: DefaultSystemHarnessProvider.shared)
    }

    /// Конфигурация полного резидентного отряда агентов через встроенный `DefaultSystemHarnessProvider.shared` (`AC-1`, `AC-2`).
    static func defaultSquadConfiguration() -> AgentCatalogConfiguration {
        defaultSquadConfiguration(using: DefaultSystemHarnessProvider.shared)
    }

    /// Возвращает манифест агента из каталога с фолбэком на `DefaultSystemHarnessProvider.shared`.
    func manifest(for actorTag: AgentActorTag) -> AgentManifestDescriptor {
        manifest(for: actorTag, using: DefaultSystemHarnessProvider.shared)
    }

    /// Досеивает отряд и синхронизирует дефолты через встроенный `DefaultSystemHarnessProvider.shared`.
    mutating func synchronizeSystemHarnessDefaults() {
        synchronizeSystemHarnessDefaults(using: DefaultSystemHarnessProvider.shared)
    }
}
