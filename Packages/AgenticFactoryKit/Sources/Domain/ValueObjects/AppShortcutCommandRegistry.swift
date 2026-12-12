// ABOUTME: Domain/ValueObjects/AppShortcutCommandRegistry.swift
// ROLE: Реестр категорий и 40 глобальных команд приложения с метаданными доступности и сочетаниями по умолчанию.
// BOUNDARIES: Pure Foundation/Sendable; запрещены импорты SwiftUI, AppKit и локализованные UI-строки.
// CONTEXT: Единый каталог AppShortcutCategory и AppShortcutCommandID для конфигурации горячих клавиш и меню macOS.

import Foundation

// MARK: - Категории команд

/// Логическая группа команд в разделе настроек горячих клавиш.
package enum AppShortcutCategory: String, Codable, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    case navigation
    case workspace
    case agent
    case codeAndTerminal
    case tools

    package var id: String {
        rawValue
    }
}

// MARK: - Идентификаторы команд и метаданные

private struct AppShortcutCommandMetadata: Sendable {
    let category: AppShortcutCategory
    let requiresSelectedSession: Bool
    let defaultChords: [KeyboardShortcutChord]

    init(
        category: AppShortcutCategory,
        requiresSelectedSession: Bool = false,
        defaultKey: String,
        modifiers: [KeyboardShortcutModifier]
    ) {
        self.category = category
        self.requiresSelectedSession = requiresSelectedSession
        self.defaultChords = [KeyboardShortcutChord(key: defaultKey, modifiers: modifiers)]
    }
}

