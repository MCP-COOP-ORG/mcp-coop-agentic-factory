// ABOUTME: DesignSystem/Localization/AppStrings+Shell.swift
// ROLE: Локализация вкладок всех четырёх слотов WorkbenchShell, кнопок тулбара, тултипов и статусной строки.
// BOUNDARIES: Чистые вызовы AppStrings.tr / trFormat; запрещены зависимости от PresentationState или AppKit.
// CONTEXT: Обеспечивает локализованные заголовки вкладок, подсказки кнопок тулбара и статусные индикаторы WorkbenchShell.

import Foundation

package extension AppStrings {
    private enum ShellTokens {
        static let sidebarConversationsKey = "sidebar.section.conversations.title"
        static let sidebarProjectsKey = "sidebar.section.projects.title"
        static let sidebarLogsKey = "inspector.logs.title"
        static let sidebarChangesKey = "inspector.changes.title"
        static let sidebarArtifactsKey = "inspector.artifacts.title"
        static let centerMainChatKey = "workspace.tab.chat.title"
        static let centerMainPipelineKey = "workspace.tab.pipeline.title"
        static let centerMainHarnessKey = "workspace.tab.harness.title"
        static let centerMainContextKey = "workspace.tab.context.title"
        static let centerMainTelemetryKey = "workspace.tab.telemetry.title"
    }

    static func sidebarTabTitle(_ tab: WorkbenchLeadingSidebarTab, manager: LanguageManager? = nil) -> String {
        switch tab {
        case .conversations:
            tr(ShellTokens.sidebarConversationsKey, manager: manager)
        case .projects:
            tr(ShellTokens.sidebarProjectsKey, manager: manager)
        }
    }

    static func sidebarTabTitle(_ tab: WorkbenchTrailingSidebarTab, manager: LanguageManager? = nil) -> String {
        switch tab {
        case .logs:
            tr(ShellTokens.sidebarLogsKey, manager: manager)
        case .changes:
            tr(ShellTokens.sidebarChangesKey, manager: manager)
        case .artifacts:
            tr(ShellTokens.sidebarArtifactsKey, manager: manager)
        }
    }

    static func centerMainTabTitle(_ tab: WorkbenchCenterMainTab, manager: LanguageManager? = nil) -> String {
        switch tab {
        case .chat:
            tr(ShellTokens.centerMainChatKey, manager: manager)
        case .pipeline:
            tr(ShellTokens.centerMainPipelineKey, manager: manager)
        case .harness:
            tr(ShellTokens.centerMainHarnessKey, manager: manager)
        case .context:
            tr(ShellTokens.centerMainContextKey, manager: manager)
        case .telemetry:
            tr(ShellTokens.centerMainTelemetryKey, manager: manager)
        }
    }

    static func centerBottomTabTitle(_ tab: WorkbenchCenterBottomTab, manager: LanguageManager? = nil) -> String {
        switch tab {
        case .prompt:
            bottomInputModeTitle(.prompt, manager: manager)
        case .terminal:
            bottomInputModeTitle(.terminal, manager: manager)
        }
    }
}
