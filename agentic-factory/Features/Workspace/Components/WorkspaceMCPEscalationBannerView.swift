//
//  WorkspaceMCPEscalationBannerView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/Components
//  Единый неблокирующий баннер подтверждения эскалаций MCP, локальных shell-команд и исходящих сетевых доменов прокси на базе AppActionBannerCardView (AC-4, AC-7, AC-8, AC-9 / SRP / DRY / Zero Magic)
//

import SwiftUI

/// Единый неблокирующий интерактивный баннер подтверждения пользователя для вызовов опасных инструментов MCP,
/// локальных терминальных команд `run_command` и исходящих сетевых доменов `SandboxEgressProxyService` (`AC-4`, `AC-7`, `AC-8`, `AC-9`).
struct WorkspaceMCPEscalationBannerView: View {
    private enum Tokens {
        static let commaSeparator = ", "
        static let colonSeparator = ": "
        static let arrowSeparator = " → "
        static let reasonSeparator = " \(AppSymbols.breadcrumbDotSeparator) "
    }

    let request: MCPUserEscalationRequest
    var canAllowForProject: Bool = false
    var onApprove: (() -> Void)? = nil
    var onDecline: (() -> Void)? = nil
    var onResolve: ((AgentEscalationResolution) -> Void)? = nil
    var onConfigure: (() -> Void)? = nil

    @Environment(\.theme) private var theme

    private var leadingSymbolName: String {
        switch request.kind {
        case .shellCommandConfirmation:
            return AppSymbols.processCommandActivity
        case .networkDomainConfirmation:
            return AppSymbols.permissionNetworkDomain
        case .authenticationRequired, .urlElicitation, .destructiveToolConfirmation:
            return AppSymbols.connectorEscalationShield
        }
    }

    private var bannerTitle: String {
        switch request.kind {
        case .shellCommandConfirmation:
            return AppStrings.workspaceEscalationShellTitle
        case .networkDomainConfirmation:
            return AppStrings.workspaceEscalationDomainTitle
        case .authenticationRequired, .urlElicitation, .destructiveToolConfirmation:
            return request.serverTitle
        }
    }

    private var descriptionText: String {
        switch request.kind {
        case let .authenticationRequired(missingKeys, _):
            return "\(request.serverTitle)\(Tokens.colonSeparator)\(missingKeys.joined(separator: Tokens.commaSeparator))"
        case let .urlElicitation(url, purpose):
            return "\(request.serverTitle) (\(purpose))\(Tokens.colonSeparator)\(url)"
        case let .destructiveToolConfirmation(toolName, argumentsSummary):
            return "\(request.serverTitle)\(Tokens.arrowSeparator)\(toolName)\(Tokens.colonSeparator)\(argumentsSummary)"
        case let .shellCommandConfirmation(_, reasons):
            return reasons.isEmpty ? request.serverTitle : reasons.joined(separator: Tokens.reasonSeparator)
        case let .networkDomainConfirmation(domain, port):
            return AppStrings.workspaceEscalationDomainSubtitle(domain: domain, port: port)
        }
    }

    private func emitResolution(_ resolution: AgentEscalationResolution) {
        if let onResolve {
            onResolve(resolution)
            return
        }
        if resolution.isApproved {
            onApprove?()
        } else {
            onDecline?()
        }
    }

    var body: some View {
        AppActionBannerCardView(
            leadingSymbol: leadingSymbolName,
            accentColor: theme.statusWarning,
            title: bannerTitle,
            subtitle: descriptionText,
            subtitleLineLimit: theme.dimensions.workspace.mcpEscalationBannerMaxLines,
            accessibilityID: AppAccessibilityIDs.workspaceMCPEscalationBanner
        ) {
            actionButtons
        } detail: {
            if case let .shellCommandConfirmation(commandLine, _) = request.kind {
                commandPreviewDetailView(commandLine: commandLine)
            }
        }
    }

    // MARK: - Кнопки резолюции по типу запроса

    @ViewBuilder
    private var actionButtons: some View {
        switch request.kind {
        case .authenticationRequired:
            if let onConfigure {
                Button(AppStrings.workspaceMCPEscalationConfigureAuth, action: onConfigure)
                    .buttonStyle(.bordered)
                    .font(theme.typography.tileTag)
                    .accessibilityIdentifier(AppAccessibilityIDs.workspaceMCPEscalationConfigureButton)
            }
            denyButton
            approvePrimaryButton(title: AppStrings.workspaceMCPEscalationApproveOnce)

        case .urlElicitation, .destructiveToolConfirmation:
            denyButton
            approvePrimaryButton(title: AppStrings.workspaceMCPEscalationApproveOnce)

        case .shellCommandConfirmation:
            denyButton
            approvePrimaryButton(title: AppStrings.workspaceEscalationShellRunOnce)

        case .networkDomainConfirmation:
            denyButton
            if canAllowForProject {
                Button(AppStrings.workspaceEscalationAllowOnce) {
                    emitResolution(.approveOnce)
                }
                .buttonStyle(.bordered)
                .font(theme.typography.tileTag)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceMCPEscalationApproveButton)

                Button(AppStrings.workspaceEscalationAllowForProject) {
                    emitResolution(.allowForProject)
                }
                .buttonStyle(.borderedProminent)
                .font(theme.typography.tileTag)
                .accessibilityIdentifier(AppAccessibilityIDs.workspaceEscalationAllowProjectButton)
            } else {
                approvePrimaryButton(title: AppStrings.workspaceEscalationAllowOnce)
            }
        }
    }

    private var denyButton: some View {
        Button(AppStrings.workspaceMCPEscalationDeny) {
            emitResolution(.deny)
        }
        .buttonStyle(.bordered)
        .font(theme.typography.tileTag)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceMCPEscalationDenyButton)
    }

    private func approvePrimaryButton(title: String) -> some View {
        Button(title) {
            emitResolution(.approveOnce)
        }
        .buttonStyle(.borderedProminent)
        .font(theme.typography.tileTag)
        .accessibilityIdentifier(AppAccessibilityIDs.workspaceMCPEscalationApproveButton)
    }

    // MARK: - Моноширинный предпросмотр терминальной команды

    private func commandPreviewDetailView(commandLine: String) -> some View {
        let tileMetrics = theme.dimensions.tile
        return Text(commandLine)
            .font(theme.typography.tileCodeBadge)
            .foregroundStyle(theme.textPrimary)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, tileMetrics.rowHorizontalPadding)
            .padding(.vertical, tileMetrics.tagVerticalSpacing)
            .background(theme.surfaceContent)
            .clipShape(RoundedRectangle(cornerRadius: tileMetrics.codeBadgeCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: tileMetrics.codeBadgeCornerRadius, style: .continuous)
                    .strokeBorder(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
            )
            .accessibilityIdentifier(AppAccessibilityIDs.workspaceEscalationCommandPreview)
    }
}
