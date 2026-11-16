// ABOUTME: AppComposition/WorkbenchModalHostModifier.swift
// ROLE: Единый реактивный хост модальных окон, FIFO-эскалаций безопасности и верхних баннеров поверх ModalRouter.
// BOUNDARIES: Связывает PresentationState.ModalRouter с паттернами DesignSystem (DSBanner, DSModalFrame, DSButton).
// CONTEXT: Подключается к корневому WorkbenchShell в AppComposition без прокидывания замыканий по дереву.

package import DesignSystem
import Domain
package import PresentationState
package import SwiftUI

private enum ModalHostTokens {
    static let bannerMaxWidth: CGFloat = 620
    static let bannerTopPadding: CGFloat = 52
    static let escalationModalWidth: CGFloat = 540
    static let sheetModalWidth: CGFloat = 520
    static let detailMaxLines: Int = 4
}

private struct WorkbenchModalHostModifier: ViewModifier {
    @Environment(\.theme) private var theme

    let router: ModalRouter
    let manager: LanguageManager

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let banner = router.activeBanner {
                    DSBanner(
                        tone: tone(for: banner.severity),
                        code: banner.code,
                        title: banner.title,
                        message: banner.message,
                        accessibilityID: AppAccessibilityIDs.Modal.bannerContainer,
                        dismissAccessibilityID: AppAccessibilityIDs.Modal.bannerDismissButton,
                        dismissTooltip: AppStrings.Modal.bannerDismissTooltip(manager: manager),
                        onDismiss: {
                            withAnimation(DSAnimation.panelSpring) {
                                router.dismissBanner()
                            }
                        }
                    )
                    .frame(maxWidth: ModalHostTokens.bannerMaxWidth)
                    .padding(.top, ModalHostTokens.bannerTopPadding)
                    .padding(.horizontal, DSSpacing.xl)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .overlay {
                if let escalation = router.pendingEscalation {
                    modalBackdrop {
                        escalationModal(escalation)
                    }
                } else if let sheet = router.activeSheet {
                    modalBackdrop(onTapOutside: { router.dismissSheet() }) {
                        sheetModal(sheet)
                    }
                }
            }
            .animation(DSAnimation.panelSpring, value: router.activeBanner?.id)
            .animation(DSAnimation.panelSpring, value: router.pendingEscalation?.id)
            .animation(DSAnimation.panelSpring, value: router.activeSheet?.id)
    }

    private func modalBackdrop<ModalContent: View>(
        onTapOutside: (() -> Void)? = nil,
        @ViewBuilder content: () -> ModalContent
    ) -> some View {
        ZStack {
            Color.black.opacity(DSOpacity.modalBackdrop)
                .ignoresSafeArea()
                .onTapGesture {
                    onTapOutside?()
                }
            content()
                .padding(DSSpacing.xl)
        }
    }

