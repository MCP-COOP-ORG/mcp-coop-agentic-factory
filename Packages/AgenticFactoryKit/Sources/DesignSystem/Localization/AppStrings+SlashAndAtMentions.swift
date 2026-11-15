// ABOUTME: DesignSystem/Localization/AppStrings+SlashAndAtMentions.swift
// ROLE: Локализация категорий, режимов исполнения и бейджей слэш-команд `/` и 7 контуров `@`-меншенов.
// BOUNDARIES: Запрещены парсеры автодополнения и UI-компоненты палитры ввода.
// CONTEXT: spec/phase-3a-state-and-adapters-sdd.md (Раздел 4, Слайс 3A.1)

package import Domain
import Foundation

/// Псевдонимы доменных моделей автодополнения `/` и `@` для слоя представления.
package typealias SlashCommandCategory = SlashCommandSourceKind
package typealias SlashCommandExecutionBehavior = SlashCommandExecutionStyle
package typealias AtMentionContour = AtMentionCategoryKind

package extension AppStrings {
    private enum SlashAtMentionTokens {
        static let slashSystemTitleKey = "slash.category.system.title"
        static let slashSystemTitleDefault = "System Command"
        static let slashSkillLocalTitleKey = "slash.category.skillLocal.title"
        static let slashSkillLocalTitleDefault = "Project Skill (.agents)"
        static let slashSkillGlobalTitleKey = "slash.category.skillGlobal.title"
        static let slashSkillGlobalTitleDefault = "Global Skill (~/.mcp-coop)"
        static let slashSystemBadgeKey = "slash.category.system.badge"
        static let slashSystemBadgeDefault = "SYS"
        static let slashSkillBadgeKey = "slash.category.skill.badge"
        static let slashSkillBadgeDefault = "SKILL"

        static let builtinPlanTitleKey = "slash.builtin.plan.title"
        static let builtinPlanTitleDefault = "Architectural Plan"
        static let builtinPlanSummaryKey = "slash.builtin.plan.summary"
        static let builtinPlanSummaryDefault = "Draft a structured implementation plan in sticky Read-Only mode."
        static let builtinGrillTitleKey = "slash.builtin.grillMe.title"
        static let builtinGrillTitleDefault = "Alignment Interview"
        static let builtinGrillSummaryKey = "slash.builtin.grillMe.summary"
        static let builtinGrillSummaryDefault = "Clarify requirements one focused question at a time before writing code."
        static let builtinGoalTitleKey = "slash.builtin.goal.title"
        static let builtinGoalTitleDefault = "Autonomous Goal"
        static let builtinGoalSummaryKey = "slash.builtin.goal.summary"
        static let builtinGoalSummaryDefault = "Execute an extended multi-iteration objective until verification passes."
        static let builtinCompactTitleKey = "slash.builtin.compact.title"
        static let builtinCompactTitleDefault = "Compact Context"
        static let builtinCompactSummaryKey = "slash.builtin.compact.summary"
        static let builtinCompactSummaryDefault = "Summarize conversation history and reset branch prefix cache."
        static let builtinLearnTitleKey = "slash.builtin.learn.title"
        static let builtinLearnTitleDefault = "Extract Reusable Skill"
        static let builtinLearnSummaryKey = "slash.builtin.learn.summary"
        static let builtinLearnSummaryDefault = "Distill session insights into a reusable SKILL.md or rule with user review."

        static let execKernelTitleKey = "slash.executionStyle.kernelAction.title"
        static let execKernelTitleDefault = "Direct Kernel Action"
        static let execDirectiveTitleKey = "slash.executionStyle.workflowDirective.title"
        static let execDirectiveTitleDefault = "KV-Safe Workflow Directive"
        static let lifecycleOneShotKey = "slash.lifecycle.oneShot.title"
        static let lifecycleOneShotDefault = "Single Turn"
        static let lifecycleStickyKey = "slash.lifecycle.stickyReadOnly.title"
        static let lifecycleStickyDefault = "Sticky Read-Only"
        static let stickyChipFormatKey = "workspace.slash.stickyMode.chipTitle"
        static let stickyChipFormatDefault = "/%@ · Read-Only"

        static let contourFilesTitleKey = "workspace.atMention.category.filesAndFolders.title"
        static let contourFilesTitleDefault = "Files & Folders"
        static let contourSymbolsTitleKey = "workspace.atMention.category.astSymbols.title"
        static let contourSymbolsTitleDefault = "Code Symbols"
        static let contourContextTitleKey = "workspace.atMention.category.contextGraph.title"
        static let contourContextTitleDefault = "Context Graph"
        static let contourGitTitleKey = "workspace.atMention.category.git.title"
        static let contourGitTitleDefault = "Git Diff & Commits"
        static let contourSubagentsTitleKey = "workspace.atMention.category.subagents.title"
        static let contourSubagentsTitleDefault = "Subagents Squad"
        static let contourArtifactsTitleKey = "workspace.atMention.category.artifacts.title"
        static let contourArtifactsTitleDefault = "Session Artifacts"
        static let contourMCPTitleKey = "workspace.atMention.category.mcpResources.title"
        static let contourMCPTitleDefault = "MCP Resources"

        static let contourFilesSummaryKey = "workspace.atMention.category.filesAndFolders.summary"
        static let contourFilesSummaryDefault = "Relative paths and directories with structural passports"
        static let contourSymbolsSummaryKey = "workspace.atMention.category.astSymbols.summary"
        static let contourSymbolsSummaryDefault = "Swift declarations and signatures with line anchors"
        static let contourContextSummaryKey = "workspace.atMention.category.contextGraph.summary"
        static let contourContextSummaryDefault = "Architectural contracts, decisions, and module specs"
        static let contourGitSummaryKey = "workspace.atMention.category.git.summary"
        static let contourGitSummaryDefault = "Working tree unstaged/staged diff and unpushed commits"
        static let contourSubagentsSummaryKey = "workspace.atMention.category.subagents.summary"
        static let contourSubagentsSummaryDefault = "Specialized roles for parallel research and implementation"
        static let contourArtifactsSummaryKey = "workspace.atMention.category.artifacts.summary"
        static let contourArtifactsSummaryDefault = "Plans, walkthroughs, images, and attachments from current session"
        static let contourMCPSummaryKey = "workspace.atMention.category.mcpResources.summary"
        static let contourMCPSummaryDefault = "Discovered resources from connected MCP tool servers"

        static let badgeFileKey = "atMention.badge.file"
        static let badgeFileDefault = "File"
        static let badgeDirKey = "atMention.badge.directory"
        static let badgeDirDefault = "Directory"
        static let badgeSymKey = "atMention.badge.symbol"
        static let badgeSymDefault = "Symbol"
        static let badgeCtxKey = "atMention.badge.contextNode"
        static let badgeCtxDefault = "Context Node"
        static let badgeGitKey = "atMention.badge.git"
        static let badgeGitDefault = "Git"
        static let badgeAgentKey = "atMention.badge.subagent"
        static let badgeAgentDefault = "Subagent"
        static let badgeArtKey = "atMention.badge.artifact"
        static let badgeArtDefault = "Artifact"
        static let badgeMCPKey = "atMention.badge.mcpResource"
        static let badgeMCPDefault = "MCP Resource"

        static let warnSymlinkKey = "runtime.atMention.symlinkBlocked"
        static let warnSymlinkDefault = "Blocked symlink escape in @-mention: %@"
        static let warnProtectedKey = "runtime.atMention.protectedBlocked"
        static let warnProtectedDefault = "Blocked protected or secret path in @-mention: %@"
        static let warnNotFoundKey = "runtime.atMention.notFound"
        static let warnNotFoundDefault = "Mentioned target not found and skipped: @%@"
        static let warnReadFailedKey = "runtime.atMention.readFailed"
        static let warnReadFailedDefault = "Failed to read @-mention %@: %@"
        static let warnBudgetKey = "runtime.atMention.budgetExceeded"
        static let warnBudgetDefault = "Truncated oversized @-mention @%@ (~%lld tok) to structural passport"
    }

    // MARK: - Slash Commands (`/`)

    static func slashCategoryTitle(_ category: SlashCommandCategory, manager: LanguageManager? = nil) -> String {
        switch category {
        case .systemHarness:
            return tr(SlashAtMentionTokens.slashSystemTitleKey, default: SlashAtMentionTokens.slashSystemTitleDefault, manager: manager)
        case .skill(_, let scope, _):
            switch scope {
            case .local:
                return tr(SlashAtMentionTokens.slashSkillLocalTitleKey, default: SlashAtMentionTokens.slashSkillLocalTitleDefault, manager: manager)
            case .global:
                return tr(SlashAtMentionTokens.slashSkillGlobalTitleKey, default: SlashAtMentionTokens.slashSkillGlobalTitleDefault, manager: manager)
            }
        }
    }

    static func slashCategoryBadge(_ category: SlashCommandCategory, manager: LanguageManager? = nil) -> String {
        switch category {
        case .systemHarness:
            return tr(SlashAtMentionTokens.slashSystemBadgeKey, default: SlashAtMentionTokens.slashSystemBadgeDefault, manager: manager)
        case .skill:
            return tr(SlashAtMentionTokens.slashSkillBadgeKey, default: SlashAtMentionTokens.slashSkillBadgeDefault, manager: manager)
        }
    }

    static func builtInSlashCommandTitle(_ kind: BuiltInSlashCommandKind, manager: LanguageManager? = nil) -> String {
        switch kind {
        case .plan:
            return tr(SlashAtMentionTokens.builtinPlanTitleKey, default: SlashAtMentionTokens.builtinPlanTitleDefault, manager: manager)
        case .grillMe:
            return tr(SlashAtMentionTokens.builtinGrillTitleKey, default: SlashAtMentionTokens.builtinGrillTitleDefault, manager: manager)
        case .goal:
            return tr(SlashAtMentionTokens.builtinGoalTitleKey, default: SlashAtMentionTokens.builtinGoalTitleDefault, manager: manager)
        case .compact:
            return tr(SlashAtMentionTokens.builtinCompactTitleKey, default: SlashAtMentionTokens.builtinCompactTitleDefault, manager: manager)
        case .learn:
            return tr(SlashAtMentionTokens.builtinLearnTitleKey, default: SlashAtMentionTokens.builtinLearnTitleDefault, manager: manager)
        }
    }

    static func builtInSlashCommandSummary(_ kind: BuiltInSlashCommandKind, manager: LanguageManager? = nil) -> String {
        switch kind {
        case .plan:
            return tr(SlashAtMentionTokens.builtinPlanSummaryKey, default: SlashAtMentionTokens.builtinPlanSummaryDefault, manager: manager)
        case .grillMe:
            return tr(SlashAtMentionTokens.builtinGrillSummaryKey, default: SlashAtMentionTokens.builtinGrillSummaryDefault, manager: manager)
        case .goal:
            return tr(SlashAtMentionTokens.builtinGoalSummaryKey, default: SlashAtMentionTokens.builtinGoalSummaryDefault, manager: manager)
        case .compact:
            return tr(SlashAtMentionTokens.builtinCompactSummaryKey, default: SlashAtMentionTokens.builtinCompactSummaryDefault, manager: manager)
        case .learn:
            return tr(SlashAtMentionTokens.builtinLearnSummaryKey, default: SlashAtMentionTokens.builtinLearnSummaryDefault, manager: manager)
        }
    }

    static func slashExecutionBehaviorTitle(_ behavior: SlashCommandExecutionBehavior, manager: LanguageManager? = nil) -> String {
        switch behavior {
        case .kernelAction:
            return tr(SlashAtMentionTokens.execKernelTitleKey, default: SlashAtMentionTokens.execKernelTitleDefault, manager: manager)
        case .workflowDirective:
            return tr(SlashAtMentionTokens.execDirectiveTitleKey, default: SlashAtMentionTokens.execDirectiveTitleDefault, manager: manager)
        }
    }

    static func slashLifecycleModeTitle(_ mode: SlashCommandLifecycleMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .oneShot:
            return tr(SlashAtMentionTokens.lifecycleOneShotKey, default: SlashAtMentionTokens.lifecycleOneShotDefault, manager: manager)
        case .stickyReadOnly:
            return tr(SlashAtMentionTokens.lifecycleStickyKey, default: SlashAtMentionTokens.lifecycleStickyDefault, manager: manager)
        }
    }

    static func slashStickyModeBadge(commandSlug: String, manager: LanguageManager? = nil) -> String {
        trFormat(SlashAtMentionTokens.stickyChipFormatKey, default: SlashAtMentionTokens.stickyChipFormatDefault, manager: manager, commandSlug)
    }

    // MARK: - @-Mentions (`7` Contours & Badges)

    static func atMentionContourTitle(_ contour: AtMentionContour, manager: LanguageManager? = nil) -> String {
        switch contour {
        case .filesAndFolders:
            return tr(SlashAtMentionTokens.contourFilesTitleKey, default: SlashAtMentionTokens.contourFilesTitleDefault, manager: manager)
        case .astSymbols:
            return tr(SlashAtMentionTokens.contourSymbolsTitleKey, default: SlashAtMentionTokens.contourSymbolsTitleDefault, manager: manager)
        case .contextGraph:
            return tr(SlashAtMentionTokens.contourContextTitleKey, default: SlashAtMentionTokens.contourContextTitleDefault, manager: manager)
        case .git:
            return tr(SlashAtMentionTokens.contourGitTitleKey, default: SlashAtMentionTokens.contourGitTitleDefault, manager: manager)
        case .subagents:
            return tr(SlashAtMentionTokens.contourSubagentsTitleKey, default: SlashAtMentionTokens.contourSubagentsTitleDefault, manager: manager)
        case .artifacts:
            return tr(SlashAtMentionTokens.contourArtifactsTitleKey, default: SlashAtMentionTokens.contourArtifactsTitleDefault, manager: manager)
        case .mcpResources:
            return tr(SlashAtMentionTokens.contourMCPTitleKey, default: SlashAtMentionTokens.contourMCPTitleDefault, manager: manager)
        }
    }

    static func atMentionContourSummary(_ contour: AtMentionContour, manager: LanguageManager? = nil) -> String {
        switch contour {
        case .filesAndFolders:
            return tr(SlashAtMentionTokens.contourFilesSummaryKey, default: SlashAtMentionTokens.contourFilesSummaryDefault, manager: manager)
        case .astSymbols:
            return tr(SlashAtMentionTokens.contourSymbolsSummaryKey, default: SlashAtMentionTokens.contourSymbolsSummaryDefault, manager: manager)
        case .contextGraph:
            return tr(SlashAtMentionTokens.contourContextSummaryKey, default: SlashAtMentionTokens.contourContextSummaryDefault, manager: manager)
        case .git:
            return tr(SlashAtMentionTokens.contourGitSummaryKey, default: SlashAtMentionTokens.contourGitSummaryDefault, manager: manager)
        case .subagents:
            return tr(SlashAtMentionTokens.contourSubagentsSummaryKey, default: SlashAtMentionTokens.contourSubagentsSummaryDefault, manager: manager)
        case .artifacts:
            return tr(SlashAtMentionTokens.contourArtifactsSummaryKey, default: SlashAtMentionTokens.contourArtifactsSummaryDefault, manager: manager)
        case .mcpResources:
            return tr(SlashAtMentionTokens.contourMCPSummaryKey, default: SlashAtMentionTokens.contourMCPSummaryDefault, manager: manager)
        }
    }

    static func atMentionBadgeLabel(_ badge: AtMentionBadgeKind, manager: LanguageManager? = nil) -> String {
        switch badge {
        case .file:
            return tr(SlashAtMentionTokens.badgeFileKey, default: SlashAtMentionTokens.badgeFileDefault, manager: manager)
        case .directory:
            return tr(SlashAtMentionTokens.badgeDirKey, default: SlashAtMentionTokens.badgeDirDefault, manager: manager)
        case .symbol:
            return tr(SlashAtMentionTokens.badgeSymKey, default: SlashAtMentionTokens.badgeSymDefault, manager: manager)
        case .contextNode:
            return tr(SlashAtMentionTokens.badgeCtxKey, default: SlashAtMentionTokens.badgeCtxDefault, manager: manager)
        case .git:
            return tr(SlashAtMentionTokens.badgeGitKey, default: SlashAtMentionTokens.badgeGitDefault, manager: manager)
        case .subagent:
            return tr(SlashAtMentionTokens.badgeAgentKey, default: SlashAtMentionTokens.badgeAgentDefault, manager: manager)
        case .artifact:
            return tr(SlashAtMentionTokens.badgeArtKey, default: SlashAtMentionTokens.badgeArtDefault, manager: manager)
        case .mcpResource:
            return tr(SlashAtMentionTokens.badgeMCPKey, default: SlashAtMentionTokens.badgeMCPDefault, manager: manager)
        }
    }

    static func atMentionWarningMessage(_ warning: AtMentionSecurityWarningKind, manager: LanguageManager? = nil) -> String {
        switch warning {
        case .symlinkEscapeRejected(let path):
            return trFormat(SlashAtMentionTokens.warnSymlinkKey, default: SlashAtMentionTokens.warnSymlinkDefault, manager: manager, path)
        case .protectedPathBlocked(let path):
            return trFormat(SlashAtMentionTokens.warnProtectedKey, default: SlashAtMentionTokens.warnProtectedDefault, manager: manager, path)
        case .nonexistentTarget(let token):
            return trFormat(SlashAtMentionTokens.warnNotFoundKey, default: SlashAtMentionTokens.warnNotFoundDefault, manager: manager, token)
        case .readFailed(let path, let reason):
            return trFormat(SlashAtMentionTokens.warnReadFailedKey, default: SlashAtMentionTokens.warnReadFailedDefault, manager: manager, path, reason)
        case .tokenBudgetExceeded(let token, let estimatedTokens):
            return trFormat(SlashAtMentionTokens.warnBudgetKey, default: SlashAtMentionTokens.warnBudgetDefault, manager: manager, token, Int64(estimatedTokens))
        }
    }
}
