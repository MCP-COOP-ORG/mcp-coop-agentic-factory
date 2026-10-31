//
//  AgentChangesSortCriteria.swift
//  MCP Coop: Agentic Factory
//  Features/AgentChanges/Models
//  Адаптация доменной модели статуса изменения файла AgentChangeKind к контракту UI-сортировки InspectorSortCriterion и правилам представления AgentChangedFileItem в стиле Xcode Source Control (Clean Architecture / SOLID / DRY)
//

import SwiftUI

extension AgentChangeKind: InspectorSortCriterion {
    public static let resetAccessibilityID = AppAccessibilityIDs.inspectorChangesSortAll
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

    /// Возвращает семантический цвет статуса изменения файла в стиле Xcode Source Control (`WarmGraphiteTheme` / `LightTheme`):
    /// - `.added` (`A` в залитом квадрате `a.square.fill`) — салатовый (`statusSuccess`) с контрастной буквой внутри (`statusBadgeCutout`)
    /// - `.modified` (`M` в контурном квадрате `m.square`) — голубой/синий как в Xcode (`statusInfo`)
    /// - `.deleted` (`D` в залитом квадрате `d.square.fill`) — красный (`statusError`) с контрастной буквой внутри (`statusBadgeCutout`)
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

    /// Возвращает семантический цвет иконки статуса для капсулы сортировки во вкладке `Changes`.
    public func symbolColor(in theme: any ThemePalette) -> Color? {
        statusColor(in: theme)
    }

    /// Для новых (`.added`, `a.square.fill`) и удалённых (`.deleted`, `d.square.fill`) файлов возвращает контрастный цвет выреза буквы (`A` / `D`) из палитры темы (`theme.statusBadgeCutout`).
    public func symbolPrimaryCutoutColor(in theme: any ThemePalette) -> Color? {
        switch self {
        case .added, .deleted:
            return theme.statusBadgeCutout
        case .modified:
            return nil
        }
    }

    /// Возвращает шрифт `18pt` специально для буквенных бейджей `A` / `M` / `D`, не затрагивая кнопку сброса `All` и иконки других вкладок.
    public func customSymbolFont(in theme: any ThemePalette) -> Font? {
        theme.typography.changeStatusBadgeIcon
    }

    /// Единая стилизация иконки статуса изменения в стиле Xcode через переиспользуемый `AppPaletteSymbolView` (`100% DRY`)
    /// с поддержкой прозрачности в покое и при ховере (`statusIconInactiveOpacity` / `statusIconActiveOpacity`).
    public func styledStatusIcon(
        in theme: any ThemePalette,
        opacity: Double = AppAnimations.statusIconActiveOpacity
    ) -> some View {
        AppPaletteSymbolView(
            systemImage: systemImage,
            font: theme.typography.changeStatusBadgeIcon,
            primaryCutoutColor: symbolPrimaryCutoutColor(in: theme)?.opacity(opacity),
            symbolColor: statusColor(in: theme).opacity(opacity)
        )
    }

    /// Базовый стабильный идентификатор доступности строки изменённого файла для первичных демонстрационных записей.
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
}

public extension AgentChangedFileItem {
    /// Разделитель между зелёным и красным счётчиками строк (`/`).
    static let diffCountSeparator = AgentChangeSyntaxTokens.diffCountSeparator

    /// Расширение файла вместе с ведущей точкой (например, `".swift"`, `".xcstrings"`, `".md"`, `".json"`),
    /// либо `nil`, если у файла нет расширения или имя начинается с точки без суффикса.
    var fileExtensionWithDot: String? {
        guard let dotIndex = fileName.lastIndex(of: AgentChangeSyntaxTokens.extensionDotCharacter),
              dotIndex > fileName.startIndex else {
            return nil
        }
        let suffix = String(fileName[dotIndex...])
        return suffix.count > 1 ? suffix : nil
    }

    /// Форматированный зелёный счётчик добавленных строк (`+N`) из отдельной сущности `addedStat`.
    var formattedAddedLines: String? {
        addedStat.formattedText
    }

    /// Форматированный красный счётчик удалённых строк (`-M`) из отдельной сущности `deletedStat`.
    var formattedDeletedLines: String? {
        deletedStat.formattedText
    }

    /// Показывается ли слеш `/` между зелёным (`+N`) и красным (`-M`) счётчиками строк.
    var showsDiffSeparator: Bool {
        addedStat.isVisible && deletedStat.isVisible
    }

    /// Сводная текстовая строка статистики диффа (`+N/-M` или `+N` / `-M`).
    var formattedDiffSummary: String {
        let parts = [formattedAddedLines, formattedDeletedLines].compactMap { $0 }
        return parts.joined(separator: Self.diffCountSeparator)
    }

    /// Полный текст всплывающей подсказки (`tooltip`) при усечении имени файла — без количества изменений (`+N/-M`).
    var fullTooltipText: String {
        fileName
    }
}
