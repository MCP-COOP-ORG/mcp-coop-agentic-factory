//
//  ThemePalette.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Models
//  Строго типизированные дизайн-токены: цвета, модульно декомпозированная геометрия (0 байт на стеке) и типографика (Zero Magic Numbers)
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
    /// Акцентные цвета типов сущностей плитки (`hook`, `model`), не пересекающиеся с семантикой статусов.
    var accentViolet: Color { get }
    var accentTeal: Color { get }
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
/// Декомпозированы на логические доменные подструктуры (`Common`, `Sidebar`, `Workspace`, `Tile`, `Prompt`, `Inspector`, `Settings`, `Preview`),
/// хранящиеся в статической памяти процесса. Сама структура `ThemeDimensions` не содержит хранимых полей (`0 байт` на стеке),
/// что исключает копирование сотен байт при передаче через экзистенциальный контейнер `any ThemePalette` и SwiftUI Environment.
public struct ThemeDimensions: Sendable {
    /// Каноническая ширина левого контейнера списка агентов в верхней секции `WorkspaceView` (`250pt`).
    nonisolated public static let defaultWorkspaceAgentsPanelWidth: CGFloat = 250

    // MARK: - 1. Базовые общие метрики (Common)
    public struct Common: Sendable {
        public let dividerThickness: CGFloat = 1
        public let buttonCornerRadius: CGFloat = 6
        public let iconButtonHoverPadding: CGFloat = 4
        public let iconGroupSpacing: CGFloat = 2
        public let scrollFadeMaxContainerRatio: CGFloat = 0.45
        public let layoutSubpixelThreshold: CGFloat = 0.5

        nonisolated public init() {}
        nonisolated public static let standard = Common()
    }

    // MARK: - 2. Боковая панель (Sidebar & Mini-Rail)
    public struct Sidebar: Sendable {
        public let minWidth: CGFloat = 240
        public let idealWidth: CGFloat = 300
        public let compactWidth: CGFloat = 52
        public let topPadding: CGFloat = 10
        public let footerVerticalPadding: CGFloat = 8
        public let horizontalPadding: CGFloat = 12
        public let blockSpacing: CGFloat = 12
        public let sectionContentSpacing: CGFloat = 4
        public let rowInnerHorizontalPadding: CGFloat = 8
        public let rowVerticalPadding: CGFloat = 5
        public let rowContentHeight: CGFloat = 24
        public let iconSlotSize: CGFloat = 24
        public let rowIconTextSpacing: CGFloat = 8
        public let sectionHeaderVerticalPadding: CGFloat = 2
        public let sectionHeaderChevronSpacing: CGFloat = 5
        public let projectChildrenLeadingIndent: CGFloat = 18
        public let rowTrailingAccessorySpacing: CGFloat = 4
        public let unreadIndicatorDotSize: CGFloat = 6
        public let compactRailItemSpacing: CGFloat = 8
        public let compactRailDividerWidth: CGFloat = 24
        public let compactRailDividerVerticalPadding: CGFloat = 4

        nonisolated public init() {}
        nonisolated public static let standard = Sidebar()
    }

    // MARK: - 3. Рабочая область и унифицированные колонки (Workspace & Top Columns)
    public struct Workspace: Sendable {
        /// Минимально допустимое количество колонок в правой верхней секции `Workspace` (`0`).
        nonisolated public static let minTopColumnCount: Int = 0
        /// Максимально допустимое количество колонок в правой верхней секции `Workspace` (`5`).
        nonisolated public static let maxTopColumnCount: Int = 5
        /// Допустимый диапазон количества колонок (`0...5`) в правой части верхней секции `Workspace`.
        nonisolated public static let topColumnCountRange: ClosedRange<Int> = minTopColumnCount...maxTopColumnCount

        public let padding: CGFloat = 24
        public let columnSpacing: CGFloat = 24
        public let headerBottomSpacing: CGFloat = 16
        /// Высота текстовой части компактного заголовка колонки (`Agents`, `Hooks`, ...).
        public let topColumnHeaderContentHeight: CGFloat = 11
        /// Сколько плиток должно целиком помещаться в верхней области без скролла.
        public let topVisibleTileCount: Int = 3
        /// Минимальная высота верхней области: заголовок + `topVisibleTileCount` плиток с зазорами и отступами списка (вычисляется из токенов плитки).
        public var topMinHeight: CGFloat {
            let tile = Tile.standard
            let header = topColumnHeaderTopPadding + topColumnHeaderContentHeight + topColumnHeaderBottomPadding
            let count = CGFloat(topVisibleTileCount)
            let list = count * tile.tileHeight
                + (count - 1) * tile.listSpacing
                + 2 * tile.listVerticalInset
            return header + list + topColumnContentBottomPadding
        }
        public let bottomMinHeight: CGFloat = 300
        public let agentsPanelWidth: CGFloat = ThemeDimensions.defaultWorkspaceAgentsPanelWidth

