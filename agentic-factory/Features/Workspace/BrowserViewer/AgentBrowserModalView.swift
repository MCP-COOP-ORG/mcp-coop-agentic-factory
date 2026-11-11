//
//  AgentBrowserModalView.swift
//  MCP Coop: Agentic Factory
//  Features/Workspace/BrowserViewer
//  Центрированное живое модальное окно изолированного браузера [SA-4] (AgentBrowserModalView): read-only адресная строка, бейдж Split-Horizon, перехват кликов до включения Interactive Takeover, сохранение скриншота в SessionArtifactStore и футер <browser_host_facts> (con-runtime-hardened-browser AC-7, AC-8 / SRP / Zero Magic)
//

import SwiftUI
#if os(macOS)
import AppKit
import WebKit
#endif

/// Центрированное модальное окно живого просмотра и ручного перехвата (`Interactive Takeover`) сессии браузера `[SA-4]` (`AC-7`, `AC-8`).
public struct AgentBrowserModalView: View {
    @Binding var isPresented: Bool
    @Bindable var viewModel: AgentBrowserViewModel
    let parentSize: CGSize

    @Environment(\.theme) private var theme

    public init(
        isPresented: Binding<Bool> = .constant(true),
        viewModel: AgentBrowserViewModel,
        parentSize: CGSize
    ) {
        self._isPresented = isPresented
        self.viewModel = viewModel
        self.parentSize = parentSize
    }

    private var targetWidth: CGFloat {
        let metrics = theme.dimensions.browserViewer
        return max(metrics.modalMinWidth, parentSize.width * metrics.modalParentScale)
    }

    private var targetHeight: CGFloat {
        let metrics = theme.dimensions.browserViewer
        return max(metrics.modalMinHeight, parentSize.height * metrics.modalParentScale)
    }

