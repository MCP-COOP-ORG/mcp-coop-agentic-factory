// ABOUTME: EngineSandbox/Persistence/ModelCatalogStore.swift
// ROLE: Файловое хранилище конфигурации моделей LLM и цепочек фолбэка в ~/.mcp-coop/config/models.json с правами 0o700.
// BOUNDARIES: Запрещены сетевые запросы к провайдерам, обращение к Keychain и UI-зависимости.
// CONTEXT: .context/entities/modules/mod-core-sandbox.md

package import Domain
package import Foundation

/// Персистентное файловое хранилище паспортов моделей и цепочек фолбэка в `~/.mcp-coop/config/models.json`.
package struct ModelCatalogStore: LLMModelCatalogStoring, Sendable {
    private let homeDirectoryURL: URL

    package init(homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeDirectoryURL = homeDirectoryURL
    }

    package var configFileURL: URL {
        SandboxTokens.modelsConfigFileURL(homeDirectoryURL: homeDirectoryURL)
    }

    package var configRootURL: URL {
        SandboxTokens.configRootURL(homeDirectoryURL: homeDirectoryURL)
    }

    package func loadCatalogConfiguration() throws -> LLMModelCatalogConfiguration {
        try SandboxTokens.loadJSONConfig(
            from: configFileURL,
            defaultValue: LLMModelCatalogConfiguration()
        )
    }

    package func saveCatalogConfiguration(_ configuration: LLMModelCatalogConfiguration) throws {
        try SandboxTokens.saveJSONConfig(configuration, to: configFileURL)
    }
}