    private func escalationModal(_ request: WorkbenchEscalationRequest) -> some View {
        DSModalFrame(
            title: AppStrings.Modal.escalationTitle(manager: manager),
            systemImage: AppSymbols.securityShield,
            tone: .warning,
            width: ModalHostTokens.escalationModalWidth,
            accessibilityID: AppAccessibilityIDs.Modal.escalationContainer
        ) {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                if router.escalationQueueCount > 1 {
                    DSBadge(
                        text: AppStrings.Modal.escalationQueue(router.escalationQueueCount - 1, manager: manager),
                        tone: .warning,
                        isMonospaced: true
                    )
                }

                escalationDetails(request.kind)
            }
        } footer: {
            DSButton(
                title: AppStrings.Modal.escalationDeny(manager: manager),
                variant: .destructive,
                accessibilityID: AppAccessibilityIDs.Modal.escalationDenyButton
            ) {
                router.resolveActiveEscalation(.deny)
            }

            DSButton(
                title: AppStrings.Modal.escalationAllowSession(manager: manager),
                variant: .secondary,
                accessibilityID: AppAccessibilityIDs.Modal.escalationAllowSessionButton
            ) {
                router.resolveActiveEscalation(.allowForProject)
            }

            DSButton(
                title: AppStrings.Modal.escalationAllowOnce(manager: manager),
                variant: .primary,
                accessibilityID: AppAccessibilityIDs.Modal.escalationAllowOnceButton
            ) {
                router.resolveActiveEscalation(.approveOnce)
            }
        }
    }

    @ViewBuilder
    private func escalationDetails(_ kind: WorkbenchEscalationKind) -> some View {
        switch kind {
        case let .commandPermission(_, commandLine, verdict):
            DSSurfaceCard {
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    Text(commandLine)
                        .font(DSTypography.monoBody)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(ModalHostTokens.detailMaxLines)
                    Text(verdict.reason)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

        case let .untrustedHook(_, hook, actualSHA256):
            DSSurfaceCard {
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    Text(hook.title)
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)
                    Text(actualSHA256)
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(ModalHostTokens.detailMaxLines)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

        case let .mcp(mcpRequest):
            DSSurfaceCard {
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    Text(mcpRequest.serverTitle)
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)
                    Text(mcpSummary(mcpRequest.kind))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func sheetModal(_ destination: WorkbenchModalDestination) -> some View {
        DSModalFrame(
            title: sheetTitle(for: destination),
            systemImage: sheetSymbol(for: destination),
            tone: .accent,
            width: ModalHostTokens.sheetModalWidth,
            closeTooltip: AppStrings.Modal.closeTooltip(manager: manager),
            accessibilityID: AppAccessibilityIDs.Modal.sheetContainer,
            closeAccessibilityID: AppAccessibilityIDs.Modal.sheetCloseButton,
            onClose: { router.dismissSheet() }
        ) {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSBadge(text: destination.id, tone: .info, isMonospaced: true)
                Text(AppStrings.Modal.placeholderBody(manager: manager))
                    .font(DSTypography.body)
                    .foregroundStyle(theme.textSecondary)
            }
        } footer: {
            DSButton(
                title: AppStrings.Modal.closeButton(manager: manager),
                variant: .primary
            ) {
                router.dismissSheet()
            }
        }
    }

    private func tone(for severity: WorkbenchAlertSeverity) -> DSTone {
        switch severity {
        case .info: .info
        case .warning: .warning
        case .error: .danger
        }
    }

    private func mcpSummary(_ kind: MCPUserEscalationKind) -> String {
        switch kind {
        case let .authenticationRequired(missingSecretKeys, _):
            missingSecretKeys.joined(separator: ", ")
        case let .urlElicitation(url, purpose):
            "\(purpose) (\(url))"
        case let .destructiveToolConfirmation(toolName, argumentsSummary):
            "\(toolName): \(argumentsSummary)"
        case let .shellCommandConfirmation(commandLine, _):
            commandLine
        case let .networkDomainConfirmation(domain, port):
            "\(domain):\(port)"
        }
    }

    private func sheetTitle(for destination: WorkbenchModalDestination) -> String {
        switch destination {
        case .settings:
            AppStrings.Modal.placeholderSettingsTitle(manager: manager)
        case .diffViewer:
            AppStrings.Modal.placeholderDiffTitle(manager: manager)
        case .mcpConnectorEditor:
            AppStrings.Modal.placeholderMCPEditorTitle(manager: manager)
        case .modelEditor:
            AppStrings.Modal.placeholderModelEditorTitle(manager: manager)
        case .browserTakeover:
            AppStrings.Modal.placeholderBrowserTitle(manager: manager)
        case .shadowDryRunReview:
            AppStrings.Modal.placeholderShadowTitle(manager: manager)
        }
    }

    private func sheetSymbol(for destination: WorkbenchModalDestination) -> String {
        switch destination {
        case .settings: AppSymbols.settings
        case .diffViewer: AppSymbols.gitBranch
        case .mcpConnectorEditor: AppSymbols.serverRack
        case .modelEditor: AppSymbols.cpu
        case .browserTakeover: AppSymbols.link
        case .shadowDryRunReview: AppSymbols.securityShield
        }
    }
}

package extension View {
    /// Подключает единый хост баннеров, эскалаций безопасности и модальных листов поверх `ModalRouter`.
    func workbenchModalHost(router: ModalRouter, manager: LanguageManager) -> some View {
        modifier(WorkbenchModalHostModifier(router: router, manager: manager))
    }
}
