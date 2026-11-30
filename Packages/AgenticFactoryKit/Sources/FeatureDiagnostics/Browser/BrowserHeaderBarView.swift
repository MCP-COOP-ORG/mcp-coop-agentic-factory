// ABOUTME: FeatureDiagnostics/Browser/BrowserHeaderBarView.swift
// ROLE: Верхняя панель XL-окна браузера: навигация Back/Forward/Reload, адресная строка с TLS-индикатором, прогресс, бейдж горизонта, HTTP-статус и щит аудита.
// BOUNDARIES: Чистый SwiftUI-компонент; не импортирует WebKit/AppKit/EngineSandbox.
// CONTEXT: Формирует командную шапку BrowserTakeoverModalWidget с адресной строкой, статусом безопасности и вызовом аудита.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

/// Компактная профессиональная шапка XL-окна браузера песочницы.
struct BrowserHeaderBarView: View {
    @Environment(BrowserSessionStore.self) private var browserSession
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var addressText: String = ""
    @State private var isAuditPopoverPresented: Bool = false

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var telemetry: BrowserPageTelemetrySnapshot {
        browserSession.browserPageTelemetry
    }

    private var horizonMode: BrowserNetworkHorizonMode {
        browserSession.browserHostFacts?.horizonMode ?? .externalWeb
    }

    private var hasSecurityAlerts: Bool {
        guard let facts = browserSession.browserHostFacts else { return false }
        return !facts.blockedOrigins.isEmpty || !facts.detectedInjectionSignals.isEmpty
    }

    private var addressLeadingSymbol: String {
        if case .localDevPreview = horizonMode {
            return AppSymbols.serverRack
        }
        return telemetry.hasOnlySecureContent ? AppSymbols.lock : AppSymbols.globe
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: DSSpacing.sm) {
                navigationControls
                addressField
                horizonAndTelemetryBadges
                auditShieldButton
            }
            .padding(.horizontal, DSSpacing.md)
            .padding(.vertical, DSSpacing.sm)
            .background(theme.surfaceElevated)

            progressIndicatorBar
            DSDivider()
        }
        .onChange(of: browserSession.browserHostFacts?.currentURL, initial: true) { _, newURL in
            addressText = newURL ?? ""
        }
    }

    private var navigationControls: some View {
        HStack(spacing: DSSpacing.xxs) {
            Button {
                Task { await browserSession.browserGoBack() }
            } label: {
                Image(systemName: AppSymbols.chevronLeft)
            }
            .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))
            .disabled(!telemetry.canGoBack)
            .help(AppStrings.browserBackTooltip(manager: languageManager))
            .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.browserBackButton)

            Button {
                Task { await browserSession.browserGoForward() }
            } label: {
                Image(systemName: AppSymbols.chevronRight)
            }
            .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))
            .disabled(!telemetry.canGoForward)
            .help(AppStrings.browserForwardTooltip(manager: languageManager))
            .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.browserForwardButton)

            Button {
                Task { await browserSession.browserReloadOrStop() }
            } label: {
                Image(systemName: telemetry.isLoading ? AppSymbols.stop : AppSymbols.refresh)
            }
            .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))
            .help(
                telemetry.isLoading
                    ? AppStrings.browserStopTooltip(manager: languageManager)
                    : AppStrings.browserReloadTooltip(manager: languageManager)
            )
            .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.browserReloadButton)
        }
    }

    private var addressField: some View {
        DSTextField(
            placeholder: AppStrings.Diagnostics.browserAddressPlaceholder(manager: languageManager),
            text: $addressText,
            leadingSymbol: addressLeadingSymbol,
            accessibilityID: AppAccessibilityIDs.Diagnostics.browserAddressField,
            onSubmit: {
                let submitted = addressText
                Task {
                    await browserSession.navigateBrowser(urlString: submitted)
                }
            }
        )
    }

    private var horizonAndTelemetryBadges: some View {
        HStack(spacing: DSSpacing.xs) {
            DSBadge(
                text: AppStrings.browserHorizonBadge(horizonMode, manager: languageManager),
                tone: horizonMode == .externalWeb ? .info : .accent
            )
            .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.browserHorizonBadge)

            if let statusCode = telemetry.lastHTTPStatusCode,
               let durationMs = telemetry.lastLoadDurationMs {
                DSBadge(
                    text: AppStrings.browserPerformancePill(
                        statusCode: statusCode,
                        durationMs: durationMs,
                        manager: languageManager
                    ),
                    tone: Self.statusTone(for: statusCode)
                )
                .monospacedDigit()
                .frame(width: BrowserModalTokens.performancePillWidth, alignment: .center)
                .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.browserPerformancePill)
            } else {
                DSBadge(
                    text: AppStrings.browserPerformancePlaceholder(manager: languageManager),
                    tone: .neutral
                )
                .monospacedDigit()
                .frame(width: BrowserModalTokens.performancePillWidth, alignment: .center)
                .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.browserPerformancePill)
            }
        }
    }

    private var auditShieldButton: some View {
        Button {
            isAuditPopoverPresented.toggle()
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: AppSymbols.securityShield)
                    .foregroundStyle(hasSecurityAlerts ? theme.statusError : theme.textSecondary)

                if hasSecurityAlerts {
                    Circle()
                        .fill(theme.statusError)
                        .frame(
                            width: BrowserModalTokens.auditAlertDotSize,
                            height: BrowserModalTokens.auditAlertDotSize
                        )
                        .offset(
                            x: BrowserModalTokens.auditAlertDotOffset,
                            y: -BrowserModalTokens.auditAlertDotOffset
                        )
                }
            }
        }
        .buttonStyle(.ds(.bare(tone: hasSecurityAlerts ? .danger : .neutral, size: .s)))
        .help(AppStrings.browserAuditShieldTooltip(manager: languageManager))
        .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.browserAuditShieldButton)
        .popover(isPresented: $isAuditPopoverPresented, arrowEdge: .bottom) {
            BrowserSecurityAuditPopover()
        }
    }

    @ViewBuilder
    private var progressIndicatorBar: some View {
        if telemetry.isLoading {
            Rectangle()
                .fill(theme.accentPrimary)
                .frame(height: BrowserModalTokens.progressBarHeight)
                .scaleEffect(x: max(0, min(1, telemetry.estimatedProgress)), y: 1, anchor: .leading)
                .animation(DSAnimation.micro, value: telemetry.estimatedProgress)
        }
    }

    private static func statusTone(for code: Int) -> DSTone {
        switch code {
        case BrowserModalTokens.httpSuccessMin ..< BrowserModalTokens.httpRedirectMin: .success
        case BrowserModalTokens.httpClientErrorMin ..< BrowserModalTokens.httpServerErrorMin: .warning
        case BrowserModalTokens.httpServerErrorMin...: .danger
        default: .neutral
        }
    }
}