        /// Единые метрики шапки и скролла для всех колонок верхней области (`Agents`, `Pipeline`, `Harness`, `Context`).
        public let topColumnHeaderHorizontalPadding: CGFloat = 12
        public let topColumnHeaderTopPadding: CGFloat = 10
        public let topColumnHeaderBottomPadding: CGFloat = 6
        public let topColumnHeaderIconSpacing: CGFloat = 6
        public let topColumnContentHorizontalPadding: CGFloat = 6
        /// Ширина зарезервированной полосы индикатора скролла у правого края колонки: индикатор стоит ровно посередине зазора, по `5pt` до плиток с каждой стороны.
        public let topColumnScrollIndicatorWidth: CGFloat = 10
        public let topColumnContentBottomPadding: CGFloat = 8
        public let topColumnScrollFadeHeight: CGFloat = 16

        public let topColumnsSpacing: CGFloat = 0
        public let topColumnsHorizontalPadding: CGFloat = 5
        public let sectionDividerBadgeHorizontalPadding: CGFloat = 8

        public let outputVerticalSpacing: CGFloat = 30
        public let outputMessageSpacing: CGFloat = 16
        public let outputLineSpacing: CGFloat = 4
        public let outputUserBubbleHorizontalPadding: CGFloat = 12
        public let outputUserBubbleVerticalPadding: CGFloat = 8
        public let outputUserBubbleCornerRadius: CGFloat = 10
        public let outputScrollFadeHeight: CGFloat = 24
        public let outputUserBubbleCompactWidthRatio: CGFloat = 0.50
        public let outputUserBubbleExpandedWidthRatio: CGFloat = 0.80
        public let outputAnchorViewportActivationRatio: CGFloat = 0.50
        public let outputUserBubbleCollapsedMaxLines: Int = 4
        public let outputUserBubbleCollapsedFadeHeight: CGFloat = 28
        public let outputUserHoverBarHeight: CGFloat = 20
        public let outputUserHoverBarTopSpacing: CGFloat = 4
        public let outputUserHoverBarItemSpacing: CGFloat = 8
        public let outputUserHoverIconSize: CGFloat = 12
        public let outputScrollerClearance: CGFloat = 28
        public let outputAnchorRailWidth: CGFloat = 16
        public let outputAnchorDotSize: CGFloat = 6
        public let outputAnchorActiveDotSize: CGFloat = 8
        public let outputAnchorDotSpacing: CGFloat = 10
        public let outputStepRowHeight: CGFloat = 26
        public let outputStepRowHorizontalPadding: CGFloat = 8
        public let outputStepRowVerticalSpacing: CGFloat = 4
        public let outputStepTitleTargetSpacing: CGFloat = 4
        public let outputStepTrailingMetricsSpacing: CGFloat = 6
        public let outputTurnBlockSpacing: CGFloat = 8
        public let outputStepChildrenIndent: CGFloat = 16
        public let outputStepChildrenHalfIndent: CGFloat = 8
        public let outputStepIconSlotWidth: CGFloat = 16
        public let outputStepChevronSize: CGFloat = 10
        public let outputStepBodyMaxHeight: CGFloat = 220
        public let outputStepBodyPadding: CGFloat = 10
        public let outputStepBodyCornerRadius: CGFloat = 8
        public let outputMarkdownParagraphSpacing: CGFloat = 8
        public let outputCodeBlockCornerRadius: CGFloat = 8
        public let outputCodeBlockHeaderVerticalPadding: CGFloat = 6
        public let outputCodeBlockHeaderHorizontalPadding: CGFloat = 10
        public let outputCodeBlockBodyPadding: CGFloat = 10
        public let outputUndoModalWidth: CGFloat = 380
        public let outputUndoModalPadding: CGFloat = 20
        public let outputUndoModalCornerRadius: CGFloat = 14
        public let outputUndoModalSectionSpacing: CGFloat = 14
        public let outputUndoModalButtonHorizontalPadding: CGFloat = 14
        public let outputUndoModalButtonVerticalPadding: CGFloat = 6
        public let outputUndoModalButtonCornerRadius: CGFloat = 14
        public let outputUndoCheckboxSize: CGFloat = 16
        public let outputUndoCheckboxCornerRadius: CGFloat = 4

        // Метрики поповера выбора активных моделей модуля ([THK] / [DEC] / [EXC] — AC-4) и поповера/баннера MCP (AC-9, AC-11)
        public let modelPopoverWidth: CGFloat = 460
        public let modelPopoverMinHeight: CGFloat = 220
        public let modelPopoverMaxHeight: CGFloat = 380
        public let modelPopoverPadding: CGFloat = 14
        public let modelPopoverSectionSpacing: CGFloat = 10
        public let mcpPopoverToolsListMaxHeight: CGFloat = 120
        public let mcpPopoverMaxStderrLines: Int = 3
        public let mcpEscalationBannerMaxLines: Int = 2

        // Метрики селектора ветки и режима Worktree слева над PromptComposerView (AC-2)
        public let checkoutBarBottomSpacing: CGFloat = 6
        public let checkoutPillHorizontalPadding: CGFloat = 8
        public let checkoutPillVerticalPadding: CGFloat = 4
        public let checkoutPillItemSpacing: CGFloat = 5
        public let checkoutPopoverWidth: CGFloat = 270
        public let checkoutPopoverPadding: CGFloat = 8
        public let checkoutPopoverRowHorizontalPadding: CGFloat = 8
        public let checkoutPopoverRowVerticalPadding: CGFloat = 6
        public let checkoutPopoverSectionSpacing: CGFloat = 4
        public let checkoutPopoverSubtitleSpacing: CGFloat = 2
        public let checkoutPopoverIconWidth: CGFloat = 14

