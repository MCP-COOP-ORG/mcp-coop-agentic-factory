//
//  WorkspaceMCPEscalationBannerView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Components
//  Неблокирующий баннер подтверждения запросов эскалации MCP на базе общего каркаса AppActionBannerCardView (AC-9 / SRP / DRY / Zero Magic)
//

import SwiftUI

/// Неблокирующий интерактивный баннер запроса подтверждения пользователя при вызове опасных инструментов MCP или запросе аутентификации (`AC-9`).
struct WorkspaceMCPEscalationBannerView: View {
    private enum Tokens {
        static let commaSeparator = ", "
        static let colonSeparator = ": "
        static let arrowSeparator = " → "
    }

    let request: MCPUserEscalationRequest
    let onApprove: () -> Void
    let onDecline: () -> Void
    var onConfigure: (() -> Void)? = nil

    @Environment(\.theme) private var theme

    private var descriptionText: String {
        switch request.kind {
        case let .authenticationRequired(missingKeys, _):
            return "\(request.serverTitle)\(Tokens.colonSeparator)\(missingKeys.joined(separator: Tokens.commaSeparator))"
        case let .urlElicitation(url, purpose):
            return "\(request.serverTitle) (\(purpose))\(Tokens.colonSeparator)\(url)"
        case let .destructiveToolConfirmation(toolName, argumentsSummary):
            return "\(request.serverTitle)\(Tokens.arrowSeparator)\(toolName)\(Tokens.colonSeparator)\(argumentsSummary)"
        }
    }

    private var isAuthRequired: Bool {
        if case .authenticationRequired = request.kind { return true }
        return false
    }

    var body: some View {
        AppActionBannerCardView(
            leadingSymbol: AppSymbols.connectorEscalationShield,
            accentColor: theme.statusWarning,
            title: request.serverTitle,
            subtitle: descriptionText,
            subtitleLineLimit: theme.dimensions.workspace.mcpEscalationBannerMaxLines,
            accessibilityID: AppAccessibilityIDs.workspaceMCPEscalationBanner
        ) {
            if isAuthRequired, let onConfigure {
                Button(AppStrings.workspaceMCPEscalationConfigureAuth, action: onConfigure)
                    .buttonStyle(.bordered)
                    .font(theme.typography.tileTag)
                    .accessibilityIdentifier(AppAccessibilityIDs.workspaceMCPEscalationConfigureButton)
            }

            Button(AppStrings.workspaceMCPEscalationDeny, action: onDecline)
                .buttonStyle(.bordered)
                .font(theme.typography.tileTag)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceMCPEscalationDenyButton)

            Button(AppStrings.workspaceMCPEscalationApproveOnce, action: onApprove)
                .buttonStyle(.borderedProminent)
                .font(theme.typography.tileTag)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceMCPEscalationApproveButton)
        }
    }
}
