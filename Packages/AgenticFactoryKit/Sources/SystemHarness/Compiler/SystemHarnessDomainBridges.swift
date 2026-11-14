// ABOUTME: SystemHarness/Compiler/SystemHarnessDomainBridges.swift
// ROLE: Мосты обратной совместимости между доменными сущностями и дефолтным провайдером системного харнеса.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, вызовы I/O и обращение к AppStrings.
// CONTEXT: .context/entities/modules/mod-system-harness.md

package import Foundation
package import Domain

// MARK: - Интеграция AgentToolKind со схемами системного харнеса

package extension AgentToolKind {
    /// Декларативная схема инструмента по умолчанию из датасета системного харнеса.
    var defaultDefinition: AgentToolDefinition {
        DefaultSystemHarnessProvider.shared.toolDefinition(for: self)
    }
}

package extension AgentToolExecuting {
    /// Дефолтная схема инструмента по умолчанию из системного харнеса.
    var definition: AgentToolDefinition {
        kind.defaultDefinition
    }
}

// MARK: - Интеграция AgentHarnessCommandKind со сводками системного харнеса

package extension AgentHarnessCommandKind {
    /// Краткое техническое описание назначения команды харнеса из системного датасета.
    var defaultSummary: String {
        DefaultSystemHarnessProvider.shared.commandSummary(for: self)
    }
}

// MARK: - Интеграция AgentManifestDescriptor с дефолтами системного харнеса

package extension AgentManifestDescriptor {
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

    /// Формирует тултип кнопки `i` на плитке агента без зависимости от UI-локализации.
    func formattedInfoTooltip(
        commandsHeader: String = Self.defaultCommandsTooltipHeader
    ) -> String {
        formattedInfoTooltip(
            commandsHeader: commandsHeader,
            builtInSlashHeader: SystemHarnessTokens.defaultBuiltInSlashHeader
        )
    }

    /// Фабрика дефолтного манифеста агента из `roleSpec(for:)`.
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

// MARK: - Мосты AgentCatalogConfiguration с DefaultSystemHarnessProvider

package extension AgentCatalogConfiguration {
    /// Конфигурация по умолчанию для одного `[MA] Orchestrator` через встроенный харнесс.
    static func defaultOrchestratorConfiguration(
        using harnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) -> AgentCatalogConfiguration {
        AgentCatalogConfiguration(
            schemaVersion: AgentManifestDescriptor.defaultSchemaVersion,
            agents: [AgentManifestDescriptor.defaultManifest(for: .mainAgent, using: harnessProvider)]
        )
    }

    /// Конфигурация полного резидентного отряда агентов через встроенный харнесс.
    static func defaultSquadConfiguration(
        using harnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) -> AgentCatalogConfiguration {
        AgentCatalogConfiguration(
            schemaVersion: AgentManifestDescriptor.defaultSchemaVersion,
            agents: harnessProvider.declaredSquadAgents.map {
                AgentManifestDescriptor.defaultManifest(for: $0, using: harnessProvider)
            }
        )
    }

    /// Возвращает манифест агента из каталога с фолбэком на провайдер системного харнеса.
    func manifest(
        for actorTag: AgentActorTag,
        using harnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) -> AgentManifestDescriptor {
        agents.first(where: { $0.actorTag == actorTag })
            ?? AgentManifestDescriptor.defaultManifest(for: actorTag, using: harnessProvider)
    }

    /// Досеивает недостающих агентов отряда и синхронизирует дефолты через системный харнесс.
    mutating func synchronizeSystemHarnessDefaults(
        using harnessProvider: any SystemHarnessProviding = DefaultSystemHarnessProvider.shared
    ) {
        for spec in harnessProvider.declaredSquadSpecs where !agents.contains(where: { $0.actorTag == spec.actorTag }) {
            agents.append(AgentManifestDescriptor.defaultManifest(for: spec.actorTag, using: harnessProvider))
        }

        for index in agents.indices where !agents[index].isCustomSystemPrompt {
            let tag = agents[index].actorTag
            let spec = harnessProvider.roleSpec(for: tag)
            agents[index].applySystemHarnessDefaults(
                name: spec.displayName,
                description: harnessProvider.defaultRoleDescription(for: tag),
                systemPrompt: harnessProvider.defaultSystemPrompt(for: tag),
                capabilities: spec.capabilityFlags,
                harnessCommands: spec.makeCommandDescriptors(using: harnessProvider)
            )
        }
    }
}