        // Метрики интерактивных карточек /grill-me, разделителя /compact и баннера /learn (AC-6, AC-9, AC-10)
        public let outputQuestionCardPadding: CGFloat = 12
        public let outputQuestionCardCornerRadius: CGFloat = 10
        public let outputQuestionOptionSpacing: CGFloat = 6
        public let outputQuestionOptionVerticalPadding: CGFloat = 8
        public let outputQuestionOptionHorizontalPadding: CGFloat = 10
        public let outputCompactionPreviewMaxHeight: CGFloat = 180
        public let learnProposalPreviewMaxHeight: CGFloat = 160

        nonisolated public init() {}
        nonisolated public static let standard = Workspace()
    }

    // MARK: - 3b. Универсальная информационная плитка (Flat Info Tile)
    public struct Tile: Sendable {
        public let cornerRadius: CGFloat = 10
        /// Единая фиксированная высота плитки (верхний ряд + разделитель + нижний ряд).
        public let tileHeight: CGFloat = 58
        public let listSpacing: CGFloat = 8
        public let listVerticalInset: CGFloat = 4
        public let listHorizontalInset: CGFloat = 0
        public let controlRailWidth: CGFloat = 24
        public let controlRailVerticalPadding: CGFloat = 7
        public let controlRailItemSpacing: CGFloat = 6
        /// Подъём иконки булавки вверх относительно центрированной группы рейки.
        public let pinLiftOffset: CGFloat = 6
        public let gripDotSize: CGFloat = 2.5
        public let gripDotSpacing: CGFloat = 2.6
        public let gripColumns: Int = 2
        public let gripRows: Int = 3
        public let rowHorizontalPadding: CGFloat = 10
        public let topRowItemSpacing: CGFloat = 6
        public let bottomRowItemSpacing: CGFloat = 6
        public let activityRingSize: CGFloat = 16
        public let activityRingStrokeWidth: CGFloat = 1.5
        public let activityIdleDotSize: CGFloat = 3.5
        public let accessorySlotSize: CGFloat = 16
        public let tagHorizontalSpacing: CGFloat = 5
        public let tagVerticalSpacing: CGFloat = 4
        public let chipHorizontalPadding: CGFloat = 5
        public let chipIconSize: CGFloat = 12
        public let chipHeight: CGFloat = 18
        public let chipCornerRadius: CGFloat = 6
        public let chipContentSpacing: CGFloat = 3
        public let codeBadgeHorizontalPadding: CGFloat = 5
        public let codeBadgeVerticalPadding: CGFloat = 1
        public let codeBadgeCornerRadius: CGFloat = 5
        public let borderWidth: CGFloat = 1
        public let draggingDashLength: CGFloat = 4
        public let draggingDashGap: CGFloat = 3
        /// Шаг горизонтального сдвига плитки слева для каждого уровня иерархии дерева в колонке `Context` (`10pt` — AC-4).
        public let hierarchyIndentationStep: CGFloat = 10
        /// Максимальный уровень вложенности плитки в дереве (`0 -> 10pt -> 20pt`).
        public let maxHierarchyIndentationLevel: Int = 2

        nonisolated public init() {}
        nonisolated public static let standard = Tile()
    }

    // MARK: - 4. Композер ввода промпта агента и Встроенный терминал (Prompt Composer & Terminal)
    public struct Prompt: Sendable {
        public let minHeight: CGFloat = 100
        public let maxHeight: CGFloat = 220
        public let minInputHeight: CGFloat = 52
        public let cornerRadius: CGFloat = 14
        public let horizontalPadding: CGFloat = 14
        public let topPadding: CGFloat = 10
        public let bottomPadding: CGFloat = 6
        public let trailingPadding: CGFloat = 8
        public let controlsSpacing: CGFloat = 6
        public let sendButtonSize: CGFloat = 26
        public let trailingButtonsHitWidth: CGFloat = 80
        public let scrollFadeHeight: CGFloat = 14
        public let attachmentChipHeight: CGFloat = 22
        public let attachmentChipHorizontalPadding: CGFloat = 8
        public let attachmentChipVerticalPadding: CGFloat = 3
        public let attachmentChipItemSpacing: CGFloat = 5
        public let attachmentChipRowSpacing: CGFloat = 6
        public let attachmentChipMaxWidth: CGFloat = 180
        public let attachmentChipCornerRadius: CGFloat = 6
        public let attachmentChipRemoveIconSize: CGFloat = 14
        public let terminalHorizontalPadding: CGFloat = 12
        public let terminalVerticalPadding: CGFloat = 10
        public let terminalFontSize: CGFloat = 12
        public let terminalCommandRefreshDebounceMilliseconds: Int = 350
        public let connectorsPickerSheetWidth: CGFloat = 540
        public let connectorsPickerSheetHeight: CGFloat = 420
        public let connectorsPickerURILineLimit: Int = 1

