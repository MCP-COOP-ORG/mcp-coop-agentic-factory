//
//  AtMentionContextResolver.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/AtMentions
//  Резолвер контекста At-Mentions: сбор явных чипов и inline-токенов, Zero-Trust валидация, прогрессивное раскрытие полезной нагрузки и прогрев Контура #4 Read Cache (SDD AC-4..AC-7 / Clean Architecture / DIP / Sendable / Zero Magic)
//

import Foundation

/// Чистый асинхронный резолвер полезной нагрузки `@`-меншенов для отправки в когнитивный пайплайн (`AC-4 .. AC-7`).
nonisolated public struct AtMentionContextResolver: AtMentionContextResolving, Sendable {
    public typealias MCPResourceReader = @Sendable (
        _ serverID: String,
        _ uri: String,
        _ workspaceAuthority: WorkspaceAuthority?
    ) async throws -> String

    private let boundaryValidator: any WorkspaceBoundaryValidating
    private let mcpResourceReader: MCPResourceReader?

    public init(
        boundaryValidator: any WorkspaceBoundaryValidating = PathCanonicalizer(),
        mcpResourceReader: MCPResourceReader? = nil
    ) {
        self.boundaryValidator = boundaryValidator
        self.mcpResourceReader = mcpResourceReader
    }

    /// Выполняет полный резолвинг контекста для входящего запроса.
    public func resolve(_ request: AtMentionResolutionRequest) async -> AtMentionResolutionOutcome {
        var collectedTargets: [String: (attachment: AtMentionAttachment, target: AtMentionTarget)] = [:]
        var warnings: [AtMentionSecurityWarningKind] = []

        // 1. Сбор явно прикреплённых меншенов (верхние чипы композера)
        for attachment in request.explicitAttachments {
            collectedTargets[attachment.target.canonicalTargetKey] = (attachment, attachment.target)
        }

        // 2. Сбор и сопоставление текстовых @-токенов из тела промпта
        let inlineMatches = AtMentionTokens.extractStandaloneMentions(in: request.promptText)
        for match in inlineMatches {
            let tokenQuery = match.query

            // Ищем совпадение в каталоге
            if let candidate = request.catalogSnapshot.findCandidate(matchingExactToken: tokenQuery) {
                let attachment = AtMentionAttachment(candidate: candidate)
                if collectedTargets[candidate.target.canonicalTargetKey] == nil {
                    collectedTargets[candidate.target.canonicalTargetKey] = (attachment, candidate.target)
                }
                continue
            }

            // Фоллбэк: проверка ручного относительного пути к файлу/папке внутри WorkspaceAuthority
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

            // Токен не опознан в каталоге и не существует в файловой системе
            warnings.append(.nonexistentTarget(token: "@\(tokenQuery)"))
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

        // 3. Резолвинг полезной нагрузки каждого меншена с Zero-Trust проверкой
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
                let fileURL = authority.rootDirectoryURL.appendingPathComponent(relativePath).standardizedFileURL

                // Zero-Trust: отклонение симлинков
                if let values = try? fileURL.resourceValues(forKeys: [.isSymbolicLinkKey]), values.isSymbolicLink == true {
                    warnings.append(.symlinkEscapeRejected(path: relativePath))
                    continue
                }

                // Zero-Trust: отклонение секретов и системных путей
                if ProtectedPathPolicy.isSecretOrProtectedAttachment(url: fileURL, relativePath: relativePath) {
                    warnings.append(.protectedPathBlocked(path: relativePath))
                    continue
                }

                // Zero-Trust: валидация границ через PathCanonicalizer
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
                        warnings.append(.tokenBudgetExceeded(token: attachment.displayTokenWithAt, estimatedTokens: estimated))
                    }
                } else {
                    warnings.append(.readFailed(path: relativePath, reason: "Unable to read UTF-8 file contents"))
                }

            case let .workspaceDirectory(relativePath):
                guard let authority = request.workspaceAuthority else {
                    warnings.append(.nonexistentTarget(token: attachment.displayTokenWithAt))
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
                    warnings.append(.readFailed(path: relativeFilePath, reason: "Symbol target line not accessible"))
                }

            case let .contextNode(nodeID, _):
                // Честная A/B изоляция: при ContextGraphMode == .disabled узлы не инжектятся (AC-1)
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
                    let sha = LLMPromptCacheWirePolicy.sha256Hex(built.seedContent)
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
                        warnings.append(.tokenBudgetExceeded(token: attachment.displayTokenWithAt, estimatedTokens: AtMentionTokens.maxGitPassportHunkBytes / 4))
                    }
                } else {
                    warnings.append(.readFailed(path: attachment.insertionToken, reason: "Git repository or commit not accessible"))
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
                    warnings.append(.readFailed(path: fileName, reason: "Session artifact file not found on disk"))
                }

            case let .mcpResource(serverID, _, uri, name, _):
                if let reader = mcpResourceReader {
                    if let content = try? await reader(serverID, uri, request.workspaceAuthority) {
                        let xml = """
                        <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="mcp_resource" \(AtMentionTokens.attributeToken)="@\(attachment.insertionToken)" server_id="\(serverID)" uri="\(uri)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.mcpResourceContent.rawValue)">
                        \(content)
                        \(AtMentionTokens.mentionCloseTag)
                        """
                        resolvedMentionsXML.append(xml)
                        resolvedAttachments.append(attachment)
                    } else {
                        warnings.append(.readFailed(path: "\(serverID):\(name)", reason: "MCP resource could not be loaded"))
                    }
                } else {
                    let xml = """
                    <\(AtMentionTokens.mentionTagName) \(AtMentionTokens.attributeKind)="mcp_resource" \(AtMentionTokens.attributeToken)="@\(attachment.insertionToken)" server_id="\(serverID)" uri="\(uri)" \(AtMentionTokens.attributeInjection)="\(AtMentionInjectionMode.artifactMetadata.rawValue)">
                    [MCP Discovered Resource: \(name), URI: \(uri), Server: \(serverID)]
                    \(AtMentionTokens.mentionCloseTag)
                    """
                    resolvedMentionsXML.append(xml)
                    resolvedAttachments.append(attachment)
                }
            }
        }

        // 4. Добавление директивы делегирования саб-агентов (<subagent_delegation_directive ...> — AC-5)
        if !delegatedSubagents.isEmpty {
            let directiveXML = AtMentionPassportBuilders.buildSubagentDirective(
                delegatedSubagents: delegatedSubagents,
                isReadOnlyTurn: request.blocksMutatingToolsInTurn
            )
            if !directiveXML.isEmpty {
                resolvedMentionsXML.append(directiveXML)
            }
        }

        // 5. Формирование финального конверта <mentioned_context>...</mentioned_context>
        let renderedXML: String?
        if !resolvedMentionsXML.isEmpty {
            let joined = resolvedMentionsXML.joined(separator: "\n")
            renderedXML = "\(AtMentionTokens.mentionedContextOpenTag)\n\(joined)\n\(AtMentionTokens.mentionedContextCloseTag)"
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
