//
//  HarnessMCPConfigWriter.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Harness/Parsers
//  Безопасная атомарная запись и удаление MCP-конфигураций в mcp_config.json / .mcp.json с экранированием секретов через плейсхолдеры (SDD AC-10 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Ошибки записи конфигураций MCP-серверов.
public enum HarnessMCPConfigWriterError: LocalizedError, Sendable {
    case missingWorkspaceRoot
    case serializationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .missingWorkspaceRoot:
            return "Workspace root URL is required for local (.mcp.json) configuration scope."
        case let .serializationFailed(details):
            return "Failed to serialize MCP configuration JSON: \(details)"
        }
    }
}

/// Атомарный писатель файлов конфигурации MCP-серверов без сохранения открытых секретов (`AC-10`).
nonisolated public struct HarnessMCPConfigWriter: MCPConnectorConfigWriting, Sendable {
    private enum Tokens {
        static let mcpServersKey = "mcpServers"
        static let commandKey = "command"
        static let argsKey = "args"
        static let urlKey = "url"
        static let envKey = "env"
        static let envPlaceholderPrefix = "${"
        static let envPlaceholderSuffix = "}"
    }

    public init() {}

    /// Добавляет или обновляет конфигурацию сервера в `mcp_config.json` или `.mcp.json`.
    public func upsertServer(
        _ draft: MCPServerConfigurationDraft,
        workspaceRootURL: URL?,
        homeDirectoryURL: URL
    ) throws -> URL {
        let targetURL = try resolveConfigFileURL(
            scope: draft.scope,
            workspaceRootURL: workspaceRootURL,
            homeDirectoryURL: homeDirectoryURL
        )

        var rootJSON = readExistingJSON(at: targetURL)
        var serversDict = (rootJSON[Tokens.mcpServersKey] as? [String: Any]) ?? [:]

        var serverConfig: [String: Any] = [:]
        switch draft.transport {
        case let .stdio(command, args):
            serverConfig[Tokens.commandKey] = command
            if !args.isEmpty {
                serverConfig[Tokens.argsKey] = args
            }
        case let .streamableHTTP(url):
            serverConfig[Tokens.urlKey] = url
        }

        if !draft.envKeyNames.isEmpty {
            var envPlaceholders: [String: String] = [:]
            for key in draft.envKeyNames {
                envPlaceholders[key] = "\(Tokens.envPlaceholderPrefix)\(key)\(Tokens.envPlaceholderSuffix)"
            }
            serverConfig[Tokens.envKey] = envPlaceholders
        }

        serversDict[draft.serverKey] = serverConfig
        rootJSON[Tokens.mcpServersKey] = serversDict

        try writeJSONAtomically(rootJSON, to: targetURL)
        return targetURL
    }

    /// Удаляет сервер из конфигурационного файла `mcpServers`.
    public func removeServer(
        serverKey: String,
        scope: HarnessScope,
        workspaceRootURL: URL?,
        homeDirectoryURL: URL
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
        guard var serversDict = rootJSON[Tokens.mcpServersKey] as? [String: Any] else {
            return
        }

        serversDict.removeValue(forKey: serverKey)
        rootJSON[Tokens.mcpServersKey] = serversDict

        try writeJSONAtomically(rootJSON, to: targetURL)
    }

    /// Удобный метод удаления сервера по ID для локальной или глобальной рабочей области (`AC-10`).
    public func removeServer(
        id: String,
        scope: HarnessScope,
        projectRootURL: URL
    ) throws {
        try removeServer(
            serverKey: id,
            scope: scope,
            workspaceRootURL: projectRootURL,
            homeDirectoryURL: projectRootURL
        )
    }

    // MARK: - Приватные вспомогательные методы

    private func resolveConfigFileURL(
        scope: HarnessScope,
        workspaceRootURL: URL?,
        homeDirectoryURL: URL
    ) throws -> URL {
        switch scope {
        case .global:
            return homeDirectoryURL
                .appendingPathComponent(SandboxTokens.userProfileRootFolderName, isDirectory: true)
                .appendingPathComponent(SandboxTokens.configFolderName, isDirectory: true)
                .appendingPathComponent(SandboxTokens.mcpConfigFileName, isDirectory: false)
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
            return [Tokens.mcpServersKey: [String: Any]()]
        }
        return json
    }

    private func writeJSONAtomically(_ json: [String: Any], to fileURL: URL) throws {
        let directoryURL = fileURL.deletingLastPathComponent()
        if !FileManager.default.fileExists(atPath: directoryURL.path) {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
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

// MARK: - Удобные инициализаторы MCPServerConfigurationDraft для тестов и маппинга секретов

extension MCPServerConfigurationDraft {
    public init(
        id: String,
        scope: HarnessScope,
        transport: HarnessMCPTransportKind,
        secretEnvMappings: [String: String] = [:]
    ) {
        self.init(
            serverKey: id,
            scope: scope,
            transport: transport,
            envKeyNames: Array(secretEnvMappings.keys).sorted()
        )
    }
}
