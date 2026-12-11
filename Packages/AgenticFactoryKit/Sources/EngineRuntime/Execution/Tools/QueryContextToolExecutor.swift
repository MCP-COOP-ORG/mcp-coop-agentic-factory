// ABOUTME: EngineRuntime/Execution/Tools/QueryContextToolExecutor.swift
// ROLE: Исполнитель нативного инструмента query_context (3-ступенчатый прогрессивный зум графа знаний и изоляция субагентов).
// BOUNDARIES: Nonisolated-структура; работает исключительно по in-memory снимку ContextGraphSnapshot без дискового I/O и SwiftUI.
// CONTEXT: Регистрируется в AgentToolDispatcher для быстрого прогрессивного чтения архитектурного графа с дедупликацией в ToolOutputReadCacheStore.

package import Domain
import EngineContext
import Foundation
import SystemHarness

/// Исполнитель запросов к графу контекста в оперативной памяти (`query_context`, `SCHEMA.md v3.0`).
package struct QueryContextToolExecutor: AgentToolExecuting, Sendable {
    private enum Tokens: Sendable {
        static let noContextMessage = "No in-memory .context/ graph found in workspace."
        static let nodeNotFoundPrefix = "Context node not found for identifier: "
        static let outOfScopeNodePrefix = "Context node is outside this subagent's scoped .context/ boundary: "
        static let outOfScopeAllowedInfix = ". Allowed scoped seed nodes: "
        static let outOfScopeEmptySeedsNotice = "none (ask Orchestrator to pass target_context_nodes if additional context nodes are needed)."
        static let scopedRootID = "scoped"
        static let scopedEmptyNotice = "  <scoped_notice>No target_context_nodes were scoped for this subagent turn.</scoped_notice>"
        static let defaultIndexRoot = ContextGraphTokens.indexNodeDefaultID
        static let untrackedOpen = "  <untracked_files>"
        static let untrackedClose = "  </untracked_files>"
        static let unindexedOpen = "  <unindexed_nodes>"
        static let unindexedClose = "  </unindexed_nodes>"
        static let unindexedNodePrefix = "    <node id=\""
        static let depthAttr = "\" tree_depth=\""
        static let categoryAttr = "\" category=\""
        static let steeringFrozenNodePrefix = "Context node is frozen by mission steering scope and cannot be queried: "
        static let steeringOutOfScopeNodePrefix = "Context node is outside active mission steering scope: "
        static let minScopedDepth = 0
    }

    private struct QueryParameters {
        let rawNodeID: String?
        let requestedDepth: Int
        let includeAST: Bool
    }

    private struct SteeringContextFilter {
        let scope: ContextSteeringScope?
        let frozenNodeIDs: Set<String>
        let allowedNodeIDs: Set<String>?

        init(scope: ContextSteeringScope?, snapshot: ContextGraphSnapshot) {
            self.scope = scope
            self.frozenNodeIDs = scope?.resolvedFrozenNodeIDs(in: snapshot) ?? []
            self.allowedNodeIDs = scope?.resolvedScopedContextNodeIDs(in: snapshot)
        }

        func isNodeAllowed(_ nodeID: String) -> Bool {
            !frozenNodeIDs.contains(nodeID) && (allowedNodeIDs?.contains(nodeID) ?? true)
        }
    }

    package let kind: AgentToolKind = .queryContext

    package init() {}

    package func execute(
        callID: String,
        argumentsJSON: String,
        context: AgentToolExecutionContext
    ) async -> AgentToolResult {
        await withDecodedArguments(callID: callID,
                                   argumentsJSON: argumentsJSON) { args throws(AgentToolValidationError) in
            executeDecodedQuery(callID: callID, args: args, context: context)
        }
    }

    private func executeDecodedQuery(
        callID: String,
        args: [String: Any],
        context: AgentToolExecutionContext
    ) -> AgentToolResult {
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

        let params = QueryParameters(
            rawNodeID: rawNodeID,
            requestedDepth: requestedDepth,
            includeAST: includeAST
        )
        let steeringFilter = SteeringContextFilter(scope: context.steeringScope, snapshot: snapshot)

        if let scopedSeeds = context.scopedContextNodeIDs {
            return executeScopedQuery(
                callID: callID,
                scopedSeeds: scopedSeeds,
                params: params,
                steeringFilter: steeringFilter,
                context: context
            )
        }

        if let nodeID = rawNodeID, !nodeID.isEmpty {
            return executeNodeQuery(
                callID: callID,
                nodeID: nodeID,
                depth: requestedDepth,
                includeAST: includeAST,
                steeringFilter: steeringFilter,
                snapshot: snapshot
            )
        }
        return executeIndexQuery(callID: callID, snapshot: snapshot, steeringFilter: steeringFilter)
    }

    private func executeScopedQuery(
        callID: String,
        scopedSeeds: Set<String>,
        params: QueryParameters,
        steeringFilter: SteeringContextFilter,
        context: AgentToolExecutionContext
    ) -> AgentToolResult {
        let snapshot = context.contextGraphSnapshot
        let maxScopedDepth = min(
            ContextGraphTokens.maxQueryDepth,
            max(Tokens.minScopedDepth, context.maxScopedContextDepth ?? ContextGraphTokens.defaultQueryDepth)
        )
        let clampedDepth = min(params.requestedDepth, maxScopedDepth)
        let boundary = Self.resolveScopedBoundary(
            seedIdentifiers: scopedSeeds,
            maxDepth: maxScopedDepth,
            snapshot: snapshot,
            steeringFilter: steeringFilter
        )
        if let nodeID = params.rawNodeID, !nodeID.isEmpty {
            return executeScopedNodeQuery(
                callID: callID,
                nodeID: nodeID,
                depth: clampedDepth,
                includeAST: params.includeAST,
                boundary: boundary,
                snapshot: snapshot
            )
        }
        return executeScopedIndexQuery(callID: callID, seedNodes: boundary.seedNodes)
    }

    private func executeScopedIndexQuery(
        callID: String,
        seedNodes: [ContextGraphNodeDescriptor]
    ) -> AgentToolResult {
        var lines = [
            "\(AgentToolTokens.projectContextSliceOpenTagPrefix)\(ContextGraphXMLTokens.rootAttr)\(Tokens.scopedRootID)\(ContextGraphXMLTokens.closeQuote)"
        ]
        if seedNodes.isEmpty {
            lines.append(Tokens.scopedEmptyNotice)
        } else {
            for node in seedNodes {
                lines.append(
                    "\(ContextGraphXMLTokens.nodePrefix)\(HarnessTokens.escapeXML(node.id))\(ContextGraphXMLTokens.kindAttr)\(node.kind.rawValue)\(ContextGraphXMLTokens.layerAttr)\(node.layer.rawValue)\(Tokens.depthAttr)\(node.treeDepth)\(ContextGraphXMLTokens.titleAttr)\(HarnessTokens.escapeXML(node.title))\(ContextGraphXMLTokens.itemSelfClose)"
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
        boundary: (seedNodes: [ContextGraphNodeDescriptor], allowedNodeIDs: Set<String>),
        snapshot: ContextGraphSnapshot
    ) -> AgentToolResult {
        guard let targetNode = snapshot.resolveNode(matching: nodeID) else {
            return errorResult(callID: callID, content: "\(Tokens.nodeNotFoundPrefix)\(nodeID)")
        }
        guard boundary.allowedNodeIDs.contains(targetNode.id) else {
            let allowedSeedsLabel = boundary.seedNodes.isEmpty
                ? Tokens.outOfScopeEmptySeedsNotice
                : boundary.seedNodes.map(\.id).joined(separator: HarnessTokens.commaSeparator)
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
            allowedNeighborIDs: boundary.allowedNodeIDs
        )
        return successResult(callID: callID, content: content)
    }

    private func executeIndexQuery(
        callID: String,
        snapshot: ContextGraphSnapshot,
        steeringFilter: SteeringContextFilter
    ) -> AgentToolResult {
        var lines = [
            "\(AgentToolTokens.projectContextSliceOpenTagPrefix)\(ContextGraphXMLTokens.rootAttr)\(Tokens.defaultIndexRoot)\(ContextGraphXMLTokens.closeQuote)"
        ]
        if !snapshot.techStack.isEmpty {
            lines.append(TechStackTokens.xmlTechStackOpenTag)
            for item in snapshot.techStack {
                lines.append(
                    "\(TechStackTokens.xmlItemPrefix)\(HarnessTokens.escapeXML(item.id))\(TechStackTokens.xmlNameAttr)\(HarnessTokens.escapeXML(item.name))\(Tokens.categoryAttr)\(item.category.rawValue)\(TechStackTokens.xmlEvidenceAttr)\(HarnessTokens.escapeXML(item.evidenceSummary))\(ContextGraphXMLTokens.itemSelfClose)"
                )
            }
            lines.append(TechStackTokens.xmlTechStackCloseTag)
        }
        for node in snapshot.orderedNodes where steeringFilter.isNodeAllowed(node.id) {
            lines.append(
                "\(ContextGraphXMLTokens.nodePrefix)\(HarnessTokens.escapeXML(node.id))\(ContextGraphXMLTokens.kindAttr)\(node.kind.rawValue)\(ContextGraphXMLTokens.layerAttr)\(node.layer.rawValue)\(Tokens.depthAttr)\(node.treeDepth)\(ContextGraphXMLTokens.titleAttr)\(HarnessTokens.escapeXML(node.title))\(ContextGraphXMLTokens.itemSelfClose)"
            )
        }
        let visibleUntracked = snapshot.untrackedSwiftRelativePaths.filter {
            steeringFilter.scope?.isReadAllowed(relativePath: $0, in: snapshot) ?? true
        }
        if !visibleUntracked.isEmpty {
            lines.append(Tokens.untrackedOpen)
            for path in visibleUntracked {
                lines
                    .append(
                        "\(ContextGraphXMLTokens.fileItemPrefix)\(HarnessTokens.escapeXML(path))\(ContextGraphXMLTokens.itemSelfClose)"
                    )
            }
            lines.append(Tokens.untrackedClose)
        }
        let visibleUnindexed = snapshot.unindexedNodeIDs.filter { steeringFilter.isNodeAllowed($0) }
        if !visibleUnindexed.isEmpty {
            lines.append(Tokens.unindexedOpen)
            for id in visibleUnindexed {
                lines
                    .append(
                        "\(Tokens.unindexedNodePrefix)\(HarnessTokens.escapeXML(id))\(ContextGraphXMLTokens.itemSelfClose)"
                    )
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
        steeringFilter: SteeringContextFilter,
        snapshot: ContextGraphSnapshot
    ) -> AgentToolResult {
        guard let targetNode = snapshot.resolveNode(matching: nodeID) else {
            return errorResult(callID: callID, content: "\(Tokens.nodeNotFoundPrefix)\(nodeID)")
        }
        if steeringFilter.frozenNodeIDs.contains(targetNode.id) {
            return errorResult(callID: callID, content: "\(Tokens.steeringFrozenNodePrefix)\(targetNode.id)")
        }
        if let allowedNodeIDs = steeringFilter.allowedNodeIDs, !allowedNodeIDs.contains(targetNode.id) {
            return errorResult(callID: callID, content: "\(Tokens.steeringOutOfScopeNodePrefix)\(targetNode.id)")
        }
        let content = Self.formatSliceResponse(
            target: targetNode,
            snapshot: snapshot,
            depth: depth,
            includeAST: includeAST,
            allowedNeighborIDs: steeringFilter.allowedNodeIDs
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

    private static func resolveScopedBoundary(
        seedIdentifiers: Set<String>,
        maxDepth: Int,
        snapshot: ContextGraphSnapshot,
        steeringFilter: SteeringContextFilter
    ) -> (seedNodes: [ContextGraphNodeDescriptor], allowedNodeIDs: Set<String>) {
        var resolvedSeedIDs = Set<String>()
        for rawSeed in seedIdentifiers {
            if let resolved = snapshot.resolveNode(matching: rawSeed),
               steeringFilter.isNodeAllowed(resolved.id) {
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
        let reachable = ContextGraphTokenEstimator.collectReachableNodes(
            seeds: seedNodes,
            maxDepth: maxDepth,
            snapshot: snapshot
        )
        let allowed = Set(reachable.map(\.id).filter { steeringFilter.isNodeAllowed($0) })
        return (seedNodes, allowed)
    }
}
