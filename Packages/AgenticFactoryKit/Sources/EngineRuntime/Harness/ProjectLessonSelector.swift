// ABOUTME: EngineRuntime/Harness/ProjectLessonSelector.swift
// ROLE: Детерминированный селектор активных уроков проекта и рендерер XML-блока <project_learned_guardrails> для tail-инжекции.
// BOUNDARIES: Чистый Sendable без дискового I/O, сетевых вызовов и UI-зависимостей; исключает любые не-.active уроки.
// CONTEXT: Выбирает до 6 подтверждённых правил для хвоста contextSupplement с сохранением префиксного KV-кэша.

package import Domain
import Foundation

/// Детерминированный ранжировщик и XML-форматтер подтверждённых проектных уроков для хвоста промпта.
package struct ProjectLessonSelector: Sendable {
    package enum Tokens {
        package static let maxInjectedLessons: Int = 6
        static let openTag = "<project_learned_guardrails>"
        static let closeTag = "</project_learned_guardrails>"
        static let itemPrefix = "  <guardrail id=\""
        static let sourceAttr = "\" source=\""
        static let modulesAttr = "\" modules=\""
        static let itemTagEnd = "\">"
        static let itemCloseTag = "</guardrail>"
        static let modulesSeparator = ","
        static let newline = "\n"
        static let pinnedPriorityTier = 3
        static let graphPriorityTier = 2
        static let globalPriorityTier = 1
        static let unrelatedPriorityTier = 0
    }

    package init() {}

    /// Отбирает не более `maxInjectedLessons` строго `.active` уроков с приоритизацией `steeringScope` и графа.
    package func selectActiveLessons(
        from lessons: [ProjectLessonRecord],
        steeringScope: ContextSteeringScope?,
        contextGraph: ContextGraphSnapshot
    ) -> [ProjectLessonRecord] {
        let activeLessons = lessons.filter { $0.status == .active }
        guard !activeLessons.isEmpty else { return [] }

        let pinnedIDs = resolvedPinnedModuleIDs(steeringScope: steeringScope, contextGraph: contextGraph)
        let graphIDs = resolvedGraphNodeIDs(contextGraph: contextGraph)

        let ranked = activeLessons.sorted { lhs, rhs in
            let leftRank = rank(for: lhs, pinnedIDs: pinnedIDs, graphIDs: graphIDs)
            let rightRank = rank(for: rhs, pinnedIDs: pinnedIDs, graphIDs: graphIDs)
            if leftRank != rightRank {
                return leftRank > rightRank
            }
            if lhs.createdAt != rhs.createdAt {
                return lhs.createdAt > rhs.createdAt
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        return Array(ranked.prefix(Tokens.maxInjectedLessons))
    }

    /// Формирует компактный XML-блок `<project_learned_guardrails>` для хвоста `contextSupplement` или `nil`, если
    /// список
    /// пуст.
    package func renderTailXML(for lessons: [ProjectLessonRecord]) -> String? {
        let activeOnly = lessons.filter { $0.status == .active }
        guard !activeOnly.isEmpty else { return nil }

        var lines = [Tokens.openTag]
        for lesson in activeOnly {
            let escapedID = HarnessTokens.escapeXML(lesson.id.uuidString)
            let escapedSource = HarnessTokens.escapeXML(lesson.source.rawValue)
            let modulesValue = HarnessTokens
                .escapeXML(lesson.scopedModuleIDs.joined(separator: Tokens.modulesSeparator))
            let escapedRule = HarnessTokens.escapeXML(lesson.guardrailRule)
            let modulesSegment = lesson.scopedModuleIDs.isEmpty
                ? ""
                : "\(Tokens.modulesAttr)\(modulesValue)"
            lines.append(
                "\(Tokens.itemPrefix)\(escapedID)\(Tokens.sourceAttr)\(escapedSource)\(modulesSegment)\(Tokens.itemTagEnd)\(escapedRule)\(Tokens.itemCloseTag)"
            )
        }
        lines.append(Tokens.closeTag)
        return lines.joined(separator: Tokens.newline)
    }

    private struct LessonRank: Comparable {
        let tier: Int
        let matchCount: Int

        static func < (lhs: LessonRank, rhs: LessonRank) -> Bool {
            if lhs.tier != rhs.tier {
                return lhs.tier < rhs.tier
            }
            return lhs.matchCount < rhs.matchCount
        }
    }

    private func rank(
        for lesson: ProjectLessonRecord,
        pinnedIDs: Set<String>,
        graphIDs: Set<String>
    ) -> LessonRank {
        if lesson.scopedModuleIDs.isEmpty {
            return LessonRank(tier: Tokens.globalPriorityTier, matchCount: 0)
        }
        let scopedSet = Set(lesson.scopedModuleIDs)
        let pinnedMatches = scopedSet.intersection(pinnedIDs).count
        if pinnedMatches > 0 {
            return LessonRank(tier: Tokens.pinnedPriorityTier, matchCount: pinnedMatches)
        }
        let graphMatches = scopedSet.intersection(graphIDs).count
        if graphMatches > 0 {
            return LessonRank(tier: Tokens.graphPriorityTier, matchCount: graphMatches)
        }
        return LessonRank(tier: Tokens.unrelatedPriorityTier, matchCount: 0)
    }

    private func resolvedPinnedModuleIDs(
        steeringScope: ContextSteeringScope?,
        contextGraph: ContextGraphSnapshot
    ) -> Set<String> {
        guard let steeringScope, !steeringScope.isEmpty else {
            return []
        }
        let frozenIDs = steeringScope.resolvedFrozenNodeIDs(in: contextGraph)
        var pinned: Set<String> = []
        for (rawID, mode) in steeringScope.nodePolicies where mode != .frozen {
            let resolvedID = contextGraph.resolveNode(matching: rawID)?.id ?? rawID
            if !frozenIDs.contains(resolvedID), !frozenIDs.contains(rawID) {
                pinned.insert(rawID)
                pinned.insert(resolvedID)
            }
        }
        return pinned
    }

    private func resolvedGraphNodeIDs(contextGraph: ContextGraphSnapshot) -> Set<String> {
        var ids = Set(contextGraph.nodesByID.keys)
        for node in contextGraph.orderedNodes {
            ids.insert(node.id)
            ids.insert(node.fileStem)
        }
        if let root = contextGraph.rootIndexNode {
            ids.insert(root.id)
            ids.insert(root.fileStem)
        }
        return ids
    }
}
