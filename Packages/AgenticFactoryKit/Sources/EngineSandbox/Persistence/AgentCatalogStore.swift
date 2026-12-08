// ABOUTME: EngineSandbox/Persistence/AgentCatalogStore.swift
// ROLE: Файловое хранилище манифестов агентов в ~/.mcp-coop/config/agents.json с синхронизацией дефолтов через SystemHarnessProviding.
// BOUNDARIES: Запрещены прямая зависимость от таргета SystemHarness (только контракт Domain) и UI-привязки.
// CONTEXT: Персистентное хранилище каталога ролей и их дефолтных профилей харнесса в модуле EngineSandbox.

package import Domain
package import Foundation

package extension AgentManifestDescriptor {
    /// Синтезирует минимальный ролевой манифест по умолчанию при отсутствии провайдера системного харнеса.
    static func fallbackDefaultManifest(for actorTag: AgentActorTag) -> AgentManifestDescriptor {
        let spec = SystemHarnessAgentRoleSpec.defaultFallbackSpec(forRoleSlug: actorTag.roleSlug)
        return AgentManifestDescriptor(
            id: actorTag.id,
            actorTag: actorTag,
            name: spec.displayName,
            version: defaultSchemaVersion,
            description: spec.summary,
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
    /// Декларативная конфигурация корневого координатора по умолчанию из `SystemHarnessProviding`.
    static func defaultCoordinatorConfiguration(
        using harnessProvider: any SystemHarnessProviding? = nil
    ) -> AgentCatalogConfiguration {
        let manifest: AgentManifestDescriptor = if let harnessProvider {
            .defaultManifest(for: .defaultRoot, using: harnessProvider)
        } else {
            .fallbackDefaultManifest(for: .defaultRoot)
        }
        return AgentCatalogConfiguration(
            schemaVersion: AgentManifestDescriptor.defaultSchemaVersion,
            agents: [manifest]
        )
    }
}

/// Персистентное файловое хранилище манифестов агентов в `~/.mcp-coop/config/agents.json` с правами `0o700`.
package struct AgentCatalogStore: Sendable {
    private let homeDirectoryURL: URL
    private let systemHarnessProvider: any SystemHarnessProviding?

    package init(
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser,
        systemHarnessProvider: any SystemHarnessProviding? = nil
    ) {
        self.homeDirectoryURL = homeDirectoryURL
        self.systemHarnessProvider = systemHarnessProvider
    }

    package var configFileURL: URL {
        SandboxTokens.agentsConfigFileURL(homeDirectoryURL: homeDirectoryURL)
    }

    package func loadCatalogConfiguration() throws -> AgentCatalogConfiguration {
        var config = try SandboxTokens.loadJSONConfig(
            from: configFileURL,
            defaultValue: AgentCatalogConfiguration.defaultCoordinatorConfiguration(using: systemHarnessProvider),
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

    /// Читает карту сохранённых ролевых профилей отключённых сущностей харнеса из `agents.json`.
    package func roleDefaultDisabledHarnessIDsByAgent() throws -> [AgentActorTag: Set<String>] {
        let config = try loadCatalogConfiguration()
        var result: [AgentActorTag: Set<String>] = [:]
        for manifest in config.agents {
            if manifest.actorTag.isDefaultRoot || manifest.hasCustomHarnessDefaults {
                result[manifest.actorTag] = Set(manifest.disabledHarnessIDs)
            }
        }
        return result
    }

    /// Сохраняет дефолтный набор отключённых сущностей харнеса для указанного агента в `agents.json`.
    package func saveRoleDefaultDisabledHarnessIDs(
        _ disabledIDs: Set<String>,
        for actorTag: AgentActorTag
    ) throws {
        var config = try loadCatalogConfiguration()
        var manifest = config.manifest(for: actorTag) ?? {
            if let systemHarnessProvider {
                return .defaultManifest(for: actorTag, using: systemHarnessProvider)
            }
            return .fallbackDefaultManifest(for: actorTag)
        }()
        manifest.disabledHarnessIDs = disabledIDs.sorted()
        manifest.hasCustomHarnessDefaults = true
        manifest.updatedAt = Date()
        config.upsertAgent(manifest)
        try saveCatalogConfiguration(config)
    }
}
