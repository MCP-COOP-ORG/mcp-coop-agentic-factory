// ABOUTME: EngineSandbox/Persistence/AgentCatalogStore.swift
// ROLE: Файловое хранилище манифестов агентов в ~/.mcp-coop/config/agents.json с синхронизацией дефолтов через SystemHarnessProviding.
// BOUNDARIES: Запрещены прямая зависимость от таргета SystemHarness (только контракт Domain) и UI-привязки.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

package import Domain
package import Foundation

package extension AgentManifestDescriptor {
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
