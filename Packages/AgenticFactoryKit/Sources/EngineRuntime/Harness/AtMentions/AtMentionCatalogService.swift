// ABOUTME: EngineRuntime/Harness/AtMentions/AtMentionCatalogService.swift
// ROLE: Сборка живого каталога `@`-меншенов по 7 контурам фабрики с честной адаптацией `Scratch` и A/B режимов графа.
// BOUNDARIES: Без UI-компонентов и без чтения содержимого файлов (только метаданные обхода и входных снимков).
// CONTEXT: Модуль EngineRuntime (Harness) пакета AgenticFactoryKit.

package import Domain
import EngineSandbox
import Foundation

/// Типизированные префиксы и лимиты сборки каталога `@`-меншенов.
enum AtMentionCatalogTokens: Sendable {
    static let directoryIDPrefix = "dir:"
    static let fileIDPrefix = "file:"
    static let symbolIDPrefix = "sym:"
    static let contextIDPrefix = "ctx:"
    static let gitDiffID = "git:diff"
    static let gitCommitIDPrefix = "git:commit:"
    static let subagentIDPrefix = "agent:"
    static let artifactIDPrefix = "art:"
    static let mcpIDPrefix = "mcp:"
    static let workingTreeDiffTitle = "Working Tree Diff"
    static let modifiedFilesSuffix = " modified file(s)"
    static let unpushedSubtitleSuffix = " · unpushed"
    static let subagentSubtitlePrefix = "Subagent · "
    static let subtitleDotSeparator = " · "
    static let symbolFileLineSeparator = ":#L"
    static let recentArtifactPriorityLimit = 3
}

