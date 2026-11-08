//
//  HarnessMCPConfigParser.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Harness/Parsers
//  Парсер файлов конфигураций MCP-серверов для валидации и тестов (SDD AC-4, AC-9, AC-10 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Парсер конфигурационных файлов `.mcp.json` и `mcp_config.json` (`AC-4`, `AC-10`).
nonisolated public enum HarnessMCPConfigParser: Sendable {
    /// Парсит конфигурационный файл MCP и возвращает список обнаруженных дескрипторов `HarnessEntityDescriptor`.
    public static func parseConfigFile(
        at fileURL: URL,
        scope: HarnessScope
    ) -> [HarnessEntityDescriptor] {
        let scanner = WorkspaceHarnessScanner()
        var seen = Set<String>()
        return scanner.parseMCPFileIfValid(
            at: fileURL,
            scope: scope,
            pluginName: nil,
            displayBaseURL: fileURL.deletingLastPathComponent(),
            displayPrefix: "",
            fileManager: .default,
            seenCanonicalPaths: &seen
        )
    }
}
