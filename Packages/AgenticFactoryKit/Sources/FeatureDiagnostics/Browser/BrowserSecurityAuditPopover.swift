// ABOUTME: FeatureDiagnostics/Browser/BrowserSecurityAuditPopover.swift
// ROLE: Поповер host-verified аудита безопасности браузера (посещённые/заблокированные домены, карантин, инъекции) и сброса эфемерной сессии.
// BOUNDARIES: Чистый SwiftUI-компонент; читает DiagnosticsStore и не импортирует WebKit или EngineSandbox.
// CONTEXT: Модуль FeatureDiagnostics (Browser) пакета AgenticFactoryKit.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

/// Поповер с host-verified телеметрией безопасности и кнопкой полного сброса эфемерной сессии.
struct BrowserSecurityAuditPopover: View {
    @Environment(DiagnosticsStore.self) private var diagnosticsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        let facts = diagnosticsStore.browserHostFacts ?? BrowserHostFactsSnapshot()

        VStack(alignment: .leading, spacing: DSSpacing.md) {
            popoverHeader
            DSDivider()
            auditSectionsScrollView(facts: facts)
            DSDivider()
            popoverFooter
        }
        .padding(DSSpacing.md)
        .frame(width: BrowserModalTokens.auditPopoverWidth)
        .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.browserAuditPopover)
    }

    private var popoverHeader: some View {
        HStack(spacing: DSSpacing.sm) {
            Image(systemName: AppSymbols.securityShield)
                .foregroundStyle(theme.accentPrimary)
            Text(AppStrings.browserAuditTitle(manager: languageManager))
                .font(DSTypography.sectionTitle)
                .foregroundStyle(theme.textPrimary)
            Spacer()
        }
    }

    private func auditSectionsScrollView(facts: BrowserHostFactsSnapshot) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                auditSection(
                    title: AppStrings.browserAuditVisitedTitle(manager: languageManager),
                    items: facts.visitedOrigins,
                    tone: .neutral
                )
                auditSection(
                    title: AppStrings.browserAuditBlockedTitle(manager: languageManager),
                    items: facts.blockedOrigins,
                    tone: facts.blockedOrigins.isEmpty ? .neutral : .warning
                )
                auditSection(
                    title: AppStrings.browserAuditDownloadsTitle(manager: languageManager),
                    items: facts.quarantinedDownloadPaths,
                    tone: .neutral
                )
                auditSection(
                    title: AppStrings.browserAuditInjectionsTitle(manager: languageManager),
                    items: facts.detectedInjectionSignals,
                    tone: facts.detectedInjectionSignals.isEmpty ? .neutral : .danger
                )
            }
        }
        .frame(maxHeight: BrowserModalTokens.auditScrollMaxHeight)
    }

    private var popoverFooter: some View {
        HStack {
            Spacer()
            Button {
                Task {
                    await diagnosticsStore.resetBrowserEphemeralSession()
                }
            } label: {
                DSButtonLabel(
                    AppStrings.browserAuditResetButton(manager: languageManager),
                    leadingSymbol: AppSymbols.resetOverride
                )
            }
            .buttonStyle(.ds(.pill(tone: .danger, size: .s)))
            .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.browserResetSessionButton)
        }
    }

    private func auditSection(title: String, items: [String], tone: DSTone) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            HStack(spacing: DSSpacing.xs) {
                Text(title)
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textSecondary)
                DSBadge(text: "\(items.count)", tone: tone)
            }

            if items.isEmpty {
                Text(AppStrings.browserAuditEmptyValue(manager: languageManager))
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textMuted)
            } else {
                ForEach(items, id: \.self) { item in
                    Text(item)
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(2)
                        .textSelection(.enabled)
                }
            }
        }
    }
}
