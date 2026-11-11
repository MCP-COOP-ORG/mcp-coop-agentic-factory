//
//  WorkspaceBrowserHandoffBannerView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Components
//  Неблокирующий интерактивный баннер паузы Human Handoff браузера [SA-4] на базе AppActionBannerCardView с кнопками Open Browser & Complete и Resume Agent (con-runtime-hardened-browser AC-7, AC-8 / 100% DRY / SRP / Zero Magic)
//

import SwiftUI

/// Неблокирующий баннер рабочей области при остановке `[SA-4] Browser` на странице авторизации/SSO, оплаты или анти-бот проверки (`AC-7`).
/// Предоставляет действия `Open Browser & Complete` (открывает `AgentBrowserModalView` сразу с активным `Interactive Takeover`) и `Resume Agent`.
public struct WorkspaceBrowserHandoffBannerView: View {
    public let state: BrowserHumanHandoffState
    public let onOpenBrowserAndComplete: () -> Void
    public let onResumeAgent: () -> Void

    @Environment(\.theme) private var theme

    public init(
        state: BrowserHumanHandoffState,
        onOpenBrowserAndComplete: @escaping () -> Void,
        onResumeAgent: @escaping () -> Void
    ) {
        self.state = state
        self.onOpenBrowserAndComplete = onOpenBrowserAndComplete
        self.onResumeAgent = onResumeAgent
    }

    private var formattedSubtitle: String {
        let originDisplay = state.origin.isEmpty ? state.url : state.origin
        return AppStrings.workspaceBrowserHandoffSubtitle(
            reason: state.reason,
            originOrURL: originDisplay
        )
    }

    public var body: some View {
        AppActionBannerCardView(
            leadingSymbol: AppSymbols.browserTakeoverHand,
            accentColor: theme.statusWarning,
            title: AppStrings.workspaceBrowserHandoffBannerTitle,
            subtitle: formattedSubtitle,
            subtitleLineLimit: theme.dimensions.workspace.mcpEscalationBannerMaxLines,
            accessibilityID: AppAccessibilityIDs.workspaceBrowserHandoffBanner
        ) {
            Button(action: onOpenBrowserAndComplete) {
                HStack(spacing: theme.dimensions.tile.chipContentSpacing) {
                    Image(systemName: AppSymbols.browserOpenLive)
                        .font(theme.typography.chevron)
                    Text(AppStrings.workspaceBrowserHandoffOpenAndCompleteButton)
                        .font(theme.typography.tileTag)
                }
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceBrowserHandoffOpenButton)

            Button(action: onResumeAgent) {
                HStack(spacing: theme.dimensions.tile.chipContentSpacing) {
                    Image(systemName: AppSymbols.browserResumeAgent)
                        .font(theme.typography.chevron)
                    Text(AppStrings.workspaceBrowserHandoffResumeAgentButton)
                        .font(theme.typography.tileTag)
                }
            }
            .buttonStyle(.borderedProminent)
            .font(theme.typography.tileTag)
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceBrowserHandoffResumeButton)
        }
    }
}
