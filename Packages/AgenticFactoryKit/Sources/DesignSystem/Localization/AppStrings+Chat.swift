// ABOUTME: DesignSystem/Localization/AppStrings+Chat.swift
// ROLE: Типизированная локализация единого таймлайна чата, аккордеонов шагов, Undo и карточек /grill-me, /learn, /plan и /compact.
// BOUNDARIES: Содержит только ключи и форматтеры локализации чата без бизнес-логики и состояния.
// CONTEXT: Предоставляет типизированные EN/RU строки и форматтеры для карточек сообщений, интерактивных действий и таймлайна.

package import Domain
import Foundation

package extension AppStrings {
    enum Chat {
        private enum Tokens {
            static let workingStatusKey = "workspace.output.workingStatus"
            static let thoughtForKey = "workspace.output.thoughtFor"
            static let workedForKey = "workspace.output.workedFor"
            static let expandPromptTooltipKey = "workspace.output.expandPromptTooltip"
            static let undoTooltipKey = "workspace.output.undoTooltip"
            static let copyTooltipKey = "workspace.output.copyTooltip"
            static let copiedTooltipKey = "workspace.output.copiedTooltip"
            static let copyCodeTooltipKey = "workspace.output.code.copyTooltip"
            static let defaultCodeLanguageKey = "workspace.output.code.defaultLanguage"
            static let cognitiveDecisionKey = "workspace.output.cognitive.decision"
            static let cognitiveExecutionKey = "workspace.output.cognitive.execution"
            static let hookTitleKey = "workspace.output.hookTitle"
            static let toolReadKey = "workspace.output.tool.read"
            static let toolWriteKey = "workspace.output.tool.write"
            static let toolEditKey = "workspace.output.tool.edit"
            static let toolSearchKey = "workspace.output.tool.search"
            static let toolRunCommandKey = "workspace.output.tool.runCommand"
            static let toolSubagentKey = "workspace.output.tool.subagent"
            static let toolSearchRoleBlueprintsKey = "workspace.output.tool.searchRoleBlueprints"
            static let toolCompleteHandoffKey = "workspace.output.tool.completeHandoff"
            static let toolAdvancePhaseKey = "workspace.output.tool.advancePhase"
            static let toolBrowserNavigateKey = "workspace.output.tool.browserNavigate"
            static let toolBrowserSnapshotKey = "workspace.output.tool.browserSnapshot"
            static let toolBrowserActKey = "workspace.output.tool.browserAct"
            static let toolBrowserScreenshotKey = "workspace.output.tool.browserScreenshot"
            static let toolFallbackKey = "workspace.output.tool.fallback"
            static let undoTitleKey = "workspace.output.undo.title"
            static let undoWithCodeChangesKey = "workspace.output.undo.withCodeChanges"
            static let undoNoCodeChangesKey = "workspace.output.undo.noCodeChanges"
            static let undoRevertFilesKey = "workspace.output.undo.revertFiles"
            static let undoCancelKey = "workspace.output.undo.cancel"
            static let undoConfirmKey = "workspace.output.undo.confirm"
            static let compactDividerTitleKey = "workspace.slash.compact.dividerTitle"
            static let compactShowSummaryTooltipKey = "workspace.slash.compact.showSummaryTooltip"
            static let grillHeaderKey = "workspace.slash.grillCard.header"
            static let grillRecommendedKey = "workspace.slash.grillCard.recommended"
            static let learnRuleBannerKey = "workspace.slash.learn.bannerTitle.rule"
            static let learnSkillBannerKey = "workspace.slash.learn.bannerTitle.skill"
            static let learnDismissKey = "workspace.slash.learn.dismissButton"
            static let learnPreviewKey = "workspace.slash.learn.previewButton"
            static let learnSaveKey = "workspace.slash.learn.saveButton"
            static let learnScopeLocalKey = "workspace.slash.learn.scope.local"
            static let learnScopeGlobalKey = "workspace.slash.learn.scope.global"
            static let planProceedButtonKey = "workspace.slash.plan.proceedButton"
            static let planProceedPromptKey = "workspace.slash.plan.proceedPrompt"
            static let planProceedTooltipKey = "workspace.slash.plan.proceedTooltip"
            static let stickyModeChipTitleKey = "workspace.slash.stickyMode.chipTitle"
            static let stickyModeDismissTooltipKey = "workspace.slash.stickyMode.dismissTooltip"
            static let relativeJustNowKey = "chat.timeline.relativeJustNow"
            static let relativeMinutesAgoKey = "chat.timeline.relativeMinutesAgo"
            static let relativeHoursAgoKey = "chat.timeline.relativeHoursAgo"
            static let operationsSummaryKey = "chat.timeline.operationsSummary"
            static let operationSingleSummaryKey = "chat.timeline.operationSingleSummary"
            static let openLiveBrowserKey = "chat.timeline.openLiveBrowser"
            static let revealInFinderKey = "chat.timeline.revealInFinder"
            static let copyPathKey = "chat.timeline.copyPath"
            static let overlayMinimizeKey = "chat.timeline.overlayMinimize"
            static let overlayExpandKey = "chat.timeline.overlayExpand"
            static let outcomeGrillTitleKey = "chat.timeline.outcomeGrillTitle"
            static let outcomeLearnSavedKey = "chat.timeline.outcomeLearnSaved"
            static let outcomeLearnDismissedKey = "chat.timeline.outcomeLearnDismissed"
            static let outcomePlanConfirmedKey = "chat.timeline.outcomePlanConfirmed"
            static let anchorPreviewCounterKey = "chat.timeline.anchorPreviewCounter"
            static let anchorGroupPreviewCounterKey = "chat.timeline.anchorGroupPreviewCounter"
            static let scrollToBottomTooltipKey = "chat.timeline.scrollToBottomTooltip"
            static let rateTurnPositiveTooltipKey = "chat.timeline.rateTurnPositiveTooltip"
            static let rateTurnNegativeTooltipKey = "chat.timeline.rateTurnNegativeTooltip"
            static let thinkingStatusKey = "chat.conveyor.thinkingStatus"
            static let queuedStatusKey = "chat.conveyor.queuedStatus"
            static let runningStatusKey = "chat.conveyor.runningStatus"
            static let queuePausedTitleKey = "chat.conveyor.queuePausedTitle"
            static let queuePausedCountKey = "chat.conveyor.queuePausedCount"
            static let runNowActionKey = "chat.conveyor.runNowAction"
            static let resumeQueueActionKey = "chat.conveyor.resumeQueueAction"
            static let clearQueueActionKey = "chat.conveyor.clearQueueAction"
            static let retryTurnActionKey = "chat.conveyor.retryTurnAction"
            static let editQueuedActionKey = "chat.conveyor.editQueuedAction"
            static let removeQueuedActionKey = "chat.conveyor.removeQueuedAction"
            static let stoppedByUserTitleKey = "chat.conveyor.stoppedByUserTitle"
            static let reasoningToggleTooltipKey = "chat.conveyor.reasoningToggleTooltip"
            static let errorDetailsShowKey = "chat.conveyor.errorDetailsShow"
            static let errorDetailsHideKey = "chat.conveyor.errorDetailsHide"
            static let liveConveyorActiveCountKey = "chat.conveyor.liveActiveCount"
        }

        package static func workingStatus(manager: LanguageManager? = nil) -> String {
            tr(Tokens.workingStatusKey, manager: manager)
        }

        package static func thoughtFor(_ formattedDuration: String, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.thoughtForKey, manager: manager, formattedDuration)
        }

        package static func workedFor(_ formattedDuration: String, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.workedForKey, manager: manager, formattedDuration)
        }

        package static func expandPromptTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.expandPromptTooltipKey, manager: manager)
        }

        package static func undoTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.undoTooltipKey, manager: manager)
        }

        package static func copyTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.copyTooltipKey, manager: manager)
        }

        package static func copiedTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.copiedTooltipKey, manager: manager)
        }

        package static func copyCodeTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.copyCodeTooltipKey, manager: manager)
        }

        package static func defaultCodeLanguage(manager: LanguageManager? = nil) -> String {
            tr(Tokens.defaultCodeLanguageKey, manager: manager)
        }

        package static func cognitiveDecision(manager: LanguageManager? = nil) -> String {
            tr(Tokens.cognitiveDecisionKey, manager: manager)
        }

        package static func cognitiveExecution(manager: LanguageManager? = nil) -> String {
            tr(Tokens.cognitiveExecutionKey, manager: manager)
        }

        package static func hookTitle(_ hookName: String, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.hookTitleKey, manager: manager, hookName)
        }

        package static func toolActionTitle(_ kind: AgentToolKind, manager: LanguageManager? = nil) -> String {
            switch kind {
            case .readFile:
                tr(Tokens.toolReadKey, manager: manager)
            case .writeFile:
                tr(Tokens.toolWriteKey, manager: manager)
            case .editFile:
                tr(Tokens.toolEditKey, manager: manager)
            case .searchCodebase, .queryContext:
                tr(Tokens.toolSearchKey, manager: manager)
            case .runCommand:
                tr(Tokens.toolRunCommandKey, manager: manager)
            case .delegateSubagent:
                tr(Tokens.toolSubagentKey, manager: manager)
            case .searchRoleBlueprints:
                tr(Tokens.toolSearchRoleBlueprintsKey, manager: manager)
            case .completeHandoff:
                tr(Tokens.toolCompleteHandoffKey, manager: manager)
            case .advancePhase:
                tr(Tokens.toolAdvancePhaseKey, manager: manager)
            case .browserNavigate:
                tr(Tokens.toolBrowserNavigateKey, manager: manager)
            case .browserSnapshot:
                tr(Tokens.toolBrowserSnapshotKey, manager: manager)
            case .browserAct:
                tr(Tokens.toolBrowserActKey, manager: manager)
            case .browserScreenshot:
                tr(Tokens.toolBrowserScreenshotKey, manager: manager)
            }
        }

        package static func toolFallbackTitle(_ toolName: String, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.toolFallbackKey, manager: manager, toolName)
        }

        package static func undoTitle(manager: LanguageManager? = nil) -> String {
            tr(Tokens.undoTitleKey, manager: manager)
        }

        package static func undoMessage(hasFileChanges: Bool, manager: LanguageManager? = nil) -> String {
            if hasFileChanges {
                return tr(Tokens.undoWithCodeChangesKey, manager: manager)
            }
            return tr(Tokens.undoNoCodeChangesKey, manager: manager)
        }

        package static func undoRevertFiles(manager: LanguageManager? = nil) -> String {
            tr(Tokens.undoRevertFilesKey, manager: manager)
        }

        package static func undoCancel(manager: LanguageManager? = nil) -> String {
            tr(Tokens.undoCancelKey, manager: manager)
        }

        package static func undoConfirm(manager: LanguageManager? = nil) -> String {
            tr(Tokens.undoConfirmKey, manager: manager)
        }

        package static func compactDividerTitle(beforeTokens: Int, afterTokens: Int,
                                                manager: LanguageManager? = nil) -> String {
            trFormat(
                Tokens.compactDividerTitleKey,
                manager: manager,
                Int64(beforeTokens),
                Int64(afterTokens)
            )
        }

        package static func compactShowSummaryTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.compactShowSummaryTooltipKey, manager: manager)
        }

        package static func grillHeader(manager: LanguageManager? = nil) -> String {
            tr(Tokens.grillHeaderKey, manager: manager)
        }

        package static func grillRecommended(manager: LanguageManager? = nil) -> String {
            tr(Tokens.grillRecommendedKey, manager: manager)
        }

        package static func learnBannerTitle(
            kind: HarnessLearnArtifactKind,
            slug: String,
            manager: LanguageManager? = nil
        ) -> String {
            switch kind {
            case .rule:
                trFormat(Tokens.learnRuleBannerKey, manager: manager, slug)
            case .skill:
                trFormat(Tokens.learnSkillBannerKey, manager: manager, slug)
            }
        }

        package static func learnDismissButton(manager: LanguageManager? = nil) -> String {
            tr(Tokens.learnDismissKey, manager: manager)
        }

        package static func learnPreviewButton(manager: LanguageManager? = nil) -> String {
            tr(Tokens.learnPreviewKey, manager: manager)
        }

        package static func learnSaveButton(manager: LanguageManager? = nil) -> String {
            tr(Tokens.learnSaveKey, manager: manager)
        }

        package static func learnScopeLocal(manager: LanguageManager? = nil) -> String {
            tr(Tokens.learnScopeLocalKey, manager: manager)
        }

        package static func learnScopeGlobal(manager: LanguageManager? = nil) -> String {
            tr(Tokens.learnScopeGlobalKey, manager: manager)
        }

        package static func planProceedButton(manager: LanguageManager? = nil) -> String {
            tr(Tokens.planProceedButtonKey, manager: manager)
        }

        package static func planProceedPrompt(manager: LanguageManager? = nil) -> String {
            tr(Tokens.planProceedPromptKey, manager: manager)
        }

        package static func planProceedTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.planProceedTooltipKey, manager: manager)
        }

        package static func stickyModeChipTitle(slug: String, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.stickyModeChipTitleKey, manager: manager, slug)
        }

        package static func stickyModeDismissTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.stickyModeDismissTooltipKey, manager: manager)
        }

        package static func relativeJustNow(manager: LanguageManager? = nil) -> String {
            tr(Tokens.relativeJustNowKey, manager: manager)
        }

        package static func relativeMinutesAgo(minutes: Int, manager: LanguageManager? = nil) -> String {
            trFormat(
                Tokens.relativeMinutesAgoKey,
                manager: manager,
                Int64(minutes)
            )
        }

        package static func relativeHoursAgo(hours: Int, manager: LanguageManager? = nil) -> String {
            trFormat(
                Tokens.relativeHoursAgoKey,
                manager: manager,
                Int64(hours)
            )
        }

        package static func operationsSummary(count: Int, duration: String, manager: LanguageManager? = nil) -> String {
            if count == 1 {
                return trFormat(
                    Tokens.operationSingleSummaryKey,
                    manager: manager,
                    duration
                )
            }
            return trFormat(
                Tokens.operationsSummaryKey,
                manager: manager,
                Int64(count),
                duration
            )
        }

        package static func openLiveBrowser(manager: LanguageManager? = nil) -> String {
            tr(Tokens.openLiveBrowserKey, manager: manager)
        }

        package static func revealInFinder(manager: LanguageManager? = nil) -> String {
            tr(Tokens.revealInFinderKey, manager: manager)
        }

        package static func copyPath(manager: LanguageManager? = nil) -> String {
            tr(Tokens.copyPathKey, manager: manager)
        }

        package static func overlayMinimize(manager: LanguageManager? = nil) -> String {
            tr(Tokens.overlayMinimizeKey, manager: manager)
        }

        package static func overlayExpand(manager: LanguageManager? = nil) -> String {
            tr(Tokens.overlayExpandKey, manager: manager)
        }

        package static func outcomeGrillTitle(manager: LanguageManager? = nil) -> String {
            tr(Tokens.outcomeGrillTitleKey, manager: manager)
        }

        package static func outcomeLearnSaved(kind: String, slug: String, manager: LanguageManager? = nil) -> String {
            trFormat(
                Tokens.outcomeLearnSavedKey,
                manager: manager,
                kind,
                slug
            )
        }

        package static func outcomeLearnDismissed(kind: String, slug: String,
                                                  manager: LanguageManager? = nil) -> String {
            trFormat(
                Tokens.outcomeLearnDismissedKey,
                manager: manager,
                kind,
                slug
            )
        }

        package static func outcomePlanConfirmed(manager: LanguageManager? = nil) -> String {
            tr(Tokens.outcomePlanConfirmedKey, manager: manager)
        }

        package static func anchorPreviewCounter(
            index: Int,
            total: Int,
            manager: LanguageManager? = nil
        ) -> String {
            trFormat(
                Tokens.anchorPreviewCounterKey,
                manager: manager,
                Int64(index),
                Int64(total)
            )
        }

        package static func anchorGroupPreviewCounter(
            rangeLabel: String,
            total: Int,
            manager: LanguageManager? = nil
        ) -> String {
            trFormat(
                Tokens.anchorGroupPreviewCounterKey,
                manager: manager,
                rangeLabel,
                Int64(total)
            )
        }

        package static func scrollToBottomTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.scrollToBottomTooltipKey, manager: manager)
        }

        package static func rateTurnPositiveTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.rateTurnPositiveTooltipKey, manager: manager)
        }

        package static func rateTurnNegativeTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.rateTurnNegativeTooltipKey, manager: manager)
        }

        package static func thinkingStatus(manager: LanguageManager? = nil) -> String {
            tr(Tokens.thinkingStatusKey, manager: manager)
        }

        package static func queuedStatus(manager: LanguageManager? = nil) -> String {
            tr(Tokens.queuedStatusKey, manager: manager)
        }

        package static func runningStatus(manager: LanguageManager? = nil) -> String {
            tr(Tokens.runningStatusKey, manager: manager)
        }

        package static func queuePausedTitle(manager: LanguageManager? = nil) -> String {
            tr(Tokens.queuePausedTitleKey, manager: manager)
        }

        package static func queuePausedCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.queuePausedCountKey, manager: manager, Int64(count))
        }

        package static func runNowAction(manager: LanguageManager? = nil) -> String {
            tr(Tokens.runNowActionKey, manager: manager)
        }

        package static func resumeQueueAction(manager: LanguageManager? = nil) -> String {
            tr(Tokens.resumeQueueActionKey, manager: manager)
        }

        package static func clearQueueAction(manager: LanguageManager? = nil) -> String {
            tr(Tokens.clearQueueActionKey, manager: manager)
        }

        package static func retryTurnAction(manager: LanguageManager? = nil) -> String {
            tr(Tokens.retryTurnActionKey, manager: manager)
        }

        package static func editQueuedAction(manager: LanguageManager? = nil) -> String {
            tr(Tokens.editQueuedActionKey, manager: manager)
        }

        package static func removeQueuedAction(manager: LanguageManager? = nil) -> String {
            tr(Tokens.removeQueuedActionKey, manager: manager)
        }

        package static func stoppedByUserTitle(manager: LanguageManager? = nil) -> String {
            tr(Tokens.stoppedByUserTitleKey, manager: manager)
        }

        package static func reasoningToggleTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.reasoningToggleTooltipKey, manager: manager)
        }

        package static func errorDetailsShow(manager: LanguageManager? = nil) -> String {
            tr(Tokens.errorDetailsShowKey, manager: manager)
        }

        package static func errorDetailsHide(manager: LanguageManager? = nil) -> String {
            tr(Tokens.errorDetailsHideKey, manager: manager)
        }

        package static func liveConveyorActiveCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.liveConveyorActiveCountKey, manager: manager, Int64(count))
        }
    }
}