        // Метрики всплывающей палитры Slash-команд над PromptComposerView (AC-3)
        public let slashPaletteMaxVisibleRows: Int = 5
        public let slashPaletteBottomOffset: CGFloat = 8
        public let slashPalettePadding: CGFloat = 6
        public let slashPaletteRowHorizontalPadding: CGFloat = 10
        public let slashPaletteRowVerticalPadding: CGFloat = 7
        public let slashPaletteRowCornerRadius: CGFloat = 8
        public let slashPaletteRowSpacing: CGFloat = 2
        public let slashPaletteIconWidth: CGFloat = 18
        public let slashPaletteShadowRadius: CGFloat = 14
        public let slashPaletteShadowYOffset: CGFloat = 6

        // Метрики всплывающей палитры @-меншенов и чипов над PromptComposerView (AC-2, AC-3)
        public let atMentionPaletteMaxVisibleRows: Int = 5
        public let atMentionPaletteBottomOffset: CGFloat = 8
        public let atMentionPalettePadding: CGFloat = 6
        public let atMentionPaletteRowHorizontalPadding: CGFloat = 10
        public let atMentionPaletteRowVerticalPadding: CGFloat = 7
        public let atMentionPaletteRowCornerRadius: CGFloat = 8
        public let atMentionPaletteRowSpacing: CGFloat = 2
        public let atMentionPaletteIconWidth: CGFloat = 18
        public let atMentionPaletteShadowRadius: CGFloat = 14
        public let atMentionPaletteShadowYOffset: CGFloat = 6
        public let atMentionPaletteCategoryHeaderSpacing: CGFloat = 6
        public let atMentionPaletteBackButtonSize: CGFloat = 18
        public let atMentionChipBadgeHorizontalPadding: CGFloat = 4
        public let atMentionChipBadgeVerticalPadding: CGFloat = 1
        public let atMentionChipBadgeCornerRadius: CGFloat = 4

        nonisolated public var reservedChromeHeight: CGFloat {
            topPadding + bottomPadding + controlsSpacing + sendButtonSize
        }

        nonisolated public var bottomChromeHeight: CGFloat {
            bottomPadding + controlsSpacing + sendButtonSize
        }

        nonisolated public var maxInputHeight: CGFloat {
            max(minInputHeight, maxHeight - reservedChromeHeight)
        }

        nonisolated public init() {}
        nonisolated public static let standard = Prompt()
    }

    // MARK: - 5. Панель инспектора (Inspector: Logs / Changes / Artifacts)
    public struct Inspector: Sendable {
        public let columnRatio: CGFloat = 0.30
        public let columnMinWidth: CGFloat = 200
        public let sortHeaderHorizontalPadding: CGFloat = 10
        public let sortHeaderVerticalPadding: CGFloat = 10
        public let listHorizontalPadding: CGFloat = 10
        public let listVerticalPadding: CGFloat = 10
        public let listVerticalSpacing: CGFloat = 8
        public let logRowCornerRadius: CGFloat = 8
        public let logRowHorizontalPadding: CGFloat = 10
        public let logRowVerticalPadding: CGFloat = 8
        public let logRowItemSpacing: CGFloat = 6
        public let changesFileRowVerticalPadding: CGFloat = 6
        public let changesFileIconWidth: CGFloat = 14
        public let changesStatusBadgeIconWidth: CGFloat = 22
        public let unpushedCommitsSectionHeight: CGFloat = 160
        public let unpushedCommitsHeaderTopPadding: CGFloat = 8
        public let unpushedCommitsHeaderBottomPadding: CGFloat = 4
        public let unpushedCommitsRowSpacing: CGFloat = 2
        public let unpushedPushButtonHorizontalPadding: CGFloat = 8
        public let unpushedPushButtonVerticalPadding: CGFloat = 3
        public let unpushedPushButtonIconSpacing: CGFloat = 4
        public let unpushedPushButtonCornerRadius: CGFloat = 6
        public let unpushedPushButtonIconSize: CGFloat = 11
        public let listScrollFadeHeight: CGFloat = 18
        public let segmentedSortIconSlotWidth: CGFloat = 34
        public let segmentedSortIconSlotHeight: CGFloat = 24

        nonisolated public init() {}
        nonisolated public static let standard = Inspector()
    }

    // MARK: - 6. Модальное окно настроек и переключатели (Settings & Pickers)
    public struct Settings: Sendable {
        public let cornerRadius: CGFloat = 12
        public let parentScale: CGFloat = 0.80
        public let leftColumnRatio: CGFloat = 0.20
        public let minWidth: CGFloat = 640
        public let minHeight: CGFloat = 440
        public let headerHorizontalPadding: CGFloat = 16
        public let headerTopPadding: CGFloat = 16
        public let headerBottomPadding: CGFloat = 12
        public let contentPadding: CGFloat = 24
        public let contentSpacing: CGFloat = 20
        public let sidebarGroupSpacing: CGFloat = 16
        public let sidebarGroupHeaderBottomPadding: CGFloat = 6
        public let sidebarGroupItemsLeadingIndent: CGFloat = 8
        public let sidebarItemSpacing: CGFloat = 4
        public let headerSubtitleSpacing: CGFloat = 6
        public let sectionTitleSpacing: CGFloat = 8
        public let cardRowHorizontalPadding: CGFloat = 16
        public let cardRowVerticalPadding: CGFloat = 12
        public let cardCornerRadius: CGFloat = 10
        public let segmentedPickerPadding: CGFloat = 3

