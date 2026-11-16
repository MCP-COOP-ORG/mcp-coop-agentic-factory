// ABOUTME: DesignSystem/Localization/AppStrings+Shell.swift
// ROLE: Типизированная локализация вкладок четырёх слотов оконного каркаса WorkbenchShell.
// BOUNDARIES: Содержит только заголовки навигационных вкладок каркаса без смешивания с доменными моделями Domain.
// CONTEXT: spec/swift6-modular-architecture-sdd.md (Раздел 6, DesignSystem/Localization и Shell)

import Foundation

package extension AppStrings {
    private enum ShellTokens {
        static let sidebarConversationsKey = "sidebar.section.conversations.title"
        static let sidebarConversationsDefault = "Conversations"
        static let sidebarProjectsKey = "sidebar.section.projects.title"
        static let sidebarProjectsDefault = "Projects"

        static let sidebarLogsKey = "inspector.logs.title"
        static let sidebarLogsDefault = "Logs"
        static let sidebarChangesKey = "inspector.changes.title"
        static let sidebarChangesDefault = "Changes"
        static let sidebarArtifactsKey = "inspector.artifacts.title"
        static let sidebarArtifactsDefault = "Artifacts"

        static let centerMainChatKey = "workspace.tab.chat.title"
        static let centerMainChatDefault = "Chat"
        static let centerMainPipelineKey = "workspace.tab.pipeline.title"
        static let centerMainPipelineDefault = "Pipeline"
        static let centerMainHarnessKey = "workspace.tab.harness.title"
        static let centerMainHarnessDefault = "Harness"
        static let centerMainContextKey = "workspace.tab.context.title"
        static let centerMainContextDefault = "Context"
        static let centerMainTelemetryKey = "workspace.tab.telemetry.title"
        static let centerMainTelemetryDefault = "Telemetry"
    }

    static func sidebarTabTitle(_ tab: WorkbenchLeadingSidebarTab, manager: LanguageManager? = nil) -> String {
        switch tab {
        case .conversations:
            return tr(ShellTokens.sidebarConversationsKey, default: ShellTokens.sidebarConversationsDefault, manager: manager)
        case .projects:
            return tr(ShellTokens.sidebarProjectsKey, default: ShellTokens.sidebarProjectsDefault, manager: manager)
        }
    }

    static func sidebarTabTitle(_ tab: WorkbenchTrailingSidebarTab, manager: LanguageManager? = nil) -> String {
        switch tab {
        case .logs:
            return tr(ShellTokens.sidebarLogsKey, default: ShellTokens.sidebarLogsDefault, manager: manager)
        case .changes:
            return tr(ShellTokens.sidebarChangesKey, default: ShellTokens.sidebarChangesDefault, manager: manager)
        case .artifacts:
            return tr(ShellTokens.sidebarArtifactsKey, default: ShellTokens.sidebarArtifactsDefault, manager: manager)
        }
    }

    static func centerMainTabTitle(_ tab: WorkbenchCenterMainTab, manager: LanguageManager? = nil) -> String {
        switch tab {
        case .chat:
            return tr(ShellTokens.centerMainChatKey, default: ShellTokens.centerMainChatDefault, manager: manager)
        case .pipeline:
            return tr(ShellTokens.centerMainPipelineKey, default: ShellTokens.centerMainPipelineDefault, manager: manager)
        case .harness:
            return tr(ShellTokens.centerMainHarnessKey, default: ShellTokens.centerMainHarnessDefault, manager: manager)
        case .context:
            return tr(ShellTokens.centerMainContextKey, default: ShellTokens.centerMainContextDefault, manager: manager)
        case .telemetry:
            return tr(ShellTokens.centerMainTelemetryKey, default: ShellTokens.centerMainTelemetryDefault, manager: manager)
        }
    }

    static func centerBottomTabTitle(_ tab: WorkbenchCenterBottomTab, manager: LanguageManager? = nil) -> String {
        switch tab {
        case .prompt:
            return bottomInputModeTitle(.prompt, manager: manager)
        case .terminal:
            return bottomInputModeTitle(.terminal, manager: manager)
        }
    }
}
