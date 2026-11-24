// ABOUTME: FeatureDiagnostics/Logs/SecurityAuditLogView.swift
// ROLE: Хронологический просмотрщик событий аудита безопасности (SecurityAuditEvent) с фильтрацией по типу и очисткой.
// BOUNDARIES: Pure SwiftUI поверх DiagnosticsStore и DesignSystem; без прямого доступа к файлу security-audit.jsonl.
// CONTEXT: Модуль FeatureDiagnostics (Logs) пакета AgenticFactoryKit.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Вкладка `Security Audit` для просмотра хронологии инцидентов и защитных срабатываний Zero-Trust контуров.
struct SecurityAuditLogView: View {
    @Environment(DiagnosticsStore.self) private var diagnosticsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        DiagnosticsSidebarScaffold(
            rootAccessibilityID: AppAccessibilityIDs.Diagnostics.securityAuditRoot,
            errorBannerTitle: AppStrings.Diagnostics.logsErrorTitle(manager: languageManager),
            errorMessage: diagnosticsStore.lastErrorMessage,
            errorBannerAccessibilityID: AppAccessibilityIDs.Diagnostics.logsErrorBanner,
            onDismissError: {
                diagnosticsStore.dismissError()
            },
            isEmpty: diagnosticsStore.filteredSecurityAuditEvents.isEmpty,
            emptySymbol: AppSymbols.securityShield,
            emptyTitle: AppStrings.ZeroTrust.securityAuditEmptyState(manager: languageManager),
            emptySubtitle: "",
            header: {
                filterHeaderRow
            },
            content: {
                ForEach(diagnosticsStore.filteredSecurityAuditEvents) { event in
                    SecurityAuditEventRowView(event: event, languageManager: languageManager)
                }
            }
        )
        .task {
            await diagnosticsStore.loadSecurityAuditEvents()
        }
    }

    private var filterHeaderRow: some View {
        HStack(spacing: DSSpacing.xs) {
            kindFilterMenu
            Spacer(minLength: 0)
            if !diagnosticsStore.securityAuditEvents.isEmpty {
                clearButton
            }
        }
    }

    private var kindFilterMenu: some View {
        Menu {
            DSMenuOptionButton(
                title: AppStrings.Diagnostics.allTitle(manager: languageManager),
                isSelected: diagnosticsStore.selectedSecurityAuditKindFilter == nil
            ) {
                diagnosticsStore.selectedSecurityAuditKindFilter = nil
            }
            Divider()
            ForEach(SecurityAuditEventKind.allCases) { kind in
                DSMenuOptionButton(
                    title: AppStrings.ZeroTrust.securityAuditEventKindTitle(kind, manager: languageManager),
                    isSelected: diagnosticsStore.selectedSecurityAuditKindFilter == kind
                ) {
                    diagnosticsStore.selectedSecurityAuditKindFilter = kind
                }
            }
        } label: {
            DSButtonLabel(
                diagnosticsStore.selectedSecurityAuditKindFilter.map {
                    AppStrings.ZeroTrust.securityAuditEventKindTitle($0, manager: languageManager)
                } ?? AppStrings.Diagnostics.allTitle(manager: languageManager),
                leadingSymbol: AppSymbols.filter
            )
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .s,
            behavior: DSButtonBehavior(isActive: diagnosticsStore.selectedSecurityAuditKindFilter != nil)
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.securityAuditFilterMenu)
    }

    private var clearButton: some View {
        Button {
            Task { await diagnosticsStore.clearSecurityAuditEventsPersisting() }
        } label: {
            DSButtonLabel(
                AppStrings.ZeroTrust.securityAuditClearButton(manager: languageManager),
                leadingSymbol: AppSymbols.trash
            )
        }
        .buttonStyle(.ds(.bare(tone: .danger, size: .s)))
        .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.securityAuditClearButton)
    }
}

private struct SecurityAuditEventRowView: View {
    private enum Tokens {
        static let summaryLineLimit = 3
    }

    @Environment(\.theme) private var theme

    let event: SecurityAuditEvent
    let languageManager: LanguageManager

    var body: some View {
        DSSurfaceCard(padding: DSSpacing.sm) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                HStack(spacing: DSSpacing.xs) {
                    DSBadge(
                        text: AppStrings.ZeroTrust.securityAuditEventKindTitle(event.kind, manager: languageManager),
                        tone: event.kind.isHighSeverity ? .danger : .warning
                    )

                    if let tier = event.tier {
                        DSBadge(
                            text: AppStrings.sandboxTierBadge(tier, manager: languageManager),
                            tone: .neutral,
                            isMonospaced: true
                        )
                    }

                    Spacer(minLength: 0)

                    Text(event.timestamp, style: .time)
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.textMuted)
                }

                Text(event.summary)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(Tokens.summaryLineLimit)
                    .textSelection(.enabled)

                if let target = event.target, !target.isEmpty {
                    Text(target)
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Diagnostics.securityAuditEventRow(event.id.uuidString))
    }
}