        // Метрики таблицы моделей и формы добавления (AC-3)
        public let modelTableRowVerticalPadding: CGFloat = 8
        public let modelTableColumnSpacing: CGFloat = 10
        public let modelFormFieldSpacing: CGFloat = 10
        public let modelProviderChipSpacing: CGFloat = 6
        public let modelProviderChipHorizontalPadding: CGFloat = 8
        public let modelProviderChipVerticalPadding: CGFloat = 4
        public let modelProviderChipCornerRadius: CGFloat = 6
        public let connectorPresetCardWidth: CGFloat = 220
        public let connectorPresetCardHeight: CGFloat = 110
        public let connectorPresetSummaryLineLimit: Int = 2

        nonisolated public init() {}
        nonisolated public static let standard = Settings()
    }

    // MARK: - 7. Размеры для SwiftUI Previews (Preview)
    public struct Preview: Sendable {
        public let sidebarHeight: CGFloat = 500
        public let parentWindowSize = CGSize(width: 1000, height: 700)

        nonisolated public init() {}
        nonisolated public static let standard = Preview()
    }

    // MARK: - 8. Модальный просмотрщик диффа и карточки файлов (Diff Viewer Modal & Cards)
    public struct DiffViewer: Sendable {
        public let modalParentScale: CGFloat = 0.84
        public let modalMinWidth: CGFloat = 720
        public let modalMinHeight: CGFloat = 520
        public let modalCornerRadius: CGFloat = 12
        public let headerHorizontalPadding: CGFloat = 16
        public let headerVerticalPadding: CGFloat = 12
        public let footerHorizontalPadding: CGFloat = 16
        public let footerVerticalPadding: CGFloat = 12
        public let contentPadding: CGFloat = 16
        public let cardSpacing: CGFloat = 14
        public let cardCornerRadius: CGFloat = 10
        public let cardHeaderHorizontalPadding: CGFloat = 12
        public let cardHeaderVerticalPadding: CGFloat = 8
        public let cardHeaderItemSpacing: CGFloat = 8
        public let codeFontSize: CGFloat = 12
        public let codeLineHeight: CGFloat = 19
        public let codeVerticalCenterRatio: CGFloat = 0.5
        public let codeVerticalPadding: CGFloat = 6
        public let codeHorizontalPadding: CGFloat = 10
        public let codeMinViewportHeight: CGFloat = 38
        public let codeMaxViewportHeight: CGFloat = 420
        public let lineNumberColumnDigitsWidth: Int = 4
        public let expandBarVerticalPadding: CGFloat = 5
        public let expandBarHorizontalPadding: CGFloat = 12
        public let actionButtonHorizontalPadding: CGFloat = 10
        public let actionButtonVerticalPadding: CGFloat = 5
        public let actionButtonCornerRadius: CGFloat = 6
        public let actionButtonIconSpacing: CGFloat = 5

        nonisolated public init() {}
        nonisolated public static let standard = DiffViewer()
    }

    // MARK: - 9. Модальное окно изолированного браузера [SA-4] (AgentBrowserModalView — AC-7, AC-8)
    public struct BrowserViewer: Sendable {
        public let modalParentScale: CGFloat = 0.86
        public let modalMinWidth: CGFloat = 780
        public let modalMinHeight: CGFloat = 560
        public let modalCornerRadius: CGFloat = 12
        public let headerHorizontalPadding: CGFloat = 16
        public let headerVerticalPadding: CGFloat = 12
        public let toolbarHorizontalPadding: CGFloat = 16
        public let toolbarVerticalPadding: CGFloat = 10
        public let toolbarItemSpacing: CGFloat = 10
        public let addressBarHorizontalPadding: CGFloat = 10
        public let addressBarVerticalPadding: CGFloat = 6
        public let addressBarCornerRadius: CGFloat = 7
        public let badgeHorizontalPadding: CGFloat = 8
        public let badgeVerticalPadding: CGFloat = 4
        public let badgeCornerRadius: CGFloat = 6
        public let footerHorizontalPadding: CGFloat = 16
        public let footerVerticalPadding: CGFloat = 10
        public let footerItemSpacing: CGFloat = 14
        public let emptyStateSpacing: CGFloat = 10
        public let emptyStateMaxTextWidth: CGFloat = 420
        public let handoffStripVerticalPadding: CGFloat = 8

        nonisolated public init() {}
        nonisolated public static let standard = BrowserViewer()
    }

    // MARK: - Доменные пространства имён (Zero-Allocation Accessors)
    nonisolated public var common: Common { .standard }
    nonisolated public var sidebar: Sidebar { .standard }
    nonisolated public var workspace: Workspace { .standard }
    nonisolated public var tile: Tile { .standard }
    nonisolated public var prompt: Prompt { .standard }
    nonisolated public var inspector: Inspector { .standard }
    nonisolated public var settings: Settings { .standard }
    nonisolated public var preview: Preview { .standard }
    nonisolated public var diffViewer: DiffViewer { .standard }
    nonisolated public var browserViewer: BrowserViewer { .standard }

