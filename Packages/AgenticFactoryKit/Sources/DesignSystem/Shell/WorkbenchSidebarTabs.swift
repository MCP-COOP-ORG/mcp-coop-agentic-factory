// ABOUTME: DesignSystem/Shell/WorkbenchSidebarTabs.swift
// ROLE: Типизированные перечисления вкладок левого и правого сайдбаров верстака с SF Symbols и accessibility ID.
// BOUNDARIES: Запрещены хардкод-строки в switch-ветках и привязка к состоянию WorkbenchLayoutState.
// CONTEXT: Конфигурация вкладок левого и правого сайдбаров для TabbedCardContainer в WorkbenchShell.

import Foundation

/// Вкладки левого сайдбара верстака.
package enum WorkbenchLeadingSidebarTab: String, CaseIterable, Identifiable, Sendable {
    private enum Tokens {
        static let conversationsSymbol = "bubble.left.and.bubble.right"
        static let projectsSymbol = "folder"
        static let conversationsAccessibilityID = "af.shell.leadingSidebar.tab.conversations"
        static let projectsAccessibilityID = "af.shell.leadingSidebar.tab.projects"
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
        switch self {
        case .conversations:
            return Tokens.conversationsAccessibilityID
        case .projects:
            return Tokens.projectsAccessibilityID
        }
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
        static let logsAccessibilityID = "af.shell.trailingSidebar.tab.logs"
        static let changesAccessibilityID = "af.shell.trailingSidebar.tab.changes"
        static let artifactsAccessibilityID = "af.shell.trailingSidebar.tab.artifacts"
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
        switch self {
        case .logs:
            return Tokens.logsAccessibilityID
        case .changes:
            return Tokens.changesAccessibilityID
        case .artifacts:
            return Tokens.artifactsAccessibilityID
        }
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
