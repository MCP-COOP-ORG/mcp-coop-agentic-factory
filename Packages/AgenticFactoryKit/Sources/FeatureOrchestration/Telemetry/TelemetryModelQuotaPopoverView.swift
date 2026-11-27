// ABOUTME: FeatureOrchestration/Telemetry/TelemetryModelQuotaPopoverView.swift
// ROLE: Детализированный поповер квот (RPM/TPM/RPD), контекстного окна, кэша, стоимости и ручного сброса RPD для карточки модели.
// BOUNDARIES: Чистый SwiftUI View поверх DSPopoverContainer(surface: .nativeGlass), TelemetryModelRingCardProjection и OrchestrationStore.
// CONTEXT: Открывается по клику на компактную кнопку детализации карточки модели в ленте TelemetryModelRingsRibbonView.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// 3-барный поповер детализации квот, контекстного окна и ручного сброса суточного лимита модели.
struct TelemetryModelQuotaPopoverView: View {
    private enum Tokens {
        static let popoverWidth: CGFloat = 296
        static let progressBarHeight: CGFloat = 6
    }

    private struct QuotaRowItem: Identifiable {
        let id: String
        let title: String
        let bar: TelemetryQuotaBarProjection
        let footnote: String?
    }

    @Environment(\.theme) private var theme
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    let card: TelemetryModelRingCardProjection
    let onDismiss: () -> Void

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var breakdown: TelemetryModelQuotaBreakdown {
        card.quotaBreakdown
    }

    private var quotaRows: [QuotaRowItem] {
        var rows: [QuotaRowItem] = []
        if let rpm = breakdown.rpm {
            rows.append(QuotaRowItem(
                id: "rpm",
                title: AppStrings.Telemetry.ringsPopoverRPMLabel(manager: languageManager),
                bar: rpm,
                footnote: nil
            ))
        }
        if let tpm = breakdown.tpm {
            rows.append(QuotaRowItem(
                id: "tpm",
                title: AppStrings.Telemetry.ringsPopoverTPMLabel(manager: languageManager),
                bar: tpm,
                footnote: nil
            ))
        }
        if let rpd = breakdown.rpd {
            let resetFootnote = breakdown.dailyResetAt.map { resetDate in
                AppStrings.Telemetry.ringsPopoverDailyReset(
                    timeText: TelemetryChartThemeMapper.formatUTCHourMinute(resetDate),
                    manager: languageManager
                )
            }
            rows.append(QuotaRowItem(
                id: "rpd",
                title: AppStrings.Telemetry.ringsPopoverRPDLabel(manager: languageManager),
                bar: rpd,
                footnote: resetFootnote
            ))
        }
        return rows
    }

    var body: some View {
        DSPopoverContainer(width: Tokens.popoverWidth, surface: .nativeGlass) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                headerRow
                DSDivider()
                rateLimitsSection

                if let contextBar = breakdown.contextWindow {
                    DSDivider()
                    quotaBarRow(
                        title: AppStrings.Telemetry.ringsPopoverContextLabel(manager: languageManager),
                        bar: contextBar,
                        footnote: nil
                    )
                }

                DSDivider()
                sessionMetricsSection

                if breakdown.canResetDailyQuota {
                    DSDivider()
                    resetDailyQuotaFooter
                }
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryModelQuotaPopover(card.modelKey))
        .onExitCommand(perform: onDismiss)
    }

    private var headerRow: some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: AppSymbols.telemetryGauge)
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.accentPrimary)
            VStack(alignment: .leading, spacing: .zero) {
                Text(card.modelDisplayName)
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Text(AppStrings.Telemetry.ringsPopoverTitle(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(1)
            }
            Spacer(minLength: DSSpacing.xs)
            if let cooldown = card.cooldownRemainingSeconds {
                DSBadge(
                    text: AppStrings.Telemetry.ringsCooldown(seconds: cooldown, manager: languageManager),
                    tone: .danger,
                    isMonospaced: true
                )
            }
        }
    }

    private var rateLimitsSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(AppStrings.Telemetry.ringsPopoverQuotasSection(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)

            let rows = quotaRows
            if rows.isEmpty {
                Text(AppStrings.Telemetry.ringsPopoverNoQuotas(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textMuted)
            } else {
                ForEach(rows) { row in
                    quotaBarRow(title: row.title, bar: row.bar, footnote: row.footnote)
                }
            }
        }
    }

    private var sessionMetricsSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            HStack(spacing: DSSpacing.xs) {
                Text(AppStrings.Telemetry.ringsPopoverCacheHitLabel(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
                Spacer(minLength: DSSpacing.xs)
                Text("\(breakdown.cacheHitPercentage)%")
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textPrimary)
            }

            if let costText = TelemetryChartThemeMapper.formatOptionalCost(breakdown.estimatedCostUSD) {
                HStack(spacing: DSSpacing.xs) {
                    Text(AppStrings.Telemetry.ringsPopoverCostLabel(manager: languageManager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textSecondary)
                    Spacer(minLength: DSSpacing.xs)
                    Text(costText)
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.telemetryPalette.savingsAccent)
                }
            }
        }
    }

    private var resetDailyQuotaFooter: some View {
        HStack {
            Spacer(minLength: .zero)
            Button {
                Task {
                    await orchestrationStore.resetModelDailyQuota(modelKey: card.modelKey)
                }
            } label: {
                DSButtonLabel(
                    AppStrings.Telemetry.ringsPopoverResetDailyQuota(manager: languageManager),
                    leadingSymbol: AppSymbols.resetOverride
                )
            }
            .buttonStyle(.ds(.pill(tone: .accent, size: .s)))
            .accessibilityIdentifier(
                AppAccessibilityIDs.Orchestration.telemetryModelResetDailyQuotaButton(card.modelKey)
            )
        }
    }

    private func quotaBarRow(
        title: String,
        bar: TelemetryQuotaBarProjection,
        footnote: String?
    ) -> some View {
        let barColor = TelemetryChartThemeMapper.quotaBarColor(for: bar.health, in: theme)
        return VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            HStack(spacing: DSSpacing.xs) {
                Text(title)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: DSSpacing.xs)
                Text(bar.formattedUsedLimit)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textPrimary)
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                        .fill(theme.borderSubtle.opacity(DSOpacity.borderTint))
                    RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                        .fill(barColor)
                        .frame(width: max(.zero, proxy.size.width * bar.usedRatio))
                }
            }
            .frame(height: Tokens.progressBarHeight)

            if let footnote, !footnote.isEmpty {
                Text(footnote)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(1)
            }
        }
    }
}
