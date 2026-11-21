// ABOUTME: EngineRuntime/Harness/HarnessMCPConfigParser.swift
// ROLE: Точечный фасад чтения и валидации отдельного конфигурационного файла .mcp.json или mcp_config.json.
// BOUNDARIES: Запрещены обход директорий проекта, мутация файлов и сетевые обращения.
// CONTEXT: .context/entities/modules/mod-core-runtime.md

package import Domain
package import Foundation

/// Фасад разбора одиночного конфигурационного файла `.mcp.json` или `mcp_config.json`.
// periphery:ignore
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
