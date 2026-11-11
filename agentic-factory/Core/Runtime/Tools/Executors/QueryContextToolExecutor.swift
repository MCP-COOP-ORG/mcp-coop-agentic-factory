//
//  QueryContextToolExecutor.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/Tools/Executors
//  Исполнитель нативного инструмента query_context(node_id?, depth?, include_ast?) для выборки срезов графа контекста и TechStack из RAM (SDD AC-7 / SRP / OCP / Sendable / Zero Magic)
//

import Foundation

/// Исполнитель запросов к графу контекста в оперативной памяти (`query_context` — `AC-7`).
nonisolated public struct QueryContextToolExecutor: AgentToolExecuting, Sendable {
    nonisolated private enum Tokens: Sendable {
        static let noContextMessage = "No in-memory .context/ graph found in workspace."
        static let nodeNotFoundPrefix = "Context node not found for identifier: "
        static let outOfScopeNodePrefix = "Context node is outside this subagent's scoped .context/ boundary: "
        static let outOfScopeAllowedInfix = ". Allowed scoped seed nodes: "
        static let outOfScopeEmptySeedsNotice = "none (ask Orchestrator to pass target_context_nodes if additional context nodes are needed)."
        static let scopedRootID = "scoped"
        static let scopedEmptyNotice = "  <scoped_notice>No target_context_nodes were scoped for this subagent turn.</scoped_notice>"
        static let commaSeparator = ", "
        static let rootAttr = " root=\"", depthAttr = "\" depth=\"", closeQuote = "\">"
        static let defaultIndexRoot = ContextGraphTokens.indexNodeDefaultID
        static let targetSourceFilesOpen = "  <target_source_files>", targetSourceFilesClose = "  </target_source_files>"
        static let astSymbolsOpen = "  <ast_symbols>", astSymbolsClose = "  </ast_symbols>"
        static let untrackedOpen = "  <untracked_files>", untrackedClose = "  </untracked_files>"
        static let unindexedOpen = "  <unindexed_nodes>", unindexedClose = "  </unindexed_nodes>"
        static let issuesOpen = "    <validation_issues>", issuesClose = "    </validation_issues>"
        static let contextNodeClose = "  </context_node>"
        static let indentFourSpaces = "    "
        static let fileItemPrefix = "    <file path=\"", itemSelfClose = "\" />"
        static let unindexedNodePrefix = "    <node id=\""
        static let indexNodePrefix = "  <node id=\"", kindAttr = "\" kind=\"", typeAttr = "\" type=\"", layerAttr = "\" layer=\"", titleAttr = "\" title=\""
        static let neighborNodePrefix = "  <neighbor_node id=\"", summaryAttr = "\" summary=\"", filesAttr = "\" files=\""
        static let contextNodePrefix = "  <context_node id=\""
        static let issueOpenPrefix = "      <issue severity=\"", issueClose = "</issue>"
        static let maxPropagatedASTSymbols: Int = 60
    }

    public let kind: AgentToolKind = .queryContext
    public init() {}

    public func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await withDecodedArguments(callID: callID, argumentsJSON: argumentsJSON) { args throws(AgentToolValidationError) in
            let snapshot = context.contextGraphSnapshot
            guard !snapshot.isEmpty else {
                return successResult(callID: callID, content: Tokens.noContextMessage)
            }
            let rawNodeID = AgentToolArgumentDecoder.optionalString(AgentToolTokens.nodeIDParam, in: args)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let requestedDepth = min(
                ContextGraphTokens.maxQueryDepth,
                max(
                    ContextGraphTokens.minQueryDepth,
                    AgentToolArgumentDecoder.optionalInt(AgentToolTokens.depthParam, in: args) ?? ContextGraphTokens.defaultQueryDepth
                )
            )
            let includeAST = AgentToolArgumentDecoder.optionalBool(AgentToolTokens.includeASTParam, in: args, default: true)

            if let scopedSeeds = context.scopedContextNodeIDs {
                let maxScopedDepth = min(
                    ContextGraphTokens.maxQueryDepth,
                    max(0, context.maxScopedContextDepth ?? ContextGraphTokens.defaultQueryDepth)
                )
                let clampedDepth = min(requestedDepth, maxScopedDepth)
                let (seedNodes, allowedNodeIDs) = Self.resolveScopedBoundary(
                    seedIdentifiers: scopedSeeds,
                    maxDepth: maxScopedDepth,
                    snapshot: snapshot
                )
                if let nodeID = rawNodeID, !nodeID.isEmpty {
                    return executeScopedNodeQuery(
                        callID: callID,
                        nodeID: nodeID,
                        depth: clampedDepth,
                        includeAST: includeAST,
                        seedNodes: seedNodes,
                        allowedNodeIDs: allowedNodeIDs,
                        snapshot: snapshot
                    )
                }
                return executeScopedIndexQuery(callID: callID, seedNodes: seedNodes)
            }

            if let nodeID = rawNodeID, !nodeID.isEmpty {
                return executeNodeQuery(callID: callID, nodeID: nodeID, depth: requestedDepth, includeAST: includeAST, snapshot: snapshot)
            }
            return executeIndexQuery(callID: callID, snapshot: snapshot)
        }
    }

    private func executeScopedIndexQuery(
        callID: String,
        seedNodes: [ContextGraphNodeDescriptor]
    ) -> AgentToolResult {
        var lines: [String] = [
            "\(AgentToolTokens.projectContextSliceOpenTagPrefix)\(Tokens.rootAttr)\(Tokens.scopedRootID)\(Tokens.closeQuote)"
        ]
        if seedNodes.isEmpty {
            lines.append(Tokens.scopedEmptyNotice)
        } else {
            for node in seedNodes {
                lines.append(
                    "\(Tokens.indexNodePrefix)\(node.id)\(Tokens.kindAttr)\(node.kind.rawValue)\(Tokens.layerAttr)\(node.layer.rawValue)\(Tokens.titleAttr)\(node.title)\(Tokens.itemSelfClose)"
                )
            }
        }
        lines.append(AgentToolTokens.projectContextSliceCloseTag)
        return successResult(callID: callID, content: lines.joined(separator: AgentToolTokens.newlineString))
    }

    private func executeScopedNodeQuery(
        callID: String,
        nodeID: String,
        depth: Int,
        includeAST: Bool,
        seedNodes: [ContextGraphNodeDescriptor],
        allowedNodeIDs: Set<String>,
        snapshot: ContextGraphSnapshot
    ) -> AgentToolResult {
        guard let targetNode = snapshot.resolveNode(matching: nodeID) else {
            return errorResult(callID: callID, content: "\(Tokens.nodeNotFoundPrefix)\(nodeID)")
        }
        guard allowedNodeIDs.contains(targetNode.id) else {
            let allowedSeedsLabel = seedNodes.isEmpty
                ? Tokens.outOfScopeEmptySeedsNotice
                : seedNodes.map(\.id).joined(separator: Tokens.commaSeparator)
            return errorResult(
                callID: callID,
                content: "\(Tokens.outOfScopeNodePrefix)\(targetNode.id)\(Tokens.outOfScopeAllowedInfix)\(allowedSeedsLabel)"
            )
        }
        let content = Self.formatSliceResponse(
            target: targetNode,
            snapshot: snapshot,
            depth: depth,
            includeAST: includeAST,
            allowedNeighborIDs: allowedNodeIDs
        )
        return successResult(callID: callID, content: content)
    }

    private func executeIndexQuery(callID: String, snapshot: ContextGraphSnapshot) -> AgentToolResult {
        var lines: [String] = ["\(AgentToolTokens.projectContextSliceOpenTagPrefix)\(Tokens.rootAttr)\(Tokens.defaultIndexRoot)\(Tokens.closeQuote)"]
        if !snapshot.techStack.isEmpty {
            lines.append(TechStackTokens.xmlTechStackOpenTag)
            for item in snapshot.techStack {
                lines.append("\(TechStackTokens.xmlItemPrefix)\(item.id)\(TechStackTokens.xmlNameAttr)\(item.name)\(TechStackTokens.xmlCategoryAttr)\(item.category.rawValue)\(TechStackTokens.xmlEvidenceAttr)\(item.evidenceSummary)\(TechStackTokens.xmlItemSelfClose)")
            }
            lines.append(TechStackTokens.xmlTechStackCloseTag)
        }
        for node in snapshot.orderedNodes {
            lines.append("\(Tokens.indexNodePrefix)\(node.id)\(Tokens.kindAttr)\(node.kind.rawValue)\(Tokens.layerAttr)\(node.layer.rawValue)\(Tokens.titleAttr)\(node.title)\(Tokens.itemSelfClose)")
        }
        if !snapshot.untrackedSwiftRelativePaths.isEmpty {
            lines.append(Tokens.untrackedOpen)
            for path in snapshot.untrackedSwiftRelativePaths { lines.append("\(Tokens.fileItemPrefix)\(path)\(Tokens.itemSelfClose)") }
            lines.append(Tokens.untrackedClose)
        }
        if !snapshot.unindexedNodeIDs.isEmpty {
            lines.append(Tokens.unindexedOpen)
            for id in snapshot.unindexedNodeIDs { lines.append("\(Tokens.unindexedNodePrefix)\(id)\(Tokens.itemSelfClose)") }
            lines.append(Tokens.unindexedClose)
        }
        lines.append(AgentToolTokens.projectContextSliceCloseTag)
        return successResult(callID: callID, content: lines.joined(separator: AgentToolTokens.newlineString))
    }

    private func executeNodeQuery(
        callID: String, nodeID: String, depth: Int, includeAST: Bool, snapshot: ContextGraphSnapshot
    ) -> AgentToolResult {
        guard let targetNode = snapshot.resolveNode(matching: nodeID) else {
            return errorResult(callID: callID, content: "\(Tokens.nodeNotFoundPrefix)\(nodeID)")
        }
        let content = Self.formatSliceResponse(
            target: targetNode,
            snapshot: snapshot,
            depth: depth,
            includeAST: includeAST
        )
        return successResult(callID: callID, content: content)
    }

    /// Формирует структурированный XML-ответ среза графа контекста для указанного целевого узла (`AC-1`, `AC-7`, `AC-10`).
    public static func formatSliceResponse(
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
                for sym in mod.astSymbols where effectiveASTSymbols.count < Tokens.maxPropagatedASTSymbols {
                    effectiveASTSymbols.append(sym)
                }
            }
        }

        var lines: [String] = ["\(AgentToolTokens.projectContextSliceOpenTagPrefix)\(Tokens.rootAttr)\(targetNode.id)\(Tokens.depthAttr)\(depth)\(Tokens.closeQuote)"]
        if !effectiveSourceFiles.isEmpty {
            lines.append(Tokens.targetSourceFilesOpen)
            for file in effectiveSourceFiles {
                let suffix = targetNode.missingSourceFiles.contains(file) ? ContextGraphTokens.missingFileSuffix : ""
                lines.append("\(Tokens.fileItemPrefix)\(file)\(suffix)\(Tokens.itemSelfClose)")
            }
            lines.append(Tokens.targetSourceFilesClose)
        }
        if includeAST && !effectiveASTSymbols.isEmpty {
            lines.append(Tokens.astSymbolsOpen)
            for symbol in effectiveASTSymbols {
                lines.append("\(Tokens.indentFourSpaces)\(symbol.formattedSignature)")
            }
            lines.append(Tokens.astSymbolsClose)
        }

        // Полный текст выводится только для самого запрошенного корневого узла (экономия токенов)
        lines.append("\(Tokens.contextNodePrefix)\(targetNode.id)\(Tokens.typeAttr)\(targetNode.kind.rawValue)\(Tokens.layerAttr)\(targetNode.layer.rawValue)\(Tokens.closeQuote)")
        lines.append(targetNode.markdownBody)
        if !targetNode.validationIssues.isEmpty {
            lines.append(Tokens.issuesOpen)
            for issue in targetNode.validationIssues {
                lines.append("\(Tokens.issueOpenPrefix)\(issue.severity.rawValue)\(Tokens.closeQuote)\(issue.message)\(Tokens.issueClose)")
            }
            lines.append(Tokens.issuesClose)
        }
        lines.append(Tokens.contextNodeClose)

        // Для соседних узлов выводятся только компактные 1-строчные резюме без склейки их полных markdown-тел
        for neighbor in neighborNodes {
            lines.append("\(Tokens.neighborNodePrefix)\(neighbor.id)\(Tokens.typeAttr)\(neighbor.kind.rawValue)\(Tokens.layerAttr)\(neighbor.layer.rawValue)\(Tokens.titleAttr)\(neighbor.title)\(Tokens.summaryAttr)\(neighbor.summaryText)\(Tokens.filesAttr)\(neighbor.sourceFiles.count)\(Tokens.itemSelfClose)")
        }

        lines.append(AgentToolTokens.projectContextSliceCloseTag)
        return lines.joined(separator: AgentToolTokens.newlineString)
    }

    /// Формирует компактную XML-шапку `<context_graph_index>` для включения в системный промпт (`AC-1`, `AC-6`).
    public static func buildSystemPromptIndexBlock(from snapshot: ContextGraphSnapshot) -> String {
        guard !snapshot.isEmpty else { return "" }
        var lines: [String] = [
            AgentToolTokens.contextGraphIndexOpenTag,
            SystemHarnessTokens.contextIndexTOCInstruction
        ]
        if !snapshot.techStack.isEmpty {
            let names = snapshot.techStack.map { escapeXML($0.name) }.joined(separator: TechStackTokens.commaSeparator)
            lines.append("\(TechStackTokens.xmlTechStackSummaryPrefix)\(names)\(TechStackTokens.xmlTechStackSummarySuffix)")
        }
        for node in snapshot.orderedNodes {
            let status: String = switch node.worstValidationStatus {
            case .error: "ERROR"
            case .warning: "WARN"
            case .none: "OK"
            }
            lines.append("  <node id=\"\(node.id)\" kind=\"\(node.kind.rawValue)\" layer=\"\(node.layer.rawValue)\" title=\"\(escapeXML(node.title))\" files=\"\(node.sourceFiles.count)\" status=\"\(status)\" />")
        }
        lines.append(AgentToolTokens.contextGraphIndexCloseTag)
        return lines.joined(separator: AgentToolTokens.newlineString)
    }

    public static func escapeXML(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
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
                  seen.insert(targetNode.id).inserted else { continue }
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

    private static func resolveScopedBoundary(
        seedIdentifiers: Set<String>,
        maxDepth: Int,
        snapshot: ContextGraphSnapshot
    ) -> (seedNodes: [ContextGraphNodeDescriptor], allowedNodeIDs: Set<String>) {
        var resolvedSeedIDs = Set<String>()
        for rawSeed in seedIdentifiers {
            if let resolved = snapshot.resolveNode(matching: rawSeed) {
                resolvedSeedIDs.insert(resolved.id)
            }
        }

        var seedNodes: [ContextGraphNodeDescriptor] = []
        var visitedSeedIDs = Set<String>()
        for node in snapshot.orderedNodes where resolvedSeedIDs.contains(node.id) {
            if visitedSeedIDs.insert(node.id).inserted {
                seedNodes.append(node)
            }
        }
        for id in resolvedSeedIDs.sorted() where !visitedSeedIDs.contains(id) {
            if let node = snapshot.nodesByID[id] {
                visitedSeedIDs.insert(id)
                seedNodes.append(node)
            }
        }

        guard !seedNodes.isEmpty else {
            return ([], [])
        }
        var allowedIDs = Set(seedNodes.map(\.id))
        guard maxDepth > 0 else {
            return (seedNodes, allowedIDs)
        }

        var frontier = seedNodes
        for _ in 1...maxDepth {
            var nextFrontier: [ContextGraphNodeDescriptor] = []
            for current in frontier {
                for edge in current.relations {
                    guard let targetID = edge.resolvedNodeID,
                          !allowedIDs.contains(targetID),
                          let neighbor = snapshot.nodesByID[targetID] else { continue }
                    allowedIDs.insert(targetID)
                    nextFrontier.append(neighbor)
                }
                for candidate in snapshot.orderedNodes where !allowedIDs.contains(candidate.id) {
                    if candidate.relations.contains(where: { $0.resolvedNodeID == current.id }) {
                        allowedIDs.insert(candidate.id)
                        nextFrontier.append(candidate)
                    }
                }
            }
            if nextFrontier.isEmpty {
                break
            }
            frontier = nextFrontier
        }
        return (seedNodes, allowedIDs)
    }

    private static func collectNodes(root: ContextGraphNodeDescriptor, depth: Int, snapshot: ContextGraphSnapshot) -> [ContextGraphNodeDescriptor] {
        guard depth > 0 else { return [root] }
        var result = [root], visited: Set<String> = [root.id], currentLevel = [root]
        for _ in 1...depth {
            var nextLevel: [ContextGraphNodeDescriptor] = []
            for node in currentLevel {
                for edge in node.relations {
                    guard let targetID = edge.resolvedNodeID, !visited.contains(targetID),
                          let targetNode = snapshot.nodesByID[targetID] else { continue }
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