    nonisolated public init() {}

    nonisolated public static let standard = ThemeDimensions()

    // MARK: - Прозрачные прокси-свойства для обратной совместимости (Zero Stack Overhead)
    public var dividerThickness: CGFloat { common.dividerThickness }
    public var buttonCornerRadius: CGFloat { common.buttonCornerRadius }
    public var iconButtonHoverPadding: CGFloat { common.iconButtonHoverPadding }
    public var iconGroupSpacing: CGFloat { common.iconGroupSpacing }
    public var scrollFadeMaxContainerRatio: CGFloat { common.scrollFadeMaxContainerRatio }
    public var layoutSubpixelThreshold: CGFloat { common.layoutSubpixelThreshold }

    public var sidebarIdealWidth: CGFloat { sidebar.idealWidth }
    public var sidebarCompactWidth: CGFloat { sidebar.compactWidth }
    public var sidebarTopPadding: CGFloat { sidebar.topPadding }
    public var sidebarFooterVerticalPadding: CGFloat { sidebar.footerVerticalPadding }
    public var sidebarHorizontalPadding: CGFloat { sidebar.horizontalPadding }
    public var sidebarBlockSpacing: CGFloat { sidebar.blockSpacing }
    public var sidebarSectionContentSpacing: CGFloat { sidebar.sectionContentSpacing }
    public var sidebarRowInnerHorizontalPadding: CGFloat { sidebar.rowInnerHorizontalPadding }
    public var sidebarRowVerticalPadding: CGFloat { sidebar.rowVerticalPadding }
    public var sidebarRowIconTextSpacing: CGFloat { sidebar.rowIconTextSpacing }
    public var sectionHeaderVerticalPadding: CGFloat { sidebar.sectionHeaderVerticalPadding }
    public var sectionHeaderChevronSpacing: CGFloat { sidebar.sectionHeaderChevronSpacing }
    public var compactRailItemSpacing: CGFloat { sidebar.compactRailItemSpacing }
    public var compactRailDividerWidth: CGFloat { sidebar.compactRailDividerWidth }
    public var compactRailDividerVerticalPadding: CGFloat { sidebar.compactRailDividerVerticalPadding }

    public var inspectorColumnMinWidth: CGFloat { inspector.columnMinWidth }
    public var inspectorSortHeaderHorizontalPadding: CGFloat { inspector.sortHeaderHorizontalPadding }
    public var inspectorSortHeaderVerticalPadding: CGFloat { inspector.sortHeaderVerticalPadding }
    public var inspectorListHorizontalPadding: CGFloat { inspector.listHorizontalPadding }
    public var inspectorListVerticalPadding: CGFloat { inspector.listVerticalPadding }
    public var inspectorListVerticalSpacing: CGFloat { inspector.listVerticalSpacing }
    public var inspectorLogRowCornerRadius: CGFloat { inspector.logRowCornerRadius }
    public var inspectorLogRowHorizontalPadding: CGFloat { inspector.logRowHorizontalPadding }
    public var inspectorLogRowVerticalPadding: CGFloat { inspector.logRowVerticalPadding }
    public var inspectorLogRowItemSpacing: CGFloat { inspector.logRowItemSpacing }
    public var inspectorChangesFileRowVerticalPadding: CGFloat { inspector.changesFileRowVerticalPadding }
    public var inspectorChangesFileIconWidth: CGFloat { inspector.changesFileIconWidth }
    public var inspectorChangesStatusBadgeIconWidth: CGFloat { inspector.changesStatusBadgeIconWidth }
    public var inspectorListScrollFadeHeight: CGFloat { inspector.listScrollFadeHeight }
    public var segmentedSortIconSlotWidth: CGFloat { inspector.segmentedSortIconSlotWidth }
    public var segmentedSortIconSlotHeight: CGFloat { inspector.segmentedSortIconSlotHeight }

    public var workspacePadding: CGFloat { workspace.padding }
    public var workspaceColumnSpacing: CGFloat { workspace.columnSpacing }
    public var workspaceHeaderBottomSpacing: CGFloat { workspace.headerBottomSpacing }
    public var workspaceAgentsPanelWidth: CGFloat { workspace.agentsPanelWidth }

    public var workspaceTopColumnHeaderBottomPadding: CGFloat { workspace.topColumnHeaderBottomPadding }

    public var workspaceTopColumnsSpacing: CGFloat { workspace.topColumnsSpacing }
    public var workspaceSectionDividerBadgeHorizontalPadding: CGFloat { workspace.sectionDividerBadgeHorizontalPadding }

    public var workspaceOutputVerticalSpacing: CGFloat { workspace.outputVerticalSpacing }
    public var workspaceOutputMessageSpacing: CGFloat { workspace.outputMessageSpacing }
    public var workspaceOutputLineSpacing: CGFloat { workspace.outputLineSpacing }
    public var workspaceOutputUserBubbleHorizontalPadding: CGFloat { workspace.outputUserBubbleHorizontalPadding }
    public var workspaceOutputUserBubbleVerticalPadding: CGFloat { workspace.outputUserBubbleVerticalPadding }
    public var workspaceOutputUserBubbleCornerRadius: CGFloat { workspace.outputUserBubbleCornerRadius }
    public var workspaceOutputScrollFadeHeight: CGFloat { workspace.outputScrollFadeHeight }

