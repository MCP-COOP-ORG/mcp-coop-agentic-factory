// ABOUTME: DesignSystem/Localization/AppStrings+PromptComposer.swift
// ROLE: Типизированная локализация композера промпта, вложений, диктовки, палитр автодополнения / и @ и пикера прав.
// BOUNDARIES: Содержит только ключи и форматтеры локализации композера без дублирования доменных расширений AppStrings.
// CONTEXT: Модуль DesignSystem (Localization) пакета AgenticFactoryKit.

import Foundation

package extension AppStrings {
    enum PromptComposer {
        private enum Tokens {
            static let placeholderKey = "workspace.prompt.placeholder"
            static let placeholderDefault = "Ask anything, @ to mention, / for actions"
            static let addContextTooltipKey = "workspace.prompt.addContext.tooltip"
            static let addContextTooltipDefault = "Add Context"
            static let addContextFilesKey = "workspace.prompt.addContext.files"
            static let addContextFilesDefault = "Files"
            static let addContextImagesKey = "workspace.prompt.addContext.images"
            static let addContextImagesDefault = "Images"
            static let addContextConnectorsKey = "workspace.prompt.addContext.connectors"
            static let addContextConnectorsDefault = "Connectors"
            static let attachmentRemoveTooltipKey = "workspace.prompt.attachment.removeTooltip"
            static let attachmentRemoveTooltipDefault = "Remove Attachment"
            static let sendTooltipKey = "workspace.prompt.sendTooltip"
            static let sendTooltipDefault = "Send Message"
            static let stopTooltipKey = "workspace.prompt.stopTooltip"
            static let stopTooltipDefault = "Stop Generation"
            static let voiceTooltipKey = "workspace.prompt.voiceTooltip"
            static let voiceTooltipDefault = "Voice Input"
            static let voiceStopTooltipKey = "workspace.prompt.voiceStopTooltip"
            static let voiceStopTooltipDefault = "Stop Voice Input"
            static let voicePermissionDeniedTooltipKey = "workspace.prompt.voicePermissionDeniedTooltip"
            static let voicePermissionDeniedTooltipDefault = "Microphone access denied — Click to open System Settings"

            static let slashPaletteHeaderHintKey = "workspace.slash.palette.headerHint"
            static let slashPaletteHeaderHintDefault = "Commands & Skills — ↑↓ navigate · ↵ select · Esc close"

            static let atMentionPaletteHeaderHintKey = "workspace.atMention.palette.headerHint"
            static let atMentionPaletteHeaderHintDefault = "Context & Mentions — ↑↓ navigate · ↵ select · Esc close"
            static let atMentionPaletteCategoryHeaderHintKey = "workspace.atMention.palette.categoryHeaderHint"
            static let atMentionPaletteCategoryHeaderHintDefault = "%@ — ↑↓ navigate · ↵ select · Esc back"
            static let atMentionPalettePrioritySectionKey = "workspace.atMention.palette.prioritySection"
            static let atMentionPalettePrioritySectionDefault = "Active Session"
            static let atMentionPaletteEmptyKey = "workspace.atMention.palette.empty"
            static let atMentionPaletteEmptyDefault = "No matching context found"
            static let atMentionPaletteBackToAllKey = "workspace.atMention.palette.backToAll"
            static let atMentionPaletteBackToAllDefault = "All Categories"
            static let atMentionChipRemoveTooltipKey = "workspace.atMention.chip.removeTooltip"
            static let atMentionChipRemoveTooltipDefault = "Remove Mention"

            static let permissionsPopoverTitleKey = "workspace.permissions.popoverTitle"
            static let permissionsPopoverTitleDefault = "Local Permissions"
            static let permissionsSelectorTooltipKey = "workspace.permissions.selectorTooltip"
            static let permissionsSelectorTooltipDefault = "Local terminal permission mode"
        }

        package static func placeholder(manager: LanguageManager? = nil) -> String {
            tr(Tokens.placeholderKey, default: Tokens.placeholderDefault, manager: manager)
        }

        package static func addContextTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.addContextTooltipKey, default: Tokens.addContextTooltipDefault, manager: manager)
        }

        package static func addContextFiles(manager: LanguageManager? = nil) -> String {
            tr(Tokens.addContextFilesKey, default: Tokens.addContextFilesDefault, manager: manager)
        }

        package static func addContextImages(manager: LanguageManager? = nil) -> String {
            tr(Tokens.addContextImagesKey, default: Tokens.addContextImagesDefault, manager: manager)
        }

        package static func addContextConnectors(manager: LanguageManager? = nil) -> String {
            tr(Tokens.addContextConnectorsKey, default: Tokens.addContextConnectorsDefault, manager: manager)
        }

        package static func attachmentRemoveTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.attachmentRemoveTooltipKey, default: Tokens.attachmentRemoveTooltipDefault, manager: manager)
        }

        package static func sendTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.sendTooltipKey, default: Tokens.sendTooltipDefault, manager: manager)
        }

        package static func stopTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.stopTooltipKey, default: Tokens.stopTooltipDefault, manager: manager)
        }

        package static func voiceTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.voiceTooltipKey, default: Tokens.voiceTooltipDefault, manager: manager)
        }

        package static func voiceStopTooltip(manager: LanguageManager? = nil) -> String {
            tr(Tokens.voiceStopTooltipKey, default: Tokens.voiceStopTooltipDefault, manager: manager)
        }

        package static func voicePermissionDeniedTooltip(manager: LanguageManager? = nil) -> String {
            tr(
                Tokens.voicePermissionDeniedTooltipKey,
                default: Tokens.voicePermissionDeniedTooltipDefault,
                manager: manager
            )
        }

        package static func slashPaletteHeaderHint(manager: LanguageManager? = nil) -> String {
            tr(Tokens.slashPaletteHeaderHintKey, default: Tokens.slashPaletteHeaderHintDefault, manager: manager)
        }

        package static func atMentionPaletteHeaderHint(manager: LanguageManager? = nil) -> String {
            tr(
                Tokens.atMentionPaletteHeaderHintKey,
                default: Tokens.atMentionPaletteHeaderHintDefault,
                manager: manager
            )
        }

        package static func atMentionPaletteCategoryHeaderHint(_ categoryTitle: String,
                                                               manager: LanguageManager? = nil) -> String {
            trFormat(
                Tokens.atMentionPaletteCategoryHeaderHintKey,
                default: Tokens.atMentionPaletteCategoryHeaderHintDefault,
                manager: manager,
                categoryTitle
            )
        }

        package static func atMentionPalettePrioritySection(manager: LanguageManager? = nil) -> String {
            tr(
                Tokens.atMentionPalettePrioritySectionKey,
                default: Tokens.atMentionPalettePrioritySectionDefault,
                manager: manager
            )
        }

        package static func atMentionPaletteEmpty(manager: LanguageManager? = nil) -> String {
            tr(Tokens.atMentionPaletteEmptyKey, default: Tokens.atMentionPaletteEmptyDefault, manager: manager)
        }

        package static func atMentionPaletteBackToAll(manager: LanguageManager? = nil) -> String {
            tr(Tokens.atMentionPaletteBackToAllKey, default: Tokens.atMentionPaletteBackToAllDefault, manager: manager)
        }

        package static func atMentionChipRemoveTooltip(manager: LanguageManager? = nil) -> String {
            tr(
                Tokens.atMentionChipRemoveTooltipKey,
                default: Tokens.atMentionChipRemoveTooltipDefault,
                manager: manager
            )
        }

        package static func permissionsPopoverTitle(manager: LanguageManager? = nil) -> String {
            tr(Tokens.permissionsPopoverTitleKey, default: Tokens.permissionsPopoverTitleDefault, manager: manager)
        }

        package static func permissionsSelectorTooltip(manager: LanguageManager? = nil) -> String {
            tr(
                Tokens.permissionsSelectorTooltipKey,
                default: Tokens.permissionsSelectorTooltipDefault,
                manager: manager
            )
        }
    }
}
