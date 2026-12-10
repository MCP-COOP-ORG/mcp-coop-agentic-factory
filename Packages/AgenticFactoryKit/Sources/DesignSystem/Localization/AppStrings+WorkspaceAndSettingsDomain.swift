// ABOUTME: DesignSystem/Localization/AppStrings+WorkspaceAndSettingsDomain.swift
// ROLE: Локализация базовых доменных перечислений темы, изоляции Git, режимов ввода, вложений, артефактов, логов и внешних IDE.
// BOUNDARIES: Запрещены экранные лейблы вёрстки и зависимости от слоёв Engine, PlatformServices или PresentationState.
// CONTEXT: Предоставляет человекочитаемые названия доменных енумов рабочего пространства для настроек и статусов.

package import Domain
import Foundation

package extension AppStrings {
    private enum WorkspaceSettingsDomainTokens {
        static let themeSystemKey = "domain.theme.system.title"
        static let themeLightKey = "domain.theme.light.title"
        static let themeDarkKey = "domain.theme.dark.title"
        static let lightVariantClassicKey = "domain.theme.lightVariant.classic.title"
        static let lightVariantParchmentKey = "domain.theme.lightVariant.parchment.title"
        static let darkVariantWarmGraphiteKey = "domain.theme.darkVariant.warmGraphite.title"
        static let darkVariantBlueprintKey = "domain.theme.darkVariant.blueprint.title"
        static let isolationDirectTitleKey = "domain.isolation.directCheckout.title"
        static let isolationSnapshotTitleKey = "domain.isolation.isolatedSnapshot.title"
        static let isolationDirectBadgeKey = "domain.isolation.directCheckout.badge"
        static let isolationSnapshotBadgeKey = "domain.isolation.isolatedSnapshot.badge"
        static let isolationDirectDescKey = "domain.isolation.directCheckout.description"
        static let isolationSnapshotDescKey = "domain.isolation.isolatedSnapshot.description"
        static let bottomPromptKey = "domain.bottomDock.prompt.title"
        static let bottomTerminalKey = "domain.bottomDock.terminal.title"
        static let attachmentFilesKey = "domain.attachmentMode.files.title"
        static let attachmentImagesKey = "domain.attachmentMode.images.title"
        static let attachmentConnectorsKey = "domain.attachmentMode.connectors.title"
        static let artifactPlanKey = "domain.artifactKind.plan.title"
        static let artifactWalkthroughKey = "domain.artifactKind.walkthrough.title"
        static let artifactHandoffKey = "domain.artifactKind.handoff.title"
        static let artifactImageKey = "domain.artifactKind.image.title"
        static let artifactAttachmentKey = "domain.artifactKind.attachment.title"
        static let logSuccessKey = "domain.logLevel.success.title"
        static let logInfoKey = "domain.logLevel.info.title"
        static let logWarningKey = "domain.logLevel.warning.title"
        static let logErrorKey = "domain.logLevel.error.title"
        static let ideXcodeKey = "domain.ide.xcode.title"
        static let ideCursorKey = "domain.ide.cursor.title"
        static let ideVSCodeKey = "domain.ide.vsCode.title"
        static let ideWindsurfKey = "domain.ide.windsurf.title"
        static let ideZedKey = "domain.ide.zed.title"
        static let ideAntigravityKey = "domain.ide.antigravity.title"
        static let ideCustomAppKey = "domain.ide.customApp.label"
    }

    // MARK: - AppThemeMode

    static func themeTitle(_ mode: AppThemeMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .system:
            tr(
                WorkspaceSettingsDomainTokens.themeSystemKey,
                manager: manager
            )
        case .light:
            tr(
                WorkspaceSettingsDomainTokens.themeLightKey,
                manager: manager
            )
        case .dark:
            tr(
                WorkspaceSettingsDomainTokens.themeDarkKey,
                manager: manager
            )
        }
    }

    static func lightThemeVariantTitle(_ variant: AppLightThemeVariant, manager: LanguageManager? = nil) -> String {
        switch variant {
        case .classic:
            tr(
                WorkspaceSettingsDomainTokens.lightVariantClassicKey,
                manager: manager
            )
        case .parchment:
            tr(
                WorkspaceSettingsDomainTokens.lightVariantParchmentKey,
                manager: manager
            )
        }
    }

    static func darkThemeVariantTitle(_ variant: AppDarkThemeVariant, manager: LanguageManager? = nil) -> String {
        switch variant {
        case .warmGraphite:
            tr(
                WorkspaceSettingsDomainTokens.darkVariantWarmGraphiteKey,
                manager: manager
            )
        case .blueprint:
            tr(
                WorkspaceSettingsDomainTokens.darkVariantBlueprintKey,
                manager: manager
            )
        }
    }

    // MARK: - WorkspaceIsolationMode

    static func isolationModeTitle(_ mode: WorkspaceIsolationMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .directCheckout:
            tr(
                WorkspaceSettingsDomainTokens.isolationDirectTitleKey,
                manager: manager
            )
        case .isolatedSnapshot:
            tr(
                WorkspaceSettingsDomainTokens.isolationSnapshotTitleKey,
                manager: manager
            )
        }
    }

    static func isolationModeBadge(_ mode: WorkspaceIsolationMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .directCheckout:
            tr(
                WorkspaceSettingsDomainTokens.isolationDirectBadgeKey,
                manager: manager
            )
        case .isolatedSnapshot:
            tr(
                WorkspaceSettingsDomainTokens.isolationSnapshotBadgeKey,
                manager: manager
            )
        }
    }

    static func isolationModeDescription(_ mode: WorkspaceIsolationMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .directCheckout:
            tr(
                WorkspaceSettingsDomainTokens.isolationDirectDescKey,
                manager: manager
            )
        case .isolatedSnapshot:
            tr(
                WorkspaceSettingsDomainTokens.isolationSnapshotDescKey,
                manager: manager
            )
        }
    }

    // MARK: - WorkspaceBottomInputMode & PromptContextAttachmentMode

    static func bottomInputModeTitle(_ mode: WorkspaceBottomInputMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .prompt:
            tr(
                WorkspaceSettingsDomainTokens.bottomPromptKey,
                manager: manager
            )
        case .terminal:
            tr(
                WorkspaceSettingsDomainTokens.bottomTerminalKey,
                manager: manager
            )
        }
    }

    static func attachmentModeTitle(_ mode: PromptContextAttachmentMode, manager: LanguageManager? = nil) -> String {
        switch mode {
        case .files:
            tr(
                WorkspaceSettingsDomainTokens.attachmentFilesKey,
                manager: manager
            )
        case .images:
            tr(
                WorkspaceSettingsDomainTokens.attachmentImagesKey,
                manager: manager
            )
        case .connectors:
            tr(
                WorkspaceSettingsDomainTokens.attachmentConnectorsKey,
                manager: manager
            )
        }
    }

    // MARK: - AgentArtifactKind & AgentLogLevel

    static func artifactKindTitle(_ kind: AgentArtifactKind, manager: LanguageManager? = nil) -> String {
        switch kind {
        case .plan:
            tr(
                WorkspaceSettingsDomainTokens.artifactPlanKey,
                manager: manager
            )
        case .walkthrough:
            tr(
                WorkspaceSettingsDomainTokens.artifactWalkthroughKey,
                manager: manager
            )
        case .handoff:
            tr(
                WorkspaceSettingsDomainTokens.artifactHandoffKey,
                manager: manager
            )
        case .image:
            tr(
                WorkspaceSettingsDomainTokens.artifactImageKey,
                manager: manager
            )
        case .attachment:
            tr(
                WorkspaceSettingsDomainTokens.artifactAttachmentKey,
                manager: manager
            )
        }
    }

    static func logLevelTitle(_ level: AgentLogLevel, manager: LanguageManager? = nil) -> String {
        switch level {
        case .success:
            tr(
                WorkspaceSettingsDomainTokens.logSuccessKey,
                manager: manager
            )
        case .info:
            tr(
                WorkspaceSettingsDomainTokens.logInfoKey,
                manager: manager
            )
        case .warning:
            tr(
                WorkspaceSettingsDomainTokens.logWarningKey,
                manager: manager
            )
        case .error:
            tr(
                WorkspaceSettingsDomainTokens.logErrorKey,
                manager: manager
            )
        }
    }

    // MARK: - KnownExternalIDE

    static func externalIDETitle(_ ide: KnownExternalIDE, manager: LanguageManager? = nil) -> String {
        switch ide {
        case .xcode:
            tr(
                WorkspaceSettingsDomainTokens.ideXcodeKey,
                manager: manager
            )
        case .cursor:
            tr(
                WorkspaceSettingsDomainTokens.ideCursorKey,
                manager: manager
            )
        case .vsCode:
            tr(
                WorkspaceSettingsDomainTokens.ideVSCodeKey,
                manager: manager
            )
        case .windsurf:
            tr(
                WorkspaceSettingsDomainTokens.ideWindsurfKey,
                manager: manager
            )
        case .zed:
            tr(
                WorkspaceSettingsDomainTokens.ideZedKey,
                manager: manager
            )
        case .antigravity:
            tr(
                WorkspaceSettingsDomainTokens.ideAntigravityKey,
                manager: manager
            )
        }
    }

    static func customExternalIDELabel(manager: LanguageManager? = nil) -> String {
        tr(
            WorkspaceSettingsDomainTokens.ideCustomAppKey,
            manager: manager
        )
    }
}
