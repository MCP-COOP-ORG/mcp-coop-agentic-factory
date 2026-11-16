// ABOUTME: DesignSystem/Localization/AppStrings+WorkspaceAndSettingsDomain.swift
// ROLE: Локализация базовых доменных перечислений темы, изоляции Git, режимов ввода, вложений, артефактов, логов и внешних IDE.
// BOUNDARIES: Запрещены экранные лейблы старой вёрстки и зависимости от слоёв Engine, PlatformServices или PresentationState.
// CONTEXT: Типизированные ключи локализации для доменных перечислений и вкладок сайдбаров DesignSystem.

package import Domain
import Foundation

package extension AppStrings {
    private enum WorkspaceSettingsDomainTokens {
        static let themeSystemKey = "domain.theme.system.title"
        static let themeSystemDefault = "System"
        static let themeLightKey = "domain.theme.light.title"
        static let themeLightDefault = "Light"
        static let themeDarkKey = "domain.theme.dark.title"
        static let themeDarkDefault = "Warm Graphite"

        static let isolationDirectTitleKey = "domain.isolation.directCheckout.title"
        static let isolationDirectTitleDefault = "Direct Checkout (Branch)"
        static let isolationSnapshotTitleKey = "domain.isolation.isolatedSnapshot.title"
        static let isolationSnapshotTitleDefault = "Isolated Worktree Snapshot"
        static let isolationDirectBadgeKey = "domain.isolation.directCheckout.badge"
        static let isolationDirectBadgeDefault = "Branch"
        static let isolationSnapshotBadgeKey = "domain.isolation.isolatedSnapshot.badge"
        static let isolationSnapshotBadgeDefault = "Worktree"
        static let isolationDirectDescKey = "domain.isolation.directCheckout.description"
        static let isolationDirectDescDefault = "Applies edits directly inside the active project Git checkout."
        static let isolationSnapshotDescKey = "domain.isolation.isolatedSnapshot.description"
        static let isolationSnapshotDescDefault = "Executes inside an isolated Git worktree without touching the primary branch."

        static let bottomPromptKey = "domain.bottomDock.prompt.title"
        static let bottomPromptDefault = "Prompt"
        static let bottomTerminalKey = "domain.bottomDock.terminal.title"
        static let bottomTerminalDefault = "Terminal"

        static let attachmentFilesKey = "domain.attachmentMode.files.title"
        static let attachmentFilesDefault = "Files & Folders"
        static let attachmentImagesKey = "domain.attachmentMode.images.title"
        static let attachmentImagesDefault = "Images"
        static let attachmentConnectorsKey = "domain.attachmentMode.connectors.title"
        static let attachmentConnectorsDefault = "MCP Connectors"

        static let artifactPlanKey = "domain.artifactKind.plan.title"
        static let artifactPlanDefault = "Implementation Plan"
        static let artifactWalkthroughKey = "domain.artifactKind.walkthrough.title"
        static let artifactWalkthroughDefault = "Walkthrough"
        static let artifactImageKey = "domain.artifactKind.image.title"
        static let artifactImageDefault = "Image"
        static let artifactAttachmentKey = "domain.artifactKind.attachment.title"
        static let artifactAttachmentDefault = "Attachment"

        static let logSuccessKey = "domain.logLevel.success.title"
        static let logSuccessDefault = "Success"
        static let logInfoKey = "domain.logLevel.info.title"
        static let logInfoDefault = "Info"
        static let logWarningKey = "domain.logLevel.warning.title"
        static let logWarningDefault = "Warning"
        static let logErrorKey = "domain.logLevel.error.title"
        static let logErrorDefault = "Error"

        static let ideXcodeKey = "domain.ide.xcode.title"
        static let ideXcodeDefault = "Xcode"
        static let ideCursorKey = "domain.ide.cursor.title"
        static let ideCursorDefault = "Cursor"
        static let ideVSCodeKey = "domain.ide.vsCode.title"
        static let ideVSCodeDefault = "VS Code"
        static let ideWindsurfKey = "domain.ide.windsurf.title"
        static let ideWindsurfDefault = "Windsurf"
        static let ideZedKey = "domain.ide.zed.title"
        static let ideZedDefault = "Zed"
        static let ideAntigravityKey = "domain.ide.antigravity.title"
        static let ideAntigravityDefault = "Antigravity"
        static let ideCustomAppKey = "domain.ide.customApp.label"
        static let ideCustomAppDefault = "Custom Application…"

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
    }

    // MARK: - AppThemeMode

    static func themeTitle(_ mode: AppThemeMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .system:
            return tr(WorkspaceSettingsDomainTokens.themeSystemKey, default: WorkspaceSettingsDomainTokens.themeSystemDefault, manager: manager)
        case .light:
            return tr(WorkspaceSettingsDomainTokens.themeLightKey, default: WorkspaceSettingsDomainTokens.themeLightDefault, manager: manager)
        case .dark:
            return tr(WorkspaceSettingsDomainTokens.themeDarkKey, default: WorkspaceSettingsDomainTokens.themeDarkDefault, manager: manager)
        }
    }

    // MARK: - WorkspaceIsolationMode

    static func isolationModeTitle(_ mode: WorkspaceIsolationMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .directCheckout:
            return tr(WorkspaceSettingsDomainTokens.isolationDirectTitleKey, default: WorkspaceSettingsDomainTokens.isolationDirectTitleDefault, manager: manager)
        case .isolatedSnapshot:
            return tr(WorkspaceSettingsDomainTokens.isolationSnapshotTitleKey, default: WorkspaceSettingsDomainTokens.isolationSnapshotTitleDefault, manager: manager)
        }
    }

    static func isolationModeBadge(_ mode: WorkspaceIsolationMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .directCheckout:
            return tr(WorkspaceSettingsDomainTokens.isolationDirectBadgeKey, default: WorkspaceSettingsDomainTokens.isolationDirectBadgeDefault, manager: manager)
        case .isolatedSnapshot:
            return tr(WorkspaceSettingsDomainTokens.isolationSnapshotBadgeKey, default: WorkspaceSettingsDomainTokens.isolationSnapshotBadgeDefault, manager: manager)
        }
    }

    static func isolationModeDescription(_ mode: WorkspaceIsolationMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .directCheckout:
            return tr(WorkspaceSettingsDomainTokens.isolationDirectDescKey, default: WorkspaceSettingsDomainTokens.isolationDirectDescDefault, manager: manager)
        case .isolatedSnapshot:
            return tr(WorkspaceSettingsDomainTokens.isolationSnapshotDescKey, default: WorkspaceSettingsDomainTokens.isolationSnapshotDescDefault, manager: manager)
        }
    }

    // MARK: - WorkspaceBottomInputMode & PromptContextAttachmentMode

    static func bottomInputModeTitle(_ mode: WorkspaceBottomInputMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .prompt:
            return tr(WorkspaceSettingsDomainTokens.bottomPromptKey, default: WorkspaceSettingsDomainTokens.bottomPromptDefault, manager: manager)
        case .terminal:
            return tr(WorkspaceSettingsDomainTokens.bottomTerminalKey, default: WorkspaceSettingsDomainTokens.bottomTerminalDefault, manager: manager)
        }
    }

    static func attachmentModeTitle(_ mode: PromptContextAttachmentMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .files:
            return tr(WorkspaceSettingsDomainTokens.attachmentFilesKey, default: WorkspaceSettingsDomainTokens.attachmentFilesDefault, manager: manager)
        case .images:
            return tr(WorkspaceSettingsDomainTokens.attachmentImagesKey, default: WorkspaceSettingsDomainTokens.attachmentImagesDefault, manager: manager)
        case .connectors:
            return tr(WorkspaceSettingsDomainTokens.attachmentConnectorsKey, default: WorkspaceSettingsDomainTokens.attachmentConnectorsDefault, manager: manager)
        }
    }

    // MARK: - AgentArtifactKind & AgentLogLevel

    static func artifactKindTitle(_ kind: AgentArtifactKind, manager: LanguageManager? = nil) -> String {
        switch kind {
        case .plan:
            return tr(WorkspaceSettingsDomainTokens.artifactPlanKey, default: WorkspaceSettingsDomainTokens.artifactPlanDefault, manager: manager)
        case .walkthrough:
            return tr(WorkspaceSettingsDomainTokens.artifactWalkthroughKey, default: WorkspaceSettingsDomainTokens.artifactWalkthroughDefault, manager: manager)
        case .image:
            return tr(WorkspaceSettingsDomainTokens.artifactImageKey, default: WorkspaceSettingsDomainTokens.artifactImageDefault, manager: manager)
        case .attachment:
            return tr(WorkspaceSettingsDomainTokens.artifactAttachmentKey, default: WorkspaceSettingsDomainTokens.artifactAttachmentDefault, manager: manager)
        }
    }

    static func logLevelTitle(_ level: AgentLogLevel, manager: LanguageManager? = nil) -> String {
        switch level {
        case .success:
            return tr(WorkspaceSettingsDomainTokens.logSuccessKey, default: WorkspaceSettingsDomainTokens.logSuccessDefault, manager: manager)
        case .info:
            return tr(WorkspaceSettingsDomainTokens.logInfoKey, default: WorkspaceSettingsDomainTokens.logInfoDefault, manager: manager)
        case .warning:
            return tr(WorkspaceSettingsDomainTokens.logWarningKey, default: WorkspaceSettingsDomainTokens.logWarningDefault, manager: manager)
        case .error:
            return tr(WorkspaceSettingsDomainTokens.logErrorKey, default: WorkspaceSettingsDomainTokens.logErrorDefault, manager: manager)
        }
    }

    // MARK: - KnownExternalIDE

    static func externalIDETitle(_ ide: KnownExternalIDE, manager: LanguageManager? = nil) -> String {
        switch ide {
        case .xcode:
            return tr(WorkspaceSettingsDomainTokens.ideXcodeKey, default: WorkspaceSettingsDomainTokens.ideXcodeDefault, manager: manager)
        case .cursor:
            return tr(WorkspaceSettingsDomainTokens.ideCursorKey, default: WorkspaceSettingsDomainTokens.ideCursorDefault, manager: manager)
        case .vsCode:
            return tr(WorkspaceSettingsDomainTokens.ideVSCodeKey, default: WorkspaceSettingsDomainTokens.ideVSCodeDefault, manager: manager)
        case .windsurf:
            return tr(WorkspaceSettingsDomainTokens.ideWindsurfKey, default: WorkspaceSettingsDomainTokens.ideWindsurfDefault, manager: manager)
        case .zed:
            return tr(WorkspaceSettingsDomainTokens.ideZedKey, default: WorkspaceSettingsDomainTokens.ideZedDefault, manager: manager)
        case .antigravity:
            return tr(WorkspaceSettingsDomainTokens.ideAntigravityKey, default: WorkspaceSettingsDomainTokens.ideAntigravityDefault, manager: manager)
        }
    }

    static func customExternalIDELabel(manager: LanguageManager? = nil) -> String {
        tr(WorkspaceSettingsDomainTokens.ideCustomAppKey, default: WorkspaceSettingsDomainTokens.ideCustomAppDefault, manager: manager)
    }

    // MARK: - Sidebar Tabs

    static func sidebarTabTitle(_ tab: WorkbenchLeadingSidebarTab, manager: LanguageManager? = nil) -> String {
        switch tab {
        case .conversations:
            return tr(WorkspaceSettingsDomainTokens.sidebarConversationsKey, default: WorkspaceSettingsDomainTokens.sidebarConversationsDefault, manager: manager)
        case .projects:
            return tr(WorkspaceSettingsDomainTokens.sidebarProjectsKey, default: WorkspaceSettingsDomainTokens.sidebarProjectsDefault, manager: manager)
        }
    }

    static func sidebarTabTitle(_ tab: WorkbenchTrailingSidebarTab, manager: LanguageManager? = nil) -> String {
        switch tab {
        case .logs:
            return tr(WorkspaceSettingsDomainTokens.sidebarLogsKey, default: WorkspaceSettingsDomainTokens.sidebarLogsDefault, manager: manager)
        case .changes:
            return tr(WorkspaceSettingsDomainTokens.sidebarChangesKey, default: WorkspaceSettingsDomainTokens.sidebarChangesDefault, manager: manager)
        case .artifacts:
            return tr(WorkspaceSettingsDomainTokens.sidebarArtifactsKey, default: WorkspaceSettingsDomainTokens.sidebarArtifactsDefault, manager: manager)
        }
    }
}
