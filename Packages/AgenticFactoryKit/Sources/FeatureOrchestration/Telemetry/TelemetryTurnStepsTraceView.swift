// ABOUTME: FeatureOrchestration/Telemetry/TelemetryTurnStepsTraceView.swift
// ROLE: Четвёртый блок нижней зоны — детальная трассировка шагов [THK]/[DEC]/[EXC] выбранного хода T#N.
// BOUNDARIES: Чистая SwiftUI-вьюха поверх TelemetryStepTraceRow; без прямого доступа к JSONL или Engine*.
// CONTEXT: Раскрывается при клике на столбик хода в TelemetryTurnsSplitChartView и сбрасывается кнопкой «Все ходы».

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Детализированная цепочка шагов `[THK]/[DEC]/[EXC]` для выбранного пользователем хода.
struct TelemetryTurnStepsTraceView: View {
    @Environment(\.theme) private var theme
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    let selectedTurn: TelemetryTurnBarProjection
    let steps: [TelemetryStepTraceRow]

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        DSSurfaceCard(padding: DSSpacing.md) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                headerRow
                DSDivider()
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    ForEach(steps) { step in
                        stepRow(step)
                    }
                }
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryTurnTraceSection)
    }

    private var headerRow: some View {
        HStack(spacing: DSSpacing.sm) {
            Text(AppStrings.Telemetry.traceTitle(
                turnLabel: selectedTurn.label,
                stepsCount: steps.count,
                manager: languageManager
            ))
            .font(DSTypography.bodyMedium)
            .foregroundStyle(theme.textPrimary)

            if !selectedTurn.promptPreview.isEmpty {
                Text(selectedTurn.promptPreview)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(1)
            }

            Spacer(minLength: DSSpacing.sm)

            Button {
                withAnimation(DSAnimation.micro) {
                    orchestrationStore.toggleTelemetryTurnSelection(selectedTurn.turnID)
                }
            } label: {
                DSButtonLabel(leadingSymbol: AppSymbols.resetOverride)
            }
            .buttonStyle(.ds(.bare(
                size: .s,
                behavior: DSButtonBehavior(
                    tooltip: AppStrings.Telemetry.allTurnsButton(manager: languageManager)
                )
            )))
            .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.telemetryTurnTraceClearButton)
        }
    }

    private func stepRow(_ step: TelemetryStepTraceRow) -> some View {
        HStack(spacing: DSSpacing.sm) {
            DSBadge(
                text: AppStrings.cognitiveNodeTitle(step.moduleKind, manager: languageManager),
                systemImage: AppSymbols.cognitiveNodeSymbol(for: step.moduleKind),
                tone: TelemetryChartThemeMapper.moduleTone(for: step.moduleKind)
            )
            DSBadge(
                text: step.agentActor.bracketedBadge,
                tone: .neutral,
                isMonospaced: true
            )

            stepDetailsColumn(step)

            Spacer(minLength: DSSpacing.sm)

            stepTimingColumn(step)
        }
        .padding(.vertical, DSSpacing.xs)
        .padding(.horizontal, DSSpacing.sm)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.sm, style: .continuous)
                .fill(theme.surfaceInput)
        )
    }

    private func stepDetailsColumn(_ step: TelemetryStepTraceRow) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            HStack(spacing: DSSpacing.xs) {
                Text(step.modelDisplayName)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Text(step.engineeringMode.rawValue)
                    .font(DSTypography.microBadge)
                    .foregroundStyle(theme.textMuted)
                if step.wasFailoverAttempt {
                    DSBadge(
                        text: AppStrings.Telemetry.traceFailoverBadge(manager: languageManager),
                        systemImage: AppSymbols.telemetryFailover,
                        tone: .warning,
                        isMonospaced: true
                    )
                }
            }

            HStack(spacing: DSSpacing.sm) {
                Text(AppStrings.Telemetry.traceInputChip(
                    value: AgentTelemetryTokens.formatCompactTokens(step.usage.inputTokens),
                    manager: languageManager
                ))
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textSecondary)
                Text(AppStrings.Telemetry.traceCacheHitChip(
                    percentage: step.usage.cacheHitPercentage,
                    manager: languageManager
                ))
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.accentTeal)
                Text(AppStrings.Telemetry.traceOutputChip(
                    value: AgentTelemetryTokens.formatCompactTokens(step.usage.outputTokens),
                    manager: languageManager
                ))
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textSecondary)
                Text(AppStrings.Telemetry.traceTools(
                    emitted: step.toolCallsEmittedCount,
                    declared: step.declaredToolCount,
                    manager: languageManager
                ))
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textMuted)
            }
        }
    }

    private func stepTimingColumn(_ step: TelemetryStepTraceRow) -> some View {
        VStack(alignment: .trailing, spacing: DSSpacing.xxs) {
            HStack(spacing: DSSpacing.xs) {
                Text(AgentTelemetryTokens.formatDuration(milliseconds: step.ttftMilliseconds))
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textMuted)
                Text(TelemetryChartThemeMapper.formatSpeed(step.tokensPerSecond))
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.accentTeal)
                DSBadge(
                    text: step.finishStatus.rawValue,
                    tone: TelemetryChartThemeMapper.finishStatusTone(for: step.finishStatus),
                    isMonospaced: true
                )
            }

            if step.cacheBustReason != .none {
                Text(step.cacheBustReason.rawValue)
                    .font(DSTypography.microBadge)
                    .foregroundStyle(theme.statusWarning)
            }
        }
    }
}
