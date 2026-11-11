//
//  WorkspaceTrustBannerView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Components
//  Неблокирующий баннер ограниченного режима недоверенного репозитория (Workspace Trust Gate) на базе общего каркаса AppActionBannerCardView (AC-13 / OWASP ASI01 / SRP / DRY / Zero Magic)
//

import SwiftUI

/// Неблокирующий интерактивный баннер предупреждения об открытии недоверенной папки проекта (`isWorkspaceTrusted == false` — `AC-13`).
/// Позволяет явно одобрить локальный харнес репозитория (`Trust Workspace`) или скрыть баннер на время сессии (`Stay Restricted`).
struct WorkspaceTrustBannerView: View {
    let onStayRestricted: () -> Void
    let onTrustWorkspace: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        AppActionBannerCardView(
            leadingSymbol: AppSymbols.workspaceUntrustedShield,
            accentColor: theme.statusWarning,
            title: AppStrings.workspaceTrustBannerTitle,
            subtitle: AppStrings.workspaceTrustBannerSubtitle,
            subtitleLineLimit: theme.dimensions.workspace.mcpEscalationBannerMaxLines,
            accessibilityID: AppAccessibilityIDs.workspaceTrustBanner
        ) {
            Button(AppStrings.workspaceTrustBannerStayRestricted, action: onStayRestricted)
                .buttonStyle(.bordered)
                .font(theme.typography.tileTag)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceTrustStayRestrictedButton)

            Button(AppStrings.workspaceTrustBannerTrustButton, action: onTrustWorkspace)
                .buttonStyle(.borderedProminent)
                .font(theme.typography.tileTag)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceTrustApproveButton)
        }
    }
}
