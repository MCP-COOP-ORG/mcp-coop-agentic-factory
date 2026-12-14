// ABOUTME: DesignSystem/Tokens/AppSymbols+Features.swift
// ROLE: Расширение централизованного каталога AppSymbols иконками функциональных модулей и полным реестром для валидации.
// BOUNDARIES: Pure nonisolated строковые константы SF Symbols без UI-зависимостей.
// CONTEXT: Единый источник имён системных иконок для всех модулей Feature* и тестов DesignSystemTests.

import Foundation

package nonisolated extension AppSymbols {
    // Вложения, директивы и действия чата
    static let paperclip = "paperclip"
    static let photo = "photo"
    static let globe = "globe"
    static let wrench = "wrench.and.screwdriver"
    static let wandAndStars = "wand.and.stars"
    static let copy = "doc.on.doc"
    static let chevronUp = "chevron.up"
    static let thumbsUp = "hand.thumbsup"
    static let thumbsUpFill = "hand.thumbsup.fill"
    static let thumbsDown = "hand.thumbsdown"
    static let thumbsDownFill = "hand.thumbsdown.fill"
    static let clock = "clock"
    static let pause = "pause.fill"
    static let forward = "forward.fill"

    // Проекты и сессии
    static let newConversation = "plus.bubble"
    static let newFolder = "folder.badge.plus"
    static let revealInFinder = "arrow.up.forward.square"
    static let archive = "archivebox"
    static let unarchive = "tray.and.arrow.up"
    static let pencil = "pencil"
    static let trash = "trash"
    static let promote = newFolder
    static let markRead = "envelope.open"
    static let markUnread = "envelope.badge"
    static let trustToggle = "checkmark.shield"

    // Оркестрация, граф контекста и телеметрия
    static let refresh = "arrow.clockwise"
    static let contextGraph = "point.3.connected.trianglepath.dotted"
    static let lensArchitecture = "square.grid.3x3"
    static let lensTokens = "chart.pie"
    static let lensHealth = "waveform.path.ecg"
    static let zoomIn = "plus.magnifyingglass"
    static let zoomOut = "minus.magnifyingglass"
    static let fitToScreen = "viewfinder"
    static let localFocus = "scope"
    static let exitFocus = "arrow.uturn.backward.circle"
    static let openInObsidian = "arrow.up.right.square"
    static let mention = "at"
    static let astSymbol = "curlybraces"
    static let techStack = "square.stack.3d.up"
    static let filter = "line.3.horizontal.decrease"
    static let hook = "bolt.horizontal"
    static let telemetryChart = "chart.bar.xaxis"
    static let telemetryGauge = "gauge.with.dots.needle.67percent"
    static let telemetryAgents = "person.2"
    static let telemetryDollar = "dollarsign.circle"
    static let telemetrySpeed = "speedometer"
    static let telemetryCache = "cylinder.split.1x2"
    static let telemetryCooldown = "clock.badge.exclamationmark"
    static let telemetryFailover = "arrow.triangle.2.circlepath"
    static let arrowUp = send
    static let arrowDown = "arrow.down"
    static let readOnly = "eye"
    static let memoryChip = "memorychip"
    static let resetOverride = "arrow.counterclockwise"
    static let lock = "lock.fill"
    static let save = "square.and.arrow.down"
    static let handoffEnvelope = "envelope.fill"
    static let dismissAgent = "eject.fill"
    static let departmentTree = "list.bullet.indent"
    static let steeringDefault = "circle.dashed"
    static let steeringFreeze = "snowflake"
    static let learnedGuardrail = "graduationcap"

    // Диагностика и браузер
    static let artifactsAll = "tray"
    static let artifactPlan = "map"
    static let artifactWalkthrough = "text.badge.checkmark"
    static let artifactHandoff = "arrow.left.arrow.right.circle"
    static let artifactImage = "photo.on.rectangle"
    static let artifactsEmpty = artifactsAll
    static let actorFilter = "line.3.horizontal.decrease.circle"
    static let logsEmpty = "text.alignleft"
    static let chevronLeft = "chevron.left"
    static let handRaised = "hand.raised"
    static let desktopComputer = "desktopcomputer"
    static let ipad = "ipad"
    static let iphone = "iphone"
    static let camera = "camera"
    static let playFill = "play.fill"

    // Настройки и модели
    static let key = "key.fill"
    static let externalAppPlaceholder = "app.dashed"
    static let sliders = "slider.horizontal.3"
    static let shieldCheck = "checkmark.shield.fill"
    static let downloadCircle = "arrow.down.circle"
    static let network = "network"
    static let keyboard = "keyboard"
    static let feedback = "bubble.left.and.text.bubble.right"
    static let feedbackBug = "ladybug"
    static let pasteClipboard = "doc.on.clipboard"

    // Контроль версий и диффы
    static let changeAdded = "a.square.fill"
    static let changeModified = "m.square"
    static let changeDeleted = "d.square.fill"
    static let gitWorktree = "arrow.triangle.swap"
    static let push = "arrow.up.circle"
    static let binaryDocument = "doc.zipper"
    static let expandLines = "chevron.up.chevron.down"
    static let approveCircle = "checkmark.circle"
    static let discardCircle = "xmark.circle"
    static let diffRejectFeedback = "exclamationmark.bubble"
    static let flagCheckered = "flag.checkered"

    /// Полный список всех уникальных зарегистрированных SF Symbols для автоматической проверки в `DesignSystemTests`.
    static let allRegisteredSymbols: [String] = [
        search, clearText, close, settings,
        leftSidebarOpen, leftSidebarClosed, rightSidebarOpen, rightSidebarClosed, swapSidebars,
        chevronRight, chevronDown, checkmark, plus,
        themeSystem, themeLight, themeDark,
        statusSuccess, statusInfo, statusWarning, statusError, securityShield,
        pin, pinFilled, infoOutline, cpu, serverRack, link, bolt, gripDots,
        folder, document,
        send, sendFilled, queue, queueFilled, microphone, stop, stopCircle, terminal, chatBubble, sparkles,
        gitBranch, gitWorktree, undo, openExternalApp,
        changeAdded, changeModified, changeDeleted,
        paperclip, photo, globe, wrench, wandAndStars, copy, chevronUp,
        thumbsUp, thumbsUpFill, thumbsDown, thumbsDownFill,
        clock, pause, forward,
        newConversation, newFolder, revealInFinder,
        archive, unarchive, pencil, trash, markRead, markUnread, trustToggle,
        refresh, contextGraph, lensArchitecture, lensTokens, lensHealth,
        zoomIn, zoomOut, fitToScreen, localFocus, exitFocus,
        openInObsidian, mention, astSymbol, techStack, filter,
        hook, telemetryChart, telemetryGauge, telemetryAgents, telemetryDollar,
        telemetrySpeed, telemetryCache, telemetryCooldown, telemetryFailover,
        arrowDown, readOnly, memoryChip, resetOverride, lock, save,
        handoffEnvelope, dismissAgent, departmentTree, steeringDefault, steeringFreeze,
        learnedGuardrail,
        artifactsAll, artifactPlan, artifactWalkthrough, artifactHandoff, artifactImage,
        actorFilter, logsEmpty,
        chevronLeft, handRaised, desktopComputer, ipad, iphone, camera, playFill,
        key, externalAppPlaceholder, sliders, shieldCheck, downloadCircle, network, keyboard,
        feedback, feedbackBug, pasteClipboard,
        push, binaryDocument, expandLines, approveCircle, discardCircle, diffRejectFeedback, flagCheckered
    ]
}
