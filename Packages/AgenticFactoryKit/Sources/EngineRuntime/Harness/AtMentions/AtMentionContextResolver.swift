// ABOUTME: EngineRuntime/Harness/AtMentions/AtMentionContextResolver.swift
// ROLE: Zero-Trust резолвер `@`-меншенов с прогрессивным раскрытием контекста и прогревом `SHA-256` Read-Cache.
// BOUNDARIES: Без UI-диалогов и без мутации файловой системы рабочей области.
// CONTEXT: Модуль EngineRuntime (Harness) пакета AgenticFactoryKit.

package import Domain
import CommonFoundation
import EngineSandbox
import Foundation

/// Константы XML-атрибутов и диагностических причин отказа резолвера `@`-меншенов.
package enum AtMentionResolverTokens: Sendable {
    package static let kindMCPResource = "mcp_resource"
    package static let attributeServerID = "server_id"
    package static let attributeURI = "uri"
    package static let newline = "\n"
    package static let utf8ReadFailureReason = "Unable to read UTF-8 file contents"
    package static let symbolLineInaccessibleReason = "Symbol target line not accessible"
    package static let gitInaccessibleReason = "Git repository or commit not accessible"
    package static let artifactMissingReason = "Session artifact file not found on disk"
    package static let mcpLoadFailedReason = "MCP resource could not be loaded"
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

    /// Собирает явные чипы и inline `@`-токены, проверяет границы безопасности и формирует `<mentioned_context>` +
    /// Read-Cache записи.
    package func resolve(_ request: AtMentionResolutionRequest) async -> AtMentionResolutionOutcome {
        var collectedTargets: [String: (attachment: AtMentionAttachment, target: AtMentionTarget)] = [:]
        var warnings: [AtMentionSecurityWarningKind] = []

        for attachment in request.explicitAttachments {
            collectedTargets[attachment.target.canonicalTargetKey] = (attachment, attachment.target)
        }

        let inlineMatches = AtMentionTokens.extractStandaloneMentions(in: request.promptText)
        for match in inlineMatches {
            let tokenQuery = match.query

            if let candidate = request.catalogSnapshot.findCandidate(matchingExactToken: tokenQuery) {
                let attachment = AtMentionAttachment(candidate: candidate)
                if collectedTargets[candidate.target.canonicalTargetKey] == nil {
                    collectedTargets[candidate.target.canonicalTargetKey] = (attachment, candidate.target)
                }
                continue
            }

            if let authority = request.workspaceAuthority, !authority.mode.isScratch {
                let fileURL = authority.rootDirectoryURL.appendingPathComponent(tokenQuery).standardizedFileURL
                var isDir: ObjCBool = false
                if FileManager.default.fileExists(atPath: fileURL.path, isDirectory: &isDir) {
                    let isDirectory = isDir.boolValue
                    let target: AtMentionTarget = isDirectory
                        ? .workspaceDirectory(relativePath: tokenQuery)
                        : .workspaceFile(relativePath: tokenQuery)
                    let badge: AtMentionBadgeKind = isDirectory ? .directory : .file
                    let attachment = AtMentionAttachment(
                        id: target.canonicalTargetKey,
                        badge: badge,
                        insertionToken: tokenQuery,
                        displayTitle: fileURL.lastPathComponent,
                        subtitle: tokenQuery,
                        target: target,
                        revealableFilePath: fileURL.path
                    )
                    if collectedTargets[target.canonicalTargetKey] == nil {
                        collectedTargets[target.canonicalTargetKey] = (attachment, target)
                    }
                    continue
                }
            }

            warnings.append(.nonexistentTarget(token: "\(AtMentionTokens.leadingAt)\(tokenQuery)"))
        }

        guard !collectedTargets.isEmpty else {
            return AtMentionResolutionOutcome(
                renderedMentionedContextXML: nil,
                resolvedAttachments: [],
                delegatedSubagentSpecs: [],
                warnings: warnings,
                preloadedReadCacheEntries: []
            )
        }

        var resolvedMentionsXML: [String] = []
        var resolvedAttachments: [AtMentionAttachment] = []
        var delegatedSubagents: [AtMentionTarget] = []
        var cacheEntries: [PreloadedReadCacheEntry] = []

        let isContextGraphDisabled = (request.contextGraphMode == .disabled)

        for (_, pair) in collectedTargets.sorted(by: { $0.key < $1.key }) {
            let attachment = pair.attachment
            let target = pair.target

            switch target {
            case let .workspaceFile(relativePath):
                guard let authority = request.workspaceAuthority else {
                    warnings.append(.nonexistentTarget(token: attachment.displayTokenWithAt))
                    continue
                }
                // Важно не разворачивать симлинки до resourceValues, чтобы lstat-подобная проверка отклонила
                // симлинк-побег.
                let uncanonicalizedURL = authority.rootDirectoryURL.appendingPathComponent(relativePath)
                if let values = try? uncanonicalizedURL.resourceValues(forKeys: [.isSymbolicLinkKey]),
                   values.isSymbolicLink == true {
                    warnings.append(.symlinkEscapeRejected(path: relativePath))
                    continue
                }

                let fileURL = uncanonicalizedURL.standardizedFileURL

                if ProtectedPathPolicy.isSecretOrProtectedAttachment(url: fileURL, relativePath: relativePath) {
                    warnings.append(.protectedPathBlocked(path: relativePath))
                    continue
                }

                guard (try? boundaryValidator.validatePath(fileURL, intent: .read, authority: authority)) != nil else {
                    warnings.append(.protectedPathBlocked(path: relativePath))
                    continue
                }

                if let built = AtMentionPassportBuilders.buildFileMention(
                    token: attachment.insertionToken,
                    relativePath: relativePath,
                    fileURL: fileURL
                ) {
                    resolvedMentionsXML.append(built.xml)
                    resolvedAttachments.append(attachment)
                    if built.mode == .full {
                        let targetKey = ToolOutputReadCacheStore.makeReadFileTargetKey(path: relativePath)
                        cacheEntries.append(
                            PreloadedReadCacheEntry(
                                toolName: AgentToolTokens.readFileToolName,
                                targetKey: targetKey,
                                outputContent: built.fullContent,
                                sha256Hex: built.sha256Hex
                            )
                        )
                    }
                    if built.isTruncated {
                        let estimated = HarnessRuleParser.estimateTokens(for: built.fullContent)
                        warnings.append(
                            .tokenBudgetExceeded(token: attachment.displayTokenWithAt, estimatedTokens: estimated)
                        )
                    }
                } else {
                    warnings.append(
                        .readFailed(path: relativePath, reason: AtMentionResolverTokens.utf8ReadFailureReason)
                    )
                }

            case let .workspaceDirectory(relativePath):
                guard let authority = request.workspaceAuthority else {
                    warnings.append(.nonexistentTarget(token: attachment.displayTokenWithAt))
                    continue
                }
                let directoryURL = authority.rootDirectoryURL.appendingPathComponent(relativePath)
                if let values = try? directoryURL.resourceValues(forKeys: [.isSymbolicLinkKey]),
                   values.isSymbolicLink == true {
                    warnings.append(.symlinkEscapeRejected(path: relativePath))
                    continue
                }
                guard (try? boundaryValidator.validatePath(
                    directoryURL.standardizedFileURL,
                    intent: .read,
                    authority: authority
                )) != nil else {
                    warnings.append(.protectedPathBlocked(path: relativePath))
                    continue
                }
                let built = AtMentionPassportBuilders.buildDirectoryPassport(
                    token: attachment.insertionToken,
                    relativePath: relativePath,
                    workspaceAuthority: authority
                )
                resolvedMentionsXML.append(built.xml)
                resolvedAttachments.append(attachment)

            case let .astSymbol(relativeFilePath, symbolName, _, line):
                guard let authority = request.workspaceAuthority else {
                    warnings.append(.nonexistentTarget(token: attachment.displayTokenWithAt))
                    continue
                }
                let symbolURL = authority.rootDirectoryURL.appendingPathComponent(relativeFilePath)
                if let values = try? symbolURL.resourceValues(forKeys: [.isSymbolicLinkKey]),
                   values.isSymbolicLink == true {
                    warnings.append(.symlinkEscapeRejected(path: relativeFilePath))
                    continue
                }
                if ProtectedPathPolicy.isSecretOrProtectedAttachment(
                    url: symbolURL.standardizedFileURL,
                    relativePath: relativeFilePath
                ) {
                    warnings.append(.protectedPathBlocked(path: relativeFilePath))
                    continue
                }
                guard (try? boundaryValidator.validatePath(
                    symbolURL.standardizedFileURL,
                    intent: .read,
                    authority: authority
                )) != nil else {
                    warnings.append(.protectedPathBlocked(path: relativeFilePath))
                    continue
                }
                if let built = AtMentionPassportBuilders.buildSymbolSliceMention(
                    token: attachment.insertionToken,
                    relativeFilePath: relativeFilePath,
                    symbolName: symbolName,
                    line: line,
                    workspaceAuthority: authority
                ) {
                    resolvedMentionsXML.append(built.xml)
                    resolvedAttachments.append(attachment)
                } else {
                    warnings.append(
                        .readFailed(
                            path: relativeFilePath,
                            reason: AtMentionResolverTokens.symbolLineInaccessibleReason
                        )
                    )
                }

            case let .contextNode(nodeID, _):
                guard !isContextGraphDisabled else {
                    continue
                }
                if let node = request.contextGraphSnapshot.resolveNode(matching: nodeID) {
                    let built = AtMentionPassportBuilders.buildContextNodeMention(
                        token: attachment.insertionToken,
                        node: node,
                        snapshot: request.contextGraphSnapshot
                    )
                    resolvedMentionsXML.append(built.xml)
                    resolvedAttachments.append(attachment)

                    let queryTargetKey = ToolOutputReadCacheStore.makeQueryContextTargetKey(
                        query: node.id,
                        depth: ContextGraphTokens.defaultQueryDepth,
                        includeAST: true
                    )
                    let sha = SHA256Digest.hex(for: built.seedContent)
                    cacheEntries.append(
                        PreloadedReadCacheEntry(
                            toolName: AgentToolTokens.queryContextToolName,
                            targetKey: queryTargetKey,
                            outputContent: built.seedContent,
                            sha256Hex: sha
                        )
                    )
                } else {
                    warnings.append(.nonexistentTarget(token: attachment.displayTokenWithAt))
                }

            case .gitWorkingDiff, .gitCommit:
                guard let authority = request.workspaceAuthority else {
                    warnings.append(.nonexistentTarget(token: attachment.displayTokenWithAt))
                    continue
                }
                if let built = AtMentionPassportBuilders.buildGitContextMention(
                    token: attachment.insertionToken,
                    target: target,
                    workspaceAuthority: authority
                ) {
                    resolvedMentionsXML.append(built.xml)
                    resolvedAttachments.append(attachment)
                    if built.isTruncated {
                        let estimatedTokens = AtMentionTokens.maxGitPassportHunkBytes / HarnessTokens
                            .charsPerTokenEstimate
                        warnings.append(
                            .tokenBudgetExceeded(
                                token: attachment.displayTokenWithAt,
                                estimatedTokens: estimatedTokens
                            )
                        )
                    }
                } else {
                    warnings.append(
                        .readFailed(
                            path: attachment.insertionToken,
                            reason: AtMentionResolverTokens.gitInaccessibleReason
                        )
                    )
                }

            case .subagent:
                delegatedSubagents.append(target)
                resolvedAttachments.append(attachment)

            case let .sessionArtifact(_, fileName, kind, artifactFilePath):
                if let built = AtMentionPassportBuilders.buildArtifactMention(
                    token: attachment.insertionToken,
                    fileName: fileName,
                    kind: kind,
                    filePath: artifactFilePath
                ) {
                    resolvedMentionsXML.append(built.xml)
                    resolvedAttachments.append(attachment)
                } else {
                    warnings.append(
                        .readFailed(path: fileName, reason: AtMentionResolverTokens.artifactMissingReason)
                    )
                }

            case let .mcpResource(serverID, _, uri, name, _):
                if let reader = mcpResourceReader {
                    if let content = try? await reader(serverID, uri, request.workspaceAuthority) {
                        let xml = """
                        <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="\(AtMentionResolverTokens.kindMCPResource)" \(AtMentionTokens.attributeToken)="\(AtMentionTokens.leadingAt)\(attachment.insertionToken)" \(AtMentionResolverTokens.attributeServerID)="\(serverID)" \(AtMentionResolverTokens.attributeURI)="\(uri)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.mcpResourceContent.rawValue)">
                        \(content)
                        \(AtMentionTokens.mentionCloseTag)
                        """
                        resolvedMentionsXML.append(xml)
                        resolvedAttachments.append(attachment)
                    } else {
                        warnings.append(
                            .readFailed(
                                path: "\(serverID)\(AtMentionTokens.colonSeparator)\(name)",
                                reason: AtMentionResolverTokens.mcpLoadFailedReason
                            )
                        )
                    }
                } else {
                    let xml = """
                    <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="\(AtMentionResolverTokens.kindMCPResource)" \(AtMentionTokens.attributeToken)="\(AtMentionTokens.leadingAt)\(attachment.insertionToken)" \(AtMentionResolverTokens.attributeServerID)="\(serverID)" \(AtMentionResolverTokens.attributeURI)="\(uri)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.artifactMetadata.rawValue)">
                    [MCP Discovered Resource: \(name), URI: \(uri), Server: \(serverID)]
                    \(AtMentionTokens.mentionCloseTag)
                    """
                    resolvedMentionsXML.append(xml)
                    resolvedAttachments.append(attachment)
                }
            }
        }

        if !delegatedSubagents.isEmpty {
            let directiveXML = AtMentionPassportBuilders.buildSubagentDirective(
                delegatedSubagents: delegatedSubagents,
                isReadOnlyTurn: request.blocksMutatingToolsInTurn
            )
            if !directiveXML.isEmpty {
                resolvedMentionsXML.append(directiveXML)
            }
        }

        let renderedXML: String?
        if !resolvedMentionsXML.isEmpty {
            let joined = resolvedMentionsXML.joined(separator: AtMentionResolverTokens.newline)
            renderedXML =
                "\(AtMentionTokens.mentionedContextOpenTag)\(AtMentionResolverTokens.newline)\(joined)\(AtMentionResolverTokens.newline)\(AtMentionTokens.mentionedContextCloseTag)"
        } else {
            renderedXML = nil
        }

        return AtMentionResolutionOutcome(
            renderedMentionedContextXML: renderedXML,
            resolvedAttachments: resolvedAttachments,
            delegatedSubagentSpecs: delegatedSubagents,
            warnings: warnings,
            preloadedReadCacheEntries: cacheEntries
        )
    }
}
