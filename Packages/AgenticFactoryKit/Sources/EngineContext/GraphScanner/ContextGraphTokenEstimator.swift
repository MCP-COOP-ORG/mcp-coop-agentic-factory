// ABOUTME: EngineContext/GraphScanner/ContextGraphTokenEstimator.swift
// ROLE: Расчёт веса токенов, XML-срезы v3.0 (module_boundary, target_test_files) и обход графа с Parent-Hub Traversal Guard.
// BOUNDARIES: Запрещены импорты EngineRuntime, обращения к QueryContextToolExecutor/HarnessRuleParser и UI-слою.
// CONTEXT: .context/entities/modules/mod-engine-context.md

package import Domain
import Foundation

/// Типизированные константы сканирования графа, оценки токенов и XML-разметки срезов внутри `EngineContext`.
package enum ContextGraphScannerTokens: Sendable {
    package static let pathSeparator = "/"
    package static let markdownFileExtension = "md"
    package static let charsPerTokenEstimate: Int = HarnessTokens.charsPerTokenEstimate
    package static let minEstimatedTokens: Int = HarnessTokens.minEstimatedTokens
    package static let maxPropagatedASTSymbols: Int = 60

    package static let contextIndexTOCInstruction =
        "  <!-- STAGE-0 ARCHITECTURE MAP (treeDepth <= 2): Lists GraphIndex, Systems, and top-level Module hubs only. Submodules, Contracts, Workflows, DecisionLogs, file paths, and AST line anchors (#L) are omitted at Turn 0. Call query_context(node_id, depth, include_ast) to zoom into any branch or leaf node. NEVER guess #L line numbers. -->"

    package static let rootAttr = " root=\""
    package static let depthAttr = "\" depth=\""
    package static let closeQuote = "\">"
    package static let moduleBoundaryPrefix = "  <module_boundary unit=\""
    package static let executionAttr = "\" execution=\""
    package static let visibilityAttr = "\" visibility=\""
    package static let constraintsAttr = "\" constraints=\""
    package static let allowedDepsAttr = "\" allowed_deps=\""
    package static let targetSourceFilesOpen = "  <target_source_files>"
    package static let targetSourceFilesClose = "  </target_source_files>"
    package static let targetTestFilesOpen = "  <target_test_files>"
    package static let targetTestFilesClose = "  </target_test_files>"
    package static let astSymbolsOpen = "  <ast_symbols>"
    package static let astSymbolsClose = "  </ast_symbols>"
    package static let issuesOpen = "    <validation_issues>"
    package static let issuesClose = "    </validation_issues>"
    package static let contextNodePrefix = "  <context_node id=\""
    package static let contextNodeClose = "  </context_node>"
    package static let indentFourSpaces = "    "
    package static let fileItemPrefix = "    <file path=\""
    package static let neighborNodePrefix = "  <neighbor_node id=\""
    package static let typeAttr = "\" type=\""
    package static let layerAttr = "\" layer=\""
    package static let titleAttr = "\" title=\""
    package static let summaryAttr = "\" summary=\""
    package static let filesAttr = "\" files=\""
    package static let itemSelfClose = "\" />"
    package static let issueOpenPrefix = "      <issue severity=\""
    package static let issueClose = "</issue>"

    /// Оценивает количество токенов для произвольного UTF-8 текста (`max(1, (utf8Count + 3) / 4)`).
    package static func estimateTokens(for text: String) -> Int {
        HarnessTokens.estimateTokens(for: text)
    }

    /// Оценивает количество токенов по известному размеру буфера UTF-8 байтов.
    package static func estimateTokens(forByteCount byteCount: Int) -> Int {
        guard byteCount > 0 else { return 0 }
        return max(
            minEstimatedTokens,
            (byteCount + charsPerTokenEstimate - 1) / charsPerTokenEstimate
        )
    }
}

