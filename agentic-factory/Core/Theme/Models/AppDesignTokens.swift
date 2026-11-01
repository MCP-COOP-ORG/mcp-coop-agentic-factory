//
//  AppDesignTokens.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Models
//  Централизованный каталог дизайн-токенов: SF Symbols, анимации и непрозрачности (Zero Magic Strings & Numbers)
//
//  Created by Виталий Шпаковский on 29/10/2026.
//

import Foundation
import SwiftUI

// MARK: - SF Symbols (Zero Magic Strings)
/// Единый каталог системных иконок SF Symbols, используемых в интерфейсе приложения.
nonisolated public enum AppSymbols {
    // MARK: Боковая панель и Навигация (Sidebar & Navigation)
    public static let sidebarLeft = "sidebar.left"
    public static let sidebarRight = "sidebar.right"
    public static let sidebarLeading = "sidebar.leading"
    public static let sidebarTrailing = "sidebar.trailing"
    public static let moveSidebarToLeading = "rectangle.lefthalf.inset.filled.arrow.left"
    public static let moveSidebarToTrailing = "rectangle.righthalf.inset.filled.arrow.right"
    public static let newConversation = "plus.bubble"
    public static let plus = "plus"
    public static let search = "magnifyingglass"
    public static let clearSearch = "xmark.circle.fill"
    public static let clearText = "xmark.circle.fill"
    public static let filter = "line.3.horizontal.decrease"
    public static let newFolder = "folder.badge.plus"
    public static let projects = "folder"
    public static let folder = "folder"
    public static let folderFill = "folder.fill"
    public static let folderCollapsed = "folder"
    public static let folderExpanded = "folder.fill"
    public static let conversations = "bubble.left.and.bubble.right"
    public static let settings = "gearshape"
    public static let close = "xmark"
    public static let closeModal = "xmark"

    // MARK: Центральная рабочая область (Workspace)
    public static let workspace = "square.split.2x2"
    public static let agents = "brain.head.profile"
    public static let tabPipeline = "point.3.connected.trianglepath.dotted"
    public static let tabHarness = "wrench.and.screwdriver"
    public static let tabContext = "square.stack.3d.up"

    /// Иконки подзаголовков колонок в `Pipeline` (`Hooks`, `MCP`, `Models`), `Harness` (`Rules / Skills`, `MCP`, `Hooks`) и `Context` (`Context`).
    public static let workspaceColumnHooks = "link"
    public static let workspaceColumnMCP = "server.rack"
    public static let workspaceColumnModels = "cpu.fill"
    public static let workspaceColumnRulesAndSkills = "slider.horizontal.3"
    public static let workspaceColumnContext = "square.stack.3d.up"

    // MARK: Универсальная информационная плитка (Info Tile: Pin, Grip, Info, Activity)
    public static let tilePinFilled = "pin.fill"
    public static let tilePinOutline = "pin"
    public static let tileGripDots = "circle.grid.2x3.fill"
    public static let tileInfo = "info.circle"
    public static let tileAdd = "plus"

    // MARK: Вкладки инспектора (Inspector Tabs)
    public static let tabLogs = "text.alignleft"
    public static let tabChanges = "arrow.triangle.branch"
    public static let tabArtifacts = "shippingbox"
    public static let inspectorLogs = "text.alignleft"
    public static let inspectorChanges = "arrow.triangle.branch"
    public static let inspectorArtifacts = "shippingbox"

    // MARK: Сортировка и фильтрация инспектора (Inspector Sort & Filter Icons)
    public static let sortResetAll = "square.grid.2x2"
    public static let sortFilterAll = "square.grid.2x2"
    public static let sortChronological = "clock.arrow.trianglehead.counterclockwise.rotate.90"
    public static let sortAgentRole = "cpu"
    public static let logSuccess = "checkmark.circle.fill"
    public static let logInfo = "info.circle.fill"
    public static let logWarning = "exclamationmark.triangle.fill"
    public static let logError = "xmark.octagon.fill"
    public static let logStatusSuccess = "checkmark.circle.fill"
    public static let logStatusInfo = "info.circle.fill"
    public static let logStatusWarning = "exclamationmark.triangle.fill"
    public static let logStatusError = "exclamationmark.octagon.fill"
    public static let changeAdded = "a.square.fill"
    public static let changeModified = "m.square"
    public static let changeDeleted = "d.square.fill"
    public static let changeKindAdded = "a.square.fill"
    public static let changeKindModified = "m.square"
    public static let changeKindDeleted = "d.square.fill"
    public static let changedFileDocument = "doc.text"

    // MARK: Артефакты агента (Agent Artifacts Icons)
    public static let artifactPlan = "map"
    public static let artifactWalkthrough = "text.badge.checkmark"
    public static let artifactImage = "photo.on.rectangle"
    public static let artifactAttachment = "paperclip"
    public static let artifactKindPlan = "map"
    public static let artifactKindWalkthrough = "text.badge.checkmark"
    public static let artifactKindImage = "photo.on.rectangle"
    public static let artifactKindAttachedFile = "paperclip"

    // MARK: Поле ввода промпта агента (Workspace Prompt Composer)
    public static let promptVoiceInput = "mic"
    public static let promptVoiceRecording = "stop.circle.fill"
    public static let promptVoicePermissionDenied = "mic.slash.fill"
    public static let promptSend = "arrow.up"

    // MARK: Секции настроек (Settings Sections)
    public static let settingsGeneral = "slider.horizontal.3"
    public static let settingsAppearance = "paintbrush"
    public static let settingsProjects = "folder"
    public static let settingsConversations = "bubble.left.and.bubble.right"

    // MARK: Режимы темы оформления (Theme Modes)
    public static let themeSystem = "circle.lefthalf.filled"
    public static let themeDark = "moon.stars.fill"
    public static let themeWarmGraphite = "moon.stars.fill"
    public static let themeLight = "sun.max.fill"

    // MARK: Шевроны раскрывающихся списков (Disclosure Chevrons)
    public static let chevronDown = "chevron.down"
    public static let chevronRight = "chevron.right"
}

