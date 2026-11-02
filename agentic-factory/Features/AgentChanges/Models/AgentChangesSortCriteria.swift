//
//  AgentChangesSortCriteria.swift
//  MCP Coop: Agentic Factory
//  Features/AgentChanges/Models
//  Адаптация доменного типа изменений файлов (AgentChangeKind) к универсальной капсуле сортировки инспектора и стилевым токенам Xcode Source Control (SOLID / Open-Closed / DRY)
//

import SwiftUI

extension AgentChangeKind: InspectorSortCriterion {
    public static let resetAccessibilityID = AppAccessibilityIDs.inspectorChangesSortAll
    public static let resetSystemImage = AppSymbols.tabChanges
    public static let sortBarAccessibilityID = AppAccessibilityIDs.inspectorChangesSortBar
    public static let contentAccessibilityID = AppAccessibilityIDs.inspectorChangesContent
    public static let rowAccessibilityPrefix = AppAccessibilityIDs.inspectorChangesRowPrefix

    @MainActor
    public var title: String {
        switch self {
        case .added:
            return AppStrings.inspectorChangesSortAddedTitle
        case .modified:
            return AppStrings.inspectorChangesSortModifiedTitle
        case .deleted:
            return AppStrings.inspectorChangesSortDeletedTitle
        }
    }

    /// Нативные квадратные бейджи в стиле Xcode Source Control:
    /// `a.square.fill` (зелёный залитый квадрат с вырезом буквы `A`),
    /// `m.square` (синий контурный квадрат с буквой `M`),
    /// `d.square.fill` (красный залитый квадрат с вырезом буквы `D`).
    public var systemImage: String {
        switch self {
        case .added:
            return AppSymbols.changeAdded
        case .modified:
            return AppSymbols.changeModified
        case .deleted:
            return AppSymbols.changeDeleted
        }
    }

    public var accessibilityID: String {
        switch self {
        case .added:
            return AppAccessibilityIDs.inspectorChangesSortAdded
        case .modified:
            return AppAccessibilityIDs.inspectorChangesSortModified
        case .deleted:
            return AppAccessibilityIDs.inspectorChangesSortDeleted
        }
    }

    public var rowAccessibilityID: String {
        switch self {
        case .added:
            return AppAccessibilityIDs.inspectorChangesRowAdded
        case .modified:
            return AppAccessibilityIDs.inspectorChangesRowModified
        case .deleted:
            return AppAccessibilityIDs.inspectorChangesRowDeleted
        }
    }

    /// Семантический цвет статуса изменения файла из активной темы (`ThemePalette`).
    public func statusColor(in theme: any ThemePalette) -> Color {
        switch self {
        case .added:
            return theme.statusSuccess
        case .modified:
            return theme.statusInfo
        case .deleted:
            return theme.statusError
        }
    }

    /// Цвет иконки в верхней капсуле сортировки инспектора (`AppSortCriterion`).
    public func symbolColor(in theme: any ThemePalette) -> Color? {
        statusColor(in: theme)
    }

    /// Для залитых символов (`a.square.fill` и `d.square.fill`) включает `.symbolRenderingMode(.palette)`
    /// с контрастным белым цветом внутренней буквы (`statusBadgeCutout`), чтобы буквы `A` и `D` не просвечивали серым фоном карточки.
    public func symbolPrimaryCutoutColor(in theme: any ThemePalette) -> Color? {
        switch self {
        case .added, .deleted:
            return theme.statusBadgeCutout
        case .modified:
            return nil
        }
    }

    /// Увеличенный шрифт (`18pt`) специально для буквенных бейджей статуса файла (`A` / `M` / `D`).
    public func customSymbolFont(in theme: any ThemePalette) -> Font? {
        theme.typography.changeStatusBadgeIcon
    }

    /// Единый переиспользуемый рендерер иконки статуса изменения файла в стиле Xcode Source Control (`A` / `M` / `D`, `18pt`) для строк списка (100% DRY).
    @MainActor
    public func styledStatusIcon(
        in theme: any ThemePalette,
        opacity: Double = AppAnimations.statusIconActiveOpacity
    ) -> some View {
        AppPaletteSymbolView(
            systemImage: systemImage,
            font: theme.typography.changeStatusBadgeIcon,
            primaryCutoutColor: symbolPrimaryCutoutColor(in: theme),
            symbolColor: statusColor(in: theme).opacity(opacity)
        )
    }
}

public extension AgentChangedFileItem {
    /// Форматированная строка добавленных линий (`+64`) или `nil`, если добавлений нет.
    var formattedAddedLines: String? {
        addedStat.formattedText
    }

    /// Форматированная строка удалённых линий (`-7`) или `nil`, если удалений нет.
    var formattedDeletedLines: String? {
        deletedStat.formattedText
    }

    /// Показывать ли разделитель `/` между зелёным (`+N`) и красным (`-M`) счётчиками.
    var showsDiffSeparator: Bool {
        addedStat.isVisible && deletedStat.isVisible
    }

    /// Краткая сводка диффа (`+64`, `+18/-7` или `-29`).
    var formattedDiffSummary: String {
        [formattedAddedLines, formattedDeletedLines]
            .compactMap { $0 }
            .joined(separator: AgentChangeSyntaxTokens.diffCountSeparator)
    }
}
