// ABOUTME: Domain/ValueObjects/HarnessControlDeckModels.swift
// ROLE: Модели сводки бюджета контекста агента и 3-группового упорядочивания MCP-серверов.
// BOUNDARIES: Запрещены импорты SwiftUI/AppKit, сторов PresentationState и файловый ввод-вывод.
// CONTEXT: Модели сводки бюджета контекста агента и упорядочивания MCP-серверов для пульта управления.

import Foundation

/// Доменные лимиты и константы пульта управления харнессом.
package enum HarnessControlDeckTokens: Sendable {
    package static let mcpEagerToolsLimit: Int = 20
}

package extension HarnessEntityDescriptor {
    /// Оценка токенового веса сущности харнесса (для `Rule` — точная из парсера, для `Skill` — по метаданным AAIF).
    var estimatedDeckTokens: Int {
        switch payload {
        case let .rule(_, estimatedTokens, _):
            return max(0, estimatedTokens)
        case let .skill(description, scriptNames, referenceNames, compatibility, allowedTools):
            let charCount = title.count
                + description.count
                + (compatibility?.count ?? 0)
                + allowedTools.joined(separator: HarnessTokens.spaceSeparator).count
                + scriptNames.joined(separator: HarnessTokens.spaceSeparator).count
                + referenceNames.joined(separator: HarnessTokens.spaceSeparator).count
            return max(
                HarnessTokens.minEstimatedTokens,
                (charCount + HarnessTokens.charsPerTokenEstimate - 1) / HarnessTokens.charsPerTokenEstimate
            )
        case .hookEvent, .mcpServer:
            return 0
        }
    }
}

/// Детерминированная сводка конфигурации харнесса и бюджета контекста для конкретного агента.
package struct HarnessAgentConfigurationSummary: Sendable, Equatable {
    package let actorTag: AgentActorTag
    package let enabledRulesCount: Int
    package let totalRulesCount: Int
    package let enabledSkillsCount: Int
    package let totalSkillsCount: Int
    package let enabledHooksCount: Int
    package let totalHooksCount: Int
    package let enabledMCPCount: Int
    package let totalMCPCount: Int
    package let estimatedRuleTokens: Int
    package let activeMCPToolsCount: Int
    package let isMCPLazyDisclosureActive: Bool
    package let hasSessionOverride: Bool

    package init(
        actorTag: AgentActorTag,
        enabledRulesCount: Int,
        totalRulesCount: Int,
        enabledSkillsCount: Int,
        totalSkillsCount: Int,
        enabledHooksCount: Int,
        totalHooksCount: Int,
        enabledMCPCount: Int,
        totalMCPCount: Int,
        estimatedRuleTokens: Int,
        activeMCPToolsCount: Int,
        isMCPLazyDisclosureActive: Bool,
        hasSessionOverride: Bool
    ) {
        self.actorTag = actorTag
        self.enabledRulesCount = enabledRulesCount
        self.totalRulesCount = totalRulesCount
        self.enabledSkillsCount = enabledSkillsCount
        self.totalSkillsCount = totalSkillsCount
        self.enabledHooksCount = enabledHooksCount
        self.totalHooksCount = totalHooksCount
        self.enabledMCPCount = enabledMCPCount
        self.totalMCPCount = totalMCPCount
        self.estimatedRuleTokens = estimatedRuleTokens
        self.activeMCPToolsCount = activeMCPToolsCount
        self.isMCPLazyDisclosureActive = isMCPLazyDisclosureActive
        self.hasSessionOverride = hasSessionOverride
    }
}

/// Группы упорядочивания карточек MCP-серверов в нижней ленте: `Pinned → Active → Inactive`.
enum HarnessMCPOrderingGroup: Int, Sendable, Equatable, Comparable {
    case pinned = 0
    case active = 1
    case inactive = 2

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