// MARK: - Системные URL-адреса macOS (Zero Magic URLs)
/// Канонические deep-link URL системных настроек macOS.
nonisolated public enum AppSystemURLs {
    /// Открывает раздел «Конфиденциальность и безопасность -> Микрофон» в Системных настройках macOS.
    public static let microphonePrivacySettings = "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
}

// MARK: - Настройки нативных всплывающих подсказок macOS (NSUserDefaults Tooltip Keys)
/// Системные ключи и тайминги `NSUserDefaults` для ускоренного показа нативных тултипов (`.help(...)`) во всём приложении.
nonisolated public enum AppSystemDefaults {
    /// Системный ключ AppKit задержки перед появлением тултипа (в миллисекундах).
    public static let initialToolTipDelayKey = "NSInitialToolTipDelay"
    /// Ускоренная задержка появления тултипа (`120 мс` вместо системных `1000 мс`).
    public static let initialToolTipDelayMilliseconds: Int = 120
}

// MARK: - Анимации и тайминги переходов (Zero Magic Numbers)
/// Единые параметры анимаций и геометрических трансформаций для всего приложения.
public enum AppAnimations {
    /// Плавная пружинная анимация раскрытия/сворачивания боковой панели и секций.
    public static let sidebarTransition: Animation = .spring(response: 0.25, dampingFraction: 0.85)
    /// Плавная анимация раскрытия/сворачивания секций сайдбара.
    public static let sectionToggle: Animation = .spring(response: 0.24, dampingFraction: 0.86)
    /// Быстрая анимация микро-взаимодействий (hover, появление кнопки очистки, смена таба).
    public static let microInteraction: Animation = .easeInOut(duration: 0.14)
    /// Анимация наведения курсора (hover) на кнопки и строки.
    public static let hoverTransition: Animation = .easeInOut(duration: 0.12)
    /// Плавная анимация фильтрации и перестроения списка карточек в инспекторе.
    public static let logListTransition: Animation = .snappy(duration: 0.20, extraBounce: 0.0)
    /// Плавная анимация пульсации индикатора записи голоса.
    public static let voicePulse: Animation = .easeInOut(duration: 0.85).repeatForever(autoreverses: true)
    public static let voiceRingMinOpacity: Double = 0.25
    public static let voiceRingMaxOpacity: Double = 0.70
    public static let voiceRingBaseScale: CGFloat = 1.0
    public static let voiceRingExpandedScale: CGFloat = 1.32

