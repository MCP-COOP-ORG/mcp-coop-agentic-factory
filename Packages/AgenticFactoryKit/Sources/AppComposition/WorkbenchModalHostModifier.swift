// ABOUTME: AppComposition/WorkbenchModalHostModifier.swift
// ROLE: Единый реактивный хост модальных окон, FIFO-эскалаций безопасности и верхних баннеров поверх ModalRouter.
// BOUNDARIES: Связывает PresentationState.ModalRouter с паттернами DesignSystem (DSBanner, DSModalFrame, DSButton).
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
    static let previewGridColumns: Int = 2
    static let previewEscalationCommand = "git push --force origin main"
    static let previewEscalationReason = "Preview escalation dialog for manual UI inspection."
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
            title: AppStrings.Modal.escalationTitle(manager: manager),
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
                HStack(spacing: DSSpacing.md) {
                    Spacer(minLength: 0)
                    Button {
                        router.resolveActiveEscalation(.deny)
                    } label: {
                        DSButtonLabel(AppStrings.Modal.escalationDeny(manager: manager))
                    }
                    .buttonStyle(.ds(.pill(tone: .danger, size: .m)))
                    .accessibilityIdentifier(AppAccessibilityIDs.Modal.escalationDenyButton)

                    Button {
                        router.resolveActiveEscalation(.allowForProject)
                    } label: {
                        DSButtonLabel(AppStrings.Modal.escalationAllowSession(manager: manager))
                    }
                    .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
                    .accessibilityIdentifier(AppAccessibilityIDs.Modal.escalationAllowSessionButton)

                    Button {
                        router.resolveActiveEscalation(.approveOnce)
                    } label: {
                        DSButtonLabel(AppStrings.Modal.escalationAllowOnce(manager: manager))
                    }
                    .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
                    .accessibilityIdentifier(AppAccessibilityIDs.Modal.escalationAllowOnceButton)
                }
            }
        }
        .optionalAccessibilityIdentifier(AppAccessibilityIDs.Modal.escalationContainer)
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

    @ViewBuilder
    private func sheetModal(_ destination: WorkbenchModalDestination) -> some View {
        switch destination {
        case let .settings(section):
            SettingsModalWidget(initialSection: section)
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
        case .experimentalModalV2:
            DSModalFrame(
                title: AppStrings.Projects.searchPlaceholder(manager: manager),
                systemImage: AppSymbols.search,
                configuration: DSModalConfiguration(size: .adaptive, placement: .top),
                onClose: { router.dismissSheet() }
            ) {
                experimentalModalLauncher
            }
        }
    }

    private var experimentalModalLauncher: some View {
        let previewSessionID = projectsStore?.selectedSessionID ?? UUID()
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: DSSpacing.sm),
            count: ModalHostTokens.previewGridColumns
        )

        return LazyVGrid(columns: columns, spacing: DSSpacing.sm) {
            modalLauncherButton("1. Settings", symbol: AppSymbols.settings) {
                router.present(.settings())
            }
            modalLauncherButton("2. Diff Viewer", symbol: AppSymbols.gitBranch) {
                router.present(.diffViewer(sessionID: previewSessionID, initialFilePath: nil))
            }
            modalLauncherButton("3. Shadow Dry-Run", symbol: AppSymbols.shieldHalf) {
                router.present(.shadowDryRunReview(sessionID: previewSessionID))
            }
            modalLauncherButton("4. Browser Takeover", symbol: AppSymbols.globe) {
                router.present(.browserTakeover(sessionID: previewSessionID))
            }
            modalLauncherButton("5. Security Escalation", symbol: AppSymbols.securityShield, tone: .danger) {
                router.dismissSheet()
                router.enqueueEscalation(
                    .commandPermission(
                        sessionID: previewSessionID,
                        commandLine: ModalHostTokens.previewEscalationCommand,
                        verdict: .ask(reason: ModalHostTokens.previewEscalationReason)
                    )
                )
            }
        }
    }

    private func modalLauncherButton(
        _ title: String,
        symbol: String,
        tone: DSTone = .neutral,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            DSButtonLabel(title, leadingSymbol: symbol)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.ds(.pill(tone: tone, size: .m)))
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
