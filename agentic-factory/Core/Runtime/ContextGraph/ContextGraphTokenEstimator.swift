//
//  ContextGraphTokenEstimator.swift
//  MCP Coop: Agentic Factory
//  Core/Runtime/ContextGraph
//  Обогатитель срезов графа контекста .context/ оценками веса токенов (AC-1 / Progressive Disclosure / Zero Magic / Sendable)
//

import Foundation

/// Утилита детерминированного расчёта и обогащения графа контекста `.context/` метриками веса токенов (`AC-1`).
/// Рассчитывает:
/// - Вес самого `.md`-файла узла при прямом чтении (`read_file`).
/// - Вес среза графа при вызове `query_context(node_id, depth: 1, include_ast: true)`.
/// - Вес компактной XML-шапки `<context_graph_index>` в системном промпте.
/// - Суммарный вес всех файлов `.context/` при загрузке без прогрессивного раскрытия.
nonisolated public enum ContextGraphTokenEstimator: Sendable {
    /// Обогащает дескрипторы узлов и сводный слепок графа контекста оценками токенов.
    public static func enrich(
        snapshot: ContextGraphSnapshot,
        rawBytesByNodeID: [String: Int] = [:]
    ) -> ContextGraphSnapshot {
        guard !snapshot.isEmpty else { return snapshot }

        // 1. Обогащение корневого узла index.md
        let enrichedRootNode: ContextGraphNodeDescriptor?
        if let root = snapshot.rootIndexNode {
            enrichedRootNode = enrichNode(
                root,
                snapshot: snapshot,
                rawBytesByNodeID: rawBytesByNodeID
            )
        } else {
            enrichedRootNode = nil
        }

        // 2. Обогащение упорядоченного списка узлов
        let enrichedOrderedNodes = snapshot.orderedNodes.map { node in
            enrichNode(
                node,
                snapshot: snapshot,
                rawBytesByNodeID: rawBytesByNodeID
            )
        }

        var enrichedNodesByID = Dictionary(uniqueKeysWithValues: enrichedOrderedNodes.map { ($0.id, $0) })
        if let root = enrichedRootNode, enrichedNodesByID[root.id] == nil {
            enrichedNodesByID[root.id] = root
        }

        // 3. Вычисление агрегированных весов для слепка ContextGraphSnapshot
        let xmlBlock = QueryContextToolExecutor.buildSystemPromptIndexBlock(from: snapshot)
        let systemPromptIndexTokens = HarnessRuleParser.estimateTokens(for: xmlBlock)

        let indexMarkdownTokens = enrichedRootNode?.markdownTokens ?? 0
        let totalMarkdownTokens = indexMarkdownTokens + enrichedOrderedNodes.reduce(0) { sum, node in
            // Не дублируем корневой узел, если он уже входит в orderedNodes
            if node.id == enrichedRootNode?.id {
                return sum
            }
            return sum + node.markdownTokens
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

    // MARK: - Приватные методы оценки узла

    private static func enrichNode(
        _ node: ContextGraphNodeDescriptor,
        snapshot: ContextGraphSnapshot,
        rawBytesByNodeID: [String: Int]
    ) -> ContextGraphNodeDescriptor {
        // Оценка markdownTokens
        let markdownTokens: Int
        if let bytes = rawBytesByNodeID[node.id] {
            markdownTokens = HarnessRuleParser.estimateTokens(forByteCount: bytes)
        } else {
            let combined = [node.title, node.summaryText, node.markdownBody]
                .filter { !$0.isEmpty }
                .joined(separator: AgentToolTokens.newlineString)
            markdownTokens = HarnessRuleParser.estimateTokens(for: combined)
        }

        // Оценка querySliceTokens
        let querySliceTokens: Int
        if node.kind == .index {
            let summariesWeight = snapshot.orderedNodes.reduce(0) { sum, candidate in
                sum + HarnessRuleParser.estimateTokens(for: candidate.summaryText)
            }
            querySliceTokens = markdownTokens + summariesWeight
        } else {
            let sliceText = QueryContextToolExecutor.formatSliceResponse(
                target: node,
                snapshot: snapshot,
                depth: ContextGraphTokens.defaultQueryDepth,
                includeAST: true
            )
            let bodyTokens = HarnessRuleParser.estimateTokens(for: node.markdownBody)
            let sliceOverheadTokens = max(0, HarnessRuleParser.estimateTokens(for: sliceText) - bodyTokens)
            querySliceTokens = markdownTokens + sliceOverheadTokens
        }

        return node.withTokenEstimates(
            markdownTokens: markdownTokens,
            querySliceTokens: querySliceTokens
        )
    }
}
