// ABOUTME: DesignSystem/Accessibility/AppAccessibilityIDs+PromptComposer.swift
// ROLE: Канонические accessibility-идентификаторы композера промпта, чипов вложений, палитр автодополнения и нижней панели.
// BOUNDARIES: Запрещены ручные строковые конкатенации в обход AppAccessibilityIDs.scopedID.
// CONTEXT: spec/swift6-modular-architecture-sdd.md (Раздел 6, DesignSystem/Accessibility)

package import Foundation

package extension AppAccessibilityIDs {
    enum PromptComposer {
        private enum Tokens {
            static let scope = "composer"
            static let textEditor = "textEditor"
            static let attachmentChip = "attachmentChip"
            static let mentionChip = "mentionChip"
            static let addContextButton = "addContextButton"
            static let addContextFiles = "addContextFiles"
            static let addContextImages = "addContextImages"
            static let permissionModeChip = "permissionModeChip"
            static let permissionModeOption = "permissionModeOption"
            static let voiceButton = "voiceButton"
            static let sendStopButton = "sendStopButton"
            static let slashPalette = "slashPalette"
            static let slashPaletteOption = "slashPaletteOption"
            static let atMentionPalette = "atMentionPalette"
            static let atMentionPaletteOption = "atMentionPaletteOption"
        }

        package static let textEditor = scopedID(Tokens.scope, Tokens.textEditor)
        package static let addContextButton = scopedID(Tokens.scope, Tokens.addContextButton)
        package static let addContextFiles = scopedID(Tokens.scope, Tokens.addContextFiles)
        package static let addContextImages = scopedID(Tokens.scope, Tokens.addContextImages)
        package static let permissionModeChip = scopedID(Tokens.scope, Tokens.permissionModeChip)
        package static let voiceButton = scopedID(Tokens.scope, Tokens.voiceButton)
        package static let sendStopButton = scopedID(Tokens.scope, Tokens.sendStopButton)
        package static let slashPalette = scopedID(Tokens.scope, Tokens.slashPalette)
        package static let atMentionPalette = scopedID(Tokens.scope, Tokens.atMentionPalette)

        package static func attachmentChip(_ id: UUID) -> String {
            scopedID(Tokens.scope, Tokens.attachmentChip, item: id.uuidString)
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
    }
}
