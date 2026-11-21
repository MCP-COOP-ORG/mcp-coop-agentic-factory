// ABOUTME: SystemHarness/Compiler/SystemHarnessDomainBridges.swift
// ROLE: Мосты обратной совместимости между доменными сущностями и дефолтным провайдером системного харнеса.
// BOUNDARIES: Запрещены платформенные UI-фреймворки, вызовы I/O и обращение к AppStrings.
// CONTEXT: .context/entities/modules/mod-system-harness.md

package import Domain
package import Foundation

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
    /// Формирует тултип кнопки `i` на плитке агента без зависимости от UI-локализации.
    // periphery:ignore
    func formattedInfoTooltip(
        commandsHeader: String = Self.defaultCommandsTooltipHeader
    ) -> String {
        formattedInfoTooltip(
            commandsHeader: commandsHeader,
            builtInSlashHeader: SystemHarnessTokens.defaultBuiltInSlashHeader
        )
    }

    /// Фабрика дефолтного манифеста агента с `DefaultSystemHarnessProvider.shared` по умолчанию.
    static func defaultManifest(
        for actorTag: AgentActorTag,
        updatedAt: Date = Date(timeIntervalSince1970: 0)
    ) -> AgentManifestDescriptor {
        defaultManifest(for: actorTag, using: DefaultSystemHarnessProvider.shared, updatedAt: updatedAt)
    }
}

// MARK: - Мосты AgentCatalogConfiguration с DefaultSystemHarnessProvider

package extension AgentCatalogConfiguration {
    /// Конфигурация по умолчанию для одного `[MA] Orchestrator` через встроенный харнесс.
    // periphery:ignore
    static func defaultOrchestratorConfiguration() -> AgentCatalogConfiguration {
        AgentCatalogConfiguration(
            schemaVersion: AgentManifestDescriptor.defaultSchemaVersion,
            agents: [AgentManifestDescriptor.defaultManifest(
                for: .mainAgent,
                using: DefaultSystemHarnessProvider.shared
            )]
        )
    }

    /// Конфигурация полного резидентного отряда агентов через встроенный харнесс.
    static func defaultSquadConfiguration() -> AgentCatalogConfiguration {
        defaultSquadConfiguration(using: DefaultSystemHarnessProvider.shared)
    }

    /// Досеивает недостающих агентов отряда и синхронизирует дефолты через системный харнесс.
    mutating func synchronizeSystemHarnessDefaults() {
        synchronizeSystemHarnessDefaults(using: DefaultSystemHarnessProvider.shared)
    }
}
