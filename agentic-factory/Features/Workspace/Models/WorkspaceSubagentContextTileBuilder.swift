//
//  WorkspaceSubagentContextTileBuilder.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Models
//  Чистый построитель изолированного дерева контекста субагента ([BRIEF], узлы .context/ и затронутые файлы [FILE]) для вкладки Workspace -> Context (AC-10 / Pure Function / SRP)
//

import Foundation

/// Чистый (stateless) построитель иерархии плиток `InfoTileEntity` для вкладки `Workspace -> Context` выбранного субагента (`[SA-1]`..`[SA-N]` — `AC-10`).
/// Правила проекции:
/// - Если субагент находится в состоянии `.sleeping` или его снимок контекста `snapshot.isEmpty` пуст, возвращает `[]` (`Context (0)`).
/// - Иначе рендерит:
///   - Уровень `0` (`indentationLevel: 0`): корневую закреплённую плитку `[BRIEF]` с текстом делегированного задания от `[MA]`, оценкой токенов `~N tok` и полным текстом брифа в `infoTooltip`.
///   - Уровень `1` (`indentationLevel: 1`): рекомендованные и запрошенные через `query_context` узлы `.context/` (разрешаемые из `ContextGraphSnapshot`) и затронутые файлы `[FILE]` с метками чтения/модификации (`Read` / `Modified`) и числом токенов.
public enum WorkspaceSubagentContextTileBuilder {
    nonisolated private enum Tokens {
        static let briefCodeBadge = "BRIEF"
        static let fileCodeBadge = "FILE"
        static let nodesLabel = "Nodes"
        static let filesLabel = "Files"
        static let tokensLabel = "Tokens"
        static let tokSuffix = " tok"
        static let approximatePrefix = "~"
        static let charsPerTokenDivisor = 4
        static let rootIndentationLevel = 0
        static let childIndentationLevel = 1
    }

    /// Строит упорядоченный список плиток контекста субагента с учётом пользовательских закреплений (`pinnedContextIDs`).
    @MainActor
    public static func buildTiles(
        actorTag: AgentActorTag,
        lifecycleState: SubagentLifecycleState,
        snapshot: SubagentWorkingContextSnapshot,
        contextGraphSnapshot: ContextGraphSnapshot = .empty,
        pinnedContextIDs: Set<String> = []
    ) -> [InfoTileEntity] {
        guard lifecycleState != .sleeping, !snapshot.isEmpty else {
            return []
        }

        let recommendedSet = Set(snapshot.recommendedNodeIDs)
        let queriedSet = Set(snapshot.queriedNodeIDs)
        var orderedNodeIDs: [String] = []
        var seenNodeIDs: Set<String> = []

        for rawID in snapshot.recommendedNodeIDs + snapshot.queriedNodeIDs {
            let trimmed = rawID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seenNodeIDs.insert(trimmed).inserted else { continue }
            orderedNodeIDs.append(trimmed)
        }

        let briefTile = makeBriefTile(
            actorTag: actorTag,
            snapshot: snapshot,
            orderedNodeIDs: orderedNodeIDs,
            defaultTitle: AppStrings.workspaceSubagentBriefDefaultTitle,
            subtitle: AppStrings.workspaceSubagentBriefSubtitle
        )

        var childTiles: [InfoTileEntity] = []

        // 1. Уровень 1: узлы графа знаний .context/, рекомендованные [MA] или запрошенные субагентом
        for nodeID in orderedNodeIDs {
            let isRecommended = recommendedSet.contains(nodeID)
            let isQueried = queriedSet.contains(nodeID)
            let tile = makeContextNodeTile(
                actorTag: actorTag,
                nodeID: nodeID,
                isRecommended: isRecommended,
                isQueried: isQueried,
                contextGraphSnapshot: contextGraphSnapshot,
                pinnedContextIDs: pinnedContextIDs,
                recommendedLabel: AppStrings.workspaceSubagentContextRecommendedTag,
                queriedLabel: AppStrings.workspaceSubagentContextQueriedTag
            )
            childTiles.append(tile)
        }

        // 2. Уровень 1: затронутые файлы рабочей области ([FILE])
        for fileEntry in snapshot.touchedFiles {
            let tile = makeTouchedFileTile(
                actorTag: actorTag,
                entry: fileEntry,
                pinnedContextIDs: pinnedContextIDs,
                readLabel: AppStrings.workspaceSubagentFileReadTag,
                modifiedLabel: AppStrings.workspaceSubagentFileModifiedTag
            )
            childTiles.append(tile)
        }

        return [briefTile] + childTiles
    }

