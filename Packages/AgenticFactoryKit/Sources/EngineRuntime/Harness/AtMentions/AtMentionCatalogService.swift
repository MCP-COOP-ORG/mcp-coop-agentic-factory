// ABOUTME: EngineRuntime/Harness/AtMentions/AtMentionCatalogService.swift
// ROLE: Сборка живого каталога `@`-меншенов по 7 контурам фабрики с честной адаптацией `Scratch` и A/B режимов графа.
// BOUNDARIES: Без UI-компонентов и без чтения содержимого файлов (только метаданные обхода и входных снимков).
// CONTEXT: .context/entities/modules/mod-core-runtime.md; spec/phase-2-headless-engine-sdd.md (§4 Слайс 2.6b)

package import Domain
import EngineSandbox
import Foundation

/// Типизированные префиксы и лимиты сборки каталога `@`-меншенов.
package enum AtMentionCatalogTokens: Sendable {
    package static let directoryIDPrefix = "dir:"
    package static let fileIDPrefix = "file:"
    package static let symbolIDPrefix = "sym:"
    package static let contextIDPrefix = "ctx:"
    package static let gitDiffID = "git:diff"
    package static let gitCommitIDPrefix = "git:commit:"
    package static let subagentIDPrefix = "agent:"
    package static let artifactIDPrefix = "art:"
    package static let mcpIDPrefix = "mcp:"
    package static let workingTreeDiffTitle = "Working Tree Diff"
    package static let modifiedFilesSuffix = " modified file(s)"
    package static let unpushedSubtitleSuffix = " · unpushed"
    package static let subagentSubtitlePrefix = "Subagent · "
    package static let subtitleDotSeparator = " · "
    package static let symbolFileLineSeparator = ":#L"
    package static let recentArtifactPriorityLimit = 3
}

/// Потокобезопасный сервис индексации и фильтрации каталога `@`-меншенов по 7 контурам фабрики.
package struct AtMentionCatalogService: AtMentionCatalogProviding, Sendable {
    package init() {}

    /// Формирует иммутабельный снимок каталога `@`-меншенов с учётом режима рабочей области и активности графа `.context/`.
    package func buildCatalogSnapshot(input: AtMentionCatalogInput) -> AtMentionCatalogSnapshot {
        let isScratch = (input.workspaceAuthority == nil || input.workspaceAuthority?.mode.isScratch == true)
        let isContextGraphActive = (input.contextGraphMode == .enabled && !input.contextGraphSnapshot.isEmpty)

        var availableCategories: [AtMentionCategoryKind] = []
        if !isScratch {
            availableCategories.append(.filesAndFolders)
            if isContextGraphActive {
                availableCategories.append(.contextGraph)
                availableCategories.append(.astSymbols)
            }
            availableCategories.append(.git)
        }
        availableCategories.append(.subagents)
        availableCategories.append(.artifacts)
        availableCategories.append(.mcpResources)

        var allCandidates: [AtMentionCandidateDescriptor] = []
        var priorityItems: [AtMentionCandidateDescriptor] = []

        let changedFilePaths = Set(input.changedFiles.map(\.relativePath))

        if !isScratch, let authority = input.workspaceAuthority {
            let entries = WorkspaceSafeFileWalker.walkFilesAndDirectories(in: authority)
            for entry in entries {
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
                if isDirty && !entry.isDirectory {
                    priorityItems.append(descriptor)
                }
            }
        }

        if !isScratch, isContextGraphActive {
            var nameFrequencies: [String: Int] = [:]
            for node in input.contextGraphSnapshot.orderedNodes {
                for symbol in node.astSymbols {
                    nameFrequencies[symbol.name, default: 0] += 1
                }
            }

            for node in input.contextGraphSnapshot.orderedNodes {
                for symbol in node.astSymbols {
                    let isUnique = (nameFrequencies[symbol.name] ?? 0) <= 1
                    let token = isUnique
                        ? "\(symbol.name)\(AtMentionTokens.symbolLineAnchorInfix)\(symbol.lineNumber)"
                        : "\(symbol.relativeFilePath)\(AtMentionTokens.symbolLineAnchorInfix)\(symbol.lineNumber)\(AtMentionTokens.colonSeparator)\(symbol.name)"

                    let descriptor = AtMentionCandidateDescriptor(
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
                    allCandidates.append(descriptor)
                }
            }

            for node in input.contextGraphSnapshot.orderedNodes where node.kind != .index {
                let descriptor = AtMentionCandidateDescriptor(
                    id: "\(AtMentionCatalogTokens.contextIDPrefix)\(node.id)",
                    category: .contextGraph,
                    badge: .contextNode,
                    insertionToken: node.fileStem,
                    title: node.title,
                    subtitle: "\(node.id)\(AtMentionCatalogTokens.subtitleDotSeparator)\(node.layer.rawValue)",
                    target: .contextNode(nodeID: node.id, relativeFilePath: node.relativeDisplayPath),
                    isPrioritySessionItem: false
                )
                allCandidates.append(descriptor)
            }
        }

        if !isScratch {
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
                let descriptor = AtMentionCandidateDescriptor(
                    id: "\(AtMentionCatalogTokens.gitCommitIDPrefix)\(commit.shortHash)",
                    category: .git,
                    badge: .git,
                    insertionToken: "\(AtMentionTokens.gitCommitPrefix)\(commit.shortHash)",
                    title: commit.subject,
                    subtitle: "\(commit.shortHash)\(AtMentionCatalogTokens.unpushedSubtitleSuffix)",
                    target: .gitCommit(shortSHA: commit.shortHash, fullSHA: commit.id, subject: commit.subject),
                    isPrioritySessionItem: false
                )
                allCandidates.append(descriptor)
            }
        }

        for spec in input.squadSpecs where spec.actorTag != .mainAgent {
            let descriptor = AtMentionCandidateDescriptor(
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
            allCandidates.append(descriptor)
        }

        for (index, artifact) in input.sessionArtifacts.enumerated() {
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

        for resource in input.mcpResources {
            let serverSlug = MCPDomainTokens.sanitizeServerSlug(resource.serverTitle)
            let resourceSlug = MCPDomainTokens.sanitizeServerSlug(resource.name)
            let insertion = "\(AtMentionCatalogTokens.mcpIDPrefix)\(serverSlug)\(AtMentionTokens.colonSeparator)\(resourceSlug)"

            let descriptor = AtMentionCandidateDescriptor(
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
            allCandidates.append(descriptor)
        }

        let cappedPriority = Array(priorityItems.prefix(AtMentionTokens.maxPriorityItems))

        return AtMentionCatalogSnapshot(
            categories: availableCategories,
            priorityCandidates: cappedPriority,
            allCandidates: allCandidates
        )
    }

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
}