    public var workspacePromptScrollFadeHeight: CGFloat { prompt.scrollFadeHeight }
    public var workspacePromptMinHeight: CGFloat { prompt.minHeight }
    public var workspacePromptMaxHeight: CGFloat { prompt.maxHeight }
    public var workspacePromptMinInputHeight: CGFloat { prompt.minInputHeight }
    public var workspacePromptCornerRadius: CGFloat { prompt.cornerRadius }
    public var workspacePromptHorizontalPadding: CGFloat { prompt.horizontalPadding }
    public var workspacePromptTopPadding: CGFloat { prompt.topPadding }
    public var workspacePromptBottomPadding: CGFloat { prompt.bottomPadding }
    public var workspacePromptTrailingPadding: CGFloat { prompt.trailingPadding }
    public var workspacePromptControlsSpacing: CGFloat { prompt.controlsSpacing }
    public var workspacePromptSendButtonSize: CGFloat { prompt.sendButtonSize }
    public var workspacePromptTrailingButtonsHitWidth: CGFloat { prompt.trailingButtonsHitWidth }
    public var workspacePromptReservedChromeHeight: CGFloat { prompt.reservedChromeHeight }
    public var workspacePromptBottomChromeHeight: CGFloat { prompt.bottomChromeHeight }
    public var workspacePromptMaxInputHeight: CGFloat { prompt.maxInputHeight }
    public var workspaceTerminalHorizontalPadding: CGFloat { prompt.terminalHorizontalPadding }
    public var workspaceTerminalVerticalPadding: CGFloat { prompt.terminalVerticalPadding }
    public var workspaceTerminalFontSize: CGFloat { prompt.terminalFontSize }

    public var settingsCornerRadius: CGFloat { settings.cornerRadius }
    public var settingsParentScale: CGFloat { settings.parentScale }
    public var settingsLeftColumnRatio: CGFloat { settings.leftColumnRatio }
    public var settingsMinWidth: CGFloat { settings.minWidth }
    public var settingsMinHeight: CGFloat { settings.minHeight }
    public var settingsHeaderHorizontalPadding: CGFloat { settings.headerHorizontalPadding }
    public var settingsHeaderTopPadding: CGFloat { settings.headerTopPadding }
    public var settingsHeaderBottomPadding: CGFloat { settings.headerBottomPadding }
    public var settingsContentPadding: CGFloat { settings.contentPadding }
    public var settingsContentSpacing: CGFloat { settings.contentSpacing }
    public var settingsSidebarGroupSpacing: CGFloat { settings.sidebarGroupSpacing }
    public var settingsSidebarGroupHeaderBottomPadding: CGFloat { settings.sidebarGroupHeaderBottomPadding }
    public var settingsSidebarGroupItemsLeadingIndent: CGFloat { settings.sidebarGroupItemsLeadingIndent }
    public var settingsSidebarItemSpacing: CGFloat { settings.sidebarItemSpacing }
    public var settingsHeaderSubtitleSpacing: CGFloat { settings.headerSubtitleSpacing }
    public var settingsSectionTitleSpacing: CGFloat { settings.sectionTitleSpacing }
    public var settingsCardRowHorizontalPadding: CGFloat { settings.cardRowHorizontalPadding }
    public var settingsCardRowVerticalPadding: CGFloat { settings.cardRowVerticalPadding }
    public var settingsCardCornerRadius: CGFloat { settings.cardCornerRadius }
    public var segmentedPickerPadding: CGFloat { settings.segmentedPickerPadding }

    public var previewSidebarHeight: CGFloat { preview.sidebarHeight }
    public var previewParentWindowSize: CGSize { preview.parentWindowSize }
}

/// Семантическая шкала шрифтов приложения на основе системных стилей macOS (`0 байт` на стеке).
public struct ThemeTypography: Sendable {
    public var windowTitle: Font { .headline }
    public var pageTitle: Font { .title2.weight(.semibold) }
    public var sectionHeader: Font { .subheadline.weight(.medium) }
    public var body: Font { .body }
    public var chevron: Font { .caption2.weight(.semibold) }
    /// Моноширинный шрифт относительного времени (`11m`, `4h`, `4d`) справа в строках разговоров сайдбара в едином размере с `body`.
    public var sidebarRelativeTime: Font { .body.monospacedDigit() }
    /// Моноширинный полужирный шрифт для префикса роли агента (`[MA]:`, `[SA-1]:`) и счётчиков диффа (`+N` / `-M`).
    public var logActorBadge: Font { .caption.monospaced().weight(.semibold) }
    /// Компактный читаемый шрифт для текста сообщения или имени файла внутри карточки инспектора.
    public var logMessage: Font { .subheadline }
    /// Шрифт `18pt` специально для буквенных бейджей статуса файла (`A` / `M` / `D`) в стиле Xcode (остальные иконки не затронуты).
    public var changeStatusBadgeIcon: Font { .system(size: 18, weight: .medium) }

