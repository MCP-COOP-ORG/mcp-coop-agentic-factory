//
//  ThemePalette.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Models
//  Контракт семантических дизайн-токенов (SOLID / DRY / Zero-Hardcode)
//

import SwiftUI

/// Базовый протокол палитры темы приложения.
public protocol ThemePalette: Sendable {
    var id: String { get }
    var displayName: String { get }
    var colorScheme: ColorScheme { get }

    // Поверхности (Surfaces)
    var surfaceWindow: Color { get }
    var surfaceSidebar: Color { get }
    var surfaceContent: Color { get }
    var surfaceHover: Color { get }

    // Текст и иконки
    var textPrimary: Color { get }
    var textSecondary: Color { get }
    var textMuted: Color { get }

    // Границы и разделители
    var borderSubtle: Color { get }
    var divider: Color { get }

    // Метрики и типографика
    var dimensions: ThemeDimensions { get }
    var typography: ThemeTypography { get }
}

/// Строгие размерные константы контейнеров и отступов интерфейса (Zero Magic Numbers).
/// Изменение любого токена здесь автоматически синхронизирует весь UI.
public struct ThemeDimensions: Sendable {
    // MARK: - Общие линии и разделители
    /// Толщина всех разделительных линий и тонких рамок (1pt).
    public let dividerThickness: CGFloat

    // MARK: - Боковая панель (Sidebar Expanded 300pt vs Compact Mini-Rail 52pt)
    public let sidebarMinWidth: CGFloat
    public let sidebarIdealWidth: CGFloat
    public let sidebarCompactWidth: CGFloat
    public let sidebarTopPadding: CGFloat
    public let sidebarFooterVerticalPadding: CGFloat

    /// Единый горизонтальный отступ слева и справа для всех элементов сайдбара (New Conversation, Search, Projects, Conversations, Settings).
    public let sidebarHorizontalPadding: CGFloat

    /// Единый вертикальный шаг между блоками сайдбара (между New Conversation -> Search -> Projects -> Conversations).
    public let sidebarBlockSpacing: CGFloat

    /// Вертикальный интервал между заголовком секции и её внутренним списком.
    public let sidebarSectionContentSpacing: CGFloat

    // MARK: - Строки, капсула поиска и заголовки секций
    /// Внутренний горизонтальный отступ строк и капсулы поиска для выравнивания иконок по одной вертикальной линии.
    public let sidebarRowInnerHorizontalPadding: CGFloat
    /// Внутренний вертикальный отступ кнопок-строк (`New Conversation`, `Settings`) и капсулы `Search`.
    public let sidebarRowVerticalPadding: CGFloat
    /// Горизонтальный интервал между иконкой и текстом внутри кнопки-строки и поля поиска.
    public let sidebarRowIconTextSpacing: CGFloat
    /// Внутренний вертикальный отступ заголовков секций (`Projects`, `Conversations`).
    public let sectionHeaderVerticalPadding: CGFloat
    /// Горизонтальный интервал между названием секции и шевроном `>`.
    public let sectionHeaderChevronSpacing: CGFloat

    // MARK: - Иконочные кнопки и компактная полоска (Mini-Rail)
    /// Внутренний отступ вокруг иконки для ховер-плашки в `.minimal` кнопках.
    public let iconButtonHoverPadding: CGFloat
    /// Расстояние между соседними иконочными кнопками в группах (тулбар, шапки секций).
    public let iconGroupSpacing: CGFloat
    /// Вертикальный шаг между иконками в свёрнутой полоске (Mini-Rail).
    public let compactRailItemSpacing: CGFloat
    /// Ширина короткого горизонтального разделителя в свёрнутой полоске.
    public let compactRailDividerWidth: CGFloat
    /// Вертикальный отступ вокруг разделителя в свёрнутой полоске.
    public let compactRailDividerVerticalPadding: CGFloat

    // MARK: - Радиусы скругления
    public let buttonCornerRadius: CGFloat
    public let windowCornerRadius: CGFloat
    public let settingsCornerRadius: CGFloat

