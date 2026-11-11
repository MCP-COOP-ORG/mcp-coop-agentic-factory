//
//  AtMentionCatalogService.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/AtMentions
//  Сервис сборки живого каталога `@`-меншенов по 7 контурам фабрики с честной адаптацией Scratch/A-B режимов и ранжированием палитры (SDD AC-1, AC-2 / Clean Architecture / DIP / Sendable / Zero Magic)
//

import Foundation

/// Чистый потокобезопасный сервис индексации и поставки каталога `@`-меншенов (`AC-1`, `AC-2`).
nonisolated public struct AtMentionCatalogService: AtMentionCatalogProviding, Sendable {
    public init() {}

    /// Формирует актуальный иммутабельный снимок каталога `@`-меншенов на основе входных данных инспекторов и рабочей области (`AC-1`).
    public func buildCatalogSnapshot(input: AtMentionCatalogInput) -> AtMentionCatalogSnapshot {
        let isScratch = (input.workspaceAuthority == nil || input.workspaceAuthority?.mode.isScratch == true)
        let isContextGraphActive = (input.contextGraphMode == .enabled && !input.contextGraphSnapshot.isEmpty)

        // 1. Определение доступных категорий контуров в текущем режиме (Honest Mode — AC-1)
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

        // 2. Контур 1: Файлы и папки рабочей области ([FILE], [DIR])
        if !isScratch, let authority = input.workspaceAuthority {
            let entries = WorkspaceSafeFileWalker.walkFilesAndDirectories(in: authority)
            for entry in entries {
                let isDirty = changedFilePaths.contains(entry.relativePath)
                let badge: AtMentionBadgeKind = entry.isDirectory ? .directory : .file
                let descriptor = AtMentionCandidateDescriptor(
                    id: entry.isDirectory ? "dir:\(entry.relativePath)" : "file:\(entry.relativePath)",
                    category: .filesAndFolders,
                    badge: badge,
                    insertionToken: entry.relativePath,
                    title: entry.url.lastPathComponent,
                    subtitle: entry.relativePath,
                    target: entry.isDirectory ? .workspaceDirectory(relativePath: entry.relativePath) : .workspaceFile(relativePath: entry.relativePath),
                    isPrioritySessionItem: isDirty
                )
                allCandidates.append(descriptor)
                if isDirty && !entry.isDirectory {
                    priorityItems.append(descriptor)
                }
            }
        }

        // 3. Контур 2: AST-символы кода ([SYM])
        if !isScratch, isContextGraphActive {
            // Подсчёт частотности имён для дедупликации токенов вставки
            var nameFrequencies: [String: Int] = [:]
            for node in input.contextGraphSnapshot.orderedNodes {
                for symbol in node.astSymbols {
                    nameFrequencies[symbol.name, default: 0] += 1
                }
            }

            for node in input.contextGraphSnapshot.orderedNodes {
                for symbol in node.astSymbols {
                    let isUnique = (nameFrequencies[symbol.name] ?? 0) <= 1
                    let token: String
                    if isUnique {
                        token = "\(symbol.name)\(AtMentionTokens.symbolLineAnchorInfix)\(symbol.lineNumber)"
                    } else {
                        token = "\(symbol.relativeFilePath)\(AtMentionTokens.symbolLineAnchorInfix)\(symbol.lineNumber)\(AtMentionTokens.colonSeparator)\(symbol.name)"
                    }

                    let descriptor = AtMentionCandidateDescriptor(
                        id: "sym:\(symbol.relativeFilePath)#L\(symbol.lineNumber):\(symbol.name)",
                        category: .astSymbols,
                        badge: .symbol,
                        insertionToken: token,
                        title: symbol.name,
                        subtitle: "\(symbol.relativeFilePath):#L\(symbol.lineNumber) (\(symbol.kind.rawValue))",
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
        }

        // 4. Контур 3: Узлы графа контекста .context/ ([CTX])
        if !isScratch, isContextGraphActive {
            for node in input.contextGraphSnapshot.orderedNodes where node.kind != .index {
                let descriptor = AtMentionCandidateDescriptor(
                    id: "ctx:\(node.id)",
                    category: .contextGraph,
                    badge: .contextNode,
                    insertionToken: node.fileStem,
                    title: node.title,
                    subtitle: "\(node.id) · \(node.layer.rawValue)",
                    target: .contextNode(nodeID: node.id, relativeFilePath: node.relativeDisplayPath),
                    isPrioritySessionItem: false
                )
                allCandidates.append(descriptor)
            }
        }

        // 5. Контур 4: Git контекст ([GIT])
        if !isScratch {
            if !input.changedFiles.isEmpty {
                let gitDiffDescriptor = AtMentionCandidateDescriptor(
                    id: "git:diff",
                    category: .git,
                    badge: .git,
                    insertionToken: AtMentionTokens.gitDiffTokenBody,
                    title: "Working Tree Diff",
                    subtitle: "\(input.changedFiles.count) modified file(s)",
                    target: .gitWorkingDiff,
                    isPrioritySessionItem: true
                )
                allCandidates.append(gitDiffDescriptor)
                priorityItems.insert(gitDiffDescriptor, at: 0)
            }

            for commit in input.unpushedCommits {
                let descriptor = AtMentionCandidateDescriptor(
                    id: "git:commit:\(commit.shortHash)",
                    category: .git,
                    badge: .git,
                    insertionToken: "\(AtMentionTokens.gitCommitPrefix)\(commit.shortHash)",
                    title: commit.subject,
                    subtitle: "\(commit.shortHash) · unpushed",
                    target: .gitCommit(shortSHA: commit.shortHash, fullSHA: commit.id, subject: commit.subject),
                    isPrioritySessionItem: false
                )
                allCandidates.append(descriptor)
            }
        }

        // 6. Контур 5: Саб-агенты отряда ([AGENT])
        let activeSubagents = input.squadSpecs.filter { $0.actorTag != .mainAgent }
        for spec in activeSubagents {
            let descriptor = AtMentionCandidateDescriptor(
                id: "agent:\(spec.roleSlug)",
                category: .subagents,
                badge: .subagent,
                insertionToken: spec.roleSlug,
                title: spec.displayName,
                subtitle: "Subagent · \(spec.actorTag.code)",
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

        // 7. Контур 6: Сессионные артефакты ([ART])
        for (index, artifact) in input.sessionArtifacts.enumerated() {
            let isRecent = index < 3
            let descriptor = AtMentionCandidateDescriptor(
                id: "art:\(artifact.runtimeIdentityKey)",
                category: .artifacts,
                badge: .artifact,
                insertionToken: artifact.fileName,
                title: artifact.fileName,
                subtitle: "\(artifact.kind.rawValue.capitalized) · \(artifact.actorTag.code)",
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

        // 8. Контур 7: Ресурсы подключённых MCP-серверов ([MCP])
        for resource in input.mcpResources {
            let serverSlug = MCPDomainTokens.sanitizeServerSlug(resource.serverTitle)
            let resourceSlug = MCPDomainTokens.sanitizeServerSlug(resource.name)
            let insertion = "mcp:\(serverSlug):\(resourceSlug)"

            let descriptor = AtMentionCandidateDescriptor(
                id: "mcp:\(resource.serverID):\(resource.uri)",
                category: .mcpResources,
                badge: .mcpResource,
                insertionToken: insertion,
                title: resource.name,
                subtitle: "\(resource.serverTitle) · \(resource.uri)",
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

        // Ограничиваем приоритетные элементы бюджетом maxPriorityItems
        let cappedPriority = Array(priorityItems.prefix(AtMentionTokens.maxPriorityItems))

        return AtMentionCatalogSnapshot(
            categories: availableCategories,
            priorityCandidates: cappedPriority,
            allCandidates: allCandidates
        )
    }

    /// Фильтрует кандидатов снимка с использованием оптимизированного ранжирования.
    public func filterCandidates(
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
