// ABOUTME: DesignSystem/Localization/AppStrings+Chat.swift
// ROLE: Типизированная локализация единого таймлайна чата, аккордеонов шагов, Undo и карточек /grill-me, /learn, /plan и /compact.
// BOUNDARIES: Содержит только ключи и форматтеры локализации чата без бизнес-логики и состояния.
// CONTEXT: spec/swift6-modular-architecture-sdd.md (Раздел 6, DesignSystem/Localization)

package import Domain
import Foundation

package extension AppStrings {
    enum Chat {
        private enum Tokens {
            static let emptyPlaceholderKey = "workspace.output.emptyPlaceholder"
            static let emptyPlaceholderDefault = "Agent output and conversation stream will appear here"
            static let workingStatusKey = "workspace.output.workingStatus"
            static let workingStatusDefault = "Working..."
            static let thoughtForKey = "workspace.output.thoughtFor"
            static let thoughtForDefault = "Thought for %@"
            static let workedForKey = "workspace.output.workedFor"
            static let workedForDefault = "Worked for %@"
            static let expandPromptTooltipKey = "workspace.output.expandPromptTooltip"
            static let expandPromptTooltipDefault = "Click to expand or collapse prompt"
            static let undoTooltipKey = "workspace.output.undoTooltip"
            static let undoTooltipDefault = "Undo to this point"
            static let copyTooltipKey = "workspace.output.copyTooltip"
            static let copyTooltipDefault = "Copy message"
            static let copiedTooltipKey = "workspace.output.copiedTooltip"
            static let copiedTooltipDefault = "Copied"
            static let copyCodeTooltipKey = "workspace.output.code.copyTooltip"
            static let copyCodeTooltipDefault = "Copy code"
            static let defaultCodeLanguageKey = "workspace.output.code.defaultLanguage"
            static let defaultCodeLanguageDefault = "code"
            static let cognitiveDecisionKey = "workspace.output.cognitive.decision"
            static let cognitiveDecisionDefault = "Decision Arbitrator [DEC]"
            static let cognitiveExecutionKey = "workspace.output.cognitive.execution"
            static let cognitiveExecutionDefault = "Code Executor [EXC]"
            static let hookTitleKey = "workspace.output.hookTitle"
            static let hookTitleDefault = "Hook %@"

            static let toolReadKey = "workspace.output.tool.read"
            static let toolReadDefault = "Read"
            static let toolWriteKey = "workspace.output.tool.write"
            static let toolWriteDefault = "Wrote"
            static let toolEditKey = "workspace.output.tool.edit"
            static let toolEditDefault = "Edited"
            static let toolSearchKey = "workspace.output.tool.search"
            static let toolSearchDefault = "Explored files"
            static let toolRunCommandKey = "workspace.output.tool.runCommand"
            static let toolRunCommandDefault = "Ran command"
            static let toolSubagentKey = "workspace.output.tool.subagent"
            static let toolSubagentDefault = "Delegated to subagent"
            static let toolBrowserNavigateKey = "workspace.output.tool.browserNavigate"
            static let toolBrowserNavigateDefault = "Navigated"
            static let toolBrowserSnapshotKey = "workspace.output.tool.browserSnapshot"
            static let toolBrowserSnapshotDefault = "Captured DOM snapshot"
            static let toolBrowserActKey = "workspace.output.tool.browserAct"
            static let toolBrowserActDefault = "Interacted with page"
            static let toolBrowserScreenshotKey = "workspace.output.tool.browserScreenshot"
            static let toolBrowserScreenshotDefault = "Captured screenshot"
            static let toolFallbackKey = "workspace.output.tool.fallback"
            static let toolFallbackDefault = "Executed %@"

            static let undoTitleKey = "workspace.output.undo.title"
            static let undoTitleDefault = "Confirm Undo"
            static let undoWithCodeChangesKey = "workspace.output.undo.withCodeChanges"
            static let undoWithCodeChangesDefault = "This undo action will roll back the conversation from this prompt onward."
            static let undoNoCodeChangesKey = "workspace.output.undo.noCodeChanges"
            static let undoNoCodeChangesDefault = "This undo action will not make any code changes."
            static let undoRevertFilesKey = "workspace.output.undo.revertFiles"
            static let undoRevertFilesDefault = "Revert file changes"
            static let undoCancelKey = "workspace.output.undo.cancel"
            static let undoCancelDefault = "Cancel"
            static let undoConfirmKey = "workspace.output.undo.confirm"
            static let undoConfirmDefault = "Confirm"

            static let compactDividerTitleKey = "workspace.slash.compact.dividerTitle"
            static let compactDividerTitleDefault = "Context Compacted (%lld tok → %lld tok)"
            static let compactShowSummaryTooltipKey = "workspace.slash.compact.showSummaryTooltip"
            static let compactShowSummaryTooltipDefault = "Show or hide compacted context summary"

            static let grillHeaderKey = "workspace.slash.grillCard.header"
            static let grillHeaderDefault = "Alignment Question"
            static let grillRecommendedKey = "workspace.slash.grillCard.recommended"
            static let grillRecommendedDefault = "Recommended"

            static let learnRuleBannerKey = "workspace.slash.learn.bannerTitle.rule"
            static let learnRuleBannerDefault = "Save Learned Rule: %@"
            static let learnSkillBannerKey = "workspace.slash.learn.bannerTitle.skill"
            static let learnSkillBannerDefault = "Save Learned Skill: /%@"
            static let learnDismissKey = "workspace.slash.learn.dismissButton"
            static let learnDismissDefault = "Dismiss"
            static let learnPreviewKey = "workspace.slash.learn.previewButton"
            static let learnPreviewDefault = "Preview"
            static let learnSaveKey = "workspace.slash.learn.saveButton"
            static let learnSaveDefault = "Save"
            static let learnScopeLocalKey = "workspace.slash.learn.scope.local"
            static let learnScopeLocalDefault = "Local (.agents/)"
            static let learnScopeGlobalKey = "workspace.slash.learn.scope.global"
            static let learnScopeGlobalDefault = "Global (~/.mcp-coop/)"

            static let planProceedButtonKey = "workspace.slash.plan.proceedButton"
            static let planProceedButtonDefault = "Implement Plan"
            static let planProceedPromptKey = "workspace.slash.plan.proceedPrompt"
            static let planProceedPromptDefault = "Proceed with implementing the approved plan step by step."
            static let planProceedTooltipKey = "workspace.slash.plan.proceedTooltip"
            static let planProceedTooltipDefault = "Exit Read-Only mode and start implementing this plan"

            static let stickyModeChipTitleKey = "workspace.slash.stickyMode.chipTitle"
            static let stickyModeChipTitleDefault = "/%@ · Read-Only"
            static let stickyModeDismissTooltipKey = "workspace.slash.stickyMode.dismissTooltip"
            static let stickyModeDismissTooltipDefault = "Exit Read-Only mode"
        }

        package static func emptyPlaceholder(manager: LanguageManager? = nil) -> String {
            tr(Tokens.emptyPlaceholderKey, default: Tokens.emptyPlaceholderDefault, manager: manager)
        }

        package static func workingStatus(manager: LanguageManager? = nil) -> String {
            tr(Tokens.workingStatusKey, default: Tokens.workingStatusDefault, manager: manager)
        }

        package static func thoughtFor(_ formattedDuration: String, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.thoughtForKey, default: Tokens.thoughtForDefault, manager: manager, formattedDuration)
        }

        package static func workedFor(_ formattedDuration: String, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.workedForKey, default: Tokens.workedForDefault, manager: manager, formattedDuration)
        }

        package static func expandPromptTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.expandPromptTooltipKey, default: Tokens.expandPromptTooltipDefault, manager: manager)
        }

        package static func undoTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.undoTooltipKey, default: Tokens.undoTooltipDefault, manager: manager)
        }

        package static func copyTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.copyTooltipKey, default: Tokens.copyTooltipDefault, manager: manager)
        }

        package static func copiedTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.copiedTooltipKey, default: Tokens.copiedTooltipDefault, manager: manager)
        }

        package static func copyCodeTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.copyCodeTooltipKey, default: Tokens.copyCodeTooltipDefault, manager: manager)
        }

        package static func defaultCodeLanguage(manager: LanguageManager? = nil) -> String {
            tr(Tokens.defaultCodeLanguageKey, default: Tokens.defaultCodeLanguageDefault, manager: manager)
        }

        package static func cognitiveDecision(manager: LanguageManager? = nil) -> String {
            tr(Tokens.cognitiveDecisionKey, default: Tokens.cognitiveDecisionDefault, manager: manager)
        }

        package static func cognitiveExecution(manager: LanguageManager? = nil) -> String {
            tr(Tokens.cognitiveExecutionKey, default: Tokens.cognitiveExecutionDefault, manager: manager)
        }

        package static func hookTitle(_ hookName: String, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.hookTitleKey, default: Tokens.hookTitleDefault, manager: manager, hookName)
        }

        package static func toolActionTitle(_ kind: AgentToolKind, manager: LanguageManager? = nil) -> String {
            switch kind {
            case .readFile:
                return tr(Tokens.toolReadKey, default: Tokens.toolReadDefault, manager: manager)
            case .writeFile:
                return tr(Tokens.toolWriteKey, default: Tokens.toolWriteDefault, manager: manager)
            case .editFile:
                return tr(Tokens.toolEditKey, default: Tokens.toolEditDefault, manager: manager)
            case .searchCodebase, .queryContext:
                return tr(Tokens.toolSearchKey, default: Tokens.toolSearchDefault, manager: manager)
            case .runCommand:
                return tr(Tokens.toolRunCommandKey, default: Tokens.toolRunCommandDefault, manager: manager)
            case .delegateSubagent:
                return tr(Tokens.toolSubagentKey, default: Tokens.toolSubagentDefault, manager: manager)
            case .browserNavigate:
                return tr(Tokens.toolBrowserNavigateKey, default: Tokens.toolBrowserNavigateDefault, manager: manager)
            case .browserSnapshot:
                return tr(Tokens.toolBrowserSnapshotKey, default: Tokens.toolBrowserSnapshotDefault, manager: manager)
            case .browserAct:
                return tr(Tokens.toolBrowserActKey, default: Tokens.toolBrowserActDefault, manager: manager)
            case .browserScreenshot:
                return tr(Tokens.toolBrowserScreenshotKey, default: Tokens.toolBrowserScreenshotDefault, manager: manager)
            }
        }

        package static func toolFallbackTitle(_ toolName: String, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.toolFallbackKey, default: Tokens.toolFallbackDefault, manager: manager, toolName)
        }

        package static func undoTitle(manager: LanguageManager? = nil) -> String {
            tr(Tokens.undoTitleKey, default: Tokens.undoTitleDefault, manager: manager)
        }

        package static func undoMessage(hasFileChanges: Bool, manager: LanguageManager? = nil) -> String {
            if hasFileChanges {
                return tr(Tokens.undoWithCodeChangesKey, default: Tokens.undoWithCodeChangesDefault, manager: manager)
            }
            return tr(Tokens.undoNoCodeChangesKey, default: Tokens.undoNoCodeChangesDefault, manager: manager)
        }

        package static func undoRevertFiles(manager: LanguageManager? = nil) -> String {
            tr(Tokens.undoRevertFilesKey, default: Tokens.undoRevertFilesDefault, manager: manager)
        }

        package static func undoCancel(manager: LanguageManager? = nil) -> String {
            tr(Tokens.undoCancelKey, default: Tokens.undoCancelDefault, manager: manager)
        }

        package static func undoConfirm(manager: LanguageManager? = nil) -> String {
            tr(Tokens.undoConfirmKey, default: Tokens.undoConfirmDefault, manager: manager)
        }

        package static func compactDividerTitle(beforeTokens: Int, afterTokens: Int, manager: LanguageManager? = nil) -> String {
            trFormat(
                Tokens.compactDividerTitleKey,
                default: Tokens.compactDividerTitleDefault,
                manager: manager,
                Int64(beforeTokens),
                Int64(afterTokens)
            )
        }

        package static func compactShowSummaryTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.compactShowSummaryTooltipKey, default: Tokens.compactShowSummaryTooltipDefault, manager: manager)
        }

        package static func grillHeader(manager: LanguageManager? = nil) -> String {
            tr(Tokens.grillHeaderKey, default: Tokens.grillHeaderDefault, manager: manager)
        }

        package static func grillRecommended(manager: LanguageManager? = nil) -> String {
            tr(Tokens.grillRecommendedKey, default: Tokens.grillRecommendedDefault, manager: manager)
        }

        package static func learnBannerTitle(kind: HarnessLearnArtifactKind, slug: String, manager: LanguageManager? = nil) -> String {
            switch kind {
            case .rule:
                return trFormat(Tokens.learnRuleBannerKey, default: Tokens.learnRuleBannerDefault, manager: manager, slug)
            case .skill:
                return trFormat(Tokens.learnSkillBannerKey, default: Tokens.learnSkillBannerDefault, manager: manager, slug)
            }
        }

        package static func learnDismissButton(manager: LanguageManager? = nil) -> String {
            tr(Tokens.learnDismissKey, default: Tokens.learnDismissDefault, manager: manager)
        }

        package static func learnPreviewButton(manager: LanguageManager? = nil) -> String {
            tr(Tokens.learnPreviewKey, default: Tokens.learnPreviewDefault, manager: manager)
        }

        package static func learnSaveButton(manager: LanguageManager? = nil) -> String {
            tr(Tokens.learnSaveKey, default: Tokens.learnSaveDefault, manager: manager)
        }

        package static func learnScopeLocal(manager: LanguageManager? = nil) -> String {
            tr(Tokens.learnScopeLocalKey, default: Tokens.learnScopeLocalDefault, manager: manager)
        }

        package static func learnScopeGlobal(manager: LanguageManager? = nil) -> String {
            tr(Tokens.learnScopeGlobalKey, default: Tokens.learnScopeGlobalDefault, manager: manager)
        }

        package static func planProceedButton(manager: LanguageManager? = nil) -> String {
            tr(Tokens.planProceedButtonKey, default: Tokens.planProceedButtonDefault, manager: manager)
        }

        package static func planProceedPrompt(manager: LanguageManager? = nil) -> String {
            tr(Tokens.planProceedPromptKey, default: Tokens.planProceedPromptDefault, manager: manager)
        }

        package static func planProceedTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.planProceedTooltipKey, default: Tokens.planProceedTooltipDefault, manager: manager)
        }

        package static func stickyModeChipTitle(slug: String, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.stickyModeChipTitleKey, default: Tokens.stickyModeChipTitleDefault, manager: manager, slug)
        }

        package static func stickyModeDismissTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.stickyModeDismissTooltipKey, default: Tokens.stickyModeDismissTooltipDefault, manager: manager)
        }
    }
}
