//
//  AppDesignTokens.swift
//  MCP Coop: Agentic Factory
//  Core/Theme/Models
//  Визуальные дизайн-токены приложения: иконки SF Symbols, системные URI, нативные настройки macOS и кривые анимаций (Zero Magic Strings / Numbers)
//

import SwiftUI

/// Строго типизированные системные иконки SF Symbols.
public enum AppSymbols: Sendable {
    public static let sidebarLeading = "sidebar.left"
    public static let sidebarTrailing = "sidebar.right"
    public static let moveSidebarToLeading = "rectangle.lefthalf.inset.filled.arrow.left"
    public static let moveSidebarToTrailing = "rectangle.righthalf.inset.filled.arrow.right"

    public static let newConversation = "square.and.pencil"
    public static let search = "magnifyingglass"
    public static let clearText = "xmark.circle.fill"
    public static let close = "xmark"

    public static let chevronRight = "chevron.right"
    public static let filter = "line.3.horizontal.decrease"
    public static let newFolder = "folder.badge.plus"
    public static let plus = "plus"

    public static let folder = "folder"
    public static let folderCollapsed = "folder.fill"
    public static let workspace = "square.grid.2x2"
    public static let agents = "cpu"
    public static let conversations = "bubble.left.and.bubble.right"
    public static let settings = "gearshape"

    // Иконки вкладок верхней секции рабочей области (Workspace Top Tabs)
    public static let tabPipeline = "point.3.connected.trianglepath.dotted"
    public static let tabHarness = "wrench.and.screwdriver"
    public static let tabContext = "square.stack.3d.up"

    // Иконки композера ввода промпта агента (Workspace Prompt Composer)
    public static let promptVoiceInput = "mic"
    public static let promptVoiceRecording = "waveform"
    public static let promptVoicePermissionDenied = "mic.slash"
    public static let promptSend = "arrow.right"

    // Иконки вкладок панели инспектора (Inspector Tabs: Logs / Changes / Artifacts)
    public static let tabLogs = "list.bullet.rectangle"
    public static let tabChanges = "plus.forwardslash.minus"
    public static let tabArtifacts = "cube.box"

    // Иконки капсульной панели сортировки и фильтрации инспектора (Inspector Sort & Scope Bar)
    public static let sortResetAll = "circle.grid.2x2"

    public static let logSuccess = "checkmark.diamond"
    public static let logInfo = "info.circle"
    public static let logWarning = "exclamationmark.triangle"
    public static let logError = "xmark.octagon"

    // Нативные иконки статусов изменений в стиле Xcode Source Control (A залитый / M контурный / D залитый)
    public static let changeAdded = "a.square.fill"
    public static let changeModified = "m.square"
    public static let changeDeleted = "d.square.fill"

    // Нативные иконки категорий артефактов ИИ-агента (Plans / Walkthroughs / Images / Attached Files)
    public static let artifactPlan = "map"
    public static let artifactWalkthrough = "text.badge.checkmark"
    public static let artifactImage = "photo.on.rectangle"
    public static let artifactAttachment = "paperclip"

    // Иконки режимов темы оформления (Settings -> Appearance)
    public static let themeSystem = "display"
    public static let themeLight = "sun.max"
    public static let themeDark = "moon"
}

/// Строго типизированные системные URL-схемы macOS (Zero Magic Strings).
public enum AppSystemURLs: Sendable {
    /// Прямая ссылка на раздел «Конфиденциальность и безопасность -> Микрофон» в Системных настройках macOS.
    public static let microphonePrivacySettings = "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
}

/// Системные ключи и параметры нативного поведения macOS AppKit (Zero Magic Strings / Numbers).
public enum AppSystemDefaults: Sendable {
    /// Системный ключ AppKit для управления задержкой перед появлением нативных тултипов (`.help(...)`) в миллисекундах.
    public static let initialToolTipDelayKey = "NSInitialToolTipDelay"
    /// Задержка показа нативного тултипа для всего приложения: `700 мс`.
    public static let initialToolTipDelayMilliseconds: Int = 700
}

/// Единые кривые и длительности анимаций приложения (Zero Magic Numbers).
public enum AppAnimations: Sendable {
    /// Плавная пружинная анимация переключения панелей и секций.
    public static let sidebarTransition: Animation = .snappy(duration: 0.22, extraBounce: 0)
    /// Быстрая анимация очистки поля ввода и микровзаимодействий.
    public static let microInteraction: Animation = .easeInOut(duration: 0.15)
    /// Плавная анимация появления, удаления и фильтрации карточек в потоке инспектора (`Logs` / `Changes` / `Artifacts`).
    public static let logListTransition: Animation = .snappy(duration: 0.22, extraBounce: 0)
    /// Пульсирующая анимация индикатора активной записи голосового ввода.
    public static let voicePulse: Animation = .easeInOut(duration: 0.85).repeatForever(autoreverses: true)
    /// Базовый масштаб кольца индикатора записи в покое.
    public static let voiceRingBaseScale: CGFloat = 1.0
    /// Максимальный масштаб пульсирующего кольца активной записи.
    public static let voiceRingExpandedScale: CGFloat = 1.24
    /// Прозрачность кольца индикатора записи в фазе расширения.
    public static let voiceRingMinOpacity: Double = 0.18
    /// Прозрачность кольца индикатора записи в начальной фазе.
    public static let voiceRingMaxOpacity: Double = 0.45
    /// Угол поворота шеврона в закрытом состоянии.
    public static let chevronCollapsedDegrees: Double = 0
    /// Угол поворота шеврона в раскрытом состоянии.
    public static let chevronExpandedDegrees: Double = 90
    /// Непрозрачность цветной статусной иконки в невыбранном состоянии (в покое).
    public static let statusIconInactiveOpacity: Double = 0.72
    /// Непрозрачность цветной статусной иконки в выбранном состоянии или при наведении курсора.
    public static let statusIconActiveOpacity: Double = 1.0
    /// Непрозрачность тонкого цветного бордера карточки лога в покое.
    public static let logRowBorderIdleOpacity: Double = 0.48
    /// Непрозрачность тонкого цветного бордера карточки лога при наведении курсора (`onHover`).
    public static let logRowBorderHoverOpacity: Double = 0.88
    /// Начальный масштаб карточки в инспекторе при анимации появления/исчезновения (`fade + slide + scale`).
    public static let logRowTransitionScale: CGFloat = 0.98
}