    // MARK: Универсальная плитка (3D Liquid Glass Lens, Pin Angle, Reorder & Orbit Ring)
    /// Пружинная анимация перестановки плиток при Drag-and-Drop, пине и всплытии активных элементов.
    public static let tileReorderSpring: Animation = .spring(response: 0.28, dampingFraction: 0.82)
    /// Пружинная анимация подъёма (`lift`) перетаскиваемой плитки.
    public static let tileDragLiftAnimation: Animation = .spring(response: 0.20, dampingFraction: 0.78)
    /// Непрерывная анимация вращения дуги вокруг кружка активности.
    public static let tileActivityOrbitAnimation: Animation = .linear(duration: 1.15).repeatForever(autoreverses: false)
    public static let tileActivityOrbitStartTrim: CGFloat = 0.0
    public static let tileActivityOrbitEndTrim: CGFloat = 0.34
    public static let tileActivityFullRotationDegrees: Double = 360
    public static let tileActivityCounterMinScaleFactor: CGFloat = 0.7
    public static let tileTitleIdleOpacity: Double = 0.92
    public static let tileDragScale: CGFloat = 1.02
    public static let tileIdleScale: CGFloat = 1.0
    public static let tileDraggedOpacity: Double = 0.96

    /// Канонический угол наклона закреплённой булавки (`45°` = закрашена серым и наклонена вправо; `0°` = ровная вертикальная и незакреплённая).
    public static let tilePinnedTiltDegrees: Double = 45
    public static let tileUnpinnedTiltDegrees: Double = 0
    public static let tilePinPinnedGrayOpacity: Double = 0.82
    public static let tilePinLockedGrayOpacity: Double = 0.56
    public static let tilePinUnpinnedOutlineOpacity: Double = 0.38
    public static let tilePinHoverOpacity: Double = 0.95

    /// Оптические слои объёмной стеклянной линзы (3D Convex Liquid Glass)
    public static let tileGlassFillOpacity: Double = 0.32
    public static let tileGlassHoverFillOpacity: Double = 0.48
    public static let tileGlassSelectedFillOpacity: Double = 0.64
    public static let tileGlassTopDomeLightOpacity: Double = 0.16
    public static let tileGlassHoverTopDomeLightOpacity: Double = 0.22
    public static let tileGlassSelectedTopDomeLightOpacity: Double = 0.26
    public static let tileGlassMidClearOpacity: Double = 0.03
    public static let tileGlassBottomDepthShadeOpacity: Double = 0.28
    public static let tileGlassInnerTopCrestOpacity: Double = 0.38
    public static let tileGlassHoverInnerTopCrestOpacity: Double = 0.46
    public static let tileGlassSelectedInnerTopCrestOpacity: Double = 0.58
    public static let tileGlassOuterRimTopOpacity: Double = 0.32
    public static let tileGlassHoverOuterRimTopOpacity: Double = 0.43
    public static let tileGlassOuterRimMidOpacity: Double = 0.10
    public static let tileGlassOuterRimBottomOpacity: Double = 0.22
    public static let tileGlassSelectedRimOpacity: Double = 0.72
    public static let tileGlassDomeMidStopLocation: CGFloat = 0.46
    public static let tileGlassInnerBevelClearStopLocation: CGFloat = 0.38
    public static let tileGlassOuterRimMidStopLocation: CGFloat = 0.52
    public static let tileSoftHairlineCenterOpacity: Double = 0.14
    public static let tileSoftHairlineEdgeOpacity: Double = 0.01
    public static let tileGripIdleOpacity: Double = 0.40
    public static let tileGripHoverOpacity: Double = 0.82
    public static let tileActivityTrackOpacity: Double = 0.30
    public static let tileActivityIdleRingOpacity: Double = 0.26
    public static let tileAmbientShadowOpacity: Double = 0.36
    public static let tileContactShadowOpacity: Double = 0.24
    public static let tileDragShadowOpacity: Double = 0.48

    /// Угол поворота шеврона в свёрнутом состоянии (`0°` — вправо или вниз в зависимости от базовой иконки).
    public static let chevronCollapsedDegrees: Double = 0
    /// Угол поворота шеврона в развёрнутом состоянии (`90°` для `chevron.right`, `-90°` для `chevron.down`).
    public static let chevronExpandedDegrees: Double = 90
    public static let chevronCollapsedRotationDegrees: Double = -90

    /// Коэффициент масштабирования при появлении/скрытии модального окна настроек и строк инспектора.
    public static let modalScaleTransition: CGFloat = 0.96
    public static let logRowTransitionScale: CGFloat = 0.98

    /// Непрозрачность статус-иконок и бейджей при обычном состоянии и при наведении курсора (hover).
    public static let statusIconInactiveOpacity: Double = 0.72
    public static let statusIconActiveOpacity: Double = 1.0
    public static let logRowBorderIdleOpacity: Double = 0.24
    public static let logRowBorderHoverOpacity: Double = 0.56
    public static let logCopyFeedbackDurationNanoseconds: UInt64 = 1_200_000_000
}
