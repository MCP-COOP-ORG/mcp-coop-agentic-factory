//
//  MCPResourceAttachmentService.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/MCP/Adapters
//  Сервис безопасного чтения ресурсов MCP-серверов и их помещения в карантин артефактов сессии (SDD AC-12 / SRP / DIP / Sendable / Zero Magic)
//

import Foundation

/// Сервис импорта MCP-ресурсов в карантин сессионных артефактов `SessionArtifactStore` (`AC-12`).
nonisolated public struct MCPResourceAttachmentService: MCPResourceAttaching, Sendable {
    private enum Tokens {
        static let fallbackFileName = "resource.bin"
        static let imageMimeTypePrefix = "image/"
        static let mcpScheme = "mcp"
        static let leadingSlash = "/"
    }

    private let sessionPool: any MCPSessionPooling
    private let artifactStore: any SessionArtifactStoring

    public init(
        sessionPool: any MCPSessionPooling,
        artifactStore: any SessionArtifactStoring
    ) {
        self.sessionPool = sessionPool
        self.artifactStore = artifactStore
    }

    /// Разбирает канонический URI ресурса вида `mcp://<serverID>/<resourceURI>` (`AC-12`).
    public static func parseMCPURI(_ uriString: String) -> (serverID: String, resourceURI: String)? {
        guard let url = URL(string: uriString),
              url.scheme?.lowercased() == Tokens.mcpScheme,
              let host = url.host, !host.isEmpty else {
            return nil
        }
        var path = url.path
        if path.hasPrefix(Tokens.leadingSlash) {
            path.removeFirst()
        }
        guard !path.isEmpty else {
            return nil
        }
        return (serverID: host, resourceURI: path)
    }

    /// Считывает ресурс с подключённого MCP-сервера и сохраняет его в изолированный карантин `artifacts/`.
    public func attachResource(
        serverID: String,
        uri: String,
        sessionID: UUID,
        actorTag: AgentActorTag = .mainAgent,
        workspaceAuthority: WorkspaceAuthority? = nil
    ) async throws -> AgentArtifactItem {
        let payload = try await sessionPool.readResource(
            serverID: serverID,
            uri: uri,
            workspaceAuthority: workspaceAuthority
        )

        let resolvedFileName = resolveFileName(from: payload)
        let resolvedKind = resolveArtifactKind(from: payload, fileName: resolvedFileName)

        return try artifactStore.storeGeneratedArtifact(
            fileName: resolvedFileName,
            kind: resolvedKind,
            data: payload.data,
            sessionID: sessionID,
            actorTag: actorTag
        )
    }

    // MARK: - Вспомогательные методы классификации

    private func resolveFileName(from payload: MCPResourceReadPayload) -> String {
        let rawName = payload.suggestedFileName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !rawName.isEmpty {
            return InspectorFileSyntaxTokens.normalizeFileName(rawName)
        }

        if let uriURL = URL(string: payload.uri), !uriURL.lastPathComponent.isEmpty {
            return InspectorFileSyntaxTokens.normalizeFileName(uriURL.lastPathComponent)
        }

        return Tokens.fallbackFileName
    }

    private func resolveArtifactKind(
        from payload: MCPResourceReadPayload,
        fileName: String
    ) -> AgentArtifactKind {
        if let mimeType = payload.mimeType,
           mimeType.lowercased().hasPrefix(Tokens.imageMimeTypePrefix) {
            return .image
        }
        return AgentArtifactKind.classifyFileName(fileName, forUserAttachment: false)
    }
}
