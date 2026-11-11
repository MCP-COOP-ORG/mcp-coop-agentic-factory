//
//  WorkspaceSubagentContextTileBuilder.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Models
//  Чистый построитель изолированного дерева контекста субагента ([BRIEF], узлы .context/ и затронутые файлы [FILE]) для вкладки Workspace -> Context (AC-10 / Pure Function / SRP)
//

import Foundation

/// Типизированная цель клика по кнопке `i` в плитках изолированного контекста субагента (`Zero Magic Strings`).
nonisolated public enum SubagentContextTileTarget: Sendable, Equatable {
    case brief
    case contextNode(String)
    case workspaceFile(String)
}

/// Чистый (stateless) построитель иерархии плиток `InfoTileEntity` для вкладки `Workspace -> Context` выбранного субагента (`[SA-1]`..`[SA-N]` — `AC-10`).
/// Правила проекции:
/// - Если субагент находится в состоянии `.sleeping` или его снимок контекста `snapshot.isEmpty` пуст, возвращает `[]` (`Context (0)`).
/// - Иначе рендерит:
///   - Уровень `0` (`indentationLevel: 0`): корневую закреплённую плитку `[BRIEF]` с текстом делегированного задания от `[MA]`, оценкой токенов `~N tok` и полным текстом брифа в `infoTooltip`.
///   - Уровень `1` (`indentationLevel: 1`): рекомендованные и запрошенные через `query_context` узлы `.context/` (разрешаемые из `ContextGraphSnapshot`) и затронутые файлы `[FILE]` с метками чтения/модификации (`Read` / `Modified`) и числом токенов.
public enum WorkspaceSubagentContextTileBuilder {
    nonisolated private enum Tokens: Sendable {
        static let briefCodeBadge = "BRIEF"
        static let fileCodeBadge = "FILE"
        static let nodesLabel = "Nodes"
        static let tokSuffix = " tok"
        static let approximatePrefix = "~"
        static let rootIndentationLevel = 0
        static let childIndentationLevel = 1
        static let originSeparator = " · "
        static let detailColonSeparator = ": "
        static let newline = InfoTileSyntaxTokens.tooltipLineSeparator
        static let doubleNewline = "\n\n"
        static let briefTileInfix = "_subagent_context_brief"
        static let nodeTileInfix = "_subagent_context_node_"
        static let fileTileInfix = "_subagent_context_file_"
        static let fallbackBriefTitle = "Delegated Task Brief"
        static let fallbackBriefSubtitle = "Delegated Brief"
        static let fallbackRecommendedLabel = "Recommended"
        static let fallbackQueriedLabel = "Queried"
        static let fallbackReadLabel = "Read"
        static let fallbackModifiedLabel = "Modified"
    }

    /// Декодирует семантическую цель клика `i` из детерминированного `tile.id` контекста субагента (`nil` для обычных узлов `[MA]`).
    nonisolated public static func decodeTarget(from tileID: String) -> SubagentContextTileTarget? {
        if tileID.hasSuffix(Tokens.briefTileInfix) {
            return .brief
        }
        if let range = tileID.range(of: Tokens.nodeTileInfix) {
            let nodeID = String(tileID[range.upperBound...])
            return nodeID.isEmpty ? nil : .contextNode(nodeID)
        }
        if let range = tileID.range(of: Tokens.fileTileInfix) {
            let relativePath = String(tileID[range.upperBound...])
            return relativePath.isEmpty ? nil : .workspaceFile(relativePath)
        }
        return nil
    }

    /// Строит локализованный упорядоченный список плиток контекста субагента (`@MainActor` адаптер `AppStrings`).
    @MainActor
    public static func buildTiles(
        actorTag: AgentActorTag,
        lifecycleState: SubagentLifecycleState,
        snapshot: SubagentWorkingContextSnapshot,
        contextGraphSnapshot: ContextGraphSnapshot = .empty
    ) -> [InfoTileEntity] {
        makeTiles(
            actorTag: actorTag,
            lifecycleState: lifecycleState,
            snapshot: snapshot,
            contextGraphSnapshot: contextGraphSnapshot,
            defaultBriefTitle: AppStrings.workspaceSubagentBriefDefaultTitle,
            briefSubtitle: AppStrings.workspaceSubagentBriefSubtitle,
            recommendedLabel: AppStrings.workspaceSubagentContextRecommendedTag,
            queriedLabel: AppStrings.workspaceSubagentContextQueriedTag,
            readLabel: AppStrings.workspaceSubagentFileReadTag,
            modifiedLabel: AppStrings.workspaceSubagentFileModifiedTag
        )
    }

