//
//  ProjectConfigStore.swift
//  MCP Coop: Agentic Factory
//  Core/Persistence/SessionStore
//  Хранилище паспортов подключённых проектов в ~/.mcp-coop/config/projects/<id>.json с правами 0o700 по отраслевому стандарту (AC-1 / Sendable / Zero Magic)
//  Навигация для ИИ (Related Files):
//  - Доменная модель проекта: Domain/Models/Runtime/WorkspaceAuthorityModels.swift
//  - Сервис каталога проектов и сессий: Core/Runtime/Catalog/SessionCatalogService.swift
//

import Foundation

/// Персистентное файловое хранилище паспортов проектов в `~/.mcp-coop/config/projects/<id>.json`.
/// Позволяет приложению и внешним CLI/MCP-инструментам читать и сохранять список рабочих папок и их разрешений.
nonisolated public struct ProjectConfigStore: ProjectConfigStoring, Sendable {
    /// Корневая директория паспортов проектов (`~/.mcp-coop/config/projects`).
    public let projectsRootURL: URL

    public init(projectsRootURL: URL? = nil) {
        self.projectsRootURL = projectsRootURL ?? SandboxTokens.projectsConfigRootURL()
    }

    /// Возвращает URL файла конфигурации `<projectsRootURL>/<projectID>.json`.
    public func configFileURL(for projectID: UUID) -> URL {
        projectsRootURL
            .appendingPathComponent(projectID.uuidString, isDirectory: false)
            .appendingPathExtension(SandboxTokens.jsonFileExtension)
    }

    /// Сохраняет или обновляет паспорт проекта `<id>.json` с правами `0o700` на родительскую папку.
    public func saveProjectConfig(_ config: ProjectResourceConfig) throws {
        try SandboxTokens.ensureOwnerOnlyDirectory(at: projectsRootURL)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(config)
        let fileURL = configFileURL(for: config.id)
        try data.write(to: fileURL, options: .atomic)
    }

    /// Загружает паспорт проекта по его `id` или возвращает `nil`, если файл не существует.
    public func loadProjectConfig(id: UUID) throws -> ProjectResourceConfig? {
        let fileURL = configFileURL(for: id)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return nil
        }
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode(ProjectResourceConfig.self, from: data)
    }

    /// Загружает все сохранённые паспорта проектов из `~/.mcp-coop/config/projects/`, отсортированные по `updatedAt` (новые сверху).
    public func loadAllProjectConfigs() throws -> [ProjectResourceConfig] {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: projectsRootURL.path) else {
            return []
        }
        let urls = try fileManager.contentsOfDirectory(
            at: projectsRootURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        let decoder = JSONDecoder()
        return urls
            .filter { $0.pathExtension == SandboxTokens.jsonFileExtension }
            .compactMap { url -> ProjectResourceConfig? in
                guard let data = try? Data(contentsOf: url) else { return nil }
                return try? decoder.decode(ProjectResourceConfig.self, from: data)
            }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    /// Удаляет паспорт проекта `<id>.json` из `~/.mcp-coop/config/projects/` без затрагивания рабочей папки пользователя на диске (`AC-2`).
    public func deleteProjectConfig(id: UUID) throws {
        let fileURL = configFileURL(for: id)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return
        }
        try FileManager.default.removeItem(at: fileURL)
    }

    /// Ищет зарегистрированный проект по каноническому пути корневой папки (`AC-2`).
    public func findProjectConfig(matchingRootPath canonicalPath: String) throws -> ProjectResourceConfig? {
        let normalizedTargetPath = Self.normalizedDirectoryPath(canonicalPath)
        return try loadAllProjectConfigs().first { config in
            Self.normalizedDirectoryPath(config.rootDirectoryPath) == normalizedTargetPath
        }
    }

    private static func normalizedDirectoryPath(_ path: String) -> String {
        URL(fileURLWithPath: path, isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
            .path
    }
}