    // MARK: - Типографика универсальной плитки (Info Tile Typography)
    public var tileCodeBadge: Font { .caption2.monospaced().weight(.semibold) }
    public var tileTitle: Font { .subheadline.weight(.semibold) }
    public var tileActivityCounter: Font { .system(size: 9, weight: .bold, design: .rounded) }
    public var tileTag: Font { .caption2.weight(.regular) }
    public var tileChipValue: Font { .caption2.weight(.bold) }
    public var tileChipIcon: Font { .system(size: 10, weight: .semibold) }
    public var tileStatusGlyph: Font { .system(size: 8, weight: .bold) }
    public var tilePinIcon: Font { .system(size: 10, weight: .semibold) }
    public var tileAccessoryIcon: Font { .system(size: 13, weight: .medium) }

    // MARK: - Типографика композера промпта и плашек вложений (+ Add Context)
    public var attachmentChipCategoryIcon: Font { .system(size: 11, weight: .medium) }
    public var attachmentChipRemoveIcon: Font { .system(size: 9, weight: .bold) }

    // MARK: - Типографика интерактивного таймлайна диалога (AgentOutput)
    public var outputHoverActionIcon: Font { .system(size: 12, weight: .regular) }
    public var outputStepChevron: Font { .system(size: 10, weight: .semibold) }

    public init() {}

    public static let standard = ThemeTypography()
}

// MARK: - Значения по умолчанию для всех палитр
public extension ThemePalette {
    var statusBadgeCutout: Color { surfaceWindow }
    var dimensions: ThemeDimensions { .standard }
    var typography: ThemeTypography { .standard }

    /// Возвращает семантический цвет для рантайм-статуса MCP-сервера (`100% DRY` для Settings и Workspace Popover).
    func mcpStatusColor(for status: MCPServerRuntimeStatus) -> Color {
        switch status {
        case .connected:
            return statusSuccess
        case .authRequired:
            return statusWarning
        case .error:
            return statusError
        case .connecting:
            return statusInfo
        case .disconnected:
            return textMuted
        }
    }

    /// Возвращает семантический акцентный цвет для бейджа @-меншена (`100% DRY` — AC-2, AC-3).
    func atMentionBadgeColor(for badge: AtMentionBadgeKind) -> Color {
        badge.accentColor(in: self)
    }

    /// Возвращает семантический акцентный цвет для категории @-меншена (`100% DRY` — AC-1, AC-2).
    func atMentionCategoryColor(for category: AtMentionCategoryKind) -> Color {
        category.accentColor(in: self)
    }
}

// MARK: - Презентационные расширения для контуров и бейджей @-меншенов (Zero Magic / AC-1..AC-3)

extension AtMentionCategoryKind {
    /// Системная иконка SF Symbols для категории контура.
    public var systemImage: String {
        switch self {
        case .filesAndFolders:
            return AppSymbols.atMentionCategoryFilesAndFolders
        case .astSymbols:
            return AppSymbols.atMentionCategorySymbols
        case .contextGraph:
            return AppSymbols.atMentionCategoryContext
        case .git:
            return AppSymbols.atMentionCategoryGit
        case .subagents:
            return AppSymbols.atMentionCategorySubagents
        case .artifacts:
            return AppSymbols.atMentionCategoryArtifacts
        case .mcpResources:
            return AppSymbols.atMentionCategoryMCP
        }
    }

    /// Семантический акцентный цвет категории из активной темы оформления.
    public func accentColor(in theme: any ThemePalette) -> Color {
        defaultBadge.accentColor(in: theme)
    }
}

extension AtMentionBadgeKind {
    /// Системная иконка SF Symbols для визуального бейджа контура.
    public var systemImage: String {
        switch self {
        case .file:
            return AppSymbols.atMentionBadgeFile
        case .directory:
            return AppSymbols.atMentionBadgeDirectory
        case .symbol:
            return AppSymbols.atMentionBadgeSymbol
        case .contextNode:
            return AppSymbols.atMentionBadgeContextNode
        case .git:
            return AppSymbols.atMentionBadgeGit
        case .subagent:
            return AppSymbols.atMentionBadgeSubagent
        case .artifact:
            return AppSymbols.atMentionBadgeArtifact
        case .mcpResource:
            return AppSymbols.atMentionBadgeMCP
        }
    }

    /// Семантический акцентный цвет бейджа из активной темы оформления (Zero Hardcoded Colors).
    public func accentColor(in theme: any ThemePalette) -> Color {
        switch self {
        case .file, .directory:
            return theme.statusInfo
        case .symbol:
            return theme.accentViolet
        case .contextNode:
            return theme.accentTeal
        case .git:
            return theme.statusWarning
        case .subagent:
            return theme.accentViolet
        case .artifact:
            return theme.statusSuccess
        case .mcpResource:
            return theme.accentTeal
        }
    }
}

#if os(macOS)
import AppKit

public extension ThemePalette {
    /// Разрешает семантический `SwiftUI.Color` в канонический `AppKit.NSColor` в цветовом пространстве sRGB (100% DRY).
    func resolvedSRGBNSColor(_ swiftUIColor: Color) -> NSColor {
        let baseColor = NSColor(swiftUIColor)
        return baseColor.usingColorSpace(.sRGB) ?? baseColor
    }
}
#endif
