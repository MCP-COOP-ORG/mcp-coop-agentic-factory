// ABOUTME: DesignSystem/Localization/AppStrings+PromptComposer.swift
// ROLE: Локализация поля ввода промпта, палитр автодополнения (/, @, #), вложений, переключателей режимов и токенов.
// BOUNDARIES: Чистые вызовы AppStrings.tr / trFormat; запрещены зависимости от PresentationState или AppKit.
// CONTEXT: Обеспечивает локализованные плейсхолдеры, подсказки автодополнения и плашки режимов ввода для PromptComposer.

import Foundation

package extension AppStrings {
    enum PromptComposer {
        private enum Tokens {
            static let placeholderKey = "workspace.prompt.placeholder"
            static let addContextTooltipKey = "workspace.prompt.addContext.tooltip"
            static let addContextFilesKey = "workspace.prompt.addContext.files"
            static let addContextImagesKey = "workspace.prompt.addContext.images"
            static let addContextConnectorsKey = "workspace.prompt.addContext.connectors"
            static let attachmentRemoveTooltipKey = "workspace.prompt.attachment.removeTooltip"
            static let attachmentImageLimitExceededKey = "workspace.prompt.attachments.imageLimitExceeded"
            static let sendTooltipKey = "workspace.prompt.sendTooltip"
            static let stopTooltipKey = "workspace.prompt.stopTooltip"
            static let voiceTooltipKey = "workspace.prompt.voiceTooltip"
            static let voiceStopTooltipKey = "workspace.prompt.voiceStopTooltip"
            static let voicePermissionDeniedTooltipKey = "workspace.prompt.voicePermissionDeniedTooltip"
            static let slashPaletteHeaderHintKey = "workspace.slash.palette.headerHint"
            static let atMentionPaletteHeaderHintKey = "workspace.atMention.palette.headerHint"
            static let atMentionPaletteCategoryHeaderHintKey = "workspace.atMention.palette.categoryHeaderHint"
            static let atMentionPalettePrioritySectionKey = "workspace.atMention.palette.prioritySection"
            static let atMentionPaletteEmptyKey = "workspace.atMention.palette.empty"
            static let atMentionPaletteBackToAllKey = "workspace.atMention.palette.backToAll"
            static let atMentionChipRemoveTooltipKey = "workspace.atMention.chip.removeTooltip"
            static let permissionsPopoverTitleKey = "workspace.permissions.popoverTitle"
            static let permissionsSelectorTooltipKey = "workspace.permissions.selectorTooltip"
            static let queueButtonTitleKey = "workspace.prompt.queueButtonTitle"
            static let queueButtonTooltipKey = "workspace.prompt.queueButtonTooltip"
            static let queueButtonCountTooltipKey = "workspace.prompt.queueButtonCountTooltip"
            static let steeringScopeTitleKey = "workspace.prompt.steeringScope.title"
            static let steeringScopeWriteCountKey = "workspace.prompt.steeringScope.writeCount"
            static let steeringScopeReadCountKey = "workspace.prompt.steeringScope.readCount"
            static let steeringScopeFreezeCountKey = "workspace.prompt.steeringScope.freezeCount"
            static let steeringScopeClearTooltipKey = "workspace.prompt.steeringScope.clearTooltip"
            static let raceModeTitleKey = "workspace.prompt.raceMode.title"
            static let raceModeTooltipActiveKey = "workspace.prompt.raceMode.tooltipActive"
            static let raceModeTooltipDisabledKey = "workspace.prompt.raceMode.tooltipDisabled"
        }

        package static func placeholder(manager: LanguageManager? = nil) -> String {
            tr(Tokens.placeholderKey, manager: manager)
        }

        package static func addContextTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.addContextTooltipKey, manager: manager)
        }

        package static func addContextFiles(manager: LanguageManager? = nil) -> String {
            tr(Tokens.addContextFilesKey, manager: manager)
        }

        package static func addContextImages(manager: LanguageManager? = nil) -> String {
            tr(Tokens.addContextImagesKey, manager: manager)
        }

        package static func addContextConnectors(manager: LanguageManager? = nil) -> String {
            tr(Tokens.addContextConnectorsKey, manager: manager)
        }

        package static func attachmentRemoveTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.attachmentRemoveTooltipKey, manager: manager)
        }

        package static func attachmentImageLimitExceeded(
            _ maxCount: Int,
            manager: LanguageManager? = nil
        ) -> String {
            trFormat(Tokens.attachmentImageLimitExceededKey, manager: manager, Int64(maxCount))
        }

        package static func sendTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.sendTooltipKey, manager: manager)
        }

        package static func stopTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.stopTooltipKey, manager: manager)
        }

        package static func voiceTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.voiceTooltipKey, manager: manager)
        }

        package static func voiceStopTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.voiceStopTooltipKey, manager: manager)
        }

        package static func voicePermissionDeniedTooltip(manager: LanguageManager? = nil) -> String {
            tr(
                Tokens.voicePermissionDeniedTooltipKey,
                manager: manager
            )
        }

        package static func slashPaletteHeaderHint(manager: LanguageManager? = nil) -> String {
            tr(Tokens.slashPaletteHeaderHintKey, manager: manager)
        }

        package static func atMentionPaletteHeaderHint(manager: LanguageManager? = nil) -> String {
            tr(
                Tokens.atMentionPaletteHeaderHintKey,
                manager: manager
            )
        }

        package static func atMentionPaletteCategoryHeaderHint(_ categoryTitle: String,
                                                               manager: LanguageManager? = nil) -> String {
            trFormat(
                Tokens.atMentionPaletteCategoryHeaderHintKey,
                manager: manager,
                categoryTitle
            )
        }

        package static func atMentionPalettePrioritySection(manager: LanguageManager? = nil) -> String {
            tr(
                Tokens.atMentionPalettePrioritySectionKey,
                manager: manager
            )
        }

        package static func atMentionPaletteEmpty(manager: LanguageManager? = nil) -> String {
            tr(Tokens.atMentionPaletteEmptyKey, manager: manager)
        }

        package static func atMentionPaletteBackToAll(manager: LanguageManager? = nil) -> String {
            tr(Tokens.atMentionPaletteBackToAllKey, manager: manager)
        }

        package static func atMentionChipRemoveTooltip(manager: LanguageManager? = nil) -> String {
            tr(
                Tokens.atMentionChipRemoveTooltipKey,
                manager: manager
            )
        }

        package static func permissionsPopoverTitle(manager: LanguageManager? = nil) -> String {
            tr(Tokens.permissionsPopoverTitleKey, manager: manager)
        }

        package static func permissionsSelectorTooltip(manager: LanguageManager? = nil) -> String {
            tr(
                Tokens.permissionsSelectorTooltipKey,
                manager: manager
            )
        }

        package static func queueButtonTitle(manager: LanguageManager? = nil) -> String {
            tr(Tokens.queueButtonTitleKey, manager: manager)
        }

        package static func queueButtonTooltip(queuedCount: Int = 0, manager: LanguageManager? = nil) -> String {
            if queuedCount > 0 {
                return trFormat(Tokens.queueButtonCountTooltipKey, manager: manager, Int64(queuedCount))
            }
            return tr(Tokens.queueButtonTooltipKey, manager: manager)
        }

        package static func steeringScopeTitle(nodeCount: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.steeringScopeTitleKey, manager: manager, Int64(nodeCount))
        }

        package static func steeringScopeWriteCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.steeringScopeWriteCountKey, manager: manager, Int64(count))
        }

        package static func steeringScopeReadCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.steeringScopeReadCountKey, manager: manager, Int64(count))
        }

        package static func steeringScopeFreezeCount(_ count: Int, manager: LanguageManager? = nil) -> String {
            trFormat(Tokens.steeringScopeFreezeCountKey, manager: manager, Int64(count))
        }

        package static func steeringScopeClearTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.steeringScopeClearTooltipKey, manager: manager)
        }

        package static func raceModeTitle(manager: LanguageManager? = nil) -> String {
            tr(Tokens.raceModeTitleKey, manager: manager)
        }

        package static func raceModeTooltipActive(manager: LanguageManager? = nil) -> String {
            tr(Tokens.raceModeTooltipActiveKey, manager: manager)
        }

        package static func raceModeTooltipDisabled(manager: LanguageManager? = nil) -> String {
            tr(Tokens.raceModeTooltipDisabledKey, manager: manager)
        }
    }
}
