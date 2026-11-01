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
