// ABOUTME: EngineRuntime/Harness/HarnessMCPConfigParser.swift
// ROLE: Точечный фасад чтения и валидации отдельного конфигурационного файла .mcp.json или mcp_config.json.
// BOUNDARIES: Чистый nonisolated-фасад; запрещены обход директорий проекта, мутация файлов и сетевые обращения.
// CONTEXT: Делегирует разбор JSON в HarnessMCPParser для точечной проверки и загрузки конфигов в RuntimeMCPManagementService и тестах.

package import Domain
package import Foundation

/// Фасад разбора одиночного конфигурационного файла `.mcp.json` или `mcp_config.json`.
package enum HarnessMCPConfigParser: Sendable {
    /// Парсит конфигурационный файл MCP и возвращает список обнаруженных дескрипторов серверов.
    package static func parseConfigFile(
        at fileURL: URL,
        scope: HarnessScope,
        fileManager: FileManager = .default
    ) -> [HarnessEntityDescriptor] {
        var assembler = WorkspaceHarnessCatalogAssembler()
        return HarnessMCPParser.parseMCPFileIfValid(
            at: fileURL,
            scope: scope,
            pluginName: nil,
            displayBaseURL: fileURL.deletingLastPathComponent(),
            displayPrefix: HarnessParserTokens.emptyString,
            assembler: &assembler,
            fileManager: fileManager
        )
    }
}
