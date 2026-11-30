// ABOUTME: EngineRuntime/MCP/MCPSessionPool+Hardening.swift
// ROLE: Защита схем MCP-инструментов (SHA-256 pinning против rug-pull) и LRU-прунинг пула сессий и корней.
// BOUNDARIES: Работает только с доменными слепками, секретами Keychain и аудитом безопасности без импорта UI.
// CONTEXT: Расширение безопасности и ресурсных квот для MCPSessionPool в модуле EngineRuntime (MCP).

package import Domain
package import Foundation

struct MCPSchemaPinningFailure: Error, Sendable {
    let message: String
}

extension MCPSessionPool {
    func checkMissingSecretsSnapshot(
        server: HarnessEntityDescriptor,
        transportKind: HarnessMCPTransportKind,
        envKeys: [String],
        poolKey: MCPSessionPoolKey
    ) -> MCPServerSessionSnapshot? {
        let missingKeys = envKeys.filter {
            (try? keychain.loadServerSecret(serverID: server.id, keyName: $0))?.isEmpty ?? true
        }
        guard !missingKeys.isEmpty else { return nil }
        let reason = "\(MCPSessionPoolTokens.missingSecretsPrefix)\(missingKeys.joined(separator: HarnessTokens.commaSeparator))"
        let snap = MCPServerSessionSnapshot(
            serverID: server.id,
            serverTitle: server.title,
            scope: server.scope,
            transport: transportKind,
            requiredEnvKeys: envKeys,
            status: .authRequired(reason: reason)
        )
        snapshotsByKey[poolKey] = snap
        return snap
    }

    /// Проверяет или впервые фиксирует SHA-256 отпечаток каталога инструментов сервера для защиты от rug-pull.
    package func verifyAndPinDiscoveredToolsSchema(
        serverID: String,
        workspaceRootPath: String? = nil,
        sessionID: UUID? = nil,
        descriptors: [MCPDiscoveredToolDescriptor]
    ) async -> String? {
        let canonicalRoot: String = if let workspaceRootPath {
            URL(fileURLWithPath: workspaceRootPath, isDirectory: true)
                .resolvingSymlinksInPath()
                .standardizedFileURL
                .path
        } else {
            ""
        }
        let poolKey = MCPSessionPoolKey(workspaceRootPath: canonicalRoot, serverID: serverID)
        if case let .failure(error) = await verifyAndPinDiscoveredToolsSchema(
            for: poolKey,
            sessionID: sessionID,
            descriptors: descriptors
        ) {
            return error.message
        }
        return nil
    }

    func verifyAndPinDiscoveredToolsSchema(
        for poolKey: MCPSessionPoolKey,
        sessionID: UUID?,
        descriptors: [MCPDiscoveredToolDescriptor]
    ) async -> Result<String, MCPSchemaPinningFailure> {
        let schemaHash = MCPToolSchemaAdapter.computeToolsSchemaHash(for: descriptors)
        if let pinnedHash = pinnedToolSchemaHashesByKey[poolKey], pinnedHash != schemaHash {
            if let auditLogger {
                await auditLogger.record(
                    SecurityAuditEvent(
                        sessionID: sessionID,
                        kind: .protectedPathBlocked,
                        summary: MCPSessionPoolTokens.rugPullAuditSummary,
                        target: poolKey.serverID,
                        metadata: [
                            MCPSessionPoolTokens.expectedHashMetadataKey: pinnedHash,
                            MCPSessionPoolTokens.observedHashMetadataKey: schemaHash
                        ]
                    )
                )
            }
            return .failure(
                MCPSchemaPinningFailure(
                    message: "\(MCPSessionPoolTokens.rugPullDetectedPrefix)\(poolKey.serverID)"
                )
            )
        }
        pinnedToolSchemaHashesByKey[poolKey] = schemaHash
        return .success(schemaHash)
    }

    func touchSessionAccess(_ key: MCPSessionPoolKey) {
        nextSessionAccessSequence &+= 1
        sessionAccessSequenceByKey[key] = nextSessionAccessSequence
    }

    func pruneStaleRoots(keepingRootPath activeRootPath: String) {
        let maxRoots = MCPSessionPoolTokens.maxCachedRoots
        let stalePaths = activeRootsByPath.keys.filter { path in
            path != activeRootPath && !FileManager.default.fileExists(atPath: path)
        }
        for stalePath in stalePaths {
            activeRootsByPath.removeValue(forKey: stalePath)
            activeRootAccessOrder.removeAll { $0 == stalePath }
        }
        while activeRootsByPath.count > maxRoots {
            guard let victim = activeRootAccessOrder.first(where: { $0 != activeRootPath })
                ?? activeRootsByPath.keys.first(where: { $0 != activeRootPath }) else {
                break
            }
            activeRootsByPath.removeValue(forKey: victim)
            activeRootAccessOrder.removeAll { $0 == victim }
        }
    }

    func pruneStaleRootsAndIdleProjectSessions(keepingRootPath activeRootPath: String) async {
        pruneStaleRoots(keepingRootPath: activeRootPath)

        let maxCachedOtherWorkspaces = MCPSessionPoolTokens.maxCachedOtherWorkspaces
        let otherWorkspaces = Set(
            sessions.keys
                .map(\.workspaceRootPath)
                .filter { !$0.isEmpty && $0 != activeRootPath }
        )
        guard otherWorkspaces.count > maxCachedOtherWorkspaces else { return }

        let rankedWorkspaces = otherWorkspaces.sorted { lhs, rhs in
            let lhsSeq = sessions.keys
                .filter { $0.workspaceRootPath == lhs }
                .compactMap { sessionAccessSequenceByKey[$0] }
                .max() ?? 0
            let rhsSeq = sessions.keys
                .filter { $0.workspaceRootPath == rhs }
                .compactMap { sessionAccessSequenceByKey[$0] }
                .max() ?? 0
            return lhsSeq < rhsSeq
        }
        let excessCount = otherWorkspaces.count - maxCachedOtherWorkspaces
        for staleWorkspace in rankedWorkspaces.prefix(excessCount) {
            let keysToDisconnect = sessions.keys.filter { $0.workspaceRootPath == staleWorkspace }
            for key in keysToDisconnect {
                guard inFlightConnections[key] == nil else { continue }
                await disconnectSession(for: key)
                sessionAccessSequenceByKey.removeValue(forKey: key)
            }
        }
    }
}
