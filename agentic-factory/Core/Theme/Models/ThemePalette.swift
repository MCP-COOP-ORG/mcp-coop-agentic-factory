//
//  ThemePalette.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Models
//  Строго типизированные дизайн-токены: цвета, геометрия и типографика (Zero Magic Numbers)
//

import SwiftUI

/// Контракт семантической палитры и геометрии темы оформления.
/// Любая тема в приложении обязана предоставлять полный набор токенов без магических значений в UI.
public protocol ThemePalette: Sendable {
    var id: String { get }
    @MainActor var displayName: String { get }
    var colorScheme: ColorScheme { get }

    // MARK: - Поверхности (Surfaces)
    var surfaceWindow: Color { get }
    var surfaceSidebar: Color { get }
    var surfaceContent: Color { get }
    var surfaceHover: Color { get }

    // MARK: - Типографика / Цвета текста (Text)
    var textPrimary: Color { get }
    var textSecondary: Color { get }
    var textMuted: Color { get }

    // MARK: - Границы и разделители (Borders & Dividers)
    var borderSubtle: Color { get }
    var divider: Color { get }

    // MARK: - Метрики геометрии и шрифтов (Dimensions & Typography)
    var dimensions: ThemeDimensions { get }
    var typography: ThemeTypography { get }
}

/// Единые геометрические метрики и отступы интерфейса (Zero Magic Numbers).
/// Стандартизированы под нативную сетку macOS Human Interface Guidelines.
public struct ThemeDimensions: Sendable {
    // MARK: - Базовые линии и разделители
    public let dividerThickness: CGFloat

    // MARK: - Боковая панель (Sidebar: Expanded & Compact Mini-Rail)
    public let sidebarMinWidth: CGFloat
    public let sidebarIdealWidth: CGFloat
    /// Ширина свёрнутой узкой полоски (Mini-Rail) с вертикальным рядом иконок.
    public let sidebarCompactWidth: CGFloat
    public let sidebarTopPadding: CGFloat
    public let sidebarFooterVerticalPadding: CGFloat
    /// Единый горизонтальный отступ контейнера сайдбара слева и справа.
    public let sidebarHorizontalPadding: CGFloat
    /// Вертикальный интервал между основными блоками сайдбара.
    public let sidebarBlockSpacing: CGFloat
    /// Интервал внутри раскрытой секции.
    public let sidebarSectionContentSpacing: CGFloat

    // MARK: - Выравнивание строк, заголовков и кнопок в сайдбаре
    /// Внутренний горизонтальный отступ строки/заголовка, обеспечивающий единую вертикальную ось иконок и текста.
    public let sidebarRowInnerHorizontalPadding: CGFloat
    public let sidebarRowVerticalPadding: CGFloat
    public let sidebarRowIconTextSpacing: CGFloat
    public let sectionHeaderVerticalPadding: CGFloat
    public let sectionHeaderChevronSpacing: CGFloat

    // MARK: - Иконочные кнопки и компактный ряд (Icon Buttons & Rail)
    /// Внутренний отступ минималистичной иконки для мягкого ховер-прямоугольника.
    public let iconButtonHoverPadding: CGFloat
    /// Расстояние между соседними иконочными кнопками в заголовке секции и тулбаре.
    public let iconGroupSpacing: CGFloat
    /// Вертикальный интервал между иконками в компактном режиме (Mini-Rail).
    public let compactRailItemSpacing: CGFloat
    /// Ширина короткого горизонтального разделителя внутри Mini-Rail.
    public let compactRailDividerWidth: CGFloat
    public let compactRailDividerVerticalPadding: CGFloat

    // MARK: - Радиусы скругления (Corner Radii)
    public let buttonCornerRadius: CGFloat
    public let windowCornerRadius: CGFloat
    public let settingsCornerRadius: CGFloat

