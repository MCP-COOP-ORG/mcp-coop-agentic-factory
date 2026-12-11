// ABOUTME: DesignSystem/Localization/AppStrings+SlashAndAtMentions.swift
// ROLE: Локализованные описания слэш-команд (/compact, /plan, /grill-me, /learn) и категорий @-упоминаний.
// BOUNDARIES: Запрещены зависимости от PlatformServices или Engine*; чистые аксессоры AppStrings.tr.
// CONTEXT: Предоставляет описания и подсказки палитры автодополнения для слэш-команд и контекстных меншенов.

package import Domain
import Foundation

/// Псевдонимы доменных моделей автодополнения `/` и `@` для слоя представления.
package typealias SlashCommandCategory = SlashCommandSourceKind
package typealias SlashCommandExecutionBehavior = SlashCommandExecutionStyle
package typealias AtMentionContour = AtMentionCategoryKind

package extension AppStrings {
    private enum SlashAtMentionTokens {
        static let slashSystemTitleKey = "slash.category.system.title"
        static let slashSkillLocalTitleKey = "slash.category.skillLocal.title"
        static let slashSkillGlobalTitleKey = "slash.category.skillGlobal.title"
        static let slashSystemBadgeKey = "slash.category.system.badge"
        static let slashSkillBadgeKey = "slash.category.skill.badge"
        static let builtinPlanTitleKey = "slash.builtin.plan.title"
        static let builtinPlanSummaryKey = "slash.builtin.plan.summary"
        static let builtinGrillTitleKey = "slash.builtin.grillMe.title"
        static let builtinGrillSummaryKey = "slash.builtin.grillMe.summary"
        static let builtinGoalTitleKey = "slash.builtin.goal.title"
        static let builtinGoalSummaryKey = "slash.builtin.goal.summary"
        static let builtinCompactTitleKey = "slash.builtin.compact.title"
        static let builtinCompactSummaryKey = "slash.builtin.compact.summary"
        static let builtinLearnTitleKey = "slash.builtin.learn.title"
        static let builtinLearnSummaryKey = "slash.builtin.learn.summary"
        static let builtinRaceTitleKey = "slash.builtin.race.title"
        static let builtinRaceSummaryKey = "slash.builtin.race.summary"
        static let execKernelTitleKey = "slash.executionStyle.kernelAction.title"
        static let execDirectiveTitleKey = "slash.executionStyle.workflowDirective.title"
        static let lifecycleOneShotKey = "slash.lifecycle.oneShot.title"
        static let lifecycleStickyKey = "slash.lifecycle.stickyReadOnly.title"
        static let stickyChipFormatKey = "workspace.slash.stickyMode.chipTitle"
        static let contourFilesTitleKey = "workspace.atMention.category.filesAndFolders.title"
        static let contourSymbolsTitleKey = "workspace.atMention.category.astSymbols.title"
        static let contourContextTitleKey = "workspace.atMention.category.contextGraph.title"
        static let contourGitTitleKey = "workspace.atMention.category.git.title"
        static let contourSubagentsTitleKey = "workspace.atMention.category.subagents.title"
        static let contourArtifactsTitleKey = "workspace.atMention.category.artifacts.title"
        static let contourMCPTitleKey = "workspace.atMention.category.mcpResources.title"
        static let contourFilesSummaryKey = "workspace.atMention.category.filesAndFolders.summary"
        static let contourSymbolsSummaryKey = "workspace.atMention.category.astSymbols.summary"
        static let contourContextSummaryKey = "workspace.atMention.category.contextGraph.summary"
        static let contourGitSummaryKey = "workspace.atMention.category.git.summary"
        static let contourSubagentsSummaryKey = "workspace.atMention.category.subagents.summary"
        static let contourArtifactsSummaryKey = "workspace.atMention.category.artifacts.summary"
        static let contourMCPSummaryKey = "workspace.atMention.category.mcpResources.summary"
        static let badgeFileKey = "atMention.badge.file"
        static let badgeDirKey = "atMention.badge.directory"
        static let badgeSymKey = "atMention.badge.symbol"
        static let badgeCtxKey = "atMention.badge.contextNode"
        static let badgeGitKey = "atMention.badge.git"
        static let badgeAgentKey = "atMention.badge.subagent"
        static let badgeArtKey = "atMention.badge.artifact"
        static let badgeMCPKey = "atMention.badge.mcpResource"
        static let warnSymlinkKey = "runtime.atMention.symlinkBlocked"
        static let warnProtectedKey = "runtime.atMention.protectedBlocked"
        static let warnNotFoundKey = "runtime.atMention.notFound"
        static let warnReadFailedKey = "runtime.atMention.readFailed"
        static let warnBudgetKey = "runtime.atMention.budgetExceeded"
    }

    // MARK: - Slash Commands (`/`)

    static func slashCategoryTitle(_ category: SlashCommandCategory, manager: LanguageManager? = nil) -> String {
        switch category {
        case .systemHarness:
            tr(
                SlashAtMentionTokens.slashSystemTitleKey,
                manager: manager
            )
        case let .skill(_, scope, _):
            switch scope {
            case .local:
                tr(
                    SlashAtMentionTokens.slashSkillLocalTitleKey,
                    manager: manager
                )
            case .global:
                tr(
                    SlashAtMentionTokens.slashSkillGlobalTitleKey,
                    manager: manager
                )
            }
        }
    }

    static func slashCategoryBadge(_ category: SlashCommandCategory, manager: LanguageManager? = nil) -> String {
        switch category {
        case .systemHarness:
            tr(
                SlashAtMentionTokens.slashSystemBadgeKey,
                manager: manager
            )
        case .skill:
            tr(
                SlashAtMentionTokens.slashSkillBadgeKey,
                manager: manager
            )
        }
    }

    static func builtInSlashCommandTitle(_ kind: BuiltInSlashCommandKind, manager: LanguageManager? = nil) -> String {
        switch kind {
        case .plan:
            tr(
                SlashAtMentionTokens.builtinPlanTitleKey,
                manager: manager
            )
        case .grillMe:
            tr(
                SlashAtMentionTokens.builtinGrillTitleKey,
                manager: manager
            )
        case .goal:
            tr(
                SlashAtMentionTokens.builtinGoalTitleKey,
                manager: manager
            )
        case .compact:
            tr(
                SlashAtMentionTokens.builtinCompactTitleKey,
                manager: manager
            )
        case .learn:
            tr(
                SlashAtMentionTokens.builtinLearnTitleKey,
                manager: manager
            )
        case .race:
            tr(
                SlashAtMentionTokens.builtinRaceTitleKey,
                manager: manager
            )
        }
    }

    static func builtInSlashCommandSummary(_ kind: BuiltInSlashCommandKind, manager: LanguageManager? = nil) -> String {
        switch kind {
        case .plan:
            tr(
                SlashAtMentionTokens.builtinPlanSummaryKey,
                manager: manager
            )
        case .grillMe:
            tr(
                SlashAtMentionTokens.builtinGrillSummaryKey,
                manager: manager
            )
        case .goal:
            tr(
                SlashAtMentionTokens.builtinGoalSummaryKey,
                manager: manager
            )
        case .compact:
            tr(
                SlashAtMentionTokens.builtinCompactSummaryKey,
                manager: manager
            )
        case .learn:
            tr(
                SlashAtMentionTokens.builtinLearnSummaryKey,
                manager: manager
            )
        case .race:
            tr(
                SlashAtMentionTokens.builtinRaceSummaryKey,
                manager: manager
            )
        }
    }

    static func slashExecutionBehaviorTitle(_ behavior: SlashCommandExecutionBehavior,
                                            manager: LanguageManager? = nil) -> String {
        switch behavior {
        case .kernelAction:
            tr(
                SlashAtMentionTokens.execKernelTitleKey,
                manager: manager
            )
        case .workflowDirective:
            tr(
                SlashAtMentionTokens.execDirectiveTitleKey,
                manager: manager
            )
        }
    }

    static func slashLifecycleModeTitle(_ mode: SlashCommandLifecycleMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .oneShot:
            tr(
                SlashAtMentionTokens.lifecycleOneShotKey,
                manager: manager
            )
        case .stickyReadOnly:
            tr(
                SlashAtMentionTokens.lifecycleStickyKey,
                manager: manager
            )
        }
    }

    static func slashStickyModeBadge(commandSlug: String, manager: LanguageManager? = nil) -> String {
        trFormat(
            SlashAtMentionTokens.stickyChipFormatKey,
            manager: manager,
            commandSlug
        )
    }

    // MARK: - @-Mentions (`7` Contours & Badges)

    static func atMentionContourTitle(_ contour: AtMentionContour, manager: LanguageManager? = nil) -> String {
        switch contour {
        case .filesAndFolders:
            tr(
                SlashAtMentionTokens.contourFilesTitleKey,
                manager: manager
            )
        case .astSymbols:
            tr(
                SlashAtMentionTokens.contourSymbolsTitleKey,
                manager: manager
            )
        case .contextGraph:
            tr(
                SlashAtMentionTokens.contourContextTitleKey,
                manager: manager
            )
        case .git:
            tr(
                SlashAtMentionTokens.contourGitTitleKey,
                manager: manager
            )
        case .subagents:
            tr(
                SlashAtMentionTokens.contourSubagentsTitleKey,
                manager: manager
            )
        case .artifacts:
            tr(
                SlashAtMentionTokens.contourArtifactsTitleKey,
                manager: manager
            )
        case .mcpResources:
            tr(
                SlashAtMentionTokens.contourMCPTitleKey,
                manager: manager
            )
        }
    }

    static func atMentionContourSummary(_ contour: AtMentionContour, manager: LanguageManager? = nil) -> String {
        switch contour {
        case .filesAndFolders:
            tr(
                SlashAtMentionTokens.contourFilesSummaryKey,
                manager: manager
            )
        case .astSymbols:
            tr(
                SlashAtMentionTokens.contourSymbolsSummaryKey,
                manager: manager
            )
        case .contextGraph:
            tr(
                SlashAtMentionTokens.contourContextSummaryKey,
                manager: manager
            )
        case .git:
            tr(
                SlashAtMentionTokens.contourGitSummaryKey,
                manager: manager
            )
        case .subagents:
            tr(
                SlashAtMentionTokens.contourSubagentsSummaryKey,
                manager: manager
            )
        case .artifacts:
            tr(
                SlashAtMentionTokens.contourArtifactsSummaryKey,
                manager: manager
            )
        case .mcpResources:
            tr(
                SlashAtMentionTokens.contourMCPSummaryKey,
                manager: manager
            )
        }
    }

    static func atMentionBadgeLabel(_ badge: AtMentionBadgeKind, manager: LanguageManager? = nil) -> String {
        switch badge {
        case .file:
            tr(SlashAtMentionTokens.badgeFileKey, manager: manager)
        case .directory:
            tr(SlashAtMentionTokens.badgeDirKey, manager: manager)
        case .symbol:
            tr(SlashAtMentionTokens.badgeSymKey, manager: manager)
        case .contextNode:
            tr(SlashAtMentionTokens.badgeCtxKey, manager: manager)
        case .git:
            tr(SlashAtMentionTokens.badgeGitKey, manager: manager)
        case .subagent:
            tr(SlashAtMentionTokens.badgeAgentKey, manager: manager)
        case .artifact:
            tr(SlashAtMentionTokens.badgeArtKey, manager: manager)
        case .mcpResource:
            tr(SlashAtMentionTokens.badgeMCPKey, manager: manager)
        }
    }

    static func atMentionWarningMessage(_ warning: AtMentionSecurityWarningKind,
                                        manager: LanguageManager? = nil) -> String {
        switch warning {
        case let .symlinkEscapeRejected(path):
            trFormat(
                SlashAtMentionTokens.warnSymlinkKey,
                manager: manager,
                path
            )
        case let .protectedPathBlocked(path):
            trFormat(
                SlashAtMentionTokens.warnProtectedKey,
                manager: manager,
                path
            )
        case let .nonexistentTarget(token):
            trFormat(
                SlashAtMentionTokens.warnNotFoundKey,
                manager: manager,
                token
            )
        case let .readFailed(path, reason):
            trFormat(
                SlashAtMentionTokens.warnReadFailedKey,
                manager: manager,
                path,
                reason
            )
        case let .tokenBudgetExceeded(token, estimatedTokens):
            trFormat(
                SlashAtMentionTokens.warnBudgetKey,
                manager: manager,
                token,
                Int64(estimatedTokens)
            )
        }
    }
}
