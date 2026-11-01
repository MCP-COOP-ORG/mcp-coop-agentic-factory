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

    // MARK: - Семантические цвета статусов (Status Accents: Logs & Diagnostics)
    var statusSuccess: Color { get }
    var statusInfo: Color { get }
    var statusWarning: Color { get }
    var statusError: Color { get }
    /// Контрастный цвет внутреннего выреза буквы на залитых статусных бейджах (`a.square.fill`, `d.square.fill`).
    var statusBadgeCutout: Color { get }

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
    /// Каноническая ширина левого контейнера списка агентов в верхней секции `WorkspaceView` (`250pt`).
    nonisolated public static let defaultWorkspaceAgentsPanelWidth: CGFloat = 250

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
    /// Горизонтальный внутренний отступ шапки сортировки внутри карточки инспектора (`10pt`).
    public let inspectorSortHeaderHorizontalPadding: CGFloat
    /// Вертикальный внутренний отступ шапки сортировки внутри карточки инспектора (`10pt`).
    public let inspectorSortHeaderVerticalPadding: CGFloat
    /// Внутренний горизонтальный отступ списка элементов внутри вкладки инспектора (`10pt`).
    public let inspectorListHorizontalPadding: CGFloat
    /// Внутренний вертикальный отступ списка элементов внутри вкладки инспектора сверху и снизу (`10pt`).
    public let inspectorListVerticalPadding: CGFloat
    /// Вертикальный интервал между карточками логов/элементов в списке инспектора (`8pt`).
    public let inspectorListVerticalSpacing: CGFloat
    /// Радиус скругления карточки отдельной записи лога или папки в инспекторе (`8pt`).
    public let inspectorLogRowCornerRadius: CGFloat
    /// Горизонтальный внутренний отступ карточки отдельной записи лога или папки (`10pt`).
    public let inspectorLogRowHorizontalPadding: CGFloat
    /// Вертикальный внутренний отступ карточки отдельной записи лога или папки (`8pt`).
    public let inspectorLogRowVerticalPadding: CGFloat
    /// Горизонтальный интервал между иконкой, текстом и счётчиками в строке инспектора (`6pt`).
    public let inspectorLogRowItemSpacing: CGFloat
    /// Компактный вертикальный внутренний отступ строки изменённого файла внутри карточки папки (`6pt`).
    public let inspectorChangesFileRowVerticalPadding: CGFloat
    /// Фиксированная ширина слота иконки папки в шапке группы `Changes` (`14pt`).
    public let inspectorChangesFileIconWidth: CGFloat
    /// Ширина слота буквенного бейджа статуса файла (`A` / `M` / `D`, 18pt шрифт) в стиле Xcode (`22pt`).
    public let inspectorChangesStatusBadgeIconWidth: CGFloat
    /// Высота мягкой градиентной маски затухания краёв скролла внутри вкладок инспектора (`18pt`).
    public let inspectorListScrollFadeHeight: CGFloat
    /// Фиксированная одинаковая ширина каждой ячейки-кнопки в иконочной капсуле сортировки (`34pt`).
    public let segmentedSortIconSlotWidth: CGFloat
    /// Фиксированная одинаковая высота каждой ячейки-кнопки в иконочной капсуле сортировки (`24pt`).
    public let segmentedSortIconSlotHeight: CGFloat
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
    /// Фиксированная ширина левого контейнера списка агентов в верхней секции `WorkspaceView` (`250pt`).
    public var workspaceAgentsPanelWidth: CGFloat { Self.defaultWorkspaceAgentsPanelWidth }
    /// Внутренний горизонтальный отступ компактного заголовка `Agents` с иконкой в левом контейнере (`12pt`).
    public var workspaceAgentsHeaderHorizontalPadding: CGFloat { sidebarHorizontalPadding }
    /// Верхний внутренний отступ компактного заголовка `Agents` в левом контейнере (`10pt`).
    public var workspaceAgentsHeaderTopPadding: CGFloat { sidebarTopPadding }
    /// Нижний отступ компактного заголовка `Agents` до списка агентов (`6pt`).
    public var workspaceAgentsHeaderBottomPadding: CGFloat { sidebarRowVerticalPadding }
    /// Интервал между иконкой и текстом компактного заголовка `Agents` (`6pt`).
    public var workspaceAgentsHeaderIconSpacing: CGFloat { inspectorLogRowItemSpacing }
    /// Горизонтальный внутренний отступ списка агентов в левом контейнере (`8pt`).
    public var workspaceAgentsListHorizontalPadding: CGFloat { sidebarRowInnerHorizontalPadding }
    /// Нижний внутренний отступ списка агентов в левом контейнере (`8pt`).
    public var workspaceAgentsListBottomPadding: CGFloat { sidebarFooterVerticalPadding }
    /// Вертикальный интервал между строками агентов в левом контейнере (`2pt`).
    public var workspaceAgentsRowSpacing: CGFloat { iconGroupSpacing }
    /// Горизонтальный интервал между карточками-колонками (`0...5`) в правой верхней секции `WorkspaceTopAreaView` (`12pt`).
    public var workspaceTopColumnsSpacing: CGFloat { sidebarHorizontalPadding }
    /// Горизонтальный отступ контейнера карточек-колонок (`0...5`) от вертикального разделителя и правого края (`12pt`).
    public var workspaceTopColumnsHorizontalPadding: CGFloat { sidebarHorizontalPadding }
    /// Нижний отступ контейнера карточек-колонок (`0...5`) от горизонтального разделителя секций (`12pt`).
    public var workspaceTopColumnsBottomPadding: CGFloat { sidebarHorizontalPadding }
    /// Горизонтальный отступ вокруг бейджа активного агента (`[MA]`, `[SA-1]`) посередине горизонтального разделителя секций (`8pt`).
    public var workspaceSectionDividerBadgeHorizontalPadding: CGFloat { sidebarRowInnerHorizontalPadding }

    // MARK: - Область вывода текста диалога агента (Workspace Agent Output Stream)
    /// Вертикальный отступ области вывода текста сверху (от разделителя секций) и снизу (до `PromptComposerView`) (`30pt`).
    public let workspaceOutputVerticalSpacing: CGFloat
    /// Вертикальный интервал между сообщениями в ленте вывода диалога агента (`16pt`).
    public let workspaceOutputMessageSpacing: CGFloat
    /// Межстрочный интервал текста внутри сообщений диалога агента (`4pt`).
    public let workspaceOutputLineSpacing: CGFloat
    /// Внутренний горизонтальный отступ плашки сообщения пользователя в ленте диалога (`12pt`).
    public let workspaceOutputUserBubbleHorizontalPadding: CGFloat
    /// Внутренний вертикальный отступ плашки сообщения пользователя в ленте диалога (`8pt`).
    public let workspaceOutputUserBubbleVerticalPadding: CGFloat
    /// Радиус скругления плашки сообщения пользователя в ленте диалога (`10pt`).
    public let workspaceOutputUserBubbleCornerRadius: CGFloat
    /// Высота мягкой градиентной маски затухания краёв скролла в области вывода текста (`24pt`).
    public let workspaceOutputScrollFadeHeight: CGFloat
    /// Высота мягкой градиентной маски затухания краёв скролла внутри поля ввода `PromptComposer` (`14pt`).
    public let workspacePromptScrollFadeHeight: CGFloat
    /// Максимальная доля высоты контейнера, которую может занимать одна градиентная маска скролла (`0.45`).
    public let scrollFadeMaxContainerRatio: CGFloat

    // MARK: - Композер ввода текста агента внизу Workspace (Agent Prompt Composer)
    /// Начальная (минимальная) общая высота карточки композера ввода текста (`100pt`).
    public let workspacePromptMinHeight: CGFloat
    /// Максимальная общая высота карточки композера ввода текста при расширении снизу вверх (`180pt`).
    public let workspacePromptMaxHeight: CGFloat
    /// Минимальная высота текстового поля композера (`52pt`, чтобы общая высота карточки на старте составляла `100pt`).
    public let workspacePromptMinInputHeight: CGFloat
    /// Радиус скругления карточки композера ввода промпта (`14pt`).
    public let workspacePromptCornerRadius: CGFloat
    /// Внутренний горизонтальный отступ карточки композера (`14pt`).
    public let workspacePromptHorizontalPadding: CGFloat
    /// Верхний внутренний отступ текстовой области от верхнего края карточки (`10pt`).
    public let workspacePromptTopPadding: CGFloat
    /// Нижний внутренний отступ панели управления от нижнего края карточки (`6pt`).
    public let workspacePromptBottomPadding: CGFloat
    /// Правый внутренний отступ панели управления от правого края карточки (`8pt`).
    public let workspacePromptTrailingPadding: CGFloat
    /// Интервал между текстовой областью и нижней панелью управления, а также между кнопками внутри неё (`6pt`).
    public let workspacePromptControlsSpacing: CGFloat
    /// Диаметр круглой кнопки отправки промпта в правом нижнем углу композера (`26pt`).
    public let workspacePromptSendButtonSize: CGFloat
    /// Ширина правой зоны кнопок управления (микрофон + отправка) в нижней панели композера (`80pt`).
    public let workspacePromptTrailingButtonsHitWidth: CGFloat
    /// Порог чувствительности пересчёта геометрии (субпиксельный допуск `0.5pt`).
    public let layoutSubpixelThreshold: CGFloat

    /// Суммарная высота нижней панели и вертикальных отступов карточки композера вокруг `<textarea>`.
    public var workspacePromptReservedChromeHeight: CGFloat {
        workspacePromptTopPadding
            + workspacePromptBottomPadding
            + workspacePromptControlsSpacing
            + workspacePromptSendButtonSize
    }

    /// Высота нижней зоны карточки под текстовым полем `<textarea>` (интервал + кнопки + нижний отступ).
    public var workspacePromptBottomChromeHeight: CGFloat {
        workspacePromptBottomPadding
            + workspacePromptControlsSpacing
            + workspacePromptSendButtonSize
    }

    /// Максимальная высота текстовой области `<textarea>` внутри карточки композера (`132pt`).
    public var workspacePromptMaxInputHeight: CGFloat {
        max(
            workspacePromptMinInputHeight,
            workspacePromptMaxHeight - workspacePromptReservedChromeHeight
        )
    }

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
        inspectorSortHeaderHorizontalPadding: 10,
        inspectorSortHeaderVerticalPadding: 10,
        inspectorListHorizontalPadding: 10,
        inspectorListVerticalPadding: 10,
        inspectorListVerticalSpacing: 8,
        inspectorLogRowCornerRadius: 8,
        inspectorLogRowHorizontalPadding: 10,
        inspectorLogRowVerticalPadding: 8,
        inspectorLogRowItemSpacing: 6,
        inspectorChangesFileRowVerticalPadding: 6,
        inspectorChangesFileIconWidth: 14,
        inspectorChangesStatusBadgeIconWidth: 22,
        inspectorListScrollFadeHeight: 18,
        segmentedSortIconSlotWidth: 34,
        segmentedSortIconSlotHeight: 24,
        workspacePadding: 24,
        workspaceColumnSpacing: 24,
        workspaceHeaderBottomSpacing: 16,
        workspaceTopHeightRatio: 0.30,
        workspaceTopMinHeight: 220,
        workspaceBottomMinHeight: 300,
        workspaceOutputVerticalSpacing: 30,
        workspaceOutputMessageSpacing: 16,
        workspaceOutputLineSpacing: 4,
        workspaceOutputUserBubbleHorizontalPadding: 12,
        workspaceOutputUserBubbleVerticalPadding: 8,
        workspaceOutputUserBubbleCornerRadius: 10,
        workspaceOutputScrollFadeHeight: 24,
        workspacePromptScrollFadeHeight: 14,
        scrollFadeMaxContainerRatio: 0.45,
        workspacePromptMinHeight: 100,
        workspacePromptMaxHeight: 180,
        workspacePromptMinInputHeight: 52,
        workspacePromptCornerRadius: 14,
        workspacePromptHorizontalPadding: 14,
        workspacePromptTopPadding: 10,
        workspacePromptBottomPadding: 6,
        workspacePromptTrailingPadding: 8,
        workspacePromptControlsSpacing: 6,
        workspacePromptSendButtonSize: 26,
        workspacePromptTrailingButtonsHitWidth: 80,
        layoutSubpixelThreshold: 0.5,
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
    /// Моноширинный полужирный шрифт для префикса роли агента (`[MA]:`, `[SA-1]:`) и счётчиков диффа (`+N` / `-M`).
    public let logActorBadge: Font
    /// Компактный читаемый шрифт для текста сообщения или имени файла внутри карточки инспектора.
    public let logMessage: Font
    /// Шрифт `18pt` специально для буквенных бейджей статуса файла (`A` / `M` / `D`) в стиле Xcode (остальные иконки не затронуты).
    public let changeStatusBadgeIcon: Font

    public static let standard = ThemeTypography(
        windowTitle: .headline,
        pageTitle: .title2.weight(.semibold),
        sectionHeader: .subheadline.weight(.medium),
        body: .body,
        chevron: .caption2.weight(.semibold),
        logActorBadge: .caption.monospaced().weight(.semibold),
        logMessage: .subheadline,
        changeStatusBadgeIcon: .system(size: 18, weight: .medium)
    )
}

public extension ThemePalette {
    var statusBadgeCutout: Color { .white }
    var dimensions: ThemeDimensions { .standard }
    var typography: ThemeTypography { .standard }
}
