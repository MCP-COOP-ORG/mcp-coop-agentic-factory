// ABOUTME: EngineRuntime/Execution/Tools/QueryContextToolExecutor.swift
// ROLE: Исполнитель нативного инструмента query_context для выборки срезов графа .context/, AST-символов и TechStack.
// BOUNDARIES: Работает исключительно по in-memory снимку ContextGraphSnapshot без дискового I/O.
// CONTEXT: Модуль EngineRuntime (Execution) пакета AgenticFactoryKit.

package import Domain
import EngineContext
import Foundation
import SystemHarness

/// Исполнитель запросов к графу контекста в оперативной памяти (`query_context`).
package struct QueryContextToolExecutor: AgentToolExecuting, Sendable {
    private enum Tokens: Sendable {
        static let noContextMessage = "No in-memory .context/ graph found in workspace."
        static let nodeNotFoundPrefix = "Context node not found for identifier: "
        static let outOfScopeNodePrefix = "Context node is outside this subagent's scoped .context/ boundary: "
        static let outOfScopeAllowedInfix = ". Allowed scoped seed nodes: "
        static let outOfScopeEmptySeedsNotice = "none (ask Orchestrator to pass target_context_nodes if additional context nodes are needed)."
        static let scopedRootID = "scoped"
        static let scopedEmptyNotice = "  <scoped_notice>No target_context_nodes were scoped for this subagent turn.</scoped_notice>"
        static let rootAttr = " root=\""
        static let closeQuote = "\">"
        static let defaultIndexRoot = ContextGraphTokens.indexNodeDefaultID
        static let untrackedOpen = "  <untracked_files>"
        static let untrackedClose = "  </untracked_files>"
        static let unindexedOpen = "  <unindexed_nodes>"
        static let unindexedClose = "  </unindexed_nodes>"
        static let fileItemPrefix = "    <file path=\""
        static let itemSelfClose = "\" />"
        static let unindexedNodePrefix = "    <node id=\""
        static let indexNodePrefix = "  <node id=\""
        static let kindAttr = "\" kind=\""
        static let layerAttr = "\" layer=\""
        static let titleAttr = "\" title=\""
        static let categoryAttr = "\" category=\""
        static let defaultTOCInstruction = "Use query_context(node_id, depth) to inspect architectural modules, contracts, decisions, and Swift AST signatures on demand."
        static let minScopedDepth = 0
        static let firstHopIndex = 1
    }

    package let kind: AgentToolKind = .queryContext

    package init() {}

    package func execute(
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
                    AgentToolArgumentDecoder.optionalInt(AgentToolTokens.depthParam, in: args)
                        ?? ContextGraphTokens.defaultQueryDepth
                )
            )
            let includeAST = AgentToolArgumentDecoder.optionalBool(
                AgentToolTokens.includeASTParam,
                in: args,
                default: true
            )

            if let scopedSeeds = context.scopedContextNodeIDs {
                let maxScopedDepth = min(
                    ContextGraphTokens.maxQueryDepth,
                    max(Tokens.minScopedDepth, context.maxScopedContextDepth ?? ContextGraphTokens.defaultQueryDepth)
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
                return executeNodeQuery(
                    callID: callID,
                    nodeID: nodeID,
                    depth: requestedDepth,
                    includeAST: includeAST,
                    snapshot: snapshot
                )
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
                    "\(Tokens.indexNodePrefix)\(HarnessTokens.escapeXML(node.id))\(Tokens.kindAttr)\(node.kind.rawValue)\(Tokens.layerAttr)\(node.layer.rawValue)\(Tokens.titleAttr)\(HarnessTokens.escapeXML(node.title))\(Tokens.itemSelfClose)"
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
                : seedNodes.map(\.id).joined(separator: HarnessTokens.commaSeparator)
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
        var lines: [String] = [
            "\(AgentToolTokens.projectContextSliceOpenTagPrefix)\(Tokens.rootAttr)\(Tokens.defaultIndexRoot)\(Tokens.closeQuote)"
        ]
        if !snapshot.techStack.isEmpty {
            lines.append(TechStackTokens.xmlTechStackOpenTag)
            for item in snapshot.techStack {
                lines.append(
                    "\(TechStackTokens.xmlItemPrefix)\(HarnessTokens.escapeXML(item.id))\(TechStackTokens.xmlNameAttr)\(HarnessTokens.escapeXML(item.name))\(Tokens.categoryAttr)\(item.category.rawValue)\(TechStackTokens.xmlEvidenceAttr)\(HarnessTokens.escapeXML(item.evidenceSummary))\(Tokens.itemSelfClose)"
                )
            }
            lines.append(TechStackTokens.xmlTechStackCloseTag)
        }
        for node in snapshot.orderedNodes {
            lines.append(
                "\(Tokens.indexNodePrefix)\(HarnessTokens.escapeXML(node.id))\(Tokens.kindAttr)\(node.kind.rawValue)\(Tokens.layerAttr)\(node.layer.rawValue)\(Tokens.titleAttr)\(HarnessTokens.escapeXML(node.title))\(Tokens.itemSelfClose)"
            )
        }
        if !snapshot.untrackedSwiftRelativePaths.isEmpty {
            lines.append(Tokens.untrackedOpen)
            for path in snapshot.untrackedSwiftRelativePaths {
                lines.append("\(Tokens.fileItemPrefix)\(HarnessTokens.escapeXML(path))\(Tokens.itemSelfClose)")
            }
            lines.append(Tokens.untrackedClose)
        }
        if !snapshot.unindexedNodeIDs.isEmpty {
            lines.append(Tokens.unindexedOpen)
            for id in snapshot.unindexedNodeIDs {
                lines.append("\(Tokens.unindexedNodePrefix)\(HarnessTokens.escapeXML(id))\(Tokens.itemSelfClose)")
            }
            lines.append(Tokens.unindexedClose)
        }
        lines.append(AgentToolTokens.projectContextSliceCloseTag)
        return successResult(callID: callID, content: lines.joined(separator: AgentToolTokens.newlineString))
    }

    private func executeNodeQuery(
        callID: String,
        nodeID: String,
        depth: Int,
        includeAST: Bool,
        snapshot: ContextGraphSnapshot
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

    /// Формирует структурированный XML-ответ среза графа контекста для указанного целевого узла.
    package static func formatSliceResponse(
        target targetNode: ContextGraphNodeDescriptor,
        snapshot: ContextGraphSnapshot,
        depth: Int = ContextGraphTokens.defaultQueryDepth,
        includeAST: Bool = true,
        allowedNeighborIDs: Set<String>? = nil
    ) -> String {
        ContextGraphTokenEstimator.formatSliceXML(
            target: targetNode,
            snapshot: snapshot,
            depth: depth,
            includeAST: includeAST,
            allowedNeighborIDs: allowedNeighborIDs
        )
    }

    /// Формирует компактную XML-шапку `<context_graph_index>` для включения в системный промпт.
    package static func buildSystemPromptIndexBlock(
        from snapshot: ContextGraphSnapshot,
        tocInstruction: String? = nil
    ) -> String {
        snapshot.systemPromptIndexXMLBlock(tocInstruction: tocInstruction ?? Tokens.defaultTOCInstruction)
    }

    package static func escapeXML(_ text: String) -> String {
        HarnessTokens.escapeXML(text)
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
        guard maxDepth > Tokens.minScopedDepth else {
            return (seedNodes, allowedIDs)
        }

        var frontier = seedNodes
        for _ in Tokens.firstHopIndex...maxDepth {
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
}
