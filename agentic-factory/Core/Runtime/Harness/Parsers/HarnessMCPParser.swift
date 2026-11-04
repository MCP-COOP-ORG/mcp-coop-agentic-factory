//
//  HarnessMCPParser.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Harness/Parsers
//  Парсер конфигураций MCP-серверов (mcp_config.json, .mcp.json): определение транспорта Stdio и Streamable HTTP и ключей окружения (SDD AC-4 / SRP / Zero Magic)
//

import Foundation

nonisolated extension WorkspaceHarnessScanner {
    // MARK: - Парсинг MCP (mcp_config.json, .mcp.json — AC-4)

    func parseMCPFileIfValid(
        at fileURL: URL,
        scope: HarnessScope,
        pluginName: String?,
        displayBaseURL: URL,
        displayPrefix: String,
        fileManager: FileManager,
        seenCanonicalPaths: inout Set<String>
    ) -> [HarnessEntityDescriptor] {
        guard isRegularReadableFile(at: fileURL, fileManager: fileManager) else {
            return []
        }

        let canonicalPath = fileURL.resolvingSymlinksInPath().standardizedFileURL.path
        guard seenCanonicalPaths.insert(canonicalPath).inserted else {
            return []
        }

        guard let data = try? Data(contentsOf: fileURL),
              let rootJSON = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }

        let serversDict = (rootJSON[ParserTokens.jsonKeyMCPServers] as? [String: Any])
            ?? (rootJSON[ParserTokens.jsonKeyServers] as? [String: Any])
        guard let serversDict else {
            return []
        }

        let sourceDisplayPath = formatSourceDisplayPath(
            for: fileURL,
            baseURL: displayBaseURL,
            prefix: displayPrefix
        )
        var descriptors: [HarnessEntityDescriptor] = []

        for serverKey in serversDict.keys.sorted() {
            guard let serverConfig = serversDict[serverKey] as? [String: Any],
                  !isJSONEntryDisabled(serverConfig) else {
                continue
            }

            let urlString = ((serverConfig[ParserTokens.jsonKeyURL] as? String)
                ?? (serverConfig[ParserTokens.jsonKeyServerURL] as? String))?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let commandString = (serverConfig[ParserTokens.jsonKeyCommand] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)

            let transport: HarnessMCPTransportKind
            if let urlString, !urlString.isEmpty {
                transport = .streamableHTTP(url: urlString)
            } else if let commandString, !commandString.isEmpty {
                let rawArgs = (serverConfig[ParserTokens.jsonKeyArgs] as? [Any]) ?? []
                let args = rawArgs.compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                transport = .stdio(command: commandString, args: args)
            } else {
                continue
            }

            let envDict = serverConfig[ParserTokens.jsonKeyEnv] as? [String: Any]
            let envKeys = envDict?.keys.sorted() ?? []
            let uniqueKey = "\(sourceDisplayPath)\(HarnessTokens.idComponentSeparator)\(serverKey)"
            let id = HarnessEntityDescriptor.makeDeterministicID(
                scope: scope,
                kind: .mcpServer,
                uniqueKey: uniqueKey
            )

            descriptors.append(
                HarnessEntityDescriptor(
                    id: id,
                    kind: .mcpServer,
                    scope: scope,
                    pluginName: pluginName,
                    title: serverKey,
                    sourceDisplayPath: sourceDisplayPath,
                    canonicalFilePath: canonicalPath,
                    payload: .mcpServer(
                        transport: transport,
                        envKeys: envKeys
                    )
                )
            )
        }

        return descriptors
    }

}
