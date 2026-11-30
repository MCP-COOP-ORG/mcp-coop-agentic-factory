// ABOUTME: EngineRuntime/Harness/HarnessMCPConfigWriter.swift
// ROLE: Безопасная атомарная запись и удаление серверов в mcp_config.json / .mcp.json с экранированием секретов через плейсхолдеры.
// BOUNDARIES: Nonisolated-структура; запрещено сохранять открытые значения секретов на диск (секреты хранятся только в системном Keychain) и импортировать SwiftUI.
// CONTEXT: Вызывается RuntimeMCPManagementService при добавлении/удалении MCP-коннекторов, гарантируя канонический JSON для WorkspaceHarnessScanner.

package import Domain
package import Foundation
import EngineSandbox

/// Ошибки атомарной записи конфигураций MCP-серверов.
package enum HarnessMCPConfigWriterError: LocalizedError, Sendable, Equatable {
    case missingWorkspaceRoot
    case serializationFailed(String)

    package var errorDescription: String? {
        switch self {
        case .missingWorkspaceRoot:
            "Workspace root URL is required for local (.mcp.json) configuration scope."
        case let .serializationFailed(details):
            "Failed to serialize MCP configuration JSON: \(details)"
        }
    }
}

/// Атомарный писатель конфигурационных файлов `mcp_config.json` и `.mcp.json` без сохранения открытых секретов.
package struct HarnessMCPConfigWriter: Sendable {
    package init() {}

    /// Добавляет или обновляет конфигурацию сервера в `mcp_config.json` или `.mcp.json`, записывая плейсхолдеры
    /// `${KEY}` вместо секретов.
    package func upsertServer(
        _ draft: MCPServerConfigurationDraft,
        workspaceRootURL: URL?,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) throws -> URL {
        let targetURL = try resolveConfigFileURL(
            scope: draft.scope,
            workspaceRootURL: workspaceRootURL,
            homeDirectoryURL: homeDirectoryURL
        )

        var rootJSON = readExistingJSON(at: targetURL)
        var serversDict = (rootJSON[HarnessParserTokens.jsonKeyMCPServers] as? [String: Any]) ?? [:]

        var serverConfig: [String: Any] = [:]
        switch draft.transport {
        case let .stdio(command, args):
            serverConfig[HarnessParserTokens.jsonKeyCommand] = command
            if !args.isEmpty {
                serverConfig[HarnessParserTokens.jsonKeyArgs] = args
            }
        case let .streamableHTTP(url):
            serverConfig[HarnessParserTokens.jsonKeyURL] = url
        }

        if !draft.envKeyNames.isEmpty {
            var envPlaceholders: [String: String] = [:]
            for key in draft.envKeyNames {
                envPlaceholders[key] = "\(HarnessParserTokens.envPlaceholderPrefix)\(key)\(HarnessParserTokens.envPlaceholderSuffix)"
            }
            serverConfig[HarnessParserTokens.jsonKeyEnv] = envPlaceholders
        }

        serversDict[draft.serverKey] = serverConfig
        rootJSON[HarnessParserTokens.jsonKeyMCPServers] = serversDict

        try writeJSONAtomically(rootJSON, to: targetURL, scope: draft.scope)
        return targetURL
    }

    /// Удаляет сервер из словаря `mcpServers` конфигурационного файла.
    package func removeServer(
        serverKey: String,
        scope: HarnessScope,
        workspaceRootURL: URL?,
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) throws {
        let targetURL = try resolveConfigFileURL(
            scope: scope,
            workspaceRootURL: workspaceRootURL,
            homeDirectoryURL: homeDirectoryURL
        )

        guard FileManager.default.fileExists(atPath: targetURL.path) else {
            return
        }

        var rootJSON = readExistingJSON(at: targetURL)
        guard var serversDict = rootJSON[HarnessParserTokens.jsonKeyMCPServers] as? [String: Any] else {
            return
        }

        serversDict.removeValue(forKey: serverKey)
        rootJSON[HarnessParserTokens.jsonKeyMCPServers] = serversDict

        try writeJSONAtomically(rootJSON, to: targetURL, scope: scope)
    }

    // MARK: - Приватные утилиты сериализации

    private func resolveConfigFileURL(
        scope: HarnessScope,
        workspaceRootURL: URL?,
        homeDirectoryURL: URL
    ) throws -> URL {
        switch scope {
        case .global:
            return SandboxTokens.mcpConfigFileURL(homeDirectoryURL: homeDirectoryURL)
        case .local:
            guard let workspaceRootURL else {
                throw HarnessMCPConfigWriterError.missingWorkspaceRoot
            }
            return workspaceRootURL.appendingPathComponent(SandboxTokens.dotMCPConfigFileName, isDirectory: false)
        }
    }

    private func readExistingJSON(at fileURL: URL) -> [String: Any] {
        guard let data = try? Data(contentsOf: fileURL),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return [HarnessParserTokens.jsonKeyMCPServers: [String: Any]()]
        }
        return json
    }

    private func writeJSONAtomically(_ json: [String: Any], to fileURL: URL, scope: HarnessScope) throws {
        let directoryURL = fileURL.deletingLastPathComponent()
        switch scope {
        case .global:
            try SandboxTokens.ensureOwnerOnlyDirectory(at: directoryURL)
        case .local:
            if !FileManager.default.fileExists(atPath: directoryURL.path) {
                try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            }
        }

        let writeOptions: JSONSerialization.WritingOptions = [
            .prettyPrinted,
            .sortedKeys,
            .withoutEscapingSlashes
        ]

        guard JSONSerialization.isValidJSONObject(json),
              let data = try? JSONSerialization.data(withJSONObject: json, options: writeOptions) else {
            throw HarnessMCPConfigWriterError.serializationFailed(fileURL.lastPathComponent)
        }

        try data.write(to: fileURL, options: [.atomic])
    }
}