/// Утилита детерминированного обогащения графа контекста метриками веса токенов и сборки XML-срезов (`SCHEMA.md v3.0`).
package enum ContextGraphTokenEstimator: Sendable {
    /// Обогащает узлы и сводный слепок `ContextGraphSnapshot` оценками веса токенов.
    package static func enrich(
        snapshot: ContextGraphSnapshot,
        rawBytesByNodeID: [String: Int] = [:]
    ) -> ContextGraphSnapshot {
        guard !snapshot.isEmpty else { return snapshot }

        let enrichedRootNode: ContextGraphNodeDescriptor? = snapshot.rootIndexNode.map {
            enrichNode($0, snapshot: snapshot, rawBytesByNodeID: rawBytesByNodeID)
        }
        let enrichedOrderedNodes = snapshot.orderedNodes.map {
            enrichNode($0, snapshot: snapshot, rawBytesByNodeID: rawBytesByNodeID)
        }

        var enrichedNodesByID = Dictionary(
            enrichedOrderedNodes.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        if let root = enrichedRootNode, enrichedNodesByID[root.id] == nil {
            enrichedNodesByID[root.id] = root
        }

        let xmlBlock = buildSystemPromptIndexBlock(from: snapshot)
        let systemPromptIndexTokens = ContextGraphScannerTokens.estimateTokens(for: xmlBlock)

        let indexMarkdownTokens = enrichedRootNode?.markdownTokens ?? 0
        let totalMarkdownTokens = indexMarkdownTokens + enrichedOrderedNodes.reduce(0) { sum, node in
            node.id == enrichedRootNode?.id ? sum : (sum + node.markdownTokens)
        }

        return ContextGraphSnapshot(
            rootIndexNode: enrichedRootNode,
            nodesByID: enrichedNodesByID,
            orderedNodes: enrichedOrderedNodes,
            untrackedSwiftRelativePaths: snapshot.untrackedSwiftRelativePaths,
            unindexedNodeIDs: snapshot.unindexedNodeIDs,
            techStack: snapshot.techStack,
            systemPromptIndexTokens: systemPromptIndexTokens,
            indexMarkdownTokens: indexMarkdownTokens,
            totalMarkdownTokens: totalMarkdownTokens
        )
    }

    /// Строит компактную карту Хода 0 `<context_graph_index>` (`Stage 0`, `treeDepth <= 2`) для системного промпта.
    package static func buildSystemPromptIndexBlock(from snapshot: ContextGraphSnapshot) -> String {
        snapshot.systemPromptIndexXMLBlock(
            tocInstruction: ContextGraphScannerTokens.contextIndexTOCInstruction
        )
    }

    /// Единый обход графа с защитой `Parent-Hub Traversal Guard`: вниз по `CONTAINS` и латерально по `Tier B`, без
    /// подъёма в родительские `System`/`GraphIndex`/`Module`-хабы.
    package static func collectReachableNodes(
        seeds: [ContextGraphNodeDescriptor],
        maxDepth: Int,
        snapshot: ContextGraphSnapshot
    ) -> [ContextGraphNodeDescriptor] {
        guard !seeds.isEmpty else { return [] }
        var result: [ContextGraphNodeDescriptor] = []
        var visited = Set<String>()
        for seed in seeds where visited.insert(seed.id).inserted {
            result.append(seed)
        }
        guard maxDepth > 0 else { return result }

        var frontier = result
        for _ in 1 ... maxDepth {
            var nextFrontier: [ContextGraphNodeDescriptor] = []
            for current in frontier {
                appendOutgoingNeighbors(
                    from: current,
                    snapshot: snapshot,
                    visited: &visited,
                    result: &result,
                    nextFrontier: &nextFrontier
                )
                appendIncomingNeighbors(
                    for: current,
                    snapshot: snapshot,
                    visited: &visited,
                    result: &result,
                    nextFrontier: &nextFrontier
                )
            }
            if nextFrontier.isEmpty {
                break
            }
            frontier = nextFrontier
        }
        return result
    }

    private static func appendOutgoingNeighbors(
        from current: ContextGraphNodeDescriptor,
        snapshot: ContextGraphSnapshot,
        visited: inout Set<String>,
        result: inout [ContextGraphNodeDescriptor],
        nextFrontier: inout [ContextGraphNodeDescriptor]
    ) {
        // 1. Вниз по CONTAINS и вперёд по Tier-B рёбрам (IMPLEMENTS, USES, ROUTES_TO, SUPERSEDES)
        for edge in current.relations where !edge.isBroken {
            guard let targetID = edge.resolvedNodeID,
                  !visited.contains(targetID),
                  let targetNode = snapshot.nodesByID[targetID] else {
                continue
            }
            visited.insert(targetID)
            result.append(targetNode)
            nextFrontier.append(targetNode)
        }
    }

    private static func appendIncomingNeighbors(
        for current: ContextGraphNodeDescriptor,
        snapshot: ContextGraphSnapshot,
        visited: inout Set<String>,
        result: inout [ContextGraphNodeDescriptor],
        nextFrontier: inout [ContextGraphNodeDescriptor]
    ) {
        // 2. Входящие Tier-B рёбра + владелец контракта (Module -> CONTAINS -> Contract)
        for candidate in snapshot.orderedNodes where !visited.contains(candidate.id) {
            let hasValidIncoming = candidate.relations.contains { edge in
                guard !edge.isBroken, edge.resolvedNodeID == current.id else { return false }
                if !edge.kind.isTierASpanningTree {
                    return true
                }
                // Parent-Hub Guard: разрешаем только переход от Contract к его каноническому владельцу-Module.
                return current.kind == .contract && candidate.kind == .module
            }
            if hasValidIncoming {
                visited.insert(candidate.id)
                result.append(candidate)
                nextFrontier.append(candidate)
            }
        }
    }

    /// Формирует структурированный XML-ответ среза графа контекста для целевого узла (единый SSOT для оценки токенов и
    /// `query_context`).
    package static func formatSliceXML(
        target targetNode: ContextGraphNodeDescriptor,
        snapshot: ContextGraphSnapshot,
        depth: Int = ContextGraphTokens.defaultQueryDepth,
        includeAST: Bool = true,
        allowedNeighborIDs: Set<String>? = nil
    ) -> String {
        let reachableNodes = collectReachableNodes(seeds: [targetNode], maxDepth: depth, snapshot: snapshot)
        let neighborNodes = reachableNodes.dropFirst().filter { neighbor in
            allowedNeighborIDs?.contains(neighbor.id) ?? true
        }
        let (effectiveSourceFiles, effectiveASTSymbols) = resolveEffectiveSourceAndAST(
            for: targetNode,
            snapshot: snapshot
        )

        let escapedTargetID = HarnessTokens.escapeXML(targetNode.id)
        var lines = [
            "\(AgentToolTokens.projectContextSliceOpenTagPrefix)\(ContextGraphScannerTokens.rootAttr)\(escapedTargetID)\(ContextGraphScannerTokens.depthAttr)\(depth)\(ContextGraphScannerTokens.closeQuote)"
        ]
        appendBoundaryLine(targetNode.boundary, into: &lines)
        appendFileSection(
            files: effectiveSourceFiles,
            missingFiles: Set(targetNode.missingSourceFiles),
            openTag: ContextGraphScannerTokens.targetSourceFilesOpen,
            closeTag: ContextGraphScannerTokens.targetSourceFilesClose,
            into: &lines
        )
        appendFileSection(
            files: targetNode.testFiles,
            missingFiles: Set(targetNode.missingTestFiles),
            openTag: ContextGraphScannerTokens.targetTestFilesOpen,
            closeTag: ContextGraphScannerTokens.targetTestFilesClose,
            into: &lines
        )
        if includeAST, !effectiveASTSymbols.isEmpty {
            lines.append(ContextGraphScannerTokens.astSymbolsOpen)
            lines.append(contentsOf: effectiveASTSymbols.map {
                "\(ContextGraphScannerTokens.indentFourSpaces)\($0.formattedSignature)"
            })
            lines.append(ContextGraphScannerTokens.astSymbolsClose)
        }
        appendNodeBodyAndNeighbors(
            targetNode: targetNode,
            escapedTargetID: escapedTargetID,
            neighborNodes: neighborNodes,
            into: &lines
        )
        lines.append(AgentToolTokens.projectContextSliceCloseTag)
        return lines.joined(separator: AgentToolTokens.newlineString)
    }

    private static func resolveEffectiveSourceAndAST(
        for targetNode: ContextGraphNodeDescriptor,
        snapshot: ContextGraphSnapshot
    ) -> ([String], [SwiftASTSymbolDescriptor]) {
        var effectiveSourceFiles = targetNode.sourceFiles
        var effectiveASTSymbols = targetNode.astSymbols
        guard targetNode.kind == .contract || targetNode.kind == .workflow,
              effectiveSourceFiles.isEmpty || effectiveASTSymbols.isEmpty else {
            return (effectiveSourceFiles, effectiveASTSymbols)
        }
        for mod in collectConnectedModulesForContractOrWorkflow(targetNode, snapshot: snapshot) {
            for file in mod.sourceFiles where !effectiveSourceFiles.contains(file) {
                effectiveSourceFiles.append(file)
            }
            for sym in mod.astSymbols
                where effectiveASTSymbols.count < ContextGraphScannerTokens.maxPropagatedASTSymbols {
                effectiveASTSymbols.append(sym)
            }
        }
        return (effectiveSourceFiles, effectiveASTSymbols)
    }

    private static func appendBoundaryLine(_ boundary: ContextModuleBoundaryPassport?, into lines: inout [String]) {
        guard let boundary, !boundary.isEmpty else { return }
        let constraintsJoined = boundary.constraints.joined(separator: HarnessTokens.commaSeparator)
        let depsJoined = boundary.allowedDeps.joined(separator: HarnessTokens.commaSeparator)
        lines.append(
            "\(ContextGraphScannerTokens.moduleBoundaryPrefix)\(HarnessTokens.escapeXML(boundary.unit))\(ContextGraphScannerTokens.executionAttr)\(HarnessTokens.escapeXML(boundary.execution))\(ContextGraphScannerTokens.visibilityAttr)\(HarnessTokens.escapeXML(boundary.visibility))\(ContextGraphScannerTokens.constraintsAttr)\(HarnessTokens.escapeXML(constraintsJoined))\(ContextGraphScannerTokens.allowedDepsAttr)\(HarnessTokens.escapeXML(depsJoined))\(ContextGraphScannerTokens.itemSelfClose)"
        )
    }

    private static func appendFileSection(
        files: [String],
        missingFiles: Set<String>,
        openTag: String,
        closeTag: String,
        into lines: inout [String]
    ) {
        guard !files.isEmpty else { return }
        lines.append(openTag)
        for file in files {
            let suffix = missingFiles.contains(file) ? ContextGraphTokens.missingFileSuffix : ""
            lines.append(
                "\(ContextGraphScannerTokens.fileItemPrefix)\(HarnessTokens.escapeXML(file + suffix))\(ContextGraphScannerTokens.itemSelfClose)"
            )
        }
        lines.append(closeTag)
    }

    private static func appendNodeBodyAndNeighbors(
        targetNode: ContextGraphNodeDescriptor,
        escapedTargetID: String,
        neighborNodes: [ContextGraphNodeDescriptor],
        into lines: inout [String]
    ) {
        lines.append(
            "\(ContextGraphScannerTokens.contextNodePrefix)\(escapedTargetID)\(ContextGraphScannerTokens.typeAttr)\(targetNode.kind.rawValue)\(ContextGraphScannerTokens.layerAttr)\(targetNode.layer.rawValue)\(ContextGraphScannerTokens.closeQuote)"
        )
        lines.append(targetNode.markdownBody)
        if !targetNode.validationIssues.isEmpty {
            lines.append(ContextGraphScannerTokens.issuesOpen)
            for issue in targetNode.validationIssues {
                lines.append(
                    "\(ContextGraphScannerTokens.issueOpenPrefix)\(issue.severity.rawValue)\(ContextGraphScannerTokens.closeQuote)\(HarnessTokens.escapeXML(issue.message))\(ContextGraphScannerTokens.issueClose)"
                )
            }
            lines.append(ContextGraphScannerTokens.issuesClose)
        }
        lines.append(ContextGraphScannerTokens.contextNodeClose)

        for neighbor in neighborNodes {
            lines.append(
                "\(ContextGraphScannerTokens.neighborNodePrefix)\(HarnessTokens.escapeXML(neighbor.id))\(ContextGraphScannerTokens.typeAttr)\(neighbor.kind.rawValue)\(ContextGraphScannerTokens.layerAttr)\(neighbor.layer.rawValue)\(ContextGraphScannerTokens.titleAttr)\(HarnessTokens.escapeXML(neighbor.title))\(ContextGraphScannerTokens.summaryAttr)\(HarnessTokens.escapeXML(neighbor.summaryText))\(ContextGraphScannerTokens.filesAttr)\(neighbor.sourceFiles.count)\(ContextGraphScannerTokens.itemSelfClose)"
            )
        }
    }

    // MARK: - Приватные алгоритмы расчёта веса и проброса AST

    private static func enrichNode(
        _ node: ContextGraphNodeDescriptor,
        snapshot: ContextGraphSnapshot,
        rawBytesByNodeID: [String: Int]
    ) -> ContextGraphNodeDescriptor {
        let markdownTokens: Int
        if let bytes = rawBytesByNodeID[node.id] {
            markdownTokens = ContextGraphScannerTokens.estimateTokens(forByteCount: bytes)
        } else {
            let combined = [node.title, node.summaryText, node.markdownBody]
                .filter { !$0.isEmpty }
                .joined(separator: AgentToolTokens.newlineString)
            markdownTokens = ContextGraphScannerTokens.estimateTokens(for: combined)
        }

        let querySliceTokens: Int
        if node.kind == .index {
            let summariesWeight = snapshot.orderedNodes
                .filter { $0.treeDepth <= ContextGraphTokens.maxTurnZeroTreeDepth && $0.kind.isTurnZeroIndexEligible }
                .reduce(0) { sum, candidate in
                    sum + ContextGraphScannerTokens.estimateTokens(for: candidate.summaryText)
                }
            querySliceTokens = markdownTokens + summariesWeight
        } else {
            let sliceText = formatSliceXML(
                target: node,
                snapshot: snapshot,
                depth: ContextGraphTokens.defaultQueryDepth,
                includeAST: true
            )
            let bodyTokens = ContextGraphScannerTokens.estimateTokens(for: node.markdownBody)
            let sliceOverheadTokens = max(0, ContextGraphScannerTokens.estimateTokens(for: sliceText) - bodyTokens)
            querySliceTokens = markdownTokens + sliceOverheadTokens
        }

        return node.withTokenEstimates(
            markdownTokens: markdownTokens,
            querySliceTokens: querySliceTokens
        )
    }

    private static func collectConnectedModulesForContractOrWorkflow(
        _ root: ContextGraphNodeDescriptor,
        snapshot: ContextGraphSnapshot
    ) -> [ContextGraphNodeDescriptor] {
        var modules: [ContextGraphNodeDescriptor] = []
        var seen = Set<String>()
        for edge in root.relations where !edge.isBroken {
            guard let targetID = edge.resolvedNodeID,
                  let targetNode = snapshot.nodesByID[targetID],
                  targetNode.kind == .module,
                  seen.insert(targetNode.id).inserted else {
                continue
            }
            modules.append(targetNode)
        }
        for candidate in snapshot.orderedNodes where candidate.kind == .module && !seen.contains(candidate.id) {
            let connectsToRoot = candidate.relations.contains { edge in
                !edge.isBroken && edge.resolvedNodeID == root.id
            }
            if connectsToRoot {
                seen.insert(candidate.id)
                modules.append(candidate)
            }
        }
        return modules
    }
}