    // MARK: - Модальное окно настроек (Settings Modal)
    public let settingsParentScale: CGFloat
    public let settingsLeftColumnRatio: CGFloat
    public let settingsMinWidth: CGFloat
    public let settingsMinHeight: CGFloat
    public let settingsHeaderHorizontalPadding: CGFloat
    public let settingsHeaderTopPadding: CGFloat
    public let settingsHeaderBottomPadding: CGFloat
    public let settingsContentPadding: CGFloat
    public let settingsContentSpacing: CGFloat
    /// Вертикальный интервал между пунктами навигации в левой колонке настроек.
    public let settingsSidebarItemSpacing: CGFloat
    /// Вертикальный интервал между заголовком раздела и его подзаголовком.
    public let settingsHeaderSubtitleSpacing: CGFloat
    /// Вертикальный интервал между заголовком секции настроек и карточкой.
    public let settingsSectionTitleSpacing: CGFloat
    /// Внутренний горизонтальный отступ строки внутри карточки настроек.
    public let settingsCardRowHorizontalPadding: CGFloat
    /// Внутренний вертикальный отступ строки внутри карточки настроек.
    public let settingsCardRowVerticalPadding: CGFloat
    /// Радиус скругления карточки группы настроек.
    public let settingsCardCornerRadius: CGFloat
    /// Внутренний отступ вокруг сегментированного пикера иконок темы.
    public let settingsThemePickerPadding: CGFloat

    // MARK: - Размеры для SwiftUI Previews
    public let previewSidebarHeight: CGFloat
    public let previewParentWindowSize: CGSize

    public static let standard = ThemeDimensions(
        dividerThickness: 1,
        sidebarMinWidth: 240,
        sidebarIdealWidth: 300,
        sidebarCompactWidth: 52,
        sidebarTopPadding: 10,
        sidebarFooterVerticalPadding: 8,
        sidebarHorizontalPadding: 12,
        sidebarBlockSpacing: 12,
        sidebarSectionContentSpacing: 4,
        sidebarRowInnerHorizontalPadding: 8,
        sidebarRowVerticalPadding: 6,
        sidebarRowIconTextSpacing: 8,
        sectionHeaderVerticalPadding: 2,
        sectionHeaderChevronSpacing: 5,
        iconButtonHoverPadding: 4,
        iconGroupSpacing: 2,
        compactRailItemSpacing: 8,
        compactRailDividerWidth: 24,
        compactRailDividerVerticalPadding: 4,
        buttonCornerRadius: 6,
        windowCornerRadius: 12,
        settingsCornerRadius: 12,
        settingsParentScale: 0.80,
        settingsLeftColumnRatio: 0.20,
        settingsMinWidth: 640,
        settingsMinHeight: 440,
        settingsHeaderHorizontalPadding: 16,
        settingsHeaderTopPadding: 16,
        settingsHeaderBottomPadding: 12,
        settingsContentPadding: 24,
        settingsContentSpacing: 20,
        settingsSidebarItemSpacing: 4,
        settingsHeaderSubtitleSpacing: 6,
        settingsSectionTitleSpacing: 8,
        settingsCardRowHorizontalPadding: 16,
        settingsCardRowVerticalPadding: 12,
        settingsCardCornerRadius: 10,
        settingsThemePickerPadding: 3,
        previewSidebarHeight: 500,
        previewParentWindowSize: CGSize(width: 1000, height: 700)
    )
}

/// Семантическая шкала шрифтов приложения на основе системных стилей macOS.
public struct ThemeTypography: Sendable {
    public let windowTitle: Font
    public let pageTitle: Font
    public let sectionHeader: Font
    public let body: Font
    public let caption: Font

    public static let standard = ThemeTypography(
        windowTitle: .headline,
        pageTitle: .title2.weight(.semibold),
        sectionHeader: .subheadline.weight(.semibold),
        body: .body,
        caption: .caption
    )
}