/// Канонический реестр глобальных команд приложения, поддерживающих переназначение клавиш.
package enum AppShortcutCommandID: String, Codable, CaseIterable, Sendable, Equatable, Hashable, Identifiable {
    // Навигация
    case newConversation
    case newProject
    case focusSearch
    case selectPreviousConversation
    case selectNextConversation
    case togglePinSession
    case toggleArchiveSession
    case toggleShowArchived
    case toggleLeadingSidebarTab

    // Окно и вкладки
    case openSettings
    case openActiveProjectSettings
    case toggleLeftSidebar
    case toggleRightSidebar
    case swapSidebars
    case toggleBottomTerminal
    case selectCenterTabChat
    case selectCenterTabPipeline
    case selectCenterTabHarness
    case selectCenterTabContext
    case selectCenterTabTelemetry
    case selectInspectorTabChanges
    case selectInspectorTabArtifacts
    case selectInspectorTabLogs

    // Агент и промпт
    case focusPromptComposer
    case cancelActiveTurn
    case cascadeStopAgents
    case attachComposerFiles
    case toggleVoiceInput
    case cyclePermissionMode
    case toggleRaceMode

    // Код и терминал
    case openDiffViewer
    case openCommitDialog
    case clearTerminalBuffer
    case openInExternalIDE

    // Инструменты и граф контекста
    case refreshActivePanel
    case openLiveBrowser
    case contextGraphZoomIn
    case contextGraphZoomOut
    case contextGraphFitToScreen
    case toggleAppearanceTheme

    package var id: String {
        rawValue
    }

    package var category: AppShortcutCategory {
        metadata.category
    }

    package var requiresSelectedSession: Bool {
        metadata.requiresSelectedSession
    }

    package var defaultChords: [KeyboardShortcutChord] {
        metadata.defaultChords
    }

    /// Возвращает упорядоченный список команд для указанной категории.
    package static func commands(in category: AppShortcutCategory) -> [AppShortcutCommandID] {
        allCases.filter { $0.category == category }
    }

    private var metadata: AppShortcutCommandMetadata {
        Self.metadataByCommand[self] ?? AppShortcutCommandMetadata(
            category: .navigation,
            defaultKey: "",
            modifiers: []
        )
    }

    private static let metadataByCommand: [AppShortcutCommandID: AppShortcutCommandMetadata] = [
        // Навигация (9)
        .newConversation: AppShortcutCommandMetadata(
            category: .navigation,
            defaultKey: "n",
            modifiers: [.command]
        ),
        .newProject: AppShortcutCommandMetadata(
            category: .navigation,
            defaultKey: "n",
            modifiers: [.shift, .command]
        ),
        .focusSearch: AppShortcutCommandMetadata(
            category: .navigation,
            defaultKey: "f",
            modifiers: [.command]
        ),
        .selectPreviousConversation: AppShortcutCommandMetadata(
            category: .navigation,
            defaultKey: KeyboardShortcutSpecialKey.up.rawValue,
            modifiers: [.option, .command]
        ),
        .selectNextConversation: AppShortcutCommandMetadata(
            category: .navigation,
            defaultKey: KeyboardShortcutSpecialKey.down.rawValue,
            modifiers: [.option, .command]
        ),
        .togglePinSession: AppShortcutCommandMetadata(
            category: .navigation,
            requiresSelectedSession: true,
            defaultKey: "p",
            modifiers: [.option, .command]
        ),
        .toggleArchiveSession: AppShortcutCommandMetadata(
            category: .navigation,
            requiresSelectedSession: true,
            defaultKey: "a",
            modifiers: [.option, .command]
        ),
        .toggleShowArchived: AppShortcutCommandMetadata(
            category: .navigation,
            defaultKey: "a",
            modifiers: [.option, .shift, .command]
        ),
        .toggleLeadingSidebarTab: AppShortcutCommandMetadata(
            category: .navigation,
            defaultKey: "e",
            modifiers: [.shift, .command]
        ),

        // Окно и вкладки (14)
        .openSettings: AppShortcutCommandMetadata(
            category: .workspace,
            defaultKey: ",",
            modifiers: [.command]
        ),
        .openActiveProjectSettings: AppShortcutCommandMetadata(
            category: .workspace,
            requiresSelectedSession: true,
            defaultKey: ",",
            modifiers: [.shift, .command]
        ),
        .toggleLeftSidebar: AppShortcutCommandMetadata(
            category: .workspace,
            defaultKey: "b",
            modifiers: [.command]
        ),
        .toggleRightSidebar: AppShortcutCommandMetadata(
            category: .workspace,
            defaultKey: "b",
            modifiers: [.option, .command]
        ),
        .swapSidebars: AppShortcutCommandMetadata(
            category: .workspace,
            defaultKey: "s",
            modifiers: [.option, .command]
        ),
        .toggleBottomTerminal: AppShortcutCommandMetadata(
            category: .workspace,
            defaultKey: "j",
            modifiers: [.command]
        ),
        .selectCenterTabChat: AppShortcutCommandMetadata(
            category: .workspace,
            defaultKey: "1",
            modifiers: [.command]
        ),
        .selectCenterTabPipeline: AppShortcutCommandMetadata(
            category: .workspace,
            defaultKey: "2",
            modifiers: [.command]
        ),
        .selectCenterTabHarness: AppShortcutCommandMetadata(
            category: .workspace,
            defaultKey: "3",
            modifiers: [.command]
        ),
        .selectCenterTabContext: AppShortcutCommandMetadata(
            category: .workspace,
            defaultKey: "4",
            modifiers: [.command]
        ),
        .selectCenterTabTelemetry: AppShortcutCommandMetadata(
            category: .workspace,
            defaultKey: "5",
            modifiers: [.command]
        ),
        .selectInspectorTabChanges: AppShortcutCommandMetadata(
            category: .workspace,
            defaultKey: "1",
            modifiers: [.option, .command]
        ),
        .selectInspectorTabArtifacts: AppShortcutCommandMetadata(
            category: .workspace,
            defaultKey: "2",
            modifiers: [.option, .command]
        ),
        .selectInspectorTabLogs: AppShortcutCommandMetadata(
            category: .workspace,
            defaultKey: "3",
            modifiers: [.option, .command]
        ),

        // Агент и промпт (7)
        .focusPromptComposer: AppShortcutCommandMetadata(
            category: .agent,
            defaultKey: "l",
            modifiers: [.command]
        ),
        .cancelActiveTurn: AppShortcutCommandMetadata(
            category: .agent,
            requiresSelectedSession: true,
            defaultKey: ".",
            modifiers: [.command]
        ),
        .cascadeStopAgents: AppShortcutCommandMetadata(
            category: .agent,
            requiresSelectedSession: true,
            defaultKey: ".",
            modifiers: [.shift, .command]
        ),
        .attachComposerFiles: AppShortcutCommandMetadata(
            category: .agent,
            defaultKey: "u",
            modifiers: [.command]
        ),
        .toggleVoiceInput: AppShortcutCommandMetadata(
            category: .agent,
            defaultKey: "m",
            modifiers: [.control, .command]
        ),
        .cyclePermissionMode: AppShortcutCommandMetadata(
            category: .agent,
            defaultKey: "m",
            modifiers: [.shift, .command]
        ),
        .toggleRaceMode: AppShortcutCommandMetadata(
            category: .agent,
            requiresSelectedSession: true,
            defaultKey: "r",
            modifiers: [.option, .command]
        ),

        // Код и терминал (4)
        .openDiffViewer: AppShortcutCommandMetadata(
            category: .codeAndTerminal,
            requiresSelectedSession: true,
            defaultKey: "d",
            modifiers: [.command]
        ),
        .openCommitDialog: AppShortcutCommandMetadata(
            category: .codeAndTerminal,
            requiresSelectedSession: true,
            defaultKey: "g",
            modifiers: [.shift, .command]
        ),
        .clearTerminalBuffer: AppShortcutCommandMetadata(
            category: .codeAndTerminal,
            requiresSelectedSession: true,
            defaultKey: "k",
            modifiers: [.command]
        ),
        .openInExternalIDE: AppShortcutCommandMetadata(
            category: .codeAndTerminal,
            requiresSelectedSession: true,
            defaultKey: "o",
            modifiers: [.shift, .command]
        ),

        // Инструменты и граф контекста (6)
        .refreshActivePanel: AppShortcutCommandMetadata(
            category: .tools,
            defaultKey: "r",
            modifiers: [.command]
        ),
        .openLiveBrowser: AppShortcutCommandMetadata(
            category: .tools,
            requiresSelectedSession: true,
            defaultKey: "b",
            modifiers: [.shift, .command]
        ),
        .contextGraphZoomIn: AppShortcutCommandMetadata(
            category: .tools,
            defaultKey: "=",
            modifiers: [.command]
        ),
        .contextGraphZoomOut: AppShortcutCommandMetadata(
            category: .tools,
            defaultKey: "-",
            modifiers: [.command]
        ),
        .contextGraphFitToScreen: AppShortcutCommandMetadata(
            category: .tools,
            defaultKey: "0",
            modifiers: [.command]
        ),
        .toggleAppearanceTheme: AppShortcutCommandMetadata(
            category: .tools,
            defaultKey: "t",
            modifiers: [.control, .command]
        )
    ]
}
