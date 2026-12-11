// ABOUTME: DesignSystem/Accessibility/AppAccessibilityIDs+PromptComposer.swift
// ROLE: Канонические accessibility-идентификаторы композера промпта, чипов вложений, палитр автодополнения и нижней панели.
// BOUNDARIES: Запрещены ручные строковые конкатенации в обход AppAccessibilityIDs.scopedID.
// CONTEXT: Связывает контролы ввода промпта, меню слэш-команд и модальные чипы с тестовыми селекторами UI.

package import Foundation

package extension AppAccessibilityIDs {
    enum PromptComposer {
        private enum Tokens {
            static let scope = "composer"
            static let textEditor = "textEditor"
            static let attachmentStrip = "attachmentStrip"
            static let attachmentChip = "attachmentChip"
            static let attachmentRemoveButton = "attachmentRemoveButton"
            static let attachmentLimitNotice = "attachmentLimitNotice"
            static let mentionChip = "mentionChip"
            static let addContextButton = "addContextButton"
            static let addContextFiles = "addContextFiles"
            static let addContextImages = "addContextImages"
            static let permissionModeChip = "permissionModeChip"
            static let permissionModeOption = "permissionModeOption"
            static let voiceButton = "voiceButton"
            static let sendStopButton = "sendStopButton"
            static let queueButton = "queueButton"
            static let slashPalette = "slashPalette"
            static let slashPaletteOption = "slashPaletteOption"
            static let atMentionPalette = "atMentionPalette"
            static let atMentionPaletteOption = "atMentionPaletteOption"
            static let atMentionCategoryOption = "atMentionCategoryOption"
            static let atMentionSubmenu = "atMentionSubmenu"
            static let stickyReadOnlyChip = "stickyReadOnlyChip"
            static let stickyReadOnlyDismissButton = "stickyReadOnlyDismissButton"
            static let steeringScopeBar = "steeringScopeBar"
            static let steeringScopeClearButton = "steeringScopeClearButton"
            static let raceModeToggle = "raceModeToggle"
        }

        package static let textEditor = scopedID(Tokens.scope, Tokens.textEditor)
        package static let attachmentStrip = scopedID(Tokens.scope, Tokens.attachmentStrip)
        package static let attachmentLimitNotice = scopedID(Tokens.scope, Tokens.attachmentLimitNotice)
        package static let addContextButton = scopedID(Tokens.scope, Tokens.addContextButton)
        package static let addContextFiles = scopedID(Tokens.scope, Tokens.addContextFiles)
        package static let addContextImages = scopedID(Tokens.scope, Tokens.addContextImages)
        package static let permissionModeChip = scopedID(Tokens.scope, Tokens.permissionModeChip)
        package static let voiceButton = scopedID(Tokens.scope, Tokens.voiceButton)
        package static let sendStopButton = scopedID(Tokens.scope, Tokens.sendStopButton)
        package static let queueButton = scopedID(Tokens.scope, Tokens.queueButton)
        package static let slashPalette = scopedID(Tokens.scope, Tokens.slashPalette)
        package static let atMentionPalette = scopedID(Tokens.scope, Tokens.atMentionPalette)
        package static let atMentionSubmenu = scopedID(Tokens.scope, Tokens.atMentionSubmenu)
        package static let stickyReadOnlyChip = scopedID(Tokens.scope, Tokens.stickyReadOnlyChip)
        package static let stickyReadOnlyDismissButton = scopedID(Tokens.scope, Tokens.stickyReadOnlyDismissButton)
        package static let steeringScopeBar = scopedID(Tokens.scope, Tokens.steeringScopeBar)
        package static let steeringScopeClearButton = scopedID(Tokens.scope, Tokens.steeringScopeClearButton)
        package static let raceModeToggle = scopedID(Tokens.scope, Tokens.raceModeToggle)

        package static func attachmentChip(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.attachmentChip, item: id.uuidString)
        }

        package static func attachmentRemoveButton(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.attachmentRemoveButton, item: id.uuidString)
        }

        package static func mentionChip(_ id: String) -> String {
            scopedID(Tokens.scope, Tokens.mentionChip, item: id)
        }

        package static func permissionModeOption(_ rawValue: String) -> String {
            scopedID(Tokens.scope, Tokens.permissionModeOption, item: rawValue)
        }

        package static func slashPaletteOption(_ id: String) -> String {
            scopedID(Tokens.scope, Tokens.slashPaletteOption, item: id)
        }

        package static func atMentionPaletteOption(_ id: String) -> String {
            scopedID(Tokens.scope, Tokens.atMentionPaletteOption, item: id)
        }

        package static func atMentionCategoryOption(_ rawValue: String) -> String {
            scopedID(Tokens.scope, Tokens.atMentionCategoryOption, item: rawValue)
        }
    }
}
