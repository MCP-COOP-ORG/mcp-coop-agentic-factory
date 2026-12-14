// ABOUTME: AppComposition/WorkbenchModalHostModifier.swift
// ROLE: Единый реактивный хост модальных окон, FIFO-эскалаций безопасности и верхних баннеров поверх ModalRouter.
// BOUNDARIES: Связывает PresentationState.ModalRouter с паттернами DesignSystem (DSBanner, DSModalFrame, DSButtonLabel).
// CONTEXT: Подключается к корневому WorkbenchShell в AppComposition без прокидывания замыканий по дереву.

package import DesignSystem
package import EngineSandbox
package import PresentationState
package import SwiftUI
import Domain
import FeatureDiagnostics
import FeatureSettings
import FeatureSourceControl

private enum ModalHostTokens {
    static let bannerMaxWidth: CGFloat = 620
    static let bannerTopPadding: CGFloat = 52
    static let detailMaxLines: Int = 4
    static let projectPathMaxLines: Int = 2
}

private struct WorkbenchModalHostModifier: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(ProjectsStore.self) private var projectsStore: ProjectsStore?
    @Environment(BrowserSessionStore.self) private var browserSessionStore: BrowserSessionStore?

    let router: ModalRouter
    let manager: LanguageManager
    let browserSessionRegistry: BrowserSessionRegistry?
    let onOpenInExternalIDE: ((URL) -> Void)?

    func body(content: Content) -> some View {
        let isModalPresented = router.pendingEscalation != nil || router.activeSheet != nil
        content
            .disabled(isModalPresented)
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

    private func modalBackdrop(
        onTapOutside: (() -> Void)? = nil,
        @ViewBuilder content: () -> some View
    ) -> some View {
        ZStack {
            theme.modalBackdrop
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
            title: escalationTitle(for: request.kind),
            systemImage: AppSymbols.securityShield,
            configuration: DSModalConfiguration(closeButtonTone: .danger),
            onClose: {
                router.resolveActiveEscalation(.deny)
            }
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
                escalationActions(for: request.kind)
            }
        }
        .accessibilityElement(children: .contain)
        .optionalAccessibilityIdentifier(AppAccessibilityIDs.Modal.escalationContainer)
    }

    private func escalationTitle(for kind: WorkbenchEscalationKind) -> String {
        switch kind {
        case .projectTrust:
            AppStrings.Modal.projectTrustTitle(manager: manager)
        case .commandPermission, .untrustedHook, .mcp:
            AppStrings.Modal.escalationTitle(manager: manager)
        }
    }

    private func escalationActions(for kind: WorkbenchEscalationKind) -> some View {
        HStack(spacing: DSSpacing.md) {
            Spacer(minLength: 0)
            switch kind {
            case .projectTrust:
                escalationActionButton(
                    AppStrings.Modal.projectTrustStayRestricted(manager: manager),
                    tone: .neutral,
                    resolution: .deny,
                    accessibilityID: AppAccessibilityIDs.Modal.escalationDenyButton
                )
                escalationActionButton(
                    AppStrings.Modal.projectTrustApprove(manager: manager),
                    tone: .accent,
                    resolution: .allowForProject,
                    accessibilityID: AppAccessibilityIDs.Modal.escalationAllowProjectButton
                )

            case .commandPermission, .untrustedHook, .mcp:
                escalationActionButton(
                    AppStrings.Modal.escalationDeny(manager: manager),
                    tone: .danger,
                    resolution: .deny,
                    accessibilityID: AppAccessibilityIDs.Modal.escalationDenyButton
                )
                escalationActionButton(
                    AppStrings.Modal.escalationAllowSession(manager: manager),
                    tone: .neutral,
                    resolution: .allowForSession,
                    accessibilityID: AppAccessibilityIDs.Modal.escalationAllowSessionButton
                )
                if projectsStore?.selectedSession?.projectID != nil {
                    escalationActionButton(
                        AppStrings.Modal.escalationAllowProject(manager: manager),
                        tone: .neutral,
                        resolution: .allowForProject,
                        accessibilityID: AppAccessibilityIDs.Modal.escalationAllowProjectButton
                    )
                }
                escalationActionButton(
                    AppStrings.Modal.escalationAllowOnce(manager: manager),
                    tone: .accent,
                    resolution: .approveOnce,
                    accessibilityID: AppAccessibilityIDs.Modal.escalationAllowOnceButton
                )
            }
        }
    }

    private func escalationActionButton(
        _ title: String,
        tone: DSTone,
        resolution: AgentEscalationResolution,
        accessibilityID: String
    ) -> some View {
        Button {
            router.resolveActiveEscalation(resolution)
        } label: {
            DSButtonLabel(title)
        }
        .buttonStyle(.ds(.pill(tone: tone, size: .m)))
        .accessibilityIdentifier(accessibilityID)
    }

    private func escalationDetails(_ kind: WorkbenchEscalationKind) -> some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                switch kind {
                case let .commandPermission(_, commandLine, verdict):
                    Text(commandLine)
                        .font(DSTypography.monoBody)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(ModalHostTokens.detailMaxLines)
                    Text(verdict.reason)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)

                case let .untrustedHook(_, hook, actualSHA256):
                    Text(hook.title)
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)
                    Text(actualSHA256)
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(ModalHostTokens.detailMaxLines)

                case let .mcp(mcpRequest):
                    Text(mcpRequest.serverTitle)
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)
                    Text(mcpSummary(mcpRequest.kind))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)

                case let .projectTrust(projectName, rootDirectoryPath):
                    Text(projectName)
                        .font(DSTypography.cardTitle)
                        .foregroundStyle(theme.textPrimary)
                    Text(rootDirectoryPath)
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(ModalHostTokens.projectPathMaxLines)
                        .truncationMode(.middle)
                    Text(AppStrings.Modal.projectTrustSubtitle(manager: manager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func sheetModal(_ destination: WorkbenchModalDestination) -> some View {
        switch destination {
        case let .settings(section):
            SettingsModalWidget(initialSection: section)
        case .feedback:
            FeedbackModalSheetView()
        case let .diffViewer(sessionID, initialFilePath):
            MultiFileDiffViewerModalWidget(
                sessionID: sessionID,
                initialFilePath: initialFilePath,
                onOpenInExternalIDE: onOpenInExternalIDE
            )
        case .shadowDryRunReview:
            ShadowDryRunReviewModalWidget()
        case let .browserTakeover(sessionID):
            BrowserTakeoverModalWidget(sessionID: sessionID) {
                if let browserSessionRegistry {
                    BrowserWebViewHostRepresentable(
                        sessionID: sessionID,
                        registry: browserSessionRegistry,
                        isInteractive: browserSessionStore?.isBrowserTakeoverActive ?? false,
                        cornerRadius: DSRadius.sm
                    )
                }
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
}

package extension View {
    /// Подключает единый хост баннеров, эскалаций безопасности и модальных листов поверх `ModalRouter`.
    func workbenchModalHost(
        router: ModalRouter,
        manager: LanguageManager,
        browserSessionRegistry: BrowserSessionRegistry? = nil,
        onOpenInExternalIDE: ((URL) -> Void)? = nil
    ) -> some View {
        modifier(
            WorkbenchModalHostModifier(
                router: router,
                manager: manager,
                browserSessionRegistry: browserSessionRegistry,
                onOpenInExternalIDE: onOpenInExternalIDE
            )
        )
    }
}
