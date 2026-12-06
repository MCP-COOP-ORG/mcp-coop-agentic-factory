// ABOUTME: FeatureSettings/Editors/ModelReadinessProbePanelView.swift
// ROLE: Инлайн-панель прогресса и отчёта save-gated проверки готовности LLM-модели в форме редактора.
// BOUNDARIES: Pure SwiftUI поверх DesignSystem и Domain; без сетевых вызовов и прямых мутаций SettingsStore.
// CONTEXT: Отображает шаги проверки готовности, вердикт и Soft Gate (Apply / Apply Anyway / Retry / Cancel) в ModelEditorFormView.

import DesignSystem
import Domain
import SwiftUI

/// Инлайн-карточка прогресса и результатов проверки готовности модели к когнитивной роли.
struct ModelReadinessProbePanelView: View {
    enum Mode: Equatable {
        case probing(ModelReadinessProbeProgress)
        case review(ModelReadinessPassport)
    }

    private enum Tokens {
        static let statusIconSize: CGFloat = 14
        static let disclosureIconSize: CGFloat = 10
        static let detailIndent: CGFloat = 22
    }

    @Environment(\.theme) private var theme
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    let mode: Mode
    let onCancel: () -> Void
    let onRetry: () -> Void
    let onApply: (ModelReadinessPassport) -> Void

    @State private var expandedDiagnosticSteps: Set<ModelReadinessProbeStepKind> = []

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var activeRole: AgentModelModuleKind {
        switch mode {
        case let .probing(progress):
            progress.role
        case let .review(passport):
            passport.role
        }
    }

    private var steps: [ModelReadinessProbeStepResult] {
        switch mode {
        case let .probing(progress):
            progress.steps
        case let .review(passport):
            passport.steps
        }
    }

