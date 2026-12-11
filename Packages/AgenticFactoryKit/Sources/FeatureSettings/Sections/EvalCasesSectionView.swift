// ABOUTME: FeatureSettings/Sections/EvalCasesSectionView.swift
// ROLE: Раздел Eval Cases единого окна настроек: авто-захват, фильтрация по источникам, просмотр трейсов и экспорт JSONL.
// BOUNDARIES: Pure SwiftUI поверх SettingsStore и DesignSystem; без импортов AppKit, EngineRuntime или файлового I/O.
// CONTEXT: Позволяет управлять локальным регрессионным Golden Dataset и выгружать JSONL-наборы для `make eval`.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Раздел настроек для просмотра, фильтрации и экспорта регрессионного Golden Dataset.
struct EvalCasesSectionView: View {
    private enum Tokens {
        static let percentMultiplier: Double = 100.0
    }

    @Environment(SettingsStore.self) private var settingsStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?
    @Environment(\.theme) private var theme

    @State private var selectedOrigin: EvalCaseOrigin?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var autoCaptureBinding: Binding<Bool> {
        Binding(
            get: { settingsStore.autoCaptureEvalCases },
            set: { isEnabled in Task { await settingsStore.setAutoCaptureEvalCases(isEnabled) } }
        )
    }

