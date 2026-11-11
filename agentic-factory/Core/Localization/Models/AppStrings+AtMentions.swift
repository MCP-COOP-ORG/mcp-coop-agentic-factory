//
//  AppStrings+AtMentions.swift
//  MCP Coop: Agentic Factory
//  Core/Localization/Models
//  Типизированные локализованные строки (`RU` / `EN`) для подсистемы `@`-меншенов:
//  шапки палитры, навигация по категориям, 7 контуров фабрики и тултипы чипов (SDD AC-1..AC-8 / Zero Magic Strings / SRP)
//

import Foundation

@MainActor
public extension AppStrings {
    // MARK: - Всплывающая палитра @-меншенов в PromptComposer (AC-2)

    /// Подсказка навигации по клавиатуре в шапке палитры @-меншенов.
    static var atMentionPaletteHeaderHint: String {
        LanguageManager.shared.localized(
            "workspace.atMention.palette.headerHint",
            defaultValue: "Context & Mentions — ↑↓ navigate · ↵ select · Esc close",
            comment: "Subtle keyboard navigation hint header inside the @-mentions autocomplete palette"
        )
    }

    /// Подсказка навигации по клавиатуре внутри выбранной категории @-меншенов.
    static func atMentionPaletteCategoryHeaderHint(categoryTitle: String) -> String {
        let format = LanguageManager.shared.localized(
            "workspace.atMention.palette.categoryHeaderHint",
            defaultValue: "%@ — ↑↓ navigate · ↵ select · Esc back",
            comment: "Keyboard navigation hint header when viewing items within a selected @-mention category"
        )
        return String(format: format, categoryTitle)
    }

    /// Текст кнопки возврата ко всем категориям в шапке палитры.
    static var atMentionPaletteBackToAllTitle: String {
        LanguageManager.shared.localized(
            "workspace.atMention.palette.backToAll",
            defaultValue: "All Categories",
            comment: "Back button label inside the @-mention palette to return to category list"
        )
    }

    /// Компактная метка приоритетного элемента текущей сессии (изменённый файл из Changes, недавний артефакт).
    static var atMentionPalettePrioritySectionLabel: String {
        LanguageManager.shared.localized(
            "workspace.atMention.palette.prioritySection",
            defaultValue: "Active Session",
            comment: "Section label or badge for priority session items in the @ palette"
        )
    }

    /// Сообщение при отсутствии подходящих результатов поиска в палитре.
    static var atMentionPaletteEmptyTitle: String {
        LanguageManager.shared.localized(
            "workspace.atMention.palette.empty",
            defaultValue: "No matching context found",
            comment: "Placeholder message shown when no @-mention candidates match the search query"
        )
    }

    /// Тултип кнопки «×» удаления плашки меншена из композера.
    static var atMentionRemoveChipTooltip: String {
        LanguageManager.shared.localized(
            "workspace.atMention.chip.removeTooltip",
            defaultValue: "Remove Mention",
            comment: "Tooltip for the x button on an attached @-mention chip in PromptComposer"
        )
    }

    // MARK: - Локализованные названия и описания 7 категорий AtMentionCategoryKind (AC-1, AC-2)

    /// Локализованный заголовок категории контура @-меншенов.
    static func atMentionCategoryTitle(for category: AtMentionCategoryKind) -> String {
        switch category {
        case .filesAndFolders:
            return LanguageManager.shared.localized(
                "workspace.atMention.category.filesAndFolders.title",
                defaultValue: "Files & Folders",
                comment: "Category title for workspace files and directories in @ palette"
            )
        case .astSymbols:
            return LanguageManager.shared.localized(
                "workspace.atMention.category.astSymbols.title",
                defaultValue: "Code Symbols",
                comment: "Category title for AST declarations (functions, structs, classes) in @ palette"
            )
        case .contextGraph:
            return LanguageManager.shared.localized(
                "workspace.atMention.category.contextGraph.title",
                defaultValue: "Context Graph",
                comment: "Category title for architectural GoT nodes in @ palette"
            )
        case .git:
            return LanguageManager.shared.localized(
                "workspace.atMention.category.git.title",
                defaultValue: "Git Diff & Commits",
                comment: "Category title for working-tree diff and unpushed commits in @ palette"
            )
        case .subagents:
            return LanguageManager.shared.localized(
                "workspace.atMention.category.subagents.title",
                defaultValue: "Subagents Squad",
                comment: "Category title for resident squad agents (@explorer, @implementer, @reviewer) in @ palette"
            )
        case .artifacts:
            return LanguageManager.shared.localized(
                "workspace.atMention.category.artifacts.title",
                defaultValue: "Session Artifacts",
                comment: "Category title for quarantined session artifacts in @ palette"
            )
        case .mcpResources:
            return LanguageManager.shared.localized(
                "workspace.atMention.category.mcpResources.title",
                defaultValue: "MCP Resources",
                comment: "Category title for live MCP server resources in @ palette"
            )
        }
    }

    /// Локализованное краткое описание категории контура @-меншенов.
    static func atMentionCategorySummary(for category: AtMentionCategoryKind) -> String {
        switch category {
        case .filesAndFolders:
            return LanguageManager.shared.localized(
                "workspace.atMention.category.filesAndFolders.summary",
                defaultValue: "Relative paths and directories with structural passports",
                comment: "Category summary for files and folders in @ palette"
            )
        case .astSymbols:
            return LanguageManager.shared.localized(
                "workspace.atMention.category.astSymbols.summary",
                defaultValue: "Swift declarations and signatures with line anchors",
                comment: "Category summary for code symbols in @ palette"
            )
        case .contextGraph:
            return LanguageManager.shared.localized(
                "workspace.atMention.category.contextGraph.summary",
                defaultValue: "Architectural contracts, decisions, and module specs",
                comment: "Category summary for context graph nodes in @ palette"
            )
        case .git:
            return LanguageManager.shared.localized(
                "workspace.atMention.category.git.summary",
                defaultValue: "Working tree unstaged/staged diff and unpushed commits",
                comment: "Category summary for git diff & commits in @ palette"
            )
        case .subagents:
            return LanguageManager.shared.localized(
                "workspace.atMention.category.subagents.summary",
                defaultValue: "Specialized roles for parallel research and implementation",
                comment: "Category summary for subagents squad in @ palette"
            )
        case .artifacts:
            return LanguageManager.shared.localized(
                "workspace.atMention.category.artifacts.summary",
                defaultValue: "Plans, walkthroughs, images, and attachments from current session",
                comment: "Category summary for session artifacts in @ palette"
            )
        case .mcpResources:
            return LanguageManager.shared.localized(
                "workspace.atMention.category.mcpResources.summary",
                defaultValue: "Discovered resources from connected MCP tool servers",
                comment: "Category summary for MCP resources in @ palette"
            )
        }
    }
}

// MARK: - Удобные свойства локализации на перечислении AtMentionCategoryKind (AC-1, AC-2)

extension AtMentionCategoryKind {
    /// Локализованный заголовок категории.
    @MainActor
    public var localizedTitle: String {
        AppStrings.atMentionCategoryTitle(for: self)
    }

    /// Локализованное краткое описание категории.
    @MainActor
    public var localizedSummary: String {
        AppStrings.atMentionCategorySummary(for: self)
    }
}
