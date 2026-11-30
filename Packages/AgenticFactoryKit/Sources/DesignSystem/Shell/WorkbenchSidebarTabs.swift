// ABOUTME: DesignSystem/Shell/WorkbenchSidebarTabs.swift
// ROLE: Типизированные перечисления вкладок левого сайдбара, центральной зоны, нижнего дока и правого инспектора.
// BOUNDARIES: Чистые enum-константы с привязкой к AppSymbols и строкам локализации без логики представления.
// CONTEXT: Определяет доступные вкладки рабочих областей верстака (проекты, чат, оркестрация, терминал, диагностика).

import Foundation

/// Вкладки левого сайдбара верстака.
package enum WorkbenchLeadingSidebarTab: String, CaseIterable, Identifiable, Sendable {
    private enum Tokens {
        static let conversationsSymbol = "bubble.left.and.bubble.right"
        static let projectsSymbol = "folder"
    }

    case projects
    case conversations

    package var id: String {
        rawValue
    }

    package var systemImage: String {
        switch self {
        case .conversations:
            Tokens.conversationsSymbol
        case .projects:
            Tokens.projectsSymbol
        }
    }

    package var accessibilityID: String {
        AppAccessibilityIDs.Shell.leadingSidebarTab(rawValue)
    }

    package static func cardItems(manager: LanguageManager? = nil) -> [TabbedCardItem<Self>] {
        allCases.map { tab in
            TabbedCardItem(
                id: tab,
                title: AppStrings.sidebarTabTitle(tab, manager: manager),
                systemImage: tab.systemImage,
                accessibilityID: tab.accessibilityID
            )
        }
    }
}

/// Вкладки правого сайдбара верстака.
package enum WorkbenchTrailingSidebarTab: String, CaseIterable, Identifiable, Sendable {
    private enum Tokens {
        static let logsSymbol = "text.alignleft"
        static let changesSymbol = "arrow.triangle.branch"
        static let artifactsSymbol = AppSymbols.artifactsAll
    }

    case changes
    case artifacts
    case logs

    package var id: String {
        rawValue
    }

    package var systemImage: String {
        switch self {
        case .logs:
            Tokens.logsSymbol
        case .changes:
            Tokens.changesSymbol
        case .artifacts:
            Tokens.artifactsSymbol
        }
    }

    package var accessibilityID: String {
        AppAccessibilityIDs.Shell.trailingSidebarTab(rawValue)
    }

    package static func cardItems(manager: LanguageManager? = nil) -> [TabbedCardItem<Self>] {
        allCases.map { tab in
            TabbedCardItem(
                id: tab,
                title: AppStrings.sidebarTabTitle(tab, manager: manager),
                systemImage: tab.systemImage,
                accessibilityID: tab.accessibilityID
            )
        }
    }
}

/// Вкладки главной верхней области верстака (`centerMain`).
package enum WorkbenchCenterMainTab: String, CaseIterable, Identifiable, Sendable {
    private enum Tokens {
        static let chatSymbol = "bubble.left.and.bubble.right"
        static let pipelineSymbol = "point.3.connected.trianglepath.dotted"
        static let harnessSymbol = "wrench.and.screwdriver"
        static let contextSymbol = "square.stack.3d.up"
        static let telemetrySymbol = "waveform.path.ecg"
    }

    case chat
    case pipeline
    case harness
    case context
    case telemetry

    package var id: String {
        rawValue
    }

    package var systemImage: String {
        switch self {
        case .chat:
            Tokens.chatSymbol
        case .pipeline:
            Tokens.pipelineSymbol
        case .harness:
            Tokens.harnessSymbol
        case .context:
            Tokens.contextSymbol
        case .telemetry:
            Tokens.telemetrySymbol
        }
    }

    package var accessibilityID: String {
        AppAccessibilityIDs.Shell.centerMainTab(rawValue)
    }

    package static func cardItems(manager: LanguageManager? = nil) -> [TabbedCardItem<Self>] {
        allCases.map { tab in
            TabbedCardItem(
                id: tab,
                title: AppStrings.centerMainTabTitle(tab, manager: manager),
                systemImage: tab.systemImage,
                accessibilityID: tab.accessibilityID
            )
        }
    }
}

/// Вкладки нижней области верстака (`centerBottom`, отображаются только иконками).
package enum WorkbenchCenterBottomTab: String, CaseIterable, Identifiable, Sendable {
    private enum Tokens {
        static let promptSymbol = "text.bubble"
        static let terminalSymbol = "terminal"
        static let iconOnlyEmptyTitle = ""
    }

    case terminal
    case prompt

    package var id: String {
        rawValue
    }

    package var systemImage: String {
        switch self {
        case .prompt:
            Tokens.promptSymbol
        case .terminal:
            Tokens.terminalSymbol
        }
    }

    package var accessibilityID: String {
        AppAccessibilityIDs.Shell.centerBottomTab(rawValue)
    }

    package static func cardItems() -> [TabbedCardItem<Self>] {
        allCases.map { tab in
            TabbedCardItem(
                id: tab,
                title: Tokens.iconOnlyEmptyTitle,
                systemImage: tab.systemImage,
                accessibilityID: tab.accessibilityID
            )
        }
    }
}
