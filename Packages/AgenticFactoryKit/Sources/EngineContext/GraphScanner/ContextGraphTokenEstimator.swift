// ABOUTME: EngineContext/GraphScanner/ContextGraphTokenEstimator.swift
// ROLE: Автономный расчёт веса токенов и форматирование XML-срезов графа контекста (.context/) для Progressive Disclosure.
// BOUNDARIES: Запрещены импорты EngineRuntime, обращения к QueryContextToolExecutor/HarnessRuleParser и UI-слою.
// CONTEXT: .context/entities/modules/mod-core-runtime.md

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
        "  <!-- TABLE OF CONTENTS ONLY: This index lists node IDs and titles only. It does NOT contain relations, contracts, source file paths, or AST line numbers (#L). You MUST call the query_context(node_id, depth, include_ast) tool to inspect any node's contracts, source_files, or AST symbol signatures (#L). NEVER guess or hallucinate #L line numbers. -->"

    package static let rootAttr = " root=\""
    package static let depthAttr = "\" depth=\""
    package static let closeQuote = "\">"
    package static let targetSourceFilesOpen = "  <target_source_files>"
    package static let targetSourceFilesClose = "  </target_source_files>"
    package static let astSymbolsOpen = "  <ast_symbols>"
    package static let astSymbolsClose = "  </ast_symbols>"
    package static let untrackedOpen = "  <untracked_files>"
    package static let untrackedClose = "  </untracked_files>"
    package static let unindexedOpen = "  <unindexed_nodes>"
    package static let unindexedClose = "  </unindexed_nodes>"
    package static let issuesOpen = "    <validation_issues>"
    package static let issuesClose = "    </validation_issues>"
    package static let contextNodePrefix = "  <context_node id=\""
    package static let contextNodeClose = "  </context_node>"
    package static let indentFourSpaces = "    "
    package static let fileItemPrefix = "    <file path=\""
    package static let unindexedNodePrefix = "    <node id=\""
    package static let indexNodePrefix = "  <node id=\""
    package static let neighborNodePrefix = "  <neighbor_node id=\""
    package static let kindAttr = "\" kind=\""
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

