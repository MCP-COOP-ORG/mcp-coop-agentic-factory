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
    public static let sidebarLeading = "sidebar.leading"
    public static let sidebarTrailing = "sidebar.trailing"
    public static let moveSidebarToLeading = "rectangle.lefthalf.inset.filled.arrow.left"
    public static let moveSidebarToTrailing = "rectangle.righthalf.inset.filled.arrow.right"
    public static let newConversation = "plus.bubble"
    public static let plus = "plus"
    public static let search = "magnifyingglass"
    public static let clearText = "xmark.circle.fill"
    public static let filter = "line.3.horizontal.decrease"
    public static let newFolder = "folder.badge.plus"
    public static let folder = "folder"
    public static let conversations = "bubble.left.and.bubble.right"
    public static let settings = "gearshape"
    public static let close = "xmark"
    public static let moreActions = "ellipsis"
    public static let archive = "archivebox"
    public static let unarchive = "tray.and.arrow.up"
    public static let delete = "trash"
    public static let rename = "pencil"
    public static let copy = "doc.on.doc"
    public static let markUnread = "bubble.left.and.exclamationmark.bubble.right"
    public static let markRead = "checkmark.bubble"
    public static let revealInFinder = "folder.badge.gearshape"
    public static let moveToProject = "folder.badge.plus"
    public static let checkmark = "checkmark"

    // MARK: Центральная рабочая область (Workspace)
    public static let workspace = "square.split.2x2"
    public static let agents = "brain.head.profile"
    public static let tabPipeline = "point.3.connected.trianglepath.dotted"
    public static let tabHarness = "wrench.and.screwdriver"
    public static let tabContext = "square.stack.3d.up"
    public static let tabTelemetry = "waveform.path.ecg"
    public static let workspaceTabTelemetry = tabTelemetry

    /// Иконки подзаголовков колонок в `Pipeline` (`Hooks`, `MCP`, `Models`), `Harness` (`Rules / Skills`, `MCP`, `Hooks`), `Context` (`Context`) и `Telemetry` (`Telemetry`).
    public static let workspaceColumnHooks = "link"
    public static let workspaceColumnMCP = "server.rack"
    public static let workspaceColumnModels = "cpu.fill"
    public static let workspaceColumnRulesAndSkills = "slider.horizontal.3"
    public static let workspaceColumnContext = "square.stack.3d.up"
    public static let workspaceColumnTelemetry = "waveform.path.ecg"

    // MARK: Универсальная информационная плитка (Info Tile: Pin, Grip, Info, Activity)
    public static let tilePinFilled = "pin.fill"
    public static let tilePinOutline = "pin"
    public static let tileInfo = "info.circle"
    // Иконки чипов-тегов
    public static let tileTagScopeLocal = "folder.fill"
    public static let tileTagScopeGlobal = "globe"
    public static let tileTagSkills = "bolt.fill"
    public static let tileTagHooks = workspaceColumnHooks
    public static let tileTagMCP = "server.rack"
    public static let tileTagScripts = "terminal.fill"
    public static let tileTagEvents = "bell.fill"
    public static let tileTagCommands = "command"
    public static let tileTagResources = "shippingbox.fill"
    public static let tileTagTokens = "number"
    public static let tileTagInputTokens = "arrow.down.circle"
    public static let tileTagCachedTokens = "bolt.horizontal.circle"
    public static let tileTagOutputTokens = "arrow.up.circle"
    public static let tileTagDuration = "clock"
    public static let tileTagRules = "checklist"
    public static let tileTagSuites = "checkmark.seal.fill"
    public static let tileTagFiles = "doc.text.fill"
    public static let tileTagModules = "square.stack.3d.up.fill"
    public static let tileTagModels = "cpu"
    public static let tileTagRelations = "point.3.connected.trianglepath.dotted"
    public static let tileTagSymbols = "curlybraces"

    // MARK: Модели LLM и каталог (Models Catalog & Default Star)
    public static let modelDefaultStarFilled = "star.fill"
    public static let modelDefaultStarOutline = "star"
    public static let modelEdit = rename

    // MARK: Вкладки инспектора (Inspector Tabs)
    public static let tabLogs = "text.alignleft"
    public static let tabChanges = "arrow.triangle.branch"
    public static let tabArtifacts = "shippingbox"

    // MARK: Сортировка и фильтрация инспектора (Inspector Sort & Filter Icons)
    public static let sortResetAll = "square.grid.2x2"
    public static let logSuccess = "checkmark.circle.fill"
    public static let logInfo = "info.circle.fill"
    public static let logWarning = "exclamationmark.triangle.fill"
    public static let logError = "xmark.octagon.fill"
    public static let changeAdded = "a.square.fill"
    public static let changeModified = "m.square"
    public static let changeDeleted = "d.square.fill"

    // MARK: Артефакты агента (Agent Artifacts Icons)
    public static let artifactPlan = "map"
    public static let artifactWalkthrough = "text.badge.checkmark"
    public static let artifactImage = "photo.on.rectangle"
    public static let artifactAttachment = "paperclip"

    // MARK: Режимы ввода нижней панели Workspace и Промпт (Workspace Bottom Input Modes & Prompt Composer)
    public static let workspaceInputModePrompt = "text.bubble"
    public static let workspaceInputModeTerminal = "terminal"
    public static let promptAddContext = plus
    public static let promptAttachmentRemove = close
    public static let promptVoiceInput = "mic"
    public static let promptVoiceRecording = "stop.circle.fill"
    public static let promptVoicePermissionDenied = "mic.slash.fill"
    public static let promptSend = "arrow.up"

    // MARK: Режимы темы оформления (Theme Modes)
    public static let themeSystem = "circle.lefthalf.filled"
    public static let themeDark = "moon.stars.fill"
    public static let themeLight = "sun.max.fill"

    // MARK: Шевроны раскрывающихся списков и Селектор Ветки / Worktree (Disclosure Chevrons & Checkout Bar)
    public static let chevronRight = "chevron.right"
    public static let chevronDown = "chevron.down"
    public static let gitBranch = tabChanges
    public static let gitCommit = "arrow.up.circle"
    public static let gitPush = "arrow.up.circle.fill"
    public static let worktreeSplit = "arrow.triangle.split"
    public static let scratchSandbox = "lock.shield"

    // MARK: Интерактивный диалог агента и Карта процессов (AgentOutput & Process Visual Map)
    public static let chatUndo = "arrow.uturn.backward"
    public static let chatConfirmReturn = "return"
    public static let processThinking = "sparkles"
    public static let processThinkingActivity = "brain"
    public static let processAnalyzing = "magnifyingglass"
    public static let processReadingFile = "doc.text.magnifyingglass"
    public static let processWritingFile = "doc.badge.plus"
    public static let processEditingFile = "pencil.line"
    public static let processMutatingActivity = "pencil.and.outline"
    public static let processRunningCommand = "terminal"
    public static let processCommandActivity = "terminal.fill"
    public static let processExternalHook = "bolt.horizontal.fill"
    public static let processHookActivity = "bolt.shield"
    public static let processSubagent = "person.2.wave.2"
    public static let processSubagentActivity = "arrow.triangle.branch"
    public static let processBrowser = "globe"
    public static let processBrowserAction = "cursorarrow.click"
    public static let processBrowserScreenshot = "camera.viewfinder"
    public static let browserShieldExternal = "shield.lefthalf.filled"
    public static let browserLocalPreview = "network"
    public static let browserTakeoverHand = "hand.raised.fill"
    public static let browserInteractivePointer = "cursorarrow.motionlines"
    public static let browserLockReadOnly = "eye"
    public static let browserResumeAgent = "play.fill"
    public static let browserOpenLive = "macwindow.on.rectangle"
    public static let processDefaultFallback = "gearshape.2"
    public static let processDefaultFallbackActivity = "bolt.horizontal.circle"
    public static let codeBlockIcon = "chevron.left.forwardslash.chevron.right"

    // MARK: Просмотрщик диффа и Внешние IDE (Diff Viewer & External IDE)
    public static let externalIDE = "chevron.left.forwardslash.chevron.right"
    public static let openInExternalIDE = "arrow.up.forward.app"
    public static let revertChanges = "arrow.uturn.backward"
    public static let expandDiffContext = "arrow.up.and.down.text.horizontal"

    // MARK: Коннекторы и живой рантайм MCP (Connectors & Live MCP Runtime — AC-9..AC-12)
    public static let connectorPlug = "cable.connector.horizontal"
    public static let connectorHealthy = "checkmark.circle.fill"
    public static let connectorAuthRequired = "key.fill"
    public static let connectorConnecting = "arrow.triangle.2.circlepath"
    public static let connectorError = "exclamationmark.octagon.fill"
    public static let connectorHealthCheck = "waveform.path.ecg"
    public static let connectorOAuthSignIn = "person.badge.key.fill"
    public static let connectorEscalationShield = "exclamationmark.shield.fill"
    public static let connectorPresetGitHub = "chevron.left.forwardslash.chevron.right"
    public static let connectorPresetLinear = "list.bullet.rectangle.portrait"
    public static let connectorPresetSlack = "bubble.left.and.bubble.right.fill"
    public static let connectorPresetPostgres = "cylinder.split.1x2.fill"
    public static let connectorPresetSentry = "ladybug.fill"
    public static let connectorPresetFilesystem = "externaldrive.fill"

    // MARK: Контур доверия к рабочей области (Workspace Trust Gate — AC-13)
    public static let workspaceTrustShield = "checkmark.shield.fill"
    public static let workspaceUntrustedShield = "lock.shield.fill"

    // MARK: Подсистема Slash-команд, Sticky Read-Only и интерактивных карточек (Slash Commands — AC-1..AC-11)
    public static let slashCommandPlan = "list.bullet.rectangle"
    public static let slashCommandGrillMe = "bubble.left.and.text.bubble.right"
    public static let slashCommandGoal = "timer"
    public static let slashCommandCompact = "arrow.down.right.and.arrow.up.left"
    public static let slashCommandLearn = "lightbulb"
    public static let slashCommandSkill = tileTagSkills
    public static let slashModeReadOnlyLock = "lock.fill"
    public static let slashRecommendedBadge = "sparkles"
    public static let slashPlanProceed = "play.fill"

    // MARK: Оркестрация субагентов, индикаторы жизненного цикла и управление потоком (Subagent Orchestration — AC-2, AC-3, AC-5)
    public static let subagentSleeping = "moon.zzz"
    public static let subagentStandby = tileTagCachedTokens
    public static let subagentStopped = "stop.circle"
    public static let promptStop = "stop.fill"
    public static let subagentSwitchToMain = "arrow.turn.up.left"
    public static let subagentControlCard = "person.2.badge.gearshape"

    // MARK: Подсистема @-меншенов и палитра автодополнения (At-Mentions — AC-1..AC-8)
    public static let atMentionTrigger = "at"
    public static let chevronLeft = "chevron.left"
    public static let breadcrumbDotSeparator = "·"
    public static let atMentionCategoryFilesAndFolders = folder
    public static let atMentionCategorySymbols = tileTagSymbols
    public static let atMentionCategoryContext = tabContext
    public static let atMentionCategoryGit = tabChanges
    public static let atMentionCategorySubagents = agents
    public static let atMentionCategoryArtifacts = tabArtifacts
    public static let atMentionCategoryMCP = tileTagMCP

    public static let atMentionBadgeFile = tileTagFiles
    public static let atMentionBadgeDirectory = folder
    public static let atMentionBadgeSymbol = tileTagSymbols
    public static let atMentionBadgeContextNode = tabContext
    public static let atMentionBadgeGit = tabChanges
    public static let atMentionBadgeSubagent = agents
    public static let atMentionBadgeArtifact = tabArtifacts
    public static let atMentionBadgeMCP = tileTagMCP

    // MARK: Локальные разрешения терминала и доменный прокси (Local Permissions & Domain Proxy — AC-1, AC-8)
    public static let permissionModeRequestReview = "eye.fill"
    public static let permissionModeDefault = "shield.lefthalf.filled"
    public static let permissionModeAuto = "sparkles"
    public static let permissionModeTurbo = "bolt.shield.fill"
    public static let permissionNetworkDomain = "globe"
    public static let permissionDomainDelete = delete

    // MARK: Среда Micro-VM и теневой прогон APFS CoW (Micro-VM & Shadow Dry-Run — AC-7, AC-8)
    public static let microVMContainer = "cpu"
    public static let shadowDryRun = "square.on.square.dashed"
    public static let microVMDownload = "arrow.down.circle"
    public static let microVMRemove = delete
    public static let shadowInspectDiff = "doc.text.magnifyingglass"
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

    /// Регистрирует ускоренную системную задержку показа нативных тултипов macOS (`.help(...)`).
    public static func configureToolTipDelay(in userDefaults: UserDefaults = .standard) {
        userDefaults.register(defaults: [
            initialToolTipDelayKey: initialToolTipDelayMilliseconds
        ])
    }
}