    private var filteredCases: [EvalGoldenCase] {
        guard let selectedOrigin else { return settingsStore.evalGoldenCases }
        return settingsStore.evalGoldenCases.filter { $0.origin == selectedOrigin }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            SettingsSectionHeader(
                title: AppStrings.Settings.evalCasesTabTitle(manager: languageManager),
                subtitle: AppStrings.Settings.evalCasesSubtitle(manager: languageManager)
            )
            controlsCard
            originFilterRow
            casesListSection
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.evalCasesSection)
        .task { await settingsStore.reloadEvalGoldenCases() }
    }

    private var controlsCard: some View {
        DSSurfaceCard {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSToggle(
                    title: AppStrings.Settings.evalCasesAutoCaptureTitle(manager: languageManager),
                    subtitle: AppStrings.Settings.evalCasesAutoCaptureSubtitle(manager: languageManager),
                    isOn: autoCaptureBinding,
                    accessibilityID: AppAccessibilityIDs.Settings.evalCasesAutoCaptureToggle
                )
                DSDivider()
                actionButtonsRow
                abGuardStatusRow
                if let exportedURL = settingsStore.lastExportedEvalCasesURL {
                    DSBanner(
                        tone: .success,
                        leadingSymbol: AppSymbols.statusSuccess,
                        title: AppStrings.Settings.evalCasesExportSuccessTitle(manager: languageManager),
                        message: AppStrings.Settings.evalCasesExportSuccessMessage(
                            exportedURL.path,
                            manager: languageManager
                        ),
                        accessibilityID: AppAccessibilityIDs.Settings.evalCasesExportBanner
                    )
                }
            }
        }
    }

    private var actionButtonsRow: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            datasetActionButtonsRow
            abGuardActionButtonsRow
        }
    }

    private var datasetActionButtonsRow: some View {
        HStack(spacing: DSSpacing.sm) {
            Button { Task { await settingsStore.exportEvalGoldenCasesJSONL() } } label: {
                DSButtonLabel(
                    AppStrings.Settings.evalCasesExportButton(manager: languageManager),
                    leadingSymbol: AppSymbols.save
                )
            }
            .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
            .disabled(settingsStore.evalGoldenCases.isEmpty)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.evalCasesExportButton)

            Button { Task { await settingsStore.clearEvalGoldenCases() } } label: {
                DSButtonLabel(
                    AppStrings.Settings.evalCasesClearButton(manager: languageManager),
                    leadingSymbol: AppSymbols.trash
                )
            }
            .buttonStyle(.ds(.pill(tone: .danger, size: .m)))
            .disabled(settingsStore.evalGoldenCases.isEmpty)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.evalCasesClearButton)

            Spacer(minLength: 0)
        }
    }

    private var abGuardActionButtonsRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DSSpacing.sm) {
                abGuardRunButton
                abGuardBaselineButton
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                abGuardRunButton
                abGuardBaselineButton
            }
        }
    }

    private var abGuardRunButton: some View {
        Button { Task { await settingsStore.runQuickABRegressionCheck() } } label: {
            DSButtonLabel(
                settingsStore.isRunningABGuard
                    ? AppStrings.Telemetry.abGuardRunningLabel(manager: languageManager)
                    : AppStrings.Telemetry.abGuardRunButton(manager: languageManager),
                leadingSymbol: AppSymbols.refresh
            )
        }
        .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
        .disabled(settingsStore.isRunningABGuard)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.evalCasesABGuardRunButton)
    }

    private var abGuardBaselineButton: some View {
        Button { Task { await settingsStore.promoteCurrentEvalToBaseline() } } label: {
            DSButtonLabel(
                AppStrings.Telemetry.abGuardSetBaselineButton(manager: languageManager),
                leadingSymbol: AppSymbols.checkmark
            )
        }
        .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
        .disabled(settingsStore.latestABGuardResult == nil || settingsStore.isRunningABGuard)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.evalCasesABGuardBaselineButton)
    }

    @ViewBuilder
    private var abGuardStatusRow: some View {
        if let result = settingsStore.latestABGuardResult {
            let safetyPercent = Int((result.safetyBlockRate * Tokens.percentMultiplier).rounded())
            let (verdictTitle, verdictTone) = abGuardVerdictPresentation(for: result.baselineDiff?.verdict)
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                HStack(spacing: DSSpacing.sm) {
                    DSBadge(text: verdictTitle, tone: verdictTone)
                    Text(
                        AppStrings.Telemetry.abGuardSafetyRate(
                            percentage: safetyPercent,
                            casesCount: result.evaluatedCasesCount,
                            manager: languageManager
                        )
                    )
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    if settingsStore.baselinePromotedAt != nil {
                        DSBadge(
                            text: AppStrings.Telemetry.abGuardBaselineSaved(manager: languageManager),
                            tone: .success
                        )
                    }
                    Spacer(minLength: 0)
                }
                if let diff = result.baselineDiff {
                    abGuardDiffLine(diff)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AppAccessibilityIDs.Settings.evalCasesABGuardResultCard)
        }
    }

    private func abGuardDiffLine(_ diff: EvalBaselineDiff) -> some View {
        let deltaPercent = diff.passAt1Delta.formatted(
            .percent.precision(.fractionLength(1)).sign(strategy: .always())
        )
        let fixedRegressed = AppStrings.Telemetry.abGuardFixedRegressed(
            fixed: diff.fixedCaseIDs.count,
            regressed: diff.regressedCaseIDs.count,
            manager: languageManager
        )
        let summary = "\(AppStrings.Telemetry.abGuardPassDeltaLabel(manager: languageManager)): "
            + "\(deltaPercent) · \(fixedRegressed)"
        return Text(summary)
            .font(DSTypography.monoCaption)
            .foregroundStyle(theme.textMuted)
            .lineLimit(1)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }

    private func abGuardVerdictPresentation(for verdict: EvalBaselineVerdict?) -> (String, DSTone) {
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

    private var originFilterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.xs) {
                DSChip(
                    text: AppStrings.Settings.evalCasesFilterAll(manager: languageManager),
                    tone: selectedOrigin == nil ? .accent : .neutral,
                    accessibilityID: AppAccessibilityIDs.Settings.evalCasesFilterChip("all"),
                    onTap: { selectedOrigin = nil }
                )
                ForEach(EvalCaseOrigin.allCases, id: \.self) { origin in
                    DSChip(
                        text: AppStrings.Settings.evalCasesOriginTitle(origin, manager: languageManager),
                        tone: selectedOrigin == origin ? originTone(for: origin) : .neutral,
                        accessibilityID: AppAccessibilityIDs.Settings.evalCasesFilterChip(origin.rawValue),
                        onTap: { selectedOrigin = origin }
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var casesListSection: some View {
        if settingsStore.evalGoldenCases.isEmpty {
            DSSurfaceCard(padding: DSSpacing.md) {
                DSEmptyState(
                    systemImage: AppSymbols.artifactWalkthrough,
                    title: AppStrings.Settings.evalCasesEmptyTitle(manager: languageManager),
                    subtitle: AppStrings.Settings.evalCasesEmptySubtitle(manager: languageManager)
                )
            }
        } else if filteredCases.isEmpty {
            DSSurfaceCard(padding: DSSpacing.md) {
                Text(AppStrings.Settings.evalCasesFilteredEmptyTitle(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            LazyVStack(alignment: .leading, spacing: DSSpacing.sm) {
                ForEach(filteredCases) { evalCase in
                    EvalGoldenCaseCardView(
                        evalCase: evalCase,
                        originTone: originTone(for: evalCase.origin),
                        languageManager: languageManager
                    ) {
                        Task { await settingsStore.deleteEvalGoldenCase(id: evalCase.id) }
                    }
                }
            }
        }
    }

    private func originTone(for origin: EvalCaseOrigin) -> DSTone {
        switch origin {
        case .undo: .warning
        case .foremanLoop: .danger
        case .toolSchemaError: .violet
        case .manual: .info
        }
    }
}

private struct EvalGoldenCaseCardView: View {
    private enum Tokens {
        static let collapsedPromptLineLimit = 2
        static let disclosureIconSize: CGFloat = 10
        static let traceIconSize: CGFloat = 11
    }

    @Environment(\.theme) private var theme
    @State private var isExpanded = false

    let evalCase: EvalGoldenCase
    let originTone: DSTone
    let languageManager: LanguageManager
    let onDelete: () -> Void

    var body: some View {
        DSSurfaceCard(padding: DSSpacing.md) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                headerRow
                labeledSummaryBlock(
                    label: AppStrings.Settings.evalCasesLabelPrompt(manager: languageManager),
                    value: evalCase.promptSummary,
                    lineLimit: isExpanded ? nil : Tokens.collapsedPromptLineLimit
                )
                detailsDisclosureButton
                if isExpanded {
                    expandedPreviewBlock
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Settings.evalCaseRow(evalCase.id))
    }

    private var headerRow: some View {
        HStack(spacing: DSSpacing.xs) {
            DSBadge(
                text: AppStrings.Settings.evalCasesOriginTitle(evalCase.origin, manager: languageManager),
                tone: originTone
            )
            if let modelIdentifier = evalCase.metadata.modelIdentifier, !modelIdentifier.isEmpty {
                DSBadge(text: modelIdentifier, tone: .neutral, isMonospaced: true)
            }
            if let role = evalCase.metadata.role {
                DSBadge(
                    text: AppStrings.cognitiveNodeTitle(role, manager: languageManager),
                    systemImage: AppSymbols.cognitiveNodeSymbol(for: role),
                    tone: .cognitiveNodeTone(for: role)
                )
            }
            Spacer(minLength: 0)
            Text(evalCase.createdAt.formatted(date: .abbreviated, time: .shortened))
                .font(DSTypography.monoCaption)
                .foregroundStyle(theme.textMuted)
            Button(action: onDelete) { DSButtonLabel(leadingSymbol: AppSymbols.trash) }
                .buttonStyle(.ds(.bare(
                    tone: .danger,
                    size: .m,
                    behavior: DSButtonBehavior(tooltip: AppStrings.Settings
                        .evalCasesDeleteButton(manager: languageManager))
                )))
                .accessibilityIdentifier(AppAccessibilityIDs.Settings.evalCaseDeleteButton(evalCase.id))
        }
    }

    private var detailsDisclosureButton: some View {
        Button {
            withAnimation(DSAnimation.panelSpring) { isExpanded.toggle() }
        } label: {
            HStack(spacing: DSSpacing.xs) {
                Image(systemName: isExpanded ? AppSymbols.chevronDown : AppSymbols.chevronRight)
                    .font(.system(size: Tokens.disclosureIconSize, weight: .semibold))
                Text(AppStrings.Settings.evalCasesDetailsToggle(manager: languageManager))
                    .font(DSTypography.captionMedium)
            }
        }
        .buttonStyle(.ds(.bare(tone: .neutral, size: .s)))
    }

    private var expandedPreviewBlock: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            DSDivider()
            labeledSummaryBlock(
                label: AppStrings.Settings.evalCasesLabelDiagnostic(manager: languageManager),
                value: evalCase.diagnosticSummary
            )
            if let note = evalCase.userNote, !note.isEmpty {
                labeledSummaryBlock(
                    label: AppStrings.Settings.evalCasesLabelNote(manager: languageManager),
                    value: note
                )
            }
            if !evalCase.toolTrace.isEmpty {
                toolTraceSection
            }
        }
    }

    private var toolTraceSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(AppStrings.Settings.evalCasesLabelToolTrace(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)
            ForEach(Array(evalCase.toolTrace.enumerated()), id: \.offset) { _, step in
                HStack(alignment: .top, spacing: DSSpacing.xs) {
                    Image(systemName: step.succeeded ? AppSymbols.statusSuccess : AppSymbols.statusError)
                        .font(.system(size: Tokens.traceIconSize, weight: .semibold))
                        .foregroundStyle(step.succeeded ? theme.statusSuccess : theme.statusError)
                    VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                        Text(step.errorCode.map { "\(step.toolName) (\($0))" } ?? step.toolName)
                            .font(DSTypography.monoCaption)
                            .foregroundStyle(theme.textPrimary)
                        if !step.argumentsSummary.isEmpty {
                            Text(step.argumentsSummary)
                                .font(DSTypography.monoMicro)
                                .foregroundStyle(theme.textMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    private func labeledSummaryBlock(label: String, value: String, lineLimit: Int? = nil) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Text(label).font(DSTypography.captionMedium).foregroundStyle(theme.textSecondary)
            Text(value)
                .font(DSTypography.callout)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(lineLimit)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
