// ABOUTME: EngineRuntime/Harness/HarnessMCPParser.swift
// ROLE: Парсер конфигураций MCP-серверов (mcp_config.json, .mcp.json) с определением транспорта Stdio/Streamable HTTP и ключей окружения.
// BOUNDARIES: Внутренний nonisolated-парсер; запрещены запуск процессов MCP, сетевые рукопожатия и чтение секретов из Keychain.
// CONTEXT: Используется WorkspaceHarnessScanner и HarnessMCPConfigParser для формирования дескрипторов серверов перед синхронизацией с MCPSessionPool.

import Domain
import Foundation

/// Парсер файлов `mcp_config.json` и `.mcp.json`, извлекающий декларации серверов из `mcpServers` или `servers`.
enum HarnessMCPParser: Sendable {
    /// Парсит JSON-конфигурацию MCP-серверов и возвращает список дескрипторов `HarnessEntityDescriptor`.
    static func parseMCPFileIfValid(
        at fileURL: URL,
        scope: HarnessScope,
        pluginName: String?,
        displayBaseURL: URL,
        displayPrefix: String,
        assembler: inout WorkspaceHarnessCatalogAssembler,
        fileManager: FileManager = .default
    ) -> [HarnessEntityDescriptor] {
        guard let canonicalPath = assembler.claimUniqueReadableFile(
                  at: fileURL,
                  kind: .mcpServer,
                  fileManager: fileManager
              ),
              let data = try? Data(contentsOf: fileURL),
              let rootJSON = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return []
        }

        let serversDict = (rootJSON[HarnessParserTokens.jsonKeyMCPServers] as? [String: Any])
            ?? (rootJSON[HarnessParserTokens.jsonKeyServers] as? [String: Any])
        guard let serversDict else {
            return []
        }

        let sourceDisplayPath = WorkspaceHarnessCatalogAssembler.formatSourceDisplayPath(
            for: fileURL,
            baseURL: displayBaseURL,
            prefix: displayPrefix
        )
        let context = ServerEntryContext(
            scope: scope,
            pluginName: pluginName,
            sourceDisplayPath: sourceDisplayPath,
            canonicalPath: canonicalPath
        )
        return serversDict.keys.sorted().compactMap { serverKey in
            guard let serverConfig = serversDict[serverKey] as? [String: Any],
                  !WorkspaceHarnessCatalogAssembler.isJSONEntryDisabled(serverConfig) else {
                return nil
            }
            return parseServerEntry(
                serverKey: serverKey,
                serverConfig: serverConfig,
                context: context
            )
        }
    }

    private struct ServerEntryContext {
        let scope: HarnessScope
        let pluginName: String?
        let sourceDisplayPath: String
        let canonicalPath: String
    }

    private static func parseServerEntry(
        serverKey: String,
        serverConfig: [String: Any],
        context: ServerEntryContext
    ) -> HarnessEntityDescriptor? {
        let scope = context.scope
        let pluginName = context.pluginName
        let sourceDisplayPath = context.sourceDisplayPath
        let canonicalPath = context.canonicalPath
        let urlString = ((serverConfig[HarnessParserTokens.jsonKeyURL] as? String)
            ?? (serverConfig[HarnessParserTokens.jsonKeyServerURL] as? String))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let commandString = (serverConfig[HarnessParserTokens.jsonKeyCommand] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let transport: HarnessMCPTransportKind
        if let urlString, !urlString.isEmpty {
            transport = .streamableHTTP(url: urlString)
        } else if let commandString, !commandString.isEmpty {
            let rawArgs = (serverConfig[HarnessParserTokens.jsonKeyArgs] as? [Any]) ?? []
            let args = rawArgs
                .compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            transport = .stdio(command: commandString, args: args)
        } else {
            return nil
        }

        let envDict = serverConfig[HarnessParserTokens.jsonKeyEnv] as? [String: Any]
        let envKeys = envDict?.keys.sorted() ?? []
        let uniqueKey = "\(sourceDisplayPath)\(HarnessTokens.idComponentSeparator)\(serverKey)"
        let id = HarnessEntityDescriptor.makeDeterministicID(scope: scope, kind: .mcpServer, uniqueKey: uniqueKey)

        return HarnessEntityDescriptor(
            id: id,
            kind: .mcpServer,
            scope: scope,
            pluginName: pluginName,
            title: serverKey,
            sourceDisplayPath: sourceDisplayPath,
            canonicalFilePath: canonicalPath,
            payload: .mcpServer(transport: transport, envKeys: envKeys)
        )
    }
}
