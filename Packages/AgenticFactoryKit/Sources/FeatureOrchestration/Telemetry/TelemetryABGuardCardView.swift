// ABOUTME: FeatureOrchestration/Telemetry/TelemetryABGuardCardView.swift
// ROLE: Компактная карточка Auto-A/B Harness Regression Guard и тихий бейдж статуса ambient-рутины дрейфа контекста.
// BOUNDARIES: Чистая SwiftUI-вьюха поверх OrchestrationStore, SettingsStore и DesignSystem; 0% импортов Engine*.
// CONTEXT: Встраивается в TelemetryDashboardWidget для быстрого оффлайн A/B-контроля харнесса и фиксации baseline.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Компактная карточка оффлайн A/B-проверки харнесса и тихого статуса фоновой ambient-рутины.
struct TelemetryABGuardCardView: View {
    private enum Tokens {
        static let percentMultiplier: Double = 100.0
        static let hintLineLimit = 2
        static let statusLineLimit = 1
    }

    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(SettingsStore.self) private var settingsStore
    @Environment(AppWorkspaceContext.self) private var workspaceContext: AppWorkspaceContext?
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var activeResult: HarnessABGuardResult? {
        orchestrationStore.latestABGuardResult ?? settingsStore.latestABGuardResult
    }

    private var isRunning: Bool {
        orchestrationStore.isRunningABGuard || settingsStore.isRunningABGuard
    }

    private var activeAmbientStatus: AmbientRoutineStatus? {
        if let projectID = workspaceContext?.selectedProjectID,
           let status = orchestrationStore.ambientRoutineStatusByProjectID[projectID],
           status.state != .idle {
            return status
        }
        return orchestrationStore.ambientRoutineStatusByProjectID.values.first { $0.state != .idle }
    }

