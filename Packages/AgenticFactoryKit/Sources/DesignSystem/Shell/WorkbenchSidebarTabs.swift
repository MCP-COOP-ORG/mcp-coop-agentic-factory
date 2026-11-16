// ABOUTME: DesignSystem/Shell/WorkbenchSidebarTabs.swift
// ROLE: Типизированные перечисления вкладок всех четырёх слотов верстака с SF Symbols и каноническими accessibility ID.
// BOUNDARIES: Запрещены ручные строковые ID вне AppAccessibilityIDs.Shell и привязка к состоянию WorkbenchLayoutState.
// CONTEXT: spec/swift6-modular-architecture-sdd.md (Раздел 6, DesignSystem/Shell)

import Foundation

/// Вкладки левого сайдбара верстака.
package enum WorkbenchLeadingSidebarTab: String, CaseIterable, Identifiable, Sendable {
    private enum Tokens {
        static let conversationsSymbol = "bubble.left.and.bubble.right"
        static let projectsSymbol = "folder"
    }

    case projects
    case conversations

    package var id: String { rawValue }

    package var systemImage: String {
        switch self {
        case .conversations:
            return Tokens.conversationsSymbol
        case .projects:
            return Tokens.projectsSymbol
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
        static let artifactsSymbol = "shippingbox"
    }

    case logs
    case changes
    case artifacts

    package var id: String { rawValue }

    package var systemImage: String {
        switch self {
        case .logs:
            return Tokens.logsSymbol
        case .changes:
            return Tokens.changesSymbol
        case .artifacts:
            return Tokens.artifactsSymbol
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

    package var id: String { rawValue }

    package var systemImage: String {
        switch self {
        case .chat:
            return Tokens.chatSymbol
        case .pipeline:
            return Tokens.pipelineSymbol
        case .harness:
            return Tokens.harnessSymbol
        case .context:
            return Tokens.contextSymbol
        case .telemetry:
            return Tokens.telemetrySymbol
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

    case prompt
    case terminal

    package var id: String { rawValue }

    package var systemImage: String {
        switch self {
        case .prompt:
            return Tokens.promptSymbol
        case .terminal:
            return Tokens.terminalSymbol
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
