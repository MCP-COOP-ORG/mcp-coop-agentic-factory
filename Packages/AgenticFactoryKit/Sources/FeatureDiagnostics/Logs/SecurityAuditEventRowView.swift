// ABOUTME: FeatureDiagnostics/Logs/SecurityAuditEventRowView.swift
// ROLE: Карточка события аудита безопасности (SecurityAuditEvent) в единой ленте диагностических логов.
// BOUNDARIES: Чистый SwiftUI поверх DesignSystem и Domain; без прямого доступа к файлу security-audit.jsonl.
// CONTEXT: Рендерится внутри DiagnosticsLogsWidget для визуального выделения событий безопасности и контроля изоляции.

import DesignSystem
import Domain
import SwiftUI

/// Компактная строка события аудита безопасности для объединённой ленты логов.
struct SecurityAuditEventRowView: View, Equatable {
    private enum Tokens {
        static let summaryLineLimit = 3
    }

    @Environment(\.theme) private var theme

    let event: SecurityAuditEvent
    let languageManager: LanguageManager

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.event == rhs.event &&
            lhs.languageManager.resolvedLanguageCode == rhs.languageManager.resolvedLanguageCode
    }

    var body: some View {
        DSSurfaceCard(padding: DSSpacing.sm) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                HStack(spacing: DSSpacing.xs) {
                    Image(systemName: AppSymbols.securityShield)
                        .font(.system(size: DSControlMetrics.barIconSize, weight: .medium))
                        .foregroundStyle(theme.toneColor(for: event.kind.isHighSeverity ? .danger : .warning))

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
