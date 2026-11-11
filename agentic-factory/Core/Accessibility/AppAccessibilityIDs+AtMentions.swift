//
//  AppAccessibilityIDs+AtMentions.swift
//  MCP Coop: Agentic Factory
//  Core/Accessibility
//  Идентификаторы доступности (Accessibility IDs) для всплывающей палитры @-меншенов,
//  навигации по категориям, строк кандидатов, плашек в композере и таймлайне сообщений (SDD AC-1..AC-8 / Zero Magic Strings / SRP)
//

import Foundation

nonisolated public extension AppAccessibilityIDs {
    // MARK: - Всплывающая палитра @-меншенов в PromptComposer (AC-2)
    static let workspacePromptAtMentionPalette = "workspace.prompt.atMentionPalette"
    static let workspacePromptAtMentionCategoryBackButton = "workspace.prompt.atMentionPalette.backButton"

    private static let workspacePromptAtMentionCategoryRowPrefix = "workspace.prompt.atMentionPalette.category."
    private static let workspacePromptAtMentionCandidateRowPrefix = "workspace.prompt.atMentionPalette.row."
    private static let workspacePromptAtMentionChipPrefix = "workspace.prompt.atMention.chip."
    private static let workspacePromptAtMentionChipRemovePrefix = "workspace.prompt.atMention.remove."
    private static let workspaceOutputUserMentionChipPrefix = "workspace.output.userMention.chip."

    /// Идентификатор строки категории в палитре @-меншенов.
    static func workspacePromptAtMentionCategoryRow(category: String) -> String {
        "\(workspacePromptAtMentionCategoryRowPrefix)\(category)"
    }

    /// Идентификатор строки кандидата сущности в палитре @-меншенов.
    static func workspacePromptAtMentionCandidateRow(id: String) -> String {
        "\(workspacePromptAtMentionCandidateRowPrefix)\(id)"
    }

    /// Синоним для строки палитры автодополнения (100% DRY).
    static func workspacePromptAtMentionPaletteRow(id: String) -> String {
        workspacePromptAtMentionCandidateRow(id: id)
    }

    /// Идентификатор плашки меншена в строке вложений над композером.
    static func workspacePromptAtMentionChip(id: String) -> String {
        "\(workspacePromptAtMentionChipPrefix)\(id)"
    }

    /// Идентификатор кнопки «×» удаления плашки меншена из композера.
    static func workspacePromptAtMentionChipRemoveButton(id: String) -> String {
        "\(workspacePromptAtMentionChipRemovePrefix)\(id)"
    }

    /// Идентификатор плашки меншена в шапке баббла сообщения пользователя в выводе агента.
    static func workspaceOutputUserMentionChip(id: String) -> String {
        "\(workspaceOutputUserMentionChipPrefix)\(id)"
    }
}
