// ABOUTME: FeatureDiagnostics/Browser/BrowserTakeoverModalWidget.swift
// ROLE: XL-модальное окно живого браузера [SA-4] с адаптивным холстом вьюпорта, баннером Human Handoff, Read-Only щитом и слотом для WebView-хоста.
// BOUNDARIES: Чистый SwiftUI-виджет; не импортирует WebKit, AppKit или EngineSandbox.
// CONTEXT: Презентуется через ModalRouter для инспекции и интерактивного перехвата сессий браузера субагентов.

package import Foundation
package import SwiftUI
import DesignSystem
import Domain
import PresentationState

/// XL-модальное окно живого браузера песочницы для `.browserTakeover` с инъекцией хоста `WKWebView` из
/// `AppComposition`.
package struct BrowserTakeoverModalWidget<ViewportContent: View>: View {
    private let sessionID: UUID
    private let viewportContent: () -> ViewportContent

    @Environment(BrowserSessionStore.self) private var browserSession
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    package init(
        sessionID: UUID,
        @ViewBuilder viewportContent: @escaping () -> ViewportContent
    ) {
        self.sessionID = sessionID
        self.viewportContent = viewportContent
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        DSModalFrame(
            title: AppStrings.Diagnostics.browserModalTitle(manager: languageManager),
            systemImage: AppSymbols.globe,
            configuration: DSModalConfiguration(size: .extraLarge, scrollsContent: false),
            onClose: {
                modalRouter.dismissSheet()
            }
        ) {
            VStack(spacing: 0) {
                BrowserHeaderBarView()
                statusBanners
                viewportCanvas
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                BrowserFooterBarView()
            }
            .task(id: sessionID) {
                if browserSession.activeSessionID != sessionID {
                    browserSession.activateSession(sessionID)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .optionalAccessibilityIdentifier(AppAccessibilityIDs.Diagnostics.browserModal)
    }

    @ViewBuilder
    private var statusBanners: some View {
        if let errorMessage = browserSession.lastErrorMessage {
            DSBanner(
                tone: .danger,
                leadingSymbol: AppSymbols.statusError,
                title: AppStrings.Diagnostics.logsErrorTitle(manager: languageManager),
                message: errorMessage,
                onDismiss: { browserSession.dismissError() }
            )
            .padding(.horizontal, DSSpacing.md)
            .padding(.top, DSSpacing.sm)
        }

        if let handoff = browserSession.browserHostFacts?.pendingHandoff {
            DSBanner(
                tone: .warning,
                leadingSymbol: AppSymbols.securityShield,
                title: AppStrings.Diagnostics.browserHandoffBannerTitle(manager: languageManager),
                message: "\(AppStrings.browserHandoffReasonTitle(handoff.reason, manager: languageManager)) · \(handoff.origin)",
                accessibilityID: AppAccessibilityIDs.Diagnostics.browserHandoffBanner
            )
            .padding(.horizontal, DSSpacing.md)
            .padding(.top, DSSpacing.sm)
        }
    }

    @ViewBuilder
    private var viewportCanvas: some View {
        let hasActivePage = browserSession.browserHostFacts?.currentURL != nil
            || browserSession.browserPageTelemetry.isLoading
        if hasActivePage {
            let preset = browserSession.browserViewportPreset
            let borderColor = browserSession.isBrowserTakeoverActive
                ? theme.accentPrimary.opacity(BrowserModalTokens.takeOverBorderOpacity)
                : theme.borderSubtle.opacity(BrowserModalTokens.readOnlyBorderOpacity)

            ZStack {
                theme.surfaceContent
                viewportContent()
                    .allowsHitTesting(browserSession.isBrowserTakeoverActive)
                    .frame(
                        maxWidth: preset.viewportWidth.map { CGFloat($0) } ?? .infinity,
                        maxHeight: preset.viewportHeight.map { CGFloat($0) } ?? .infinity
                    )
                    .clipShape(RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                            .strokeBorder(borderColor, lineWidth: BrowserModalTokens.viewportFrameBorderWidth)
                            .allowsHitTesting(false)
                    }
                    .padding(preset == .desktop ? 0 : BrowserModalTokens.viewportPadding)
            }
            .help(
                browserSession.isBrowserTakeoverActive
                    ? AppStrings.Diagnostics.browserInteractiveActiveLabel(manager: languageManager)
                    : AppStrings.Diagnostics.browserReadOnlyShieldLabel(manager: languageManager)
            )
        } else {
            DSEmptyState(
                systemImage: AppSymbols.globe,
                title: AppStrings.Diagnostics.browserEmptyTitle(manager: languageManager),
                subtitle: AppStrings.Diagnostics.browserEmptySubtitle(manager: languageManager)
            )
        }
    }
}

package extension BrowserTakeoverModalWidget where ViewportContent == EmptyView {
    init(sessionID: UUID) {
        self.init(sessionID: sessionID, viewportContent: { EmptyView() })
    }
}