    private var cardTone: DSTone {
        if case let .review(passport) = mode {
            return statusAppearance(for: passport.status).tone
        }
        return .accent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            headerSection
            DSDivider()
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                ForEach(steps, content: stepRow)
            }
            DSDivider()
            footerSection
        }
        .padding(DSSpacing.md)
        .background(RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous).fill(theme.surfaceContent))
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(theme.subtleBorderColor(for: cardTone), lineWidth: DSStroke.subtle)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.modelReadinessProbePanel)
    }

    @ViewBuilder
    private var headerSection: some View {
        let roleTitle = AppStrings.cognitiveNodeTitle(activeRole, manager: languageManager)
        switch mode {
        case .probing:
            HStack(spacing: DSSpacing.sm) {
                ProgressView().controlSize(.small)
                Text(AppStrings.Settings.readinessCheckingHeader(roleTitle, manager: languageManager))
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                DSBadge(
                    text: roleTitle,
                    systemImage: AppSymbols.cognitiveNodeSymbol(for: activeRole),
                    tone: .cognitiveNodeTone(for: activeRole)
                )
            }
        case let .review(passport):
            let (symbol, tone) = statusAppearance(for: passport.status)
            let verdict = AppStrings.Settings.readinessVerdictTitle(
                status: passport.status, roleTitle: roleTitle, manager: languageManager
            )
            HStack(spacing: DSSpacing.sm) {
                Image(systemName: symbol)
                    .font(.system(size: Tokens.statusIconSize, weight: .semibold))
                    .foregroundStyle(theme.toneColor(for: tone))
                Text(verdict)
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if let averageLatencyMs = passport.averageLatencyMs {
                    DSBadge(
                        text: AppStrings.Settings.readinessLatencyMs(averageLatencyMs, manager: languageManager),
                        tone: tone, isMonospaced: true
                    )
                }
            }
        }
    }

    private func stepRow(for step: ModelReadinessProbeStepResult) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            HStack(spacing: DSSpacing.sm) {
                stepStatusIndicator(for: step.status)
                Text(AppStrings.Settings.readinessStepTitle(step.kind, manager: languageManager))
                    .font(DSTypography.callout)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: DSSpacing.sm)
                if let latencyMs = step.latencyMs {
                    Text(AppStrings.Settings.readinessLatencyMs(latencyMs, manager: languageManager))
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.textMuted)
                }
            }
            if step.status == .warning || step.status == .failed {
                stepDiagnosticBlock(for: step)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.modelReadinessStepRow(step.kind))
    }

    @ViewBuilder
    private func stepStatusIndicator(for status: ModelReadinessProbeStepStatus) -> some View {
        if status == .running {
            ProgressView().controlSize(.small)
        } else {
            let (symbol, tone) = stepSymbolAndTone(for: status)
            Image(systemName: symbol)
                .font(.system(size: Tokens.statusIconSize, weight: status == .pending ? .medium : .semibold))
                .foregroundStyle(status == .pending ? theme.textMuted : theme.toneColor(for: tone))
        }
    }

    private func stepDiagnosticBlock(for step: ModelReadinessProbeStepResult) -> some View {
        let tone: DSTone = step.status == .failed ? .danger : .warning
        let trimmedDetail = step.diagnosticDetail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let isExpanded = expandedDiagnosticSteps.contains(step.kind)

        return VStack(alignment: .leading, spacing: DSSpacing.xs) {
            if let failureCode = step.failureCode {
                Text(AppStrings.Settings.readinessFailureReason(failureCode, manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.toneColor(for: tone))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !trimmedDetail.isEmpty {
                Button {
                    withAnimation(DSAnimation.panelSpring) {
                        if expandedDiagnosticSteps.remove(step.kind) == nil {
                            expandedDiagnosticSteps.insert(step.kind)
                        }
                    }
                } label: {
                    HStack(spacing: DSSpacing.xs) {
                        Image(systemName: isExpanded ? AppSymbols.chevronDown : AppSymbols.chevronRight)
                            .font(.system(size: Tokens.disclosureIconSize, weight: .semibold))
                        Text(AppStrings.Settings.readinessDetailsToggle(manager: languageManager))
                            .font(DSTypography.captionMedium)
                    }
                }
                .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))

                if isExpanded {
                    Text(trimmedDetail)
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.leading, Tokens.detailIndent)
    }

    private var footerSection: some View {
        HStack(spacing: DSSpacing.md) {
            Spacer(minLength: 0)
            Button(action: onCancel) {
                DSButtonLabel(AppStrings.Settings.cancelButton(manager: languageManager))
            }
            .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.modelReadinessCancelButton)

            if case let .review(passport) = mode {
                Button(action: onRetry) {
                    DSButtonLabel(
                        AppStrings.Settings.readinessRetryButton(manager: languageManager),
                        leadingSymbol: AppSymbols.refresh
                    )
                }
                .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier(AppAccessibilityIDs.Settings.modelReadinessRetryButton)
                applyButton(for: passport)
            }
        }
    }

    private func applyButton(for passport: ModelReadinessPassport) -> some View {
        let isPassed = passport.status == .passed
        let title = isPassed
            ? AppStrings.Settings.readinessApplyButton(manager: languageManager)
            : AppStrings.Settings.readinessApplyAnywayButton(manager: languageManager)
        let accessID = isPassed
            ? AppAccessibilityIDs.Settings.modelReadinessApplyButton
            : AppAccessibilityIDs.Settings.modelReadinessApplyAnywayButton
        return Button { onApply(passport) } label: {
            DSButtonLabel(title, leadingSymbol: isPassed ? AppSymbols.checkmark : AppSymbols.statusWarning)
        }
        .buttonStyle(.ds(.pill(
            tone: isPassed ? .accent : .warning,
            size: .m,
            behavior: isPassed ? DSButtonBehavior(isActive: true) : .standard
        )))
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityIdentifier(accessID)
    }

    private func stepSymbolAndTone(for status: ModelReadinessProbeStepStatus) -> (String, DSTone) {
        switch status {
        case .pending, .running: (AppSymbols.clock, .neutral)
        case .passed: (AppSymbols.statusSuccess, .success)
        case .warning: (AppSymbols.statusWarning, .warning)
        case .failed: (AppSymbols.statusError, .danger)
        }
    }

    private func statusAppearance(for status: ModelReadinessStatus) -> (symbol: String, tone: DSTone) {
        switch status {
        case .passed: (AppSymbols.statusSuccess, .success)
        case .warning: (AppSymbols.statusWarning, .warning)
        case .failed: (AppSymbols.statusError, .danger)
        }
    }
}
