//
//  AgentCatalogStore.swift
//  MCP Coop: Agentic Factory
//  Core/Persistence/AgentStore
//  Хранилище конфигурации каталога манифестов агентов в ~/.mcp-coop/config/agents.json (AC-2, AC-3 / Sendable / Zero Magic)
//  Навигация для ИИ (Related Files):
//  - Доменная конфигурация каталога агентов: Domain/Models/Runtime/AgentManifestDomainModels.swift
//  - Контракт хранилища каталога: Domain/Contracts/RuntimeContracts.swift
//  - Системные токены путей: Core/Sandbox/Boundary/SandboxTokens.swift
//

import Foundation

/// Персистентное файловое хранилище паспортов агентов и их манифестов в `~/.mcp-coop/config/agents.json` (`AC-2`, `AC-3`).
/// Обеспечивает сохранение настроек с правами `0o700` на родительскую директорию и автоматическую инициализацию дефолтного оркестратора `[MA]`.
nonisolated public struct AgentCatalogStore: AgentCatalogStoring, Sendable {
    /// Корневая домашняя директория пользователя.
    private let homeDirectoryURL: URL

    public init(homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeDirectoryURL = homeDirectoryURL
    }

    /// Путь к файлу конфигурации `~/.mcp-coop/config/agents.json`.
    public var configFileURL: URL {
        SandboxTokens.agentsConfigFileURL(homeDirectoryURL: homeDirectoryURL)
    }

    /// Директория конфигурации `~/.mcp-coop/config/`.
    public var configRootURL: URL {
        SandboxTokens.configRootURL(homeDirectoryURL: homeDirectoryURL)
    }

    /// Загружает текущую конфигурацию каталога агентов из `agents.json`.
    /// Если файл не существует, инициализирует дефолтный манифест для `[MA] Orchestrator`, сохраняет его на диск и возвращает.
    public func loadCatalogConfiguration() throws -> AgentCatalogConfiguration {
        let fileURL = configFileURL
        if !FileManager.default.fileExists(atPath: fileURL.path) {
            let defaultConfig = AgentCatalogConfiguration.defaultOrchestratorConfiguration()
            try? saveCatalogConfiguration(defaultConfig)
            return defaultConfig
        }

        return try SandboxTokens.loadJSONConfig(
            from: fileURL,
            defaultValue: AgentCatalogConfiguration.defaultOrchestratorConfiguration()
        )
    }

    /// Сохраняет обновлённую конфигурацию каталога агентов в `agents.json` с гарантией прав `0o700` на директорию.
    public func saveCatalogConfiguration(_ configuration: AgentCatalogConfiguration) throws {
        try SandboxTokens.saveJSONConfig(
            configuration,
            to: configFileURL,
            inDirectory: configRootURL
        )
    }
}
