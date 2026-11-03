//
//  ModelCatalogStore.swift
//  MCP Coop: Agentic Factory
//  Core/Persistence/ModelStore
//  Хранилище конфигурации каталога моделей LLM и цепочек фолбэка когнитивных модулей в ~/.mcp-coop/config/models.json (AC-2 / Sendable / Zero Magic)
//  Навигация для ИИ (Related Files):
//  - Доменная конфигурация каталога: Domain/Models/Runtime/LLMModelDomainModels.swift
//  - Контракт хранилища каталога: Domain/Contracts/RuntimeContracts.swift
//  - Системные токены путей: Core/Sandbox/Boundary/SandboxTokens.swift
//

import Foundation

/// Персистентное файловое хранилище паспортов моделей и цепочек фолбэка в `~/.mcp-coop/config/models.json` (`AC-2`).
/// Обеспечивает сохранение настроек с правами `0o700` на родительскую директорию и детерминированное чтение конфигурации.
nonisolated public struct ModelCatalogStore: LLMModelCatalogStoring, Sendable {
    /// Корневая домашняя директория пользователя.
    private let homeDirectoryURL: URL

    public init(homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeDirectoryURL = homeDirectoryURL
    }

    /// Путь к файлу конфигурации `~/.mcp-coop/config/models.json`.
    public var configFileURL: URL {
        SandboxTokens.modelsConfigFileURL(homeDirectoryURL: homeDirectoryURL)
    }

    /// Директория конфигурации `~/.mcp-coop/config/`.
    public var configRootURL: URL {
        SandboxTokens.configRootURL(homeDirectoryURL: homeDirectoryURL)
    }

    /// Загружает текущую конфигурацию каталога моделей из `models.json`.
    /// Если файл не существует, возвращает пустую конфигурацию `LLMModelCatalogConfiguration()`.
    public func loadCatalogConfiguration() throws -> LLMModelCatalogConfiguration {
        let fileURL = configFileURL
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return LLMModelCatalogConfiguration()
        }

        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(LLMModelCatalogConfiguration.self, from: data)
    }

    /// Сохраняет обновлённую конфигурацию каталога моделей в `models.json` с гарантией прав `0o700` на директорию.
    public func saveCatalogConfiguration(_ configuration: LLMModelCatalogConfiguration) throws {
        try SandboxTokens.ensureOwnerOnlyDirectory(at: configRootURL)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(configuration)
        let fileURL = configFileURL
        try data.write(to: fileURL, options: .atomic)
    }
}