    // MARK: - Основная рабочая сцена (Workspace & Inspector: 70% / 30% по горизонтали и 30% / 70% по вертикали)
    /// Доля ширины панели инспектора (`Inspector`: 30%, центральная `Workspace` занимает оставшиеся 70%).
    public let inspectorColumnRatio: CGFloat
    /// Минимальная ширина панели инспектора (`Inspector`: 200pt).
    public let inspectorColumnMinWidth: CGFloat
    /// Внешний отступ рабочей сцены главного экрана.
    public let workspacePadding: CGFloat
    /// Горизонтальный интервал между колонкой `Workspace` (70%) и колонкой `Inspector` (30%).
    public let workspaceColumnSpacing: CGFloat
    /// Вертикальный интервал от заголовка колонки до её контейнера.
    public let workspaceHeaderBottomSpacing: CGFloat
    /// Доля высоты верхней области внутри `WorkspaceView` (максимум 30%, нижняя занимает 70%).
    public let workspaceTopHeightRatio: CGFloat
    /// Минимальная высота верхней области `WorkspaceView` (220pt).
    public let workspaceTopMinHeight: CGFloat
    /// Минимальная высота нижней области `WorkspaceView` (300pt).
    public let workspaceBottomMinHeight: CGFloat

    // MARK: - Модальное окно настроек и общие компоненты (Settings Modal & Pickers)
    public let settingsParentScale: CGFloat
    public let settingsLeftColumnRatio: CGFloat
    public let settingsMinWidth: CGFloat
    public let settingsMinHeight: CGFloat
    public let settingsHeaderHorizontalPadding: CGFloat
    public let settingsHeaderTopPadding: CGFloat
    public let settingsHeaderBottomPadding: CGFloat
    public let settingsContentPadding: CGFloat
    public let settingsContentSpacing: CGFloat
    /// Вертикальный интервал между подгруппами (`Settings`, `Projects`, `Not in Project`) в левой колонке настроек.
    public let settingsSidebarGroupSpacing: CGFloat
    /// Нижний отступ от заголовка подгруппы до её списка пунктов в левой колонке настроек.
    public let settingsSidebarGroupHeaderBottomPadding: CGFloat
    /// Горизонтальный отступ слева для вложенных пунктов внутри подгруппы настроек (визуальная иерархия относительно заголовка).
    public let settingsSidebarGroupItemsLeadingIndent: CGFloat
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
    /// Радиус скругления карточки группы настроек и выделенных контейнеров.
    public let settingsCardCornerRadius: CGFloat
    /// Внутренний отступ вокруг сегментированных переключателей (`AppSegmentedTabPicker` и `ThemeModePickerView`).
    public let segmentedPickerPadding: CGFloat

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
        inspectorColumnRatio: 0.30,
        inspectorColumnMinWidth: 200,
        workspacePadding: 24,
        workspaceColumnSpacing: 24,
        workspaceHeaderBottomSpacing: 16,
        workspaceTopHeightRatio: 0.30,
        workspaceTopMinHeight: 220,
        workspaceBottomMinHeight: 300,
        settingsParentScale: 0.80,
        settingsLeftColumnRatio: 0.20,
        settingsMinWidth: 640,
        settingsMinHeight: 440,
        settingsHeaderHorizontalPadding: 16,
        settingsHeaderTopPadding: 16,
        settingsHeaderBottomPadding: 12,
        settingsContentPadding: 24,
        settingsContentSpacing: 20,
        settingsSidebarGroupSpacing: 16,
        settingsSidebarGroupHeaderBottomPadding: 6,
        settingsSidebarGroupItemsLeadingIndent: 8,
        settingsSidebarItemSpacing: 4,
        settingsHeaderSubtitleSpacing: 6,
        settingsSectionTitleSpacing: 8,
        settingsCardRowHorizontalPadding: 16,
        settingsCardRowVerticalPadding: 12,
        settingsCardCornerRadius: 10,
        segmentedPickerPadding: 3,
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
    public let chevron: Font

    public static let standard = ThemeTypography(
        windowTitle: .headline,
        pageTitle: .title2.weight(.semibold),
        sectionHeader: .subheadline.weight(.medium),
        body: .body,
        chevron: .caption2.weight(.semibold)
    )
}

public extension ThemePalette {
    var dimensions: ThemeDimensions { .standard }
    var typography: ThemeTypography { .standard }
}