    // MARK: - Приватные фабрики плиток

    private static func makeBriefTile(
        actorTag: AgentActorTag,
        snapshot: SubagentWorkingContextSnapshot,
        orderedNodeIDs: [String],
        defaultTitle: String,
        subtitle: String
    ) -> InfoTileEntity {
        let rawBrief = snapshot.activeBrief?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let headline = rawBrief
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty }) ?? defaultTitle

        let estimatedBriefTokens = max(1, (rawBrief.utf8.count + Tokens.charsPerTokenDivisor - 1) / Tokens.charsPerTokenDivisor)
        let windowTokens = max(snapshot.estimatedWindowTokens, estimatedBriefTokens)

        let tooltipBody = rawBrief.isEmpty ? defaultTitle : rawBrief
        let tooltip = "\(subtitle)\n\n\(tooltipBody)"

        var tags: [InfoTileTagItem] = []
        if !orderedNodeIDs.isEmpty {
            tags.append(
                InfoTileTagItem(
                    category: .modules,
                    label: Tokens.nodesLabel,
                    count: orderedNodeIDs.count,
                    detailItems: orderedNodeIDs
                )
            )
        }
        if !snapshot.touchedFiles.isEmpty {
            tags.append(
                InfoTileTagItem(
                    category: .files,
                    label: Tokens.filesLabel,
                    count: snapshot.touchedFiles.count,
                    detailItems: snapshot.touchedFiles.map(\.relativePath)
                )
            )
        }
        tags.append(
            makeTokenTag(
                tokens: windowTokens,
                detailItems: ["\(subtitle): \(formatApproximateTokenString(windowTokens))"]
            )
        )

        return InfoTileEntity(
            id: "\(actorTag.id)_subagent_context_brief",
            codeBadge: Tokens.briefCodeBadge,
            kind: .context,
            title: headline,
            pinMode: .pinnedLocked,
            isActive: false,
            topAccessory: .icon(systemName: AppSymbols.checkmark),
            bottomAccessory: .info,
            tags: tags,
            infoTooltip: tooltip,
            indentationLevel: Tokens.rootIndentationLevel
        )
    }

    private static func makeContextNodeTile(
        actorTag: AgentActorTag,
        nodeID: String,
        isRecommended: Bool,
        isQueried: Bool,
        contextGraphSnapshot: ContextGraphSnapshot,
        pinnedContextIDs: Set<String>,
        recommendedLabel: String,
        queriedLabel: String
    ) -> InfoTileEntity {
        let originLabel: String
        var originDetails: [String] = []
        if isRecommended && isQueried {
            originLabel = "\(recommendedLabel) · \(queriedLabel)"
            originDetails = [recommendedLabel, queriedLabel]
        } else if isQueried {
            originLabel = queriedLabel
            originDetails = [queriedLabel]
        } else {
            originLabel = recommendedLabel
            originDetails = [recommendedLabel]
        }

        if let resolvedNode = contextGraphSnapshot.resolveNode(matching: nodeID) {
            let tileID = "\(actorTag.id)_subagent_context_node_\(resolvedNode.id)"
            let isPinned = pinnedContextIDs.contains(tileID) || pinnedContextIDs.contains(resolvedNode.id)
            let nodeTokens = resolvedNode.querySliceTokens > 0
                ? resolvedNode.querySliceTokens
                : max(1, resolvedNode.markdownTokens)

            let tags: [InfoTileTagItem] = [
                InfoTileTagItem(
                    category: .relations,
                    label: originLabel,
                    detailItems: originDetails
                ),
                InfoTileTagItem(
                    category: .files,
                    label: Tokens.filesLabel,
                    count: resolvedNode.sourceFiles.count,
                    detailItems: resolvedNode.sourceFiles
                ),
                makeTokenTag(
                    tokens: nodeTokens,
                    detailItems: ["\(resolvedNode.relativeDisplayPath): \(formatApproximateTokenString(nodeTokens))"]
                )
            ]

            return InfoTileEntity(
                id: tileID,
                codeBadge: resolvedNode.kind.codeBadge,
                title: resolvedNode.title,
                pinMode: .configurable(isPinned: isPinned),
                isActive: false,
                topAccessory: resolvedNode.worstValidationStatus.map(InfoTileTopAccessory.status) ?? .icon(systemName: AppSymbols.checkmark),
                bottomAccessory: .info,
                tags: tags,
                infoTooltip: "\(resolvedNode.title) (\(resolvedNode.relativeDisplayPath))\n\(resolvedNode.summaryText)",
                indentationLevel: Tokens.childIndentationLevel
            )
        } else {
            let tileID = "\(actorTag.id)_subagent_context_node_\(nodeID)"
            let isPinned = pinnedContextIDs.contains(tileID) || pinnedContextIDs.contains(nodeID)
            let fallbackTokens = max(1, (nodeID.utf8.count + Tokens.charsPerTokenDivisor - 1) / Tokens.charsPerTokenDivisor)

            let tags: [InfoTileTagItem] = [
                InfoTileTagItem(
                    category: .relations,
                    label: originLabel,
                    detailItems: originDetails
                ),
                makeTokenTag(
                    tokens: fallbackTokens,
                    detailItems: [nodeID]
                )
            ]

            return InfoTileEntity(
                id: tileID,
                codeBadge: ContextEntityKind.contract.codeBadge,
                title: nodeID,
                pinMode: .configurable(isPinned: isPinned),
                isActive: false,
                topAccessory: .icon(systemName: AppSymbols.checkmark),
                bottomAccessory: .info,
                tags: tags,
                infoTooltip: nodeID,
                indentationLevel: Tokens.childIndentationLevel
            )
        }
    }

    private static func makeTouchedFileTile(
        actorTag: AgentActorTag,
        entry: SubagentTouchedFileEntry,
        pinnedContextIDs: Set<String>,
        readLabel: String,
        modifiedLabel: String
    ) -> InfoTileEntity {
        let tileID = "\(actorTag.id)_subagent_context_file_\(entry.relativePath)"
        let isPinned = pinnedContextIDs.contains(tileID) || pinnedContextIDs.contains(entry.relativePath)
        let lastComponent = (entry.relativePath as NSString).lastPathComponent
        let displayTitle = lastComponent.isEmpty ? entry.relativePath : lastComponent
        let accessLabel = entry.wasModified ? modifiedLabel : readLabel
        let fileTokens = max(1, entry.estimatedTokens)

        return InfoTileEntity(
            id: tileID,
            codeBadge: Tokens.fileCodeBadge,
            title: displayTitle,
            pinMode: .configurable(isPinned: isPinned),
            isActive: false,
            topAccessory: .icon(systemName: AppSymbols.checkmark),
            bottomAccessory: .info,
            tags: [
                InfoTileTagItem(
                    category: .files,
                    label: accessLabel,
                    detailItems: [entry.relativePath]
                ),
                makeTokenTag(
                    tokens: fileTokens,
                    detailItems: ["\(entry.relativePath): \(formatApproximateTokenString(fileTokens))"]
                )
            ],
            infoTooltip: "\(entry.relativePath)\n\(accessLabel)",
            indentationLevel: Tokens.childIndentationLevel
        )
    }

    private static func makeTokenTag(tokens: Int, detailItems: [String]) -> InfoTileTagItem {
        InfoTileTagItem(
            category: .tokens,
            label: Tokens.tokensLabel,
            valueText: formatApproximateTokenString(tokens),
            detailItems: detailItems
        )
    }

    private static func formatApproximateTokenString(_ tokens: Int) -> String {
        "\(Tokens.approximatePrefix)\(AgentTelemetryTokens.formatCompactTokens(max(1, tokens)))\(Tokens.tokSuffix)"
    }
}
