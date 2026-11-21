// ABOUTME: Domain/ValueObjects/HarnessControlDeckModels.swift
// ROLE: Чистые доменные модели и константы для 5-зонного пульта конфигурации агента (Harness Control Deck).
// BOUNDARIES: Pure Foundation без SwiftUI, состояния UI и дискового ввода-вывода.
// CONTEXT: Модели сводки бюджета контекста агента и 3-группового упорядочивания MCP-серверов.

import Foundation

/// Доменные лимиты и константы пульта управления харнессом.
package enum HarnessControlDeckTokens: Sendable {
    package static let mcpEagerToolsLimit: Int = 20
    package static let approxCharsPerToken: Int = 4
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
                + allowedTools.joined(separator: " ").count
                + scriptNames.joined(separator: " ").count
                + referenceNames.joined(separator: " ").count
            return max(
                1,
                (charCount + HarnessControlDeckTokens.approxCharsPerToken - 1) / HarnessControlDeckTokens
                    .approxCharsPerToken
            )
        case .hookEvent, .mcpServer:
            return 0
        }
    }
}

/// Детерминированная сводка конфигурации харнесса и бюджета контекста для конкретного агента.
package struct HarnessAgentConfigurationSummary: Sendable, Equatable {
    // periphery:ignore
    package let actorTag: AgentActorTag
    package let enabledRulesCount: Int
    package let totalRulesCount: Int
    package let enabledSkillsCount: Int
    package let totalSkillsCount: Int
    package let enabledHooksCount: Int
    package let totalHooksCount: Int
    package let enabledMCPCount: Int
    // periphery:ignore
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

    // periphery:ignore
    package static func empty(for actorTag: AgentActorTag) -> Self {
        Self(
            actorTag: actorTag,
            enabledRulesCount: 0,
            totalRulesCount: 0,
            enabledSkillsCount: 0,
            totalSkillsCount: 0,
            enabledHooksCount: 0,
            totalHooksCount: 0,
            enabledMCPCount: 0,
            totalMCPCount: 0,
            estimatedRuleTokens: 0,
            activeMCPToolsCount: 0,
            isMCPLazyDisclosureActive: false,
            hasSessionOverride: false
        )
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
