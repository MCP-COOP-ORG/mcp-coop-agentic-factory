// ABOUTME: EngineSandbox/Persistence/AgentCatalogStore.swift
// ROLE: Файловое хранилище манифестов агентов в ~/.mcp-coop/config/agents.json с синхронизацией дефолтов через SystemHarnessProviding.
// BOUNDARIES: Запрещены прямая зависимость от таргета SystemHarness (только контракт Domain) и UI-привязки.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

package import Domain
package import Foundation

package extension AgentManifestDescriptor {
    /// Синтезирует дефолтный декларативный манифест агента из провайдера системного харнеса.
    static func defaultManifest(
        for actorTag: AgentActorTag,
        using harnessProvider: any SystemHarnessProviding
    ) -> AgentManifestDescriptor {
        let spec = harnessProvider.roleSpec(for: actorTag)
        return AgentManifestDescriptor(
            id: spec.id,
            actorTag: actorTag,
            name: spec.displayName,
            version: defaultSchemaVersion,
            description: harnessProvider.defaultRoleDescription(for: actorTag),
            systemPrompt: harnessProvider.defaultSystemPrompt(for: actorTag),
            isCustomSystemPrompt: false,
            capabilities: spec.capabilityFlags,
            harnessCommands: spec.makeCommandDescriptors(using: harnessProvider)
        )
    }

    /// Синтезирует минимальный ролевой манифест по умолчанию при отсутствии провайдера системного харнеса.
    static func fallbackDefaultManifest(for actorTag: AgentActorTag) -> AgentManifestDescriptor {
        let spec = SystemHarnessAgentRoleSpec.defaultFallbackSpec(for: actorTag)
        return AgentManifestDescriptor(
            id: spec.id,
            actorTag: actorTag,
            name: spec.displayName,
            version: defaultSchemaVersion,
            description: spec.description,
            systemPrompt: "",
            isCustomSystemPrompt: false,
            capabilities: spec.capabilityFlags,
            harnessCommands: spec.enabledCommandKinds.map {
                AgentHarnessCommandDescriptor(id: $0.rawValue, summary: "", isEnabled: true)
            }
        )
    }
}

package extension AgentCatalogConfiguration {
    /// Декларативная конфигурация главного оркестратора `[MA]` из `SystemHarnessProviding`.
    static func defaultOrchestratorConfiguration(
        using harnessProvider: (any SystemHarnessProviding)? = nil
    ) -> AgentCatalogConfiguration {
        let manifest: AgentManifestDescriptor = if let harnessProvider {
            .defaultManifest(for: .mainAgent, using: harnessProvider)
        } else {
            .fallbackDefaultManifest(for: .mainAgent)
        }
        return AgentCatalogConfiguration(
            schemaVersion: AgentManifestDescriptor.defaultSchemaVersion,
            agents: [manifest]
        )
    }

    /// Декларативная конфигурация полного резидентного отряда агентов из `SystemHarnessProviding`.
    static func defaultSquadConfiguration(
        using harnessProvider: any SystemHarnessProviding
    ) -> AgentCatalogConfiguration {
        AgentCatalogConfiguration(
            schemaVersion: AgentManifestDescriptor.defaultSchemaVersion,
            agents: harnessProvider.declaredSquadAgents.map {
                AgentManifestDescriptor.defaultManifest(for: $0, using: harnessProvider)
            }
        )
    }

    /// Возвращает манифест агента из каталога либо синтезирует дефолтный из `SystemHarnessProviding`.
    func manifest(
        for actorTag: AgentActorTag,
        using harnessProvider: any SystemHarnessProviding
    ) -> AgentManifestDescriptor {
        agents.first(where: { $0.actorTag == actorTag })
            ?? AgentManifestDescriptor.defaultManifest(for: actorTag, using: harnessProvider)
    }

    /// Досеивает недостающих агентов отряда и обновляет некастомизированные манифесты из `SystemHarnessProviding`.
    mutating func synchronizeSystemHarnessDefaults(
        using harnessProvider: any SystemHarnessProviding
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

/// Персистентное файловое хранилище манифестов агентов в `~/.mcp-coop/config/agents.json` с правами `0o700`.
package struct AgentCatalogStore: AgentCatalogStoring, Sendable {
    private let homeDirectoryURL: URL
    private let systemHarnessProvider: (any SystemHarnessProviding)?

    package init(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        systemHarnessProvider: (any SystemHarnessProviding)? = nil
    ) {
        self.homeDirectoryURL = homeDirectoryURL
        self.systemHarnessProvider = systemHarnessProvider
    }

    package var configFileURL: URL {
        SandboxTokens.agentsConfigFileURL(homeDirectoryURL: homeDirectoryURL)
    }

    package var configRootURL: URL {
        SandboxTokens.configRootURL(homeDirectoryURL: homeDirectoryURL)
    }

    package func loadCatalogConfiguration() throws -> AgentCatalogConfiguration {
        var config = try SandboxTokens.loadJSONConfig(
            from: configFileURL,
            defaultValue: AgentCatalogConfiguration.defaultOrchestratorConfiguration(using: systemHarnessProvider),
            persistDefaultIfMissing: systemHarnessProvider != nil
        )
        if let systemHarnessProvider {
            let original = config
            config.synchronizeSystemHarnessDefaults(using: systemHarnessProvider)
            if config != original {
                try? SandboxTokens.saveJSONConfig(config, to: configFileURL)
            }
        }
        return config
    }

    package func saveCatalogConfiguration(_ configuration: AgentCatalogConfiguration) throws {
        try SandboxTokens.saveJSONConfig(configuration, to: configFileURL)
    }
}
