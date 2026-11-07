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
        static let contextNodePrefix = "  <context_node id=\""
        static let issueOpenPrefix = "      <issue severity=\"", issueClose = "</issue>"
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
            let depth = min(ContextGraphTokens.maxQueryDepth, max(ContextGraphTokens.minQueryDepth,
                AgentToolArgumentDecoder.optionalInt(AgentToolTokens.depthParam, in: args) ?? ContextGraphTokens.defaultQueryDepth))
            let includeAST = AgentToolArgumentDecoder.optionalBool(AgentToolTokens.includeASTParam, in: args, default: true)

            if let nodeID = rawNodeID, !nodeID.isEmpty {
                return executeNodeQuery(callID: callID, nodeID: nodeID, depth: depth, includeAST: includeAST, snapshot: snapshot)
            }
            return executeIndexQuery(callID: callID, snapshot: snapshot)
        }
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
        let nodes = collectNodes(root: targetNode, depth: depth, snapshot: snapshot)
        var lines: [String] = ["\(AgentToolTokens.projectContextSliceOpenTagPrefix)\(Tokens.rootAttr)\(targetNode.id)\(Tokens.depthAttr)\(depth)\(Tokens.closeQuote)"]
        if !targetNode.sourceFiles.isEmpty {
            lines.append(Tokens.targetSourceFilesOpen)
            for file in targetNode.sourceFiles {
                let suffix = targetNode.missingSourceFiles.contains(file) ? ContextGraphTokens.missingFileSuffix : ""
                lines.append("\(Tokens.fileItemPrefix)\(file)\(suffix)\(Tokens.itemSelfClose)")
            }
            lines.append(Tokens.targetSourceFilesClose)
        }
        if includeAST && !targetNode.astSymbols.isEmpty {
            lines.append(Tokens.astSymbolsOpen)
            for symbol in targetNode.astSymbols { lines.append("\(Tokens.indentFourSpaces)\(symbol.formattedSignature)") }
            lines.append(Tokens.astSymbolsClose)
        }
        for node in nodes {
            lines.append("\(Tokens.contextNodePrefix)\(node.id)\(Tokens.typeAttr)\(node.kind.rawValue)\(Tokens.layerAttr)\(node.layer.rawValue)\(Tokens.closeQuote)")
            lines.append(node.markdownBody)
            if !node.validationIssues.isEmpty {
                lines.append(Tokens.issuesOpen)
                for issue in node.validationIssues { lines.append("\(Tokens.issueOpenPrefix)\(issue.severity.rawValue)\(Tokens.closeQuote)\(issue.message)\(Tokens.issueClose)") }
                lines.append(Tokens.issuesClose)
            }
            lines.append(Tokens.contextNodeClose)
        }
        lines.append(AgentToolTokens.projectContextSliceCloseTag)
        return successResult(callID: callID, content: lines.joined(separator: AgentToolTokens.newlineString))
    }

    private func collectNodes(root: ContextGraphNodeDescriptor, depth: Int, snapshot: ContextGraphSnapshot) -> [ContextGraphNodeDescriptor] {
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
