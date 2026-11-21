// ABOUTME: EngineRuntime/Harness/AtMentions/AtMentionContextResolver.swift
// ROLE: Zero-Trust резолвер `@`-меншенов с прогрессивным раскрытием контекста и прогревом `SHA-256` Read-Cache.
// BOUNDARIES: Без UI-диалогов и без мутации файловой системы рабочей области.
// CONTEXT: Модуль EngineRuntime (Harness) пакета AgenticFactoryKit.

package import Domain
import CommonFoundation
import EngineSandbox
import Foundation

/// Константы XML-атрибутов и диагностических причин отказа резолвера `@`-меншенов.
enum AtMentionResolverTokens: Sendable {
    static let kindMCPResource = "mcp_resource"
    static let attributeServerID = "server_id"
    static let attributeURI = "uri"
    static let newline = "\n"
    static let utf8ReadFailureReason = "Unable to read UTF-8 file contents"
    static let symbolLineInaccessibleReason = "Symbol target line not accessible"
    static let gitInaccessibleReason = "Git repository or commit not accessible"
    static let artifactMissingReason = "Session artifact file not found on disk"
    static let mcpLoadFailedReason = "MCP resource could not be loaded"
}

/// Асинхронный резолвер полезной нагрузки `@`-меншенов для когнитивного пайплайна с Zero-Trust валидацией границ.
package struct AtMentionContextResolver: AtMentionContextResolving, Sendable {
    package typealias MCPResourceReader = @Sendable (
        _ serverID: String,
        _ uri: String,
        _ workspaceAuthority: WorkspaceAuthority?
    ) async throws -> String

    private let boundaryValidator: any WorkspaceBoundaryValidating
    private let mcpResourceReader: MCPResourceReader?

    package init(
        boundaryValidator: any WorkspaceBoundaryValidating = PathCanonicalizer(),
        mcpResourceReader: MCPResourceReader? = nil
    ) {
        self.boundaryValidator = boundaryValidator
        self.mcpResourceReader = mcpResourceReader
    }

    private struct ResolutionAccumulator {
        var resolvedMentionsXML: [String] = []
        var resolvedAttachments: [AtMentionAttachment] = []
        var delegatedSubagents: [AtMentionTarget] = []
        var cacheEntries: [PreloadedReadCacheEntry] = []
        var warnings: [AtMentionSecurityWarningKind] = []
    }

    /// Собирает явные чипы и inline `@`-токены, проверяет границы безопасности и формирует `<mentioned_context>` +
    /// Read-Cache записи.
    // periphery:ignore
    package func resolve(_ request: AtMentionResolutionRequest) async -> AtMentionResolutionOutcome {
        var accumulator = ResolutionAccumulator()
        let collectedTargets = collectMentionTargets(from: request, warnings: &accumulator.warnings)

        guard !collectedTargets.isEmpty else {
            return AtMentionResolutionOutcome(
                renderedMentionedContextXML: nil,
                resolvedAttachments: [],
                delegatedSubagentSpecs: [],
                warnings: accumulator.warnings,
                preloadedReadCacheEntries: []
            )
        }

        for (_, pair) in collectedTargets.sorted(by: { $0.key < $1.key }) {
            await resolveTarget(
                attachment: pair.attachment,
                target: pair.target,
                request: request,
                into: &accumulator
            )
        }

        if !accumulator.delegatedSubagents.isEmpty {
            let directiveXML = AtMentionPassportBuilders.buildSubagentDirective(
                delegatedSubagents: accumulator.delegatedSubagents,
                isReadOnlyTurn: request.blocksMutatingToolsInTurn
            )
            if !directiveXML.isEmpty {
                accumulator.resolvedMentionsXML.append(directiveXML)
            }
        }

        let renderedXML: String? = if !accumulator.resolvedMentionsXML.isEmpty {
            "\(AtMentionTokens.mentionedContextOpenTag)\(AtMentionResolverTokens.newline)"
                + accumulator.resolvedMentionsXML.joined(separator: AtMentionResolverTokens.newline)
                + "\(AtMentionResolverTokens.newline)\(AtMentionTokens.mentionedContextCloseTag)"
        } else {
            nil
        }

        return AtMentionResolutionOutcome(
            renderedMentionedContextXML: renderedXML,
            resolvedAttachments: accumulator.resolvedAttachments,
            delegatedSubagentSpecs: accumulator.delegatedSubagents,
            warnings: accumulator.warnings,
            preloadedReadCacheEntries: accumulator.cacheEntries
        )
    }

    private func collectMentionTargets(
        from request: AtMentionResolutionRequest,
        warnings: inout [AtMentionSecurityWarningKind]
    ) -> [String: (attachment: AtMentionAttachment, target: AtMentionTarget)] {
        var collectedTargets: [String: (attachment: AtMentionAttachment, target: AtMentionTarget)] = [:]
        for attachment in request.explicitAttachments {
            collectedTargets[attachment.target.canonicalTargetKey] = (attachment, attachment.target)
        }

        for match in AtMentionTokens.extractStandaloneMentions(in: request.promptText) {
            let tokenQuery = match.query
            if let candidate = request.catalogSnapshot.findCandidate(matchingExactToken: tokenQuery) {
                if collectedTargets[candidate.target.canonicalTargetKey] == nil {
                    collectedTargets[candidate.target.canonicalTargetKey] = (
                        AtMentionAttachment(candidate: candidate),
                        candidate.target
                    )
                }
                continue
            }

            if let fallback = resolveInlineFilesystemTarget(
                tokenQuery: tokenQuery,
                authority: request.workspaceAuthority
            ) {
                if collectedTargets[fallback.target.canonicalTargetKey] == nil {
                    collectedTargets[fallback.target.canonicalTargetKey] = fallback
                }
                continue
            }

            warnings.append(.nonexistentTarget(token: "\(AtMentionTokens.leadingAt)\(tokenQuery)"))
        }
        return collectedTargets
    }

    private func resolveInlineFilesystemTarget(
        tokenQuery: String,
        authority: WorkspaceAuthority?
    ) -> (attachment: AtMentionAttachment, target: AtMentionTarget)? {
        guard let authority, !authority.mode.isScratch else { return nil }
        let fileURL = authority.rootDirectoryURL.appendingPathComponent(tokenQuery).standardizedFileURL
        var isDir: ObjCBool = false
        // Безопасность: передаём указатель на локальную переменную ObjCBool в синхронный вызов FileManager.
        guard unsafe FileManager.default.fileExists(atPath: fileURL.path, isDirectory: &isDir) else {
            return nil
        }
        let isDirectory = isDir.boolValue
        let target: AtMentionTarget = isDirectory
            ? .workspaceDirectory(relativePath: tokenQuery)
            : .workspaceFile(relativePath: tokenQuery)
        let attachment = AtMentionAttachment(
            id: target.canonicalTargetKey,
            badge: isDirectory ? .directory : .file,
            insertionToken: tokenQuery,
            displayTitle: fileURL.lastPathComponent,
            subtitle: tokenQuery,
            target: target,
            revealableFilePath: fileURL.path
        )
        return (attachment, target)
    }

    private func resolveTarget(
        attachment: AtMentionAttachment,
        target: AtMentionTarget,
        request: AtMentionResolutionRequest,
        into accumulator: inout ResolutionAccumulator
    ) async {
        switch target {
        case let .workspaceFile(relativePath):
            resolveWorkspaceFile(
                relativePath: relativePath,
                attachment: attachment,
                request: request,
                into: &accumulator
            )
        case let .workspaceDirectory(relativePath):
            resolveWorkspaceDirectory(
                relativePath: relativePath,
                attachment: attachment,
                request: request,
                into: &accumulator
            )
        case let .astSymbol(relativeFilePath, symbolName, _, line):
            resolveASTSymbol(
                relativeFilePath: relativeFilePath,
                symbolName: symbolName,
                line: line,
                attachment: attachment,
                request: request,
                into: &accumulator
            )
        case let .contextNode(nodeID, _):
            resolveContextNode(nodeID: nodeID, attachment: attachment, request: request, into: &accumulator)
        case .gitWorkingDiff, .gitCommit:
            resolveGitContext(target: target, attachment: attachment, request: request, into: &accumulator)
        case .subagent:
            accumulator.delegatedSubagents.append(target)
            accumulator.resolvedAttachments.append(attachment)
        case let .sessionArtifact(_, fileName, kind, artifactFilePath):
            resolveSessionArtifact(
                fileName: fileName,
                kind: kind,
                artifactFilePath: artifactFilePath,
                attachment: attachment,
                into: &accumulator
            )
        case let .mcpResource(serverID, _, uri, name, _):
            await resolveMCPResource(
                serverID: serverID,
                uri: uri,
                name: name,
                attachment: attachment,
                request: request,
                into: &accumulator
            )
        }
    }

    private func validateNonSymlinkBoundary(
        relativePath: String,
        authority: WorkspaceAuthority,
        checkProtected: Bool,
        warnings: inout [AtMentionSecurityWarningKind]
    ) -> URL? {
        let uncanonicalizedURL = authority.rootDirectoryURL.appendingPathComponent(relativePath)
        if let values = try? uncanonicalizedURL.resourceValues(forKeys: [.isSymbolicLinkKey]),
           values.isSymbolicLink == true {
            warnings.append(.symlinkEscapeRejected(path: relativePath))
            return nil
        }
        let standardizedURL = uncanonicalizedURL.standardizedFileURL
        if checkProtected, ProtectedPathPolicy.isSecretOrProtectedAttachment(
            url: standardizedURL,
            relativePath: relativePath
        ) {
            warnings.append(.protectedPathBlocked(path: relativePath))
            return nil
        }
        guard (try? boundaryValidator.validatePath(standardizedURL, intent: .read, authority: authority)) != nil else {
            warnings.append(.protectedPathBlocked(path: relativePath))
            return nil
        }
        return standardizedURL
    }

    private func resolveWorkspaceFile(
        relativePath: String,
        attachment: AtMentionAttachment,
        request: AtMentionResolutionRequest,
        into accumulator: inout ResolutionAccumulator
    ) {
        guard let authority = request.workspaceAuthority else {
            accumulator.warnings.append(.nonexistentTarget(token: attachment.displayTokenWithAt))
            return
        }
        guard let fileURL = validateNonSymlinkBoundary(
            relativePath: relativePath,
            authority: authority,
            checkProtected: true,
            warnings: &accumulator.warnings
        ) else { return }

        guard let built = AtMentionPassportBuilders.buildFileMention(
            token: attachment.insertionToken,
            relativePath: relativePath,
            fileURL: fileURL
        ) else {
            accumulator.warnings.append(.readFailed(
                path: relativePath,
                reason: AtMentionResolverTokens.utf8ReadFailureReason
            ))
            return
        }
        accumulator.resolvedMentionsXML.append(built.xml)
        accumulator.resolvedAttachments.append(attachment)
        if built.mode == .full {
            accumulator.cacheEntries.append(
                PreloadedReadCacheEntry(
                    toolName: AgentToolTokens.readFileToolName,
                    targetKey: ToolOutputReadCacheStore.makeReadFileTargetKey(path: relativePath),
                    outputContent: built.fullContent,
                    sha256Hex: built.sha256Hex
                )
            )
        }
        if built.isTruncated {
            let estimated = HarnessRuleParser.estimateTokens(for: built.fullContent)
            accumulator.warnings.append(.tokenBudgetExceeded(
                token: attachment.displayTokenWithAt,
                estimatedTokens: estimated
            ))
        }
    }

    private func resolveWorkspaceDirectory(
        relativePath: String,
        attachment: AtMentionAttachment,
        request: AtMentionResolutionRequest,
        into accumulator: inout ResolutionAccumulator
    ) {
        guard let authority = request.workspaceAuthority else {
            accumulator.warnings.append(.nonexistentTarget(token: attachment.displayTokenWithAt))
            return
        }
        guard validateNonSymlinkBoundary(
            relativePath: relativePath,
            authority: authority,
            checkProtected: false,
            warnings: &accumulator.warnings
        ) != nil else { return }

        let built = AtMentionPassportBuilders.buildDirectoryPassport(
            token: attachment.insertionToken,
            relativePath: relativePath,
            workspaceAuthority: authority
        )
        accumulator.resolvedMentionsXML.append(built.xml)
        accumulator.resolvedAttachments.append(attachment)
    }

    // swiftlint:disable:next function_parameter_count
    private func resolveASTSymbol(
        relativeFilePath: String,
        symbolName: String,
        line: Int,
        attachment: AtMentionAttachment,
        request: AtMentionResolutionRequest,
        into accumulator: inout ResolutionAccumulator
    ) {
        guard let authority = request.workspaceAuthority else {
            accumulator.warnings.append(.nonexistentTarget(token: attachment.displayTokenWithAt))
            return
        }
        guard validateNonSymlinkBoundary(
            relativePath: relativeFilePath,
            authority: authority,
            checkProtected: true,
            warnings: &accumulator.warnings
        ) != nil else { return }

        if let built = AtMentionPassportBuilders.buildSymbolSliceMention(
            token: attachment.insertionToken,
            relativeFilePath: relativeFilePath,
            symbolName: symbolName,
            line: line,
            workspaceAuthority: authority
        ) {
            accumulator.resolvedMentionsXML.append(built.xml)
            accumulator.resolvedAttachments.append(attachment)
        } else {
            accumulator.warnings.append(.readFailed(
                path: relativeFilePath,
                reason: AtMentionResolverTokens.symbolLineInaccessibleReason
            ))
        }
    }

    private func resolveContextNode(
        nodeID: String,
        attachment: AtMentionAttachment,
        request: AtMentionResolutionRequest,
        into accumulator: inout ResolutionAccumulator
    ) {
        guard request.contextGraphMode != .disabled else { return }
        guard let node = request.contextGraphSnapshot.resolveNode(matching: nodeID) else {
            accumulator.warnings.append(.nonexistentTarget(token: attachment.displayTokenWithAt))
            return
        }
        let built = AtMentionPassportBuilders.buildContextNodeMention(
            token: attachment.insertionToken,
            node: node,
            snapshot: request.contextGraphSnapshot
        )
        accumulator.resolvedMentionsXML.append(built.xml)
        accumulator.resolvedAttachments.append(attachment)
        let queryTargetKey = ToolOutputReadCacheStore.makeQueryContextTargetKey(
            query: node.id,
            depth: ContextGraphTokens.defaultQueryDepth,
            includeAST: true
        )
        accumulator.cacheEntries.append(
            PreloadedReadCacheEntry(
                toolName: AgentToolTokens.queryContextToolName,
                targetKey: queryTargetKey,
                outputContent: built.seedContent,
                sha256Hex: SHA256Digest.hex(for: built.seedContent)
            )
        )
    }

    private func resolveGitContext(
        target: AtMentionTarget,
        attachment: AtMentionAttachment,
        request: AtMentionResolutionRequest,
        into accumulator: inout ResolutionAccumulator
    ) {
        guard let authority = request.workspaceAuthority else {
            accumulator.warnings.append(.nonexistentTarget(token: attachment.displayTokenWithAt))
            return
        }
        guard let built = AtMentionPassportBuilders.buildGitContextMention(
            token: attachment.insertionToken,
            target: target,
            workspaceAuthority: authority
        ) else {
            accumulator.warnings.append(.readFailed(
                path: attachment.insertionToken,
                reason: AtMentionResolverTokens.gitInaccessibleReason
            ))
            return
        }
        accumulator.resolvedMentionsXML.append(built.xml)
        accumulator.resolvedAttachments.append(attachment)
        if built.isTruncated {
            let estimatedTokens = AtMentionTokens.maxGitPassportHunkBytes / HarnessTokens.charsPerTokenEstimate
            accumulator.warnings.append(.tokenBudgetExceeded(
                token: attachment.displayTokenWithAt,
                estimatedTokens: estimatedTokens
            ))
        }
    }

    private func resolveSessionArtifact(
        fileName: String,
        kind: AgentArtifactKind,
        artifactFilePath: String?,
        attachment: AtMentionAttachment,
        into accumulator: inout ResolutionAccumulator
    ) {
        if let built = AtMentionPassportBuilders.buildArtifactMention(
            token: attachment.insertionToken,
            fileName: fileName,
            kind: kind,
            filePath: artifactFilePath
        ) {
            accumulator.resolvedMentionsXML.append(built.xml)
            accumulator.resolvedAttachments.append(attachment)
        } else {
            accumulator.warnings.append(.readFailed(
                path: fileName,
                reason: AtMentionResolverTokens.artifactMissingReason
            ))
        }
    }

    // swiftlint:disable:next function_parameter_count
    private func resolveMCPResource(
        serverID: String,
        uri: String,
        name: String,
        attachment: AtMentionAttachment,
        request: AtMentionResolutionRequest,
        into accumulator: inout ResolutionAccumulator
    ) async {
        guard let reader = mcpResourceReader else {
            let xml = """
            <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="\(AtMentionResolverTokens.kindMCPResource)" \(AtMentionTokens.attributeToken)="\(AtMentionTokens.leadingAt)\(attachment.insertionToken)" \(AtMentionResolverTokens.attributeServerID)="\(serverID)" \(AtMentionResolverTokens.attributeURI)="\(uri)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.artifactMetadata.rawValue)">
            [MCP Discovered Resource: \(name), URI: \(uri), Server: \(serverID)]
            \(AtMentionTokens.mentionCloseTag)
            """
            accumulator.resolvedMentionsXML.append(xml)
            accumulator.resolvedAttachments.append(attachment)
            return
        }
        if let content = try? await reader(serverID, uri, request.workspaceAuthority) {
            let xml = """
            <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="\(AtMentionResolverTokens.kindMCPResource)" \(AtMentionTokens.attributeToken)="\(AtMentionTokens.leadingAt)\(attachment.insertionToken)" \(AtMentionResolverTokens.attributeServerID)="\(serverID)" \(AtMentionResolverTokens.attributeURI)="\(uri)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.mcpResourceContent.rawValue)">
            \(content)
            \(AtMentionTokens.mentionCloseTag)
            """
            accumulator.resolvedMentionsXML.append(xml)
            accumulator.resolvedAttachments.append(attachment)
        } else {
            accumulator.warnings.append(
                .readFailed(
                    path: "\(serverID)\(AtMentionTokens.colonSeparator)\(name)",
                    reason: AtMentionResolverTokens.mcpLoadFailedReason
                )
            )
        }
    }
}