/// Потокобезопасный сервис индексации и фильтрации каталога `@`-меншенов по 7 контурам фабрики.
package struct AtMentionCatalogService: AtMentionCatalogProviding, Sendable {
    package init() {}

    /// Формирует иммутабельный снимок каталога `@`-меншенов с учётом режима рабочей области и активности графа
    /// `.context/`.
    package func buildCatalogSnapshot(input: AtMentionCatalogInput) -> AtMentionCatalogSnapshot {
        let isScratch = (input.workspaceAuthority == nil || input.workspaceAuthority?.mode.isScratch == true)
        let isContextGraphActive = (input.contextGraphMode == .enabled && !input.contextGraphSnapshot.isEmpty)

        let availableCategories = resolveAvailableCategories(
            isScratch: isScratch,
            isContextGraphActive: isContextGraphActive
        )
        var allCandidates: [AtMentionCandidateDescriptor] = []
        var priorityItems: [AtMentionCandidateDescriptor] = []

        if !isScratch, let authority = input.workspaceAuthority {
            appendFileAndFolderCandidates(
                authority: authority,
                changedFilePaths: Set(input.changedFiles.map(\.relativePath)),
                into: &allCandidates,
                priorityItems: &priorityItems
            )
        }
        if !isScratch, isContextGraphActive {
            appendContextGraphCandidates(snapshot: input.contextGraphSnapshot, into: &allCandidates)
        }
        if !isScratch {
            appendGitCandidates(input: input, into: &allCandidates, priorityItems: &priorityItems)
        }
        appendSubagentCandidates(specs: input.squadSpecs, into: &allCandidates)
        appendArtifactCandidates(artifacts: input.sessionArtifacts, into: &allCandidates, priorityItems: &priorityItems)
        appendMCPResourceCandidates(resources: input.mcpResources, into: &allCandidates)

        return AtMentionCatalogSnapshot(
            categories: availableCategories,
            priorityCandidates: Array(priorityItems.prefix(AtMentionTokens.maxPriorityItems)),
            allCandidates: allCandidates
        )
    }

    // periphery:ignore
    package func filterCandidates(
        in snapshot: AtMentionCatalogSnapshot,
        query: String,
        selectedCategory: AtMentionCategoryKind?,
        maxResults: Int
    ) -> [AtMentionCandidateDescriptor] {
        snapshot.filterCandidates(
            query: query,
            selectedCategory: selectedCategory,
            maxResults: maxResults
        )
    }

    private func resolveAvailableCategories(
        isScratch: Bool,
        isContextGraphActive: Bool
    ) -> [AtMentionCategoryKind] {
        var categories: [AtMentionCategoryKind] = []
        if !isScratch {
            categories.append(.filesAndFolders)
            if isContextGraphActive {
                categories.append(.contextGraph)
                categories.append(.astSymbols)
            }
            categories.append(.git)
        }
        categories.append(.subagents)
        categories.append(.artifacts)
        categories.append(.mcpResources)
        return categories
    }

    private func appendFileAndFolderCandidates(
        authority: WorkspaceAuthority,
        changedFilePaths: Set<String>,
        into allCandidates: inout [AtMentionCandidateDescriptor],
        priorityItems: inout [AtMentionCandidateDescriptor]
    ) {
        for entry in WorkspaceSafeFileWalker.walkFilesAndDirectories(in: authority) {
            let isDirty = changedFilePaths.contains(entry.relativePath)
            let badge: AtMentionBadgeKind = entry.isDirectory ? .directory : .file
            let idPrefix = entry.isDirectory
                ? AtMentionCatalogTokens.directoryIDPrefix
                : AtMentionCatalogTokens.fileIDPrefix
            let descriptor = AtMentionCandidateDescriptor(
                id: "\(idPrefix)\(entry.relativePath)",
                category: .filesAndFolders,
                badge: badge,
                insertionToken: entry.relativePath,
                title: entry.url.lastPathComponent,
                subtitle: entry.relativePath,
                target: entry.isDirectory
                    ? .workspaceDirectory(relativePath: entry.relativePath)
                    : .workspaceFile(relativePath: entry.relativePath),
                isPrioritySessionItem: isDirty
            )
            allCandidates.append(descriptor)
            if isDirty, !entry.isDirectory {
                priorityItems.append(descriptor)
            }
        }
    }

    private func appendContextGraphCandidates(
        snapshot: ContextGraphSnapshot,
        into allCandidates: inout [AtMentionCandidateDescriptor]
    ) {
        var nameFrequencies: [String: Int] = [:]
        for node in snapshot.orderedNodes {
            for symbol in node.astSymbols {
                nameFrequencies[symbol.name, default: 0] += 1
            }
        }

        for node in snapshot.orderedNodes {
            for symbol in node.astSymbols {
                let isUnique = (nameFrequencies[symbol.name] ?? 0) <= 1
                let token = isUnique
                    ? "\(symbol.name)\(AtMentionTokens.symbolLineAnchorInfix)\(symbol.lineNumber)"
                    : "\(symbol.relativeFilePath)\(AtMentionTokens.symbolLineAnchorInfix)\(symbol.lineNumber)\(AtMentionTokens.colonSeparator)\(symbol.name)"

                allCandidates.append(
                    AtMentionCandidateDescriptor(
                        id: "\(AtMentionCatalogTokens.symbolIDPrefix)\(symbol.relativeFilePath)\(AtMentionTokens.symbolLineAnchorInfix)\(symbol.lineNumber)\(AtMentionTokens.colonSeparator)\(symbol.name)",
                        category: .astSymbols,
                        badge: .symbol,
                        insertionToken: token,
                        title: symbol.name,
                        subtitle: "\(symbol.relativeFilePath)\(AtMentionCatalogTokens.symbolFileLineSeparator)\(symbol.lineNumber) (\(symbol.kind.rawValue))",
                        target: .astSymbol(
                            relativeFilePath: symbol.relativeFilePath,
                            symbolName: symbol.name,
                            kindRawValue: symbol.kind.rawValue,
                            line: symbol.lineNumber
                        ),
                        isPrioritySessionItem: false
                    )
                )
            }
        }

        for node in snapshot.orderedNodes where node.kind != .index {
            allCandidates.append(
                AtMentionCandidateDescriptor(
                    id: "\(AtMentionCatalogTokens.contextIDPrefix)\(node.id)",
                    category: .contextGraph,
                    badge: .contextNode,
                    insertionToken: node.fileStem,
                    title: node.title,
                    subtitle: "\(node.id)\(AtMentionCatalogTokens.subtitleDotSeparator)\(node.layer.rawValue)",
                    target: .contextNode(nodeID: node.id, relativeFilePath: node.relativeDisplayPath),
                    isPrioritySessionItem: false
                )
            )
        }
    }

    private func appendGitCandidates(
        input: AtMentionCatalogInput,
        into allCandidates: inout [AtMentionCandidateDescriptor],
        priorityItems: inout [AtMentionCandidateDescriptor]
    ) {
        if !input.changedFiles.isEmpty {
            let gitDiffDescriptor = AtMentionCandidateDescriptor(
                id: AtMentionCatalogTokens.gitDiffID,
                category: .git,
                badge: .git,
                insertionToken: AtMentionTokens.gitDiffTokenBody,
                title: AtMentionCatalogTokens.workingTreeDiffTitle,
                subtitle: "\(input.changedFiles.count)\(AtMentionCatalogTokens.modifiedFilesSuffix)",
                target: .gitWorkingDiff,
                isPrioritySessionItem: true
            )
            allCandidates.append(gitDiffDescriptor)
            priorityItems.insert(gitDiffDescriptor, at: 0)
        }

        for commit in input.unpushedCommits {
            allCandidates.append(
                AtMentionCandidateDescriptor(
                    id: "\(AtMentionCatalogTokens.gitCommitIDPrefix)\(commit.shortHash)",
                    category: .git,
                    badge: .git,
                    insertionToken: "\(AtMentionTokens.gitCommitPrefix)\(commit.shortHash)",
                    title: commit.subject,
                    subtitle: "\(commit.shortHash)\(AtMentionCatalogTokens.unpushedSubtitleSuffix)",
                    target: .gitCommit(shortSHA: commit.shortHash, fullSHA: commit.id, subject: commit.subject),
                    isPrioritySessionItem: false
                )
            )
        }
    }

    private func appendSubagentCandidates(
        specs: [SystemHarnessAgentRoleSpec],
        into allCandidates: inout [AtMentionCandidateDescriptor]
    ) {
        for spec in specs where spec.actorTag != .mainAgent {
            allCandidates.append(
                AtMentionCandidateDescriptor(
                    id: "\(AtMentionCatalogTokens.subagentIDPrefix)\(spec.roleSlug)",
                    category: .subagents,
                    badge: .subagent,
                    insertionToken: spec.roleSlug,
                    title: spec.displayName,
                    subtitle: "\(AtMentionCatalogTokens.subagentSubtitlePrefix)\(spec.actorTag.code)",
                    target: .subagent(
                        actorTag: spec.actorTag,
                        roleSlug: spec.roleSlug,
                        displayName: spec.displayName,
                        allowsFilesystemWrite: spec.filesystemWriteAllowed
                    ),
                    isPrioritySessionItem: false
                )
            )
        }
    }

    private func appendArtifactCandidates(
        artifacts: [AgentArtifactItem],
        into allCandidates: inout [AtMentionCandidateDescriptor],
        priorityItems: inout [AtMentionCandidateDescriptor]
    ) {
        for (index, artifact) in artifacts.enumerated() {
            let isRecent = index < AtMentionCatalogTokens.recentArtifactPriorityLimit
            let descriptor = AtMentionCandidateDescriptor(
                id: "\(AtMentionCatalogTokens.artifactIDPrefix)\(artifact.runtimeIdentityKey)",
                category: .artifacts,
                badge: .artifact,
                insertionToken: artifact.fileName,
                title: artifact.fileName,
                subtitle: "\(artifact.kind.rawValue.capitalized)\(AtMentionCatalogTokens.subtitleDotSeparator)\(artifact.actorTag.code)",
                target: .sessionArtifact(
                    runtimeIdentityKey: artifact.runtimeIdentityKey,
                    fileName: artifact.fileName,
                    kind: artifact.kind,
                    artifactFilePath: artifact.artifactFilePath
                ),
                isPrioritySessionItem: isRecent
            )
            allCandidates.append(descriptor)
            if isRecent {
                priorityItems.append(descriptor)
            }
        }
    }

    private func appendMCPResourceCandidates(
        resources: [MCPDiscoveredResourceDescriptor],
        into allCandidates: inout [AtMentionCandidateDescriptor]
    ) {
        for resource in resources {
            let serverSlug = MCPDomainTokens.sanitizeServerSlug(resource.serverTitle)
            let resourceSlug = MCPDomainTokens.sanitizeServerSlug(resource.name)
            let insertion = "\(AtMentionCatalogTokens.mcpIDPrefix)\(serverSlug)\(AtMentionTokens.colonSeparator)\(resourceSlug)"
            allCandidates.append(
                AtMentionCandidateDescriptor(
                    id: "\(AtMentionCatalogTokens.mcpIDPrefix)\(resource.serverID)\(AtMentionTokens.colonSeparator)\(resource.uri)",
                    category: .mcpResources,
                    badge: .mcpResource,
                    insertionToken: insertion,
                    title: resource.name,
                    subtitle: "\(resource.serverTitle)\(AtMentionCatalogTokens.subtitleDotSeparator)\(resource.uri)",
                    target: .mcpResource(
                        serverID: resource.serverID,
                        serverName: resource.serverTitle,
                        uri: resource.uri,
                        name: resource.name,
                        mimeType: resource.mimeType
                    ),
                    isPrioritySessionItem: false
                )
            )
        }
    }
}