// MARK: - Анимации и тайминги переходов (Zero Magic Numbers)
/// Единые параметры анимаций и геометрических трансформаций для всего приложения.
nonisolated public enum AppAnimations: Sendable {
    /// Плавная пружинная анимация раскрытия/сворачивания боковой панели и секций.
    public static let sidebarTransition: Animation = .spring(response: 0.25, dampingFraction: 0.85)
    /// Быстрая анимация микро-взаимодействий (hover, появление кнопки очистки, смена таба).
    public static let microInteraction: Animation = .easeInOut(duration: 0.14)
    /// Анимация наведения курсора (hover) на кнопки и строки.
    public static let hoverTransition: Animation = .easeInOut(duration: 0.12)
    /// Мгновенный сброс анимации (`duration: 0`) без интерполяции кадров.
    public static let instantReset: Animation = .linear(duration: 0)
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

    /// Плоский стиль плитки (flat surface + 1pt border + accent bar)
    public static let tileSelectedTintOpacity: Double = 0.09
    public static let tileHoverTintOpacity: Double = 0.08
    public static let tileHoverBorderOpacity: Double = 0.65
    public static let tileActiveBorderOpacity: Double = 0.45
    public static let tileSelectedBorderOpacity: Double = 0.75
    public static let tileDraggingBorderOpacity: Double = 0.95
    public static let tileRailIdleFillOpacity: Double = 0.10
    public static let tileRailHoverFillOpacity: Double = 0.24
    public static let tileRailActiveFillOpacity: Double = 0.28
    public static let tileChipFillOpacity: Double = 0.10
    public static let tileChipBorderOpacity: Double = 0.22
    public static let tileChipHoverFillOpacity: Double = 0.20
    public static let tileChipHoverBorderOpacity: Double = 0.55
    public static let tileCodeBadgeFillOpacity: Double = 0.14
    public static let tileGripIdleOpacity: Double = 0.40
    public static let tileGripHoverOpacity: Double = 0.82
    public static let tileAddHoverScale: CGFloat = 1.12
    public static let tileActivityTrackOpacity: Double = 0.30
    public static let tileActivityIdleRingOpacity: Double = 0.26

    /// Угол поворота шеврона в свёрнутом состоянии (`0°` — вправо или вниз в зависимости от базовой иконки).
    public static let chevronCollapsedDegrees: Double = 0
    /// Угол поворота шеврона в развёрнутом состоянии (`90°` для `chevron.right`, `-90°` для `chevron.down`).
    public static let chevronExpandedDegrees: Double = 90

    /// Коэффициент масштабирования при появлении/скрытии строк инспектора.
    public static let logRowTransitionScale: CGFloat = 0.98

    /// Непрозрачность статус-иконок и бейджей при обычном состоянии и при наведении курсора (hover).
    public static let statusIconInactiveOpacity: Double = 0.72
    public static let statusIconActiveOpacity: Double = 1.0
    public static let logRowBorderIdleOpacity: Double = 0.24
    public static let logRowBorderHoverOpacity: Double = 0.56

    // MARK: Просмотрщик диффа (Diff Viewer Opacities)
    public static let diffAddedLineBackgroundOpacity: Double = 0.14
    public static let diffDeletedLineBackgroundOpacity: Double = 0.14
    public static let diffExpandBarFillOpacity: Double = 0.06
    public static let diffExpandBarHoverFillOpacity: Double = 0.12

    // MARK: Палитра Slash-команд и интерактивные карточки (Slash Palette & Question Cards)
    public static let slashPaletteShadowOpacity: Double = 0.22
    public static let slashPaletteSelectedRowFillOpacity: Double = 0.14
    public static let floatingPopoverZIndex: Double = 1.0

    // MARK: Палитра автодополнения и плашки меншенов (Autocomplete & At-Mentions)
    public static let autocompletePaletteShadowOpacity: Double = 0.22
    public static let autocompletePaletteSelectedRowFillOpacity: Double = 0.14
    public static let atMentionChipBadgeFillOpacity: Double = 0.16
    public static let atMentionChipBadgeBorderOpacity: Double = 0.28
}