/// Утилита детерминированного обогащения графа контекста метриками веса токенов и сборки XML-срезов.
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

        var enrichedNodesByID = Dictionary(uniqueKeysWithValues: enrichedOrderedNodes.map { ($0.id, $0) })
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

    /// Строит компактный XML-индекс `<context_graph_index>` для системного промпта.
    package static func buildSystemPromptIndexBlock(from snapshot: ContextGraphSnapshot) -> String {
        snapshot.systemPromptIndexXMLBlock(
            tocInstruction: ContextGraphScannerTokens.contextIndexTOCInstruction
        )
    }

    /// Формирует структурированный XML-ответ среза графа контекста для целевого узла (единый SSOT для оценки токенов и `query_context`).
    package static func formatSliceXML(
        target targetNode: ContextGraphNodeDescriptor,
        snapshot: ContextGraphSnapshot,
        depth: Int = ContextGraphTokens.defaultQueryDepth,
        includeAST: Bool = true,
        allowedNeighborIDs: Set<String>? = nil
    ) -> String {
        let nodes = collectNodes(root: targetNode, depth: depth, snapshot: snapshot)
        let neighborNodes = nodes.dropFirst().filter { neighbor in
            guard let allowedNeighborIDs else { return true }
            return allowedNeighborIDs.contains(neighbor.id)
        }
        let directModuleNeighbors = collectDirectModuleNeighbors(for: targetNode, snapshot: snapshot)

        var effectiveSourceFiles = targetNode.sourceFiles
        var effectiveASTSymbols = targetNode.astSymbols
        if effectiveSourceFiles.isEmpty || effectiveASTSymbols.isEmpty {
            for mod in directModuleNeighbors {
                for file in mod.sourceFiles where !effectiveSourceFiles.contains(file) {
                    effectiveSourceFiles.append(file)
                }
                for sym in mod.astSymbols where effectiveASTSymbols.count < ContextGraphScannerTokens.maxPropagatedASTSymbols {
                    effectiveASTSymbols.append(sym)
                }
            }
        }

        let escapedTargetID = HarnessTokens.escapeXML(targetNode.id)
        var lines: [String] = [
            "\(AgentToolTokens.projectContextSliceOpenTagPrefix)\(ContextGraphScannerTokens.rootAttr)\(escapedTargetID)\(ContextGraphScannerTokens.depthAttr)\(depth)\(ContextGraphScannerTokens.closeQuote)"
        ]
        if !effectiveSourceFiles.isEmpty {
            lines.append(ContextGraphScannerTokens.targetSourceFilesOpen)
            for file in effectiveSourceFiles {
                let suffix = targetNode.missingSourceFiles.contains(file) ? ContextGraphTokens.missingFileSuffix : ""
                lines.append("\(ContextGraphScannerTokens.fileItemPrefix)\(HarnessTokens.escapeXML(file + suffix))\(ContextGraphScannerTokens.itemSelfClose)")
            }
            lines.append(ContextGraphScannerTokens.targetSourceFilesClose)
        }
        if includeAST && !effectiveASTSymbols.isEmpty {
            lines.append(ContextGraphScannerTokens.astSymbolsOpen)
            for symbol in effectiveASTSymbols {
                lines.append("\(ContextGraphScannerTokens.indentFourSpaces)\(symbol.formattedSignature)")
            }
            lines.append(ContextGraphScannerTokens.astSymbolsClose)
        }

        lines.append("\(ContextGraphScannerTokens.contextNodePrefix)\(escapedTargetID)\(ContextGraphScannerTokens.typeAttr)\(targetNode.kind.rawValue)\(ContextGraphScannerTokens.layerAttr)\(targetNode.layer.rawValue)\(ContextGraphScannerTokens.closeQuote)")
        lines.append(targetNode.markdownBody)
        if !targetNode.validationIssues.isEmpty {
            lines.append(ContextGraphScannerTokens.issuesOpen)
            for issue in targetNode.validationIssues {
                lines.append("\(ContextGraphScannerTokens.issueOpenPrefix)\(issue.severity.rawValue)\(ContextGraphScannerTokens.closeQuote)\(HarnessTokens.escapeXML(issue.message))\(ContextGraphScannerTokens.issueClose)")
            }
            lines.append(ContextGraphScannerTokens.issuesClose)
        }
        lines.append(ContextGraphScannerTokens.contextNodeClose)

        for neighbor in neighborNodes {
            lines.append(
                "\(ContextGraphScannerTokens.neighborNodePrefix)\(HarnessTokens.escapeXML(neighbor.id))\(ContextGraphScannerTokens.typeAttr)\(neighbor.kind.rawValue)\(ContextGraphScannerTokens.layerAttr)\(neighbor.layer.rawValue)\(ContextGraphScannerTokens.titleAttr)\(HarnessTokens.escapeXML(neighbor.title))\(ContextGraphScannerTokens.summaryAttr)\(HarnessTokens.escapeXML(neighbor.summaryText))\(ContextGraphScannerTokens.filesAttr)\(neighbor.sourceFiles.count)\(ContextGraphScannerTokens.itemSelfClose)"
            )
        }

        lines.append(AgentToolTokens.projectContextSliceCloseTag)
        return lines.joined(separator: AgentToolTokens.newlineString)
    }

    // MARK: - Приватные алгоритмы обхода и расчёта веса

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
            let summariesWeight = snapshot.orderedNodes.reduce(0) { sum, candidate in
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

    private static func collectDirectModuleNeighbors(
        for root: ContextGraphNodeDescriptor,
        snapshot: ContextGraphSnapshot
    ) -> [ContextGraphNodeDescriptor] {
        var modules: [ContextGraphNodeDescriptor] = []
        var seen: Set<String> = []
        for edge in root.relations {
            guard let targetID = edge.resolvedNodeID,
                  let targetNode = snapshot.nodesByID[targetID],
                  targetNode.kind == .module,
                  seen.insert(targetNode.id).inserted else {
                continue
            }
            modules.append(targetNode)
        }
        for candidate in snapshot.orderedNodes where candidate.kind == .module && !seen.contains(candidate.id) {
            if candidate.relations.contains(where: { $0.resolvedNodeID == root.id }) {
                seen.insert(candidate.id)
                modules.append(candidate)
            }
        }
        return modules
    }

    private static func collectNodes(
        root: ContextGraphNodeDescriptor,
        depth: Int,
        snapshot: ContextGraphSnapshot
    ) -> [ContextGraphNodeDescriptor] {
        guard depth > 0 else { return [root] }
        var result = [root]
        var visited: Set<String> = [root.id]
        var currentLevel = [root]

        for _ in 1...depth {
            var nextLevel: [ContextGraphNodeDescriptor] = []
            for node in currentLevel {
                for edge in node.relations {
                    guard let targetID = edge.resolvedNodeID,
                          !visited.contains(targetID),
                          let targetNode = snapshot.nodesByID[targetID] else {
                        continue
                    }
                    visited.insert(targetID)
                    result.append(targetNode)
                    nextLevel.append(targetNode)
                }
            }
            currentLevel = nextLevel
        }
        return result
    }
}