    /// Чистая `nonisolated`-сборка иерархии плиток контекста субагента (`100% Pure Function`).
    nonisolated public static func makeTiles(
        actorTag: AgentActorTag,
        lifecycleState: SubagentLifecycleState,
        snapshot: SubagentWorkingContextSnapshot,
        contextGraphSnapshot: ContextGraphSnapshot = .empty,
        defaultBriefTitle: String? = nil,
        briefSubtitle: String? = nil,
        recommendedLabel: String? = nil,
        queriedLabel: String? = nil,
        readLabel: String? = nil,
        modifiedLabel: String? = nil
    ) -> [InfoTileEntity] {
        guard lifecycleState != .sleeping, !snapshot.isEmpty else {
            return []
        }

        let resolvedBriefTitle = defaultBriefTitle ?? Tokens.fallbackBriefTitle
        let resolvedBriefSubtitle = briefSubtitle ?? Tokens.fallbackBriefSubtitle
        let resolvedRecommendedLabel = recommendedLabel ?? Tokens.fallbackRecommendedLabel
        let resolvedQueriedLabel = queriedLabel ?? Tokens.fallbackQueriedLabel
        let resolvedReadLabel = readLabel ?? Tokens.fallbackReadLabel
        let resolvedModifiedLabel = modifiedLabel ?? Tokens.fallbackModifiedLabel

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
            defaultTitle: resolvedBriefTitle,
            subtitle: resolvedBriefSubtitle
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
                recommendedLabel: resolvedRecommendedLabel,
                queriedLabel: resolvedQueriedLabel
            )
            childTiles.append(tile)
        }

        // 2. Уровень 1: затронутые файлы рабочей области ([FILE])
        for fileEntry in snapshot.touchedFiles {
            let tile = makeTouchedFileTile(
                actorTag: actorTag,
                entry: fileEntry,
                readLabel: resolvedReadLabel,
                modifiedLabel: resolvedModifiedLabel
            )
            childTiles.append(tile)
        }

        return [briefTile] + childTiles
    }

    // MARK: - Приватные фабрики плиток

    nonisolated private static func makeBriefTile(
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

        let estimatedBriefTokens = max(HarnessTokens.minEstimatedTokens, HarnessTokens.estimateTokens(for: rawBrief))
        let windowTokens = max(snapshot.estimatedWindowTokens, estimatedBriefTokens)

        let tooltipBody = rawBrief.isEmpty ? defaultTitle : rawBrief
        let tooltip = "\(subtitle)\(Tokens.doubleNewline)\(tooltipBody)"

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
                    label: HarnessTokens.filesTagLabel,
                    count: snapshot.touchedFiles.count,
                    detailItems: snapshot.touchedFiles.map(\.relativePath)
                )
            )
        }
        tags.append(
            makeTokenTag(
                tokens: windowTokens,
                detailItems: ["\(subtitle)\(Tokens.detailColonSeparator)\(formatApproximateTokenString(windowTokens))"]
            )
        )

        return InfoTileEntity(
            id: "\(actorTag.id)\(Tokens.briefTileInfix)",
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

    nonisolated private static func makeContextNodeTile(
        actorTag: AgentActorTag,
        nodeID: String,
        isRecommended: Bool,
        isQueried: Bool,
        contextGraphSnapshot: ContextGraphSnapshot,
        recommendedLabel: String,
        queriedLabel: String
    ) -> InfoTileEntity {
        let originLabel: String
        let originDetails: [String]
        if isRecommended && isQueried {
            originLabel = "\(recommendedLabel)\(Tokens.originSeparator)\(queriedLabel)"
            originDetails = [recommendedLabel, queriedLabel]
        } else if isQueried {
            originLabel = queriedLabel
            originDetails = [queriedLabel]
        } else {
            originLabel = recommendedLabel
            originDetails = [recommendedLabel]
        }

        if let resolvedNode = contextGraphSnapshot.resolveNode(matching: nodeID) {
            let tileID = "\(actorTag.id)\(Tokens.nodeTileInfix)\(resolvedNode.id)"
            let nodeTokens = resolvedNode.querySliceTokens > 0
                ? resolvedNode.querySliceTokens
                : max(HarnessTokens.minEstimatedTokens, resolvedNode.markdownTokens)

            let tags: [InfoTileTagItem] = [
                InfoTileTagItem(
                    category: .relations,
                    label: originLabel,
                    detailItems: originDetails
                ),
                InfoTileTagItem(
                    category: .files,
                    label: HarnessTokens.filesTagLabel,
                    count: resolvedNode.sourceFiles.count,
                    detailItems: resolvedNode.sourceFiles
                ),
                makeTokenTag(
                    tokens: nodeTokens,
                    detailItems: ["\(resolvedNode.relativeDisplayPath)\(Tokens.detailColonSeparator)\(formatApproximateTokenString(nodeTokens))"]
                )
            ]

            return InfoTileEntity(
                id: tileID,
                codeBadge: resolvedNode.kind.codeBadge,
                kind: .context,
                title: resolvedNode.title,
                pinMode: .configurable(isPinned: false),
                isActive: false,
                topAccessory: resolvedNode.worstValidationStatus.map(InfoTileTopAccessory.status) ?? .icon(systemName: AppSymbols.checkmark),
                bottomAccessory: .info,
                tags: tags,
                infoTooltip: "\(resolvedNode.title) (\(resolvedNode.relativeDisplayPath))\(Tokens.newline)\(resolvedNode.summaryText)",
                indentationLevel: Tokens.childIndentationLevel
            )
        } else {
            let tileID = "\(actorTag.id)\(Tokens.nodeTileInfix)\(nodeID)"
            let fallbackTokens = max(HarnessTokens.minEstimatedTokens, HarnessTokens.estimateTokens(for: nodeID))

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
                kind: .context,
                title: nodeID,
                pinMode: .configurable(isPinned: false),
                isActive: false,
                topAccessory: .icon(systemName: AppSymbols.checkmark),
                bottomAccessory: .info,
                tags: tags,
                infoTooltip: nodeID,
                indentationLevel: Tokens.childIndentationLevel
            )
        }
    }

    nonisolated private static func makeTouchedFileTile(
        actorTag: AgentActorTag,
        entry: SubagentTouchedFileEntry,
        readLabel: String,
        modifiedLabel: String
    ) -> InfoTileEntity {
        let tileID = "\(actorTag.id)\(Tokens.fileTileInfix)\(entry.relativePath)"
        let lastComponent = (entry.relativePath as NSString).lastPathComponent
        let displayTitle = lastComponent.isEmpty ? entry.relativePath : lastComponent
        let accessLabel = entry.wasModified ? modifiedLabel : readLabel
        let fileTokens = max(HarnessTokens.minEstimatedTokens, entry.estimatedTokens)

        return InfoTileEntity(
            id: tileID,
            codeBadge: Tokens.fileCodeBadge,
            kind: .context,
            title: displayTitle,
            pinMode: .configurable(isPinned: false),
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
                    detailItems: ["\(entry.relativePath)\(Tokens.detailColonSeparator)\(formatApproximateTokenString(fileTokens))"]
                )
            ],
            infoTooltip: "\(entry.relativePath)\(Tokens.newline)\(accessLabel)",
            indentationLevel: Tokens.childIndentationLevel
        )
    }

    nonisolated private static func makeTokenTag(tokens: Int, detailItems: [String]) -> InfoTileTagItem {
        InfoTileTagItem(
            category: .tokens,
            label: HarnessTokens.tokensTagLabel,
            valueText: formatApproximateTokenString(tokens),
            detailItems: detailItems
        )
    }

    nonisolated private static func formatApproximateTokenString(_ tokens: Int) -> String {
        "\(Tokens.approximatePrefix)\(AgentTelemetryTokens.formatCompactTokens(max(HarnessTokens.minEstimatedTokens, tokens)))\(Tokens.tokSuffix)"
    }
}