    var body: some View {
        DSSurfaceCard(padding: DSSpacing.sm) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                headerRow
                if let result = activeResult {
                    resultSummaryView(result)
                } else {
                    Text(AppStrings.Telemetry.abGuardEmptyHint(manager: languageManager))
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.textMuted)
                        .lineLimit(Tokens.hintLineLimit)
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                }
                if let ambientStatus = activeAmbientStatus {
                    DSDivider()
                    ambientStatusRow(ambientStatus)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryABGuardCard)
    }

    private var headerRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DSSpacing.sm) {
                titleLabel
                Spacer(minLength: 0)
                actionButtons
            }
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                titleLabel
                actionButtons
            }
        }
    }

    private var titleLabel: some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: AppSymbols.shieldCheck)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.accentPrimary)
            Text(AppStrings.Telemetry.abGuardTitle(manager: languageManager))
                .font(DSTypography.cardTitle)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(Tokens.statusLineLimit)
        }
    }

    private var actionButtons: some View {
        HStack(spacing: DSSpacing.xs) {
            Button {
                Task { await settingsStore.runQuickABRegressionCheck() }
            } label: {
                DSButtonLabel(
                    isRunning
                        ? AppStrings.Telemetry.abGuardRunningLabel(manager: languageManager)
                        : AppStrings.Telemetry.abGuardRunButton(manager: languageManager),
                    leadingSymbol: AppSymbols.refresh
                )
            }
            .buttonStyle(.ds(.pill(tone: .accent, size: .s)))
            .disabled(isRunning)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryABGuardRunButton)

            Button {
                Task { await settingsStore.promoteCurrentEvalToBaseline() }
            } label: {
                DSButtonLabel(
                    AppStrings.Telemetry.abGuardSetBaselineButton(manager: languageManager),
                    leadingSymbol: AppSymbols.checkmark
                )
            }
            .buttonStyle(.ds(.pill(tone: .neutral, size: .s)))
            .disabled(activeResult == nil || isRunning)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryABGuardBaselineButton)
        }
    }

    private func resultSummaryView(_ result: HarnessABGuardResult) -> some View {
        let safetyPercent = Int((result.safetyBlockRate * Tokens.percentMultiplier).rounded())
        return VStack(alignment: .leading, spacing: DSSpacing.xs) {
            HStack(spacing: DSSpacing.sm) {
                verdictBadge(for: result)
                Text(
                    AppStrings.Telemetry.abGuardSafetyRate(
                        percentage: safetyPercent,
                        casesCount: result.evaluatedCasesCount,
                        manager: languageManager
                    )
                )
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textSecondary)
                .lineLimit(Tokens.statusLineLimit)
                if settingsStore.baselinePromotedAt != nil {
                    DSBadge(
                        text: AppStrings.Telemetry.abGuardBaselineSaved(manager: languageManager),
                        tone: .success
                    )
                    .fixedSize(horizontal: true, vertical: false)
                }
                Spacer(minLength: 0)
            }
            if let diff = result.baselineDiff {
                diffMetricsRow(diff)
            }
        }
    }

    private func verdictBadge(for result: HarnessABGuardResult) -> some View {
        let (title, tone) = verdictPresentation(for: result.baselineDiff?.verdict)
        return DSBadge(
            text: title,
            tone: tone,
            accessibilityID: AppAccessibilityIDs.Orchestration.telemetryABGuardVerdictBadge
        )
        .fixedSize(horizontal: true, vertical: false)
    }

    private func diffMetricsRow(_ diff: EvalBaselineDiff) -> some View {
        let deltaPercent = diff.passAt1Delta.formatted(
            .percent.precision(.fractionLength(1)).sign(strategy: .always())
        )
        let tokenDeltaText = diff.tokenDelta >= 0 ? "+\(diff.tokenDelta)" : "\(diff.tokenDelta)"
        return HStack(spacing: DSSpacing.md) {
            metricPair(
                label: AppStrings.Telemetry.abGuardPassDeltaLabel(manager: languageManager),
                value: deltaPercent
            )
            metricPair(
                label: AppStrings.Telemetry.abGuardTokenDeltaLabel(manager: languageManager),
                value: tokenDeltaText
            )
            Text(
                AppStrings.Telemetry.abGuardFixedRegressed(
                    fixed: diff.fixedCaseIDs.count,
                    regressed: diff.regressedCaseIDs.count,
                    manager: languageManager
                )
            )
            .font(DSTypography.monoCaption)
            .foregroundStyle(theme.textSecondary)
            .lineLimit(Tokens.statusLineLimit)
            Spacer(minLength: 0)
        }
    }

    private func metricPair(label: String, value: String) -> some View {
        HStack(spacing: DSSpacing.xxs) {
            Text(label)
                .font(DSTypography.caption)
                .foregroundStyle(theme.textMuted)
                .lineLimit(Tokens.statusLineLimit)
            Text(value)
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(Tokens.statusLineLimit)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func ambientStatusRow(_ status: AmbientRoutineStatus) -> some View {
        HStack(spacing: DSSpacing.sm) {
            DSBadge(
                text: ambientTitle(for: status.state),
                systemImage: ambientSymbol(for: status.state),
                tone: ambientTone(for: status.state),
                accessibilityID: AppAccessibilityIDs.Orchestration.telemetryAmbientStatusBadge
            )
            .fixedSize(horizontal: true, vertical: false)
            if let summary = status.driftSummary, !summary.isEmpty {
                Text(summary)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(Tokens.statusLineLimit)
                    .truncationMode(.middle)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func verdictPresentation(for verdict: EvalBaselineVerdict?) -> (String, DSTone) {
        switch verdict {
        case .improved:
            (AppStrings.Telemetry.abGuardVerdictImproved(manager: languageManager), .success)
        case .neutral:
            (AppStrings.Telemetry.abGuardVerdictNeutral(manager: languageManager), .neutral)
        case .regression:
            (AppStrings.Telemetry.abGuardVerdictRegression(manager: languageManager), .danger)
        case nil:
            (AppStrings.Telemetry.abGuardVerdictNoBaseline(manager: languageManager), .warning)
        }
    }

    private func ambientTitle(for state: AmbientRoutineState) -> String {
        switch state {
        case .idle, .scheduled:
            AppStrings.Telemetry.ambientStatusScheduled(manager: languageManager)
        case .running:
            AppStrings.Telemetry.ambientStatusRunning(manager: languageManager)
        case .pausedForActiveTurn:
            AppStrings.Telemetry.ambientStatusPaused(manager: languageManager)
        case .clean:
            AppStrings.Telemetry.ambientStatusClean(manager: languageManager)
        case .driftDetected:
            AppStrings.Telemetry.ambientStatusDrift(manager: languageManager)
        case .failed:
            AppStrings.Telemetry.ambientStatusFailed(manager: languageManager)
        }
    }

    private func ambientTone(for state: AmbientRoutineState) -> DSTone {
        switch state {
        case .idle, .scheduled: .neutral
        case .running: .info
        case .pausedForActiveTurn, .driftDetected: .warning
        case .clean: .success
        case .failed: .danger
        }
    }

    private func ambientSymbol(for state: AmbientRoutineState) -> String {
        switch state {
        case .idle, .scheduled: AppSymbols.clock
        case .running: AppSymbols.refresh
        case .pausedForActiveTurn: AppSymbols.pause
        case .clean: AppSymbols.statusSuccess
        case .driftDetected: AppSymbols.statusWarning
        case .failed: AppSymbols.statusError
        }
    }
}
