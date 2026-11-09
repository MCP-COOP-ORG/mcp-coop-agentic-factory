//
//  WorkspaceContextTileTreeBuilder.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Models
//  Строитель 3-уровневого дерева плиток Workspace -> Context без дублей с чипом TechStack на [INDEX] (SDD AC-4, AC-5 / SRP / Sendable / Zero Magic)
//

import Foundation

/// Чистый строитель 3-уровневого дерева плиток графа контекста (`[INDEX]` -> `[MOD]` -> `[CON]`) без дублей (`AC-4`, `AC-5`).
nonisolated public enum WorkspaceContextTileTreeBuilder: Sendable {
    nonisolated private enum Tokens: Sendable {
        static let rootIndentationLevel = 0
        static let moduleIndentationLevel = 1
        static let contractIndentationLevel = 2
        static let nodesLabel = "Nodes", filesLabel = "Files", symbolsLabel = "Symbols", relationsLabel = "Relations"
        static let tagTokensLabel = "Tokens"
        static let layerPrefix = "Layer: ", updatedPrefix = "Updated: "
        static let issuesHeader = "\n\nIssues:\n• ", issueBullet = "\n• "
        static let tokenAuditHeader = "\n\nToken Weight Audit:\n• "
        static let nodeSummarySep = ": ", symbolsSuffix = " symbols"
        static let openBracket = InfoTileSyntaxTokens.codeOpeningBracket
        static let closeBracketSpace = "\(InfoTileSyntaxTokens.codeClosingBracket) "
        static let openParen = " \(InfoTileSyntaxTokens.tagCountOpeningParenthesis)"
        static let closeParen = InfoTileSyntaxTokens.tagCountClosingParenthesis
        static let newline = InfoTileSyntaxTokens.tooltipLineSeparator
        static let doubleNewline = "\n\n"
        static let tokSuffix = " tok"
        static let systemPromptHeaderPrefix = "System Prompt Header (<context_graph_index>): "
        static let directIndexReadFilePrefix = "Direct index.md (read_file): "
        static let directNodeReadFilePrefix = "Direct .md (read_file): "
        static let fullGraphPrefix = "Full Graph (.md sum): "
        static let graphSlicePrefix = "Graph Slice (query_context): "
    }

    public static func makeContextTiles(from snapshot: ContextGraphSnapshot) -> [InfoTileEntity] {
        guard !snapshot.isEmpty, let rootNode = snapshot.rootIndexNode else { return [] }
        var result: [InfoTileEntity] = [], emittedIDs: Set<String> = [rootNode.id]
        result.append(makeRootTile(from: snapshot, rootNode: rootNode))

        let modules = snapshot.orderedNodes
            .filter { $0.kind == .module }
            .sorted { ($0.layer.sortOrder, $0.title) < ($1.layer.sortOrder, $1.title) }

        for module in modules {
            emittedIDs.insert(module.id)
            result.append(makeNodeTile(from: module, indentation: Tokens.moduleIndentationLevel))

            let directContracts = snapshot.orderedNodes.filter { candidate in
                guard candidate.kind == .contract, !emittedIDs.contains(candidate.id) else { return false }
                return module.relations.contains { ($0.kind == .implements || $0.kind == .exposes) && $0.resolvedNodeID == candidate.id }
                    || candidate.relations.contains { ($0.kind == .implements || $0.kind == .exposes) && $0.resolvedNodeID == module.id }
            }
            for contractNode in directContracts where emittedIDs.insert(contractNode.id).inserted {
                result.append(makeNodeTile(from: contractNode, indentation: Tokens.contractIndentationLevel))
            }
        }

        for node in snapshot.orderedNodes where emittedIDs.insert(node.id).inserted {
            result.append(makeNodeTile(from: node, indentation: Tokens.moduleIndentationLevel))
        }
        return result
    }

    private static func makeRootTile(
        from snapshot: ContextGraphSnapshot, rootNode: ContextGraphNodeDescriptor
    ) -> InfoTileEntity {
        let trackedFiles = Array(Set(snapshot.orderedNodes.flatMap(\.sourceFiles))).sorted()
        let fileDetails = trackedFiles + snapshot.untrackedSwiftRelativePaths.map { "\(ContextGraphTokens.untrackedFilePrefix)\($0)" }
        let nodeDetails = snapshot.orderedNodes.map { "\(Tokens.openBracket)\($0.kind.codeBadge)\(Tokens.closeBracketSpace)\($0.title)\(Tokens.openParen)\($0.id)\(Tokens.closeParen)" }
        let symbolDetails = snapshot.orderedNodes.compactMap { node -> String? in
            node.astSymbols.isEmpty ? nil : "\(Tokens.openBracket)\(node.kind.codeBadge)\(Tokens.closeBracketSpace)\(node.title)\(Tokens.nodeSummarySep)\(node.astSymbols.count)\(Tokens.symbolsSuffix)"
        }
        let stackDetails = snapshot.techStack.map(\.formattedChipLine)
        let indexTokens = snapshot.indexMarkdownTokens > 0 ? snapshot.indexMarkdownTokens : rootNode.markdownTokens
        let tokenDetails: [String] = [
            "\(Tokens.systemPromptHeaderPrefix)\(snapshot.systemPromptIndexTokens)\(Tokens.tokSuffix)",
            "\(Tokens.directIndexReadFilePrefix)\(indexTokens)\(Tokens.tokSuffix)",
            "\(Tokens.fullGraphPrefix)\(snapshot.totalMarkdownTokens)\(Tokens.tokSuffix)"
        ]
        let tags: [InfoTileTagItem] = [
            InfoTileTagItem(category: .modules, label: Tokens.nodesLabel, count: snapshot.orderedNodes.count, detailItems: nodeDetails),
            InfoTileTagItem(category: .files, label: Tokens.filesLabel, count: fileDetails.count, detailItems: fileDetails),
            InfoTileTagItem(category: .symbols, label: Tokens.symbolsLabel, count: snapshot.totalASTSymbolCount, detailItems: symbolDetails),
            InfoTileTagItem(category: .tokens, label: Tokens.tagTokensLabel, valueText: AgentTelemetryTokens.formatCompactTokens(indexTokens), detailItems: tokenDetails),
            InfoTileTagItem(category: .resources, label: TechStackTokens.stackChipLabel, count: snapshot.techStack.count, detailItems: stackDetails)
        ]
        return InfoTileEntity(
            id: rootNode.id,
            codeBadge: ContextEntityKind.index.codeBadge,
            kind: .context,
            title: rootNode.title,
            pinMode: .pinnedLocked,
            isActive: false,
            topAccessory: rootNode.worstValidationStatus.map(InfoTileTopAccessory.status) ?? .icon(systemName: AppSymbols.checkmark),
            bottomAccessory: .info,
            tags: tags,
            infoTooltip: makeTooltip(for: rootNode, techStack: snapshot.techStack, tokenAuditLines: tokenDetails),
            indentationLevel: Tokens.rootIndentationLevel
        )
    }

    private static func makeNodeTile(from node: ContextGraphNodeDescriptor, indentation: Int) -> InfoTileEntity {
        let fileDetails = node.sourceFiles.map { file in
            node.missingSourceFiles.contains(file) ? "\(file)\(ContextGraphTokens.missingFileSuffix)" : file
        }
        let tokenDetails: [String] = [
            "\(Tokens.directNodeReadFilePrefix)\(node.markdownTokens)\(Tokens.tokSuffix)",
            "\(Tokens.graphSlicePrefix)\(node.querySliceTokens)\(Tokens.tokSuffix)"
        ]
        let tags: [InfoTileTagItem] = [
            InfoTileTagItem(category: .files, label: Tokens.filesLabel, count: node.sourceFiles.count, detailItems: fileDetails),
            InfoTileTagItem(category: .relations, label: Tokens.relationsLabel, count: node.relations.count, detailItems: node.relations.map(\.formattedTooltipLine)),
            InfoTileTagItem(category: .symbols, label: Tokens.symbolsLabel, count: node.astSymbols.count, detailItems: node.astSymbols.map(\.formattedSignature)),
            InfoTileTagItem(category: .tokens, label: Tokens.tagTokensLabel, valueText: AgentTelemetryTokens.formatCompactTokens(node.markdownTokens), detailItems: tokenDetails)
        ]
        return InfoTileEntity(
            id: node.id,
            codeBadge: node.kind.codeBadge,
            kind: .context,
            title: node.title,
            pinMode: .configurable(isPinned: false),
            isActive: false,
            topAccessory: node.worstValidationStatus.map(InfoTileTopAccessory.status) ?? .icon(systemName: AppSymbols.checkmark),
            bottomAccessory: .info,
            tags: tags,
            infoTooltip: makeTooltip(for: node, tokenAuditLines: tokenDetails),
            indentationLevel: indentation
        )
    }

    private static func makeTooltip(
        for node: ContextGraphNodeDescriptor,
        techStack: [TechStackItemDescriptor] = [],
        tokenAuditLines: [String] = []
    ) -> String {
        var passport = "\(Tokens.openBracket)\(node.kind.codeBadge)\(Tokens.closeBracketSpace)\(node.title)\(Tokens.openParen)\(node.id)\(Tokens.closeParen)\(Tokens.newline)\(Tokens.layerPrefix)\(node.layer.rawValue)\(Tokens.newline)\(Tokens.updatedPrefix)\(node.updatedAt)"
        if !node.summaryText.isEmpty { passport += "\(Tokens.doubleNewline)\(node.summaryText)" }
        if !techStack.isEmpty {
            passport += "\(TechStackTokens.tooltipStackHeader)\(techStack.map(\.name).joined(separator: TechStackTokens.commaSeparator))"
        }
        if !tokenAuditLines.isEmpty {
            passport += "\(Tokens.tokenAuditHeader)\(tokenAuditLines.joined(separator: Tokens.issueBullet))"
        }
        if !node.validationIssues.isEmpty {
            passport += "\(Tokens.issuesHeader)\(node.validationIssues.map(\.message).joined(separator: Tokens.issueBullet))"
        }
        return passport
    }
}
