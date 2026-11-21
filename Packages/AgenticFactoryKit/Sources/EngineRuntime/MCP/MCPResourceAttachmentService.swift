// ABOUTME: EngineRuntime/MCP/MCPResourceAttachmentService.swift
// ROLE: Сервис чтения ресурсов MCP-серверов и их карантинного сохранения в SessionArtifactStoring.
// BOUNDARIES: Зависит только от протоколов MCPSessionPooling и SessionArtifactStoring без прямого импорта SDK MCP.
// CONTEXT: Модуль EngineRuntime (MCP) пакета AgenticFactoryKit.

package import Domain
package import Foundation

/// Сервис импорта внешних MCP-ресурсов в карантин сессионных артефактов `SessionArtifactStoring`.
package struct MCPResourceAttachmentService: MCPResourceAttaching, Sendable {
    // periphery:ignore
    private enum Tokens {
        static let fallbackFileName = "resource.bin"
        static let imageMimeTypePrefix = "image/"
        static let mcpScheme = "mcp"
        static let leadingSlash = "/"
        static let backslash = "\\"
        static let parentTraversalSegment = ".."
        static let replacementUnderscore = "_"
    }

    private let sessionPool: any MCPSessionPooling
    private let artifactStore: any SessionArtifactStoring

    package init(
        sessionPool: any MCPSessionPooling,
        artifactStore: any SessionArtifactStoring
    ) {
        self.sessionPool = sessionPool
        self.artifactStore = artifactStore
    }

    /// Разбирает канонический URI ресурса вида `mcp://<serverID>/<resourceURI>`.
    // periphery:ignore
    package static func parseMCPURI(_ uriString: String) -> (serverID: String, resourceURI: String)? {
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

    /// Считывает ресурс с подключённого MCP-сервера и сохраняет его в изолированный карантин сессии.
    // periphery:ignore
    package func attachResource(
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

    // periphery:ignore
    private func resolveFileName(from payload: MCPResourceReadPayload) -> String {
        let suggested = Self.sanitizeFileName(payload.suggestedFileName)
        if !suggested.isEmpty {
            return suggested
        }

        if let uriURL = URL(string: payload.uri) {
            let fromURI = Self.sanitizeFileName(uriURL.lastPathComponent)
            if !fromURI.isEmpty {
                return fromURI
            }
        }

        return Tokens.fallbackFileName
    }

    // periphery:ignore
    private static func sanitizeFileName(_ rawFileName: String) -> String {
        let trimmed = rawFileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let normalizedSlashes = trimmed.replacingOccurrences(of: Tokens.backslash, with: Tokens.leadingSlash)
        let leafComponent = normalizedSlashes
            .split(separator: Character(Tokens.leadingSlash), omittingEmptySubsequences: true)
            .last
            .map(String.init) ?? ""
        let withoutTraversal = leafComponent.replacingOccurrences(
            of: Tokens.parentTraversalSegment,
            with: Tokens.replacementUnderscore
        )
        let withoutControls = String(withoutTraversal.unicodeScalars
            .filter { !CharacterSet.controlCharacters.contains($0) })
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if withoutControls.isEmpty || withoutControls == "." {
            return ""
        }
        return withoutControls
    }

    // periphery:ignore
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