    public var body: some View {
        let metrics = theme.dimensions.browserViewer
        let modalShape = RoundedRectangle(cornerRadius: metrics.modalCornerRadius, style: .continuous)

        VStack(spacing: .zero) {
            modalHeader(metrics: metrics)
            AppDivider(.horizontal)
            modalToolbar(metrics: metrics)
            AppDivider(.horizontal)
            if let handoff = viewModel.pendingHandoff {
                handoffNoticeStrip(handoff: handoff, metrics: metrics)
                AppDivider(.horizontal)
            }
            modalViewport(metrics: metrics)
            AppDivider(.horizontal)
            modalHostFactsFooter(metrics: metrics)
        }
        .frame(width: targetWidth, height: targetHeight)
        .background(theme.surfaceContent)
        .clipShape(modalShape)
        .overlay(
            modalShape.stroke(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.browserViewerModal)
    }

    // MARK: - Шапка модального окна с бейджем Split-Horizon и закрытием по Esc

    private func modalHeader(metrics: ThemeDimensions.BrowserViewer) -> some View {
        HStack(alignment: .center, spacing: theme.dimensions.iconGroupSpacing) {
            Image(systemName: AppSymbols.processBrowser)
                .font(theme.typography.sectionHeader)
                .foregroundStyle(theme.accentTeal)

            Text(AppStrings.browserViewerModalTitle)
                .font(theme.typography.windowTitle)
                .foregroundStyle(theme.textPrimary)

            horizonBadgePill(metrics: metrics)
            viewportControlModePill(metrics: metrics)

            Spacer(minLength: theme.dimensions.iconGroupSpacing)

            AppIconButton(
                systemImage: AppSymbols.close,
                tooltip: AppStrings.browserViewerCloseTooltip,
                controlSize: .regular,
                imageScale: .medium,
                action: {
                    isPresented = false
                    viewModel.onDismiss?()
                }
            )
            .accessibilityIdentifier(AppAccessibilityIDs.browserViewerCloseButton)
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, metrics.headerHorizontalPadding)
        .padding(.vertical, metrics.headerVerticalPadding)
        .background(theme.surfaceSidebar)
    }

    private func horizonBadgePill(metrics: ThemeDimensions.BrowserViewer) -> some View {
        let isExternal = viewModel.isExternalWebHorizon
        let accent = isExternal ? theme.accentTeal : theme.accentViolet
        let icon = isExternal ? AppSymbols.browserShieldExternal : AppSymbols.browserLocalPreview
        let shape = RoundedRectangle(cornerRadius: metrics.badgeCornerRadius, style: .continuous)

        return HStack(spacing: theme.dimensions.tile.chipContentSpacing) {
            Image(systemName: icon)
                .font(theme.typography.chevron)
            Text(AppStrings.browserViewerHorizonBadgeText(for: viewModel.horizonMode))
                .font(theme.typography.tileTag)
        }
        .foregroundStyle(accent)
        .padding(.horizontal, metrics.badgeHorizontalPadding)
        .padding(.vertical, metrics.badgeVerticalPadding)
        .background(accent.opacity(AppAnimations.tileCodeBadgeFillOpacity))
        .clipShape(shape)
        .overlay(shape.stroke(accent.opacity(AppAnimations.tileChipBorderOpacity), lineWidth: theme.dimensions.dividerThickness))
        .accessibilityIdentifier(AppAccessibilityIDs.browserViewerHorizonBadge)
    }

    private func viewportControlModePill(metrics: ThemeDimensions.BrowserViewer) -> some View {
        let isInteractive = viewModel.isInteractiveTakeoverEnabled
        let accent = isInteractive ? theme.statusWarning : theme.textSecondary
        let icon = isInteractive ? AppSymbols.browserInteractivePointer : AppSymbols.browserLockReadOnly
        let label = isInteractive
            ? AppStrings.browserViewerInteractiveActiveLabel
            : AppStrings.browserViewerReadOnlyShieldLabel
        let shape = RoundedRectangle(cornerRadius: metrics.badgeCornerRadius, style: .continuous)

        return HStack(spacing: theme.dimensions.tile.chipContentSpacing) {
            Image(systemName: icon)
                .font(theme.typography.chevron)
            Text(label)
                .font(theme.typography.tileTag)
        }
        .foregroundStyle(accent)
        .padding(.horizontal, metrics.badgeHorizontalPadding)
        .padding(.vertical, metrics.badgeVerticalPadding)
        .background(accent.opacity(AppAnimations.tileChipFillOpacity))
        .clipShape(shape)
        .accessibilityIdentifier(AppAccessibilityIDs.browserViewerViewportModeBadge)
    }

    // MARK: - Тулбар: Read-Only адресная строка, скриншот в артефакты, Interactive Takeover и Resume Agent

    private func modalToolbar(metrics: ThemeDimensions.BrowserViewer) -> some View {
        let addressShape = RoundedRectangle(cornerRadius: metrics.addressBarCornerRadius, style: .continuous)
        let takeoverBinding = Binding<Bool>(
            get: { viewModel.isInteractiveTakeoverEnabled },
            set: { viewModel.setInteractiveTakeover($0) }
        )

        return HStack(alignment: .center, spacing: metrics.toolbarItemSpacing) {
            HStack(spacing: theme.dimensions.tile.chipContentSpacing) {
                Image(systemName: AppSymbols.scratchSandbox)
                    .font(theme.typography.chevron)
                    .foregroundStyle(theme.textMuted)

                Text(viewModel.displayAddressText)
                    .font(theme.typography.logActorBadge)
                    .foregroundStyle(viewModel.hostFacts.currentURL == nil ? theme.textMuted : theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, metrics.addressBarHorizontalPadding)
            .padding(.vertical, metrics.addressBarVerticalPadding)
            .background(theme.surfaceContent)
            .clipShape(addressShape)
            .overlay(addressShape.stroke(theme.borderSubtle, lineWidth: theme.dimensions.dividerThickness))
            .accessibilityIdentifier(AppAccessibilityIDs.browserViewerAddressBar)

            Button {
                Task { await viewModel.captureScreenshotToArtifacts() }
            } label: {
                Label(
                    viewModel.didJustSaveScreenshot
                        ? AppStrings.browserViewerScreenshotSavedLabel
                        : AppStrings.browserViewerTakeScreenshotButton,
                    systemImage: viewModel.didJustSaveScreenshot
                        ? AppSymbols.connectorHealthy
                        : AppSymbols.processBrowserScreenshot
                )
            }
            .buttonStyle(.bordered)
            .font(theme.typography.tileTag)
            .disabled(viewModel.activeWebViewSession == nil || viewModel.isCapturingScreenshot)
            .accessibilityIdentifier(AppAccessibilityIDs.browserViewerTakeScreenshotButton)

            Toggle(isOn: takeoverBinding) {
                Text(AppStrings.browserViewerInteractiveTakeoverToggle)
                    .font(theme.typography.tileTag)
                    .foregroundStyle(theme.textPrimary)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(viewModel.activeWebViewSession == nil)
            .help(AppStrings.browserViewerInteractiveTakeoverHint)
            .accessibilityIdentifier(AppAccessibilityIDs.browserViewerInteractiveTakeoverToggle)

            if viewModel.pendingHandoff != nil {
                Button {
                    Task { await viewModel.resumeAgentAfterHandoff() }
                } label: {
                    Label(AppStrings.workspaceBrowserHandoffResumeAgentButton, systemImage: AppSymbols.browserResumeAgent)
                }
                .buttonStyle(.borderedProminent)
                .font(theme.typography.tileTag)
                .accessibilityIdentifier(AppAccessibilityIDs.browserViewerResumeAgentButton)
            }
        }
        .padding(.horizontal, metrics.toolbarHorizontalPadding)
        .padding(.vertical, metrics.toolbarVerticalPadding)
        .background(theme.surfaceSidebar)
    }

    private func handoffNoticeStrip(handoff: BrowserHumanHandoffState, metrics: ThemeDimensions.BrowserViewer) -> some View {
        HStack(spacing: theme.dimensions.iconGroupSpacing) {
            Image(systemName: AppSymbols.browserTakeoverHand)
                .font(theme.typography.chevron)
                .foregroundStyle(theme.statusWarning)

            Text(
                AppStrings.workspaceBrowserHandoffSubtitle(
                    reason: handoff.reason,
                    originOrURL: handoff.origin.isEmpty ? handoff.url : handoff.origin
                )
            )
            .font(theme.typography.tileTag)
            .foregroundStyle(theme.textPrimary)
            .lineLimit(1)

            Spacer(minLength: theme.dimensions.iconGroupSpacing)

            Text(AppStrings.browserViewerInteractiveTakeoverHint)
                .font(theme.typography.sidebarRelativeTime)
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, metrics.toolbarHorizontalPadding)
        .padding(.vertical, metrics.handoffStripVerticalPadding)
        .background(theme.statusWarning.opacity(AppAnimations.tileChipFillOpacity))
    }

    // MARK: - Живой контейнер WKWebView (Read-Only по умолчанию, интерактивный при Takeover)

    @ViewBuilder
    private func modalViewport(metrics: ThemeDimensions.BrowserViewer) -> some View {
        ZStack {
            if let session = viewModel.activeWebViewSession {
#if os(macOS)
                HardenedWebViewViewportRepresentable(
                    webView: session.webView,
                    isInteractiveTakeoverEnabled: viewModel.isInteractiveTakeoverEnabled
                )
#endif
            } else {
                VStack(spacing: metrics.emptyStateSpacing) {
                    Image(systemName: AppSymbols.processBrowser)
                        .font(theme.typography.windowTitle)
                        .foregroundStyle(theme.textMuted)
                    Text(AppStrings.browserViewerEmptySessionTitle)
                        .font(theme.typography.sectionHeader)
                        .foregroundStyle(theme.textPrimary)
                    Text(AppStrings.browserViewerEmptySessionSubtitle)
                        .font(theme.typography.tileTag)
                        .foregroundStyle(theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: metrics.emptyStateMaxTextWidth)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.browserViewerWebViewContainer)
    }

    // MARK: - Нижний футер верифицированных фактов <browser_host_facts> (AC-6, AC-8)

    private func modalHostFactsFooter(metrics: ThemeDimensions.BrowserViewer) -> some View {
        let facts = viewModel.hostFacts
        return HStack(alignment: .center, spacing: metrics.footerItemSpacing) {
            Text(AppStrings.browserViewerVisitedOriginsCount(facts.visitedOrigins.count))
                .font(theme.typography.tileTag)
                .foregroundStyle(theme.textSecondary)

            Text(AppStrings.browserViewerBlockedOriginsCount(facts.blockedOrigins.count))
                .font(theme.typography.tileTag)
                .foregroundStyle(facts.blockedOrigins.isEmpty ? theme.textSecondary : theme.statusWarning)

            Text(AppStrings.browserViewerQuarantinedDownloadsCount(facts.quarantinedDownloadPaths.count))
                .font(theme.typography.tileTag)
                .foregroundStyle(theme.textSecondary)

            if !facts.detectedInjectionSignals.isEmpty {
                Text(AppStrings.browserViewerInjectionSignalsCount(facts.detectedInjectionSignals.count))
                    .font(theme.typography.tileTag)
                    .foregroundStyle(theme.statusWarning)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, metrics.footerHorizontalPadding)
        .padding(.vertical, metrics.footerVerticalPadding)
        .background(theme.surfaceSidebar)
        .accessibilityIdentifier(AppAccessibilityIDs.browserViewerHostFactsBar)
    }
}

#if os(macOS)
/// Адаптер `NSViewRepresentable` для отображения живого `WKWebView` с блокировкой случайных кликов вне режима `Interactive Takeover`.
private struct HardenedWebViewViewportRepresentable: NSViewRepresentable {
    let webView: WKWebView
    let isInteractiveTakeoverEnabled: Bool

    func makeNSView(context: Context) -> HardenedWebViewContainerNSView {
        let container = HardenedWebViewContainerNSView()
        container.attach(webView: webView, interactive: isInteractiveTakeoverEnabled)
        return container
    }

    func updateNSView(_ nsView: HardenedWebViewContainerNSView, context: Context) {
        nsView.attach(webView: webView, interactive: isInteractiveTakeoverEnabled)
    }

    static func dismantleNSView(_ nsView: HardenedWebViewContainerNSView, coordinator: ()) {
        nsView.detachHostedWebView()
    }
}

/// Контейнер AppKit, пропускающий события указателя в `WKWebView` строго при `isInteractiveTakeoverEnabled == true` (`AC-7`, `AC-8`).
@MainActor
private final class HardenedWebViewContainerNSView: NSView {
    private weak var hostedWebView: WKWebView?
    private var isInteractive: Bool = false

    func attach(webView: WKWebView, interactive: Bool) {
        let didToggleInteractiveOn = (!isInteractive && interactive)
        isInteractive = interactive

        if hostedWebView !== webView || webView.superview !== self {
            hostedWebView?.removeFromSuperview()
            webView.removeFromSuperview()
            webView.translatesAutoresizingMaskIntoConstraints = false
            addSubview(webView)
            NSLayoutConstraint.activate([
                webView.leadingAnchor.constraint(equalTo: leadingAnchor),
                webView.trailingAnchor.constraint(equalTo: trailingAnchor),
                webView.topAnchor.constraint(equalTo: topAnchor),
                webView.bottomAnchor.constraint(equalTo: bottomAnchor)
            ])
            hostedWebView = webView
        }

        if didToggleInteractiveOn {
            window?.makeFirstResponder(webView)
        }
    }

    func detachHostedWebView() {
        if let webView = hostedWebView, webView.superview === self {
            webView.removeFromSuperview()
        }
        hostedWebView = nil
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard isInteractive else { return nil }
        return super.hitTest(point)
    }
}
#endif
