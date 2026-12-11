// ABOUTME: FeatureSourceControl/DiffViewer/ShadowDryRunReviewModalWidget.swift
// ROLE: Модальный виджет ревью результатов спекулятивного APFS CoW теневого прогона команд (Shadow Dry-Run).
// BOUNDARIES: Чистый SwiftUI-виджет поверх SourceControlStore и ModalRouter; без прямых файловых или консольных операций.
// CONTEXT: Презентуется через ModalRouter для инспекции вывода команд, сводки дельты файлов и применения или отката изменений.

package import SwiftUI
import DesignSystem
import Domain
import PresentationState

private enum Metrics {
    static let outputMaxHeight: CGFloat = 140
}

package struct ShadowDryRunReviewModalWidget: View {
    @Environment(SourceControlStore.self) private var sourceControlStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(\.theme) private var theme
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    package init() {}

    private struct ReviewTaskKey: Equatable {
        let dryRunDeltaID: UUID?
        let raceID: UUID?
        let candidateID: UUID?
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    private var reviewTaskKey: ReviewTaskKey {
        ReviewTaskKey(
            dryRunDeltaID: sourceControlStore.shadowDryRunOutcome?.delta.id,
            raceID: sourceControlStore.activeRaceOutcome?.raceID,
            candidateID: sourceControlStore.selectedRaceCandidate?.id
        )
    }

    package var body: some View {
        let isArenaMode = sourceControlStore.activeRaceOutcome != nil
        let hasOutcome = isArenaMode || sourceControlStore.shadowDryRunOutcome != nil
        DSModalFrame(
            title: isArenaMode
                ? AppStrings.SourceControl.arenaTitle(manager: languageManager)
                : AppStrings.SourceControl.shadowBannerTitle(manager: languageManager),
            systemImage: isArenaMode ? AppSymbols.flagCheckered : AppSymbols.sparkles,
            configuration: DSModalConfiguration(
                size: hasOutcome ? .medium : .adaptive,
                scrollsContent: !hasOutcome
            ),
            onClose: {
                modalRouter.dismissSheet()
            }
        ) {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                modalContent
                if hasOutcome {
                    modalFooter
                }
            }
        }
        .accessibilityElement(children: .contain)
        .optionalAccessibilityIdentifier(AppAccessibilityIDs.SourceControl.shadowReviewModal)
        .task(id: reviewTaskKey) {
            await handleReviewTaskKeyChanged()
        }
    }

    private func handleReviewTaskKeyChanged() async {
        guard let sessionID = sourceControlStore.activeSessionID else { return }
        if let raceOutcome = sourceControlStore.activeRaceOutcome,
           let candidate = sourceControlStore.selectedRaceCandidate {
            await sourceControlStore.loadRaceCandidateDiffAndMetadata(
                sessionID: sessionID,
                raceID: raceOutcome.raceID,
                candidateID: candidate.id
            )
            return
        }
        if let delta = sourceControlStore.shadowDryRunOutcome?.delta {
            let deltaPaths = delta.createdRelativePaths + delta.modifiedRelativePaths + delta.deletedRelativePaths
            await sourceControlStore.refreshDiffIntentMetadata(for: sessionID, paths: deltaPaths)
        }
    }

    @ViewBuilder
    private var modalContent: some View {
        if let raceOutcome = sourceControlStore.activeRaceOutcome {
            arenaModalContent(raceOutcome)
        } else if let outcome = sourceControlStore.shadowDryRunOutcome {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    summaryCard(outcome: outcome)
                    DiffIntentHeaderStripView(
                        metadata: sourceControlStore.diffIntentMetadata,
                        relativePath: nil,
                        languageManager: languageManager
                    )
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    outputCard(executionResult: outcome.executionResult)
                    affectedPathsCard(delta: outcome.delta)
                    diffTextViewIfAvailable
                }
                .padding(DSSpacing.md)
            }
            .frame(maxHeight: .infinity)
        } else {
            DSEmptyState(
                systemImage: AppSymbols.sparkles,
                title: AppStrings.SourceControl.shadowNoOutcomeTitle(manager: languageManager)
            )
        }
    }

    private func arenaModalContent(_ raceOutcome: SpeculativeRaceOutcome) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                ShadowDryRunArenaHeaderView(
                    outcome: raceOutcome,
                    selectedCandidateID: sourceControlStore.selectedRaceCandidate?.id,
                    languageManager: languageManager
                ) { candidateID in
                    Task {
                        await sourceControlStore.selectRaceCandidate(id: candidateID)
                    }
                }
                if let candidate = sourceControlStore.selectedRaceCandidate {
                    DiffIntentHeaderStripView(
                        metadata: sourceControlStore.diffIntentMetadata,
                        relativePath: nil,
                        languageManager: languageManager
                    )
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    affectedPathsCard(delta: candidate.delta)
                    diffTextViewIfAvailable
                }
            }
            .padding(DSSpacing.md)
        }
        .frame(maxHeight: .infinity)
    }

    @ViewBuilder
    private var diffTextViewIfAvailable: some View {
        if let diffDocument = sourceControlStore.activeDiffDocument,
           !diffDocument.segments.isEmpty {
            STUnifiedDiffTextViewBridge(
                document: diffDocument,
                languageManager: languageManager
            ) { rangeID in
                sourceControlStore.expandCollapsedDiffRange(id: rangeID)
            }
        }
    }

    private func summaryCard(outcome: ShadowDryRunOutcome) -> some View {
        DSSurfaceCard(padding: DSSpacing.md) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                HStack(spacing: DSSpacing.xs) {
                    DSBadge(
                        text: AppStrings.sandboxTierBadge(outcome.delta.executedTier, manager: languageManager),
                        tone: .info
                    )
                    DSBadge(
                        text: AppStrings.SourceControl.shadowExitCodeLabel(
                            outcome.executionResult.exitCode,
                            manager: languageManager
                        ),
                        tone: outcome.executionResult.exitCode == 0 ? .success : .danger,
                        isMonospaced: true
                    )
                    Spacer(minLength: 0)
                    Text(
                        AppStrings.SourceControl.shadowDeltaSummary(
                            created: outcome.delta.createdCount,
                            modified: outcome.delta.modifiedCount,
                            deleted: outcome.delta.deletedCount,
                            manager: languageManager
                        )
                    )
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textSecondary)
                }

                Text(outcome.delta.commandLine)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textPrimary)
                    .textSelection(.enabled)
            }
        }
    }

    @ViewBuilder
    private func outputCard(executionResult: SandboxExecutionResult) -> some View {
        let stdoutText = executionResult.stdoutUTF8.trimmingCharacters(in: .newlines)
        let stderrText = executionResult.stderrUTF8.trimmingCharacters(in: .newlines)
        if !stdoutText.isEmpty || !stderrText.isEmpty {
            DSSurfaceCard(padding: DSSpacing.md) {
                ScrollView {
                    VStack(alignment: .leading, spacing: DSSpacing.xs) {
                        if !stdoutText.isEmpty {
                            Text(stdoutText)
                                .font(DSTypography.monoCaption)
                                .foregroundStyle(theme.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                        if !stderrText.isEmpty {
                            Text(stderrText)
                                .font(DSTypography.monoCaption)
                                .foregroundStyle(theme.statusError)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                    }
                }
                .frame(maxHeight: Metrics.outputMaxHeight)
            }
        }
    }

    private func affectedPathsCard(delta: ShadowExecutionDelta) -> some View {
        DSSurfaceCard(padding: DSSpacing.md) {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                pathSection(paths: delta.createdRelativePaths, prefix: "+", tone: .success)
                pathSection(paths: delta.modifiedRelativePaths, prefix: "~", tone: .warning)
                pathSection(paths: delta.deletedRelativePaths, prefix: "-", tone: .danger)
            }
        }
    }

    private func pathSection(paths: [String], prefix: String, tone: DSTone) -> some View {
        ForEach(paths, id: \.self) { path in
            HStack(spacing: DSSpacing.xs) {
                DSBadge(text: prefix, tone: tone, isMonospaced: true)
                Text(path)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private var modalFooter: some View {
        if let raceOutcome = sourceControlStore.activeRaceOutcome {
            HStack(spacing: DSSpacing.md) {
                Button {
                    Task {
                        await sourceControlStore.discardActiveRace()
                        modalRouter.dismissSheet()
                    }
                } label: {
                    DSButtonLabel(
                        AppStrings.SourceControl.arenaDiscardBothButton(manager: languageManager),
                        leadingSymbol: AppSymbols.discardCircle
                    )
                }
                .buttonStyle(.ds(.pill(tone: .danger, size: .m)))
                .disabled(sourceControlStore.isBusy)
                .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.arenaDiscardBothButton)

                Spacer(minLength: 0)

                Button {
                    Task {
                        await sourceControlStore.applySelectedRaceWinner()
                        modalRouter.dismissSheet()
                    }
                } label: {
                    DSButtonLabel(
                        AppStrings.SourceControl.arenaApplyWinnerButton(manager: languageManager),
                        leadingSymbol: AppSymbols.approveCircle
                    )
                }
                .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
                .disabled(
                    sourceControlStore.isBusy
                        || sourceControlStore.selectedRaceCandidate == nil
                        || raceOutcome.status != .readyForReview
                )
                .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.arenaApplyWinnerButton)
            }
        } else if sourceControlStore.shadowDryRunOutcome != nil {
            HStack(spacing: DSSpacing.md) {
                Button {
                    Task {
                        await sourceControlStore.discardShadowDryRun()
                        modalRouter.dismissSheet()
                    }
                } label: {
                    DSButtonLabel(
                        AppStrings.SourceControl.shadowDiscardButton(manager: languageManager),
                        leadingSymbol: AppSymbols.discardCircle
                    )
                }
                .buttonStyle(.ds(.pill(tone: .danger, size: .m)))
                .disabled(sourceControlStore.isBusy)
                .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.shadowReviewDiscardButton)

                Spacer(minLength: 0)

                Button {
                    Task {
                        await sourceControlStore.applyShadowDryRun()
                        modalRouter.dismissSheet()
                    }
                } label: {
                    DSButtonLabel(
                        AppStrings.SourceControl.shadowApplyButton(manager: languageManager),
                        leadingSymbol: AppSymbols.approveCircle
                    )
                }
                .buttonStyle(.ds(.pill(tone: .accent, size: .m)))
                .disabled(sourceControlStore.isBusy)
                .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.shadowReviewApplyButton)
            }
        }
    }
}

#Preview("Shadow Dry-Run Review") {
    let sourceControl = SourceControlStore.previewMock()
    ShadowDryRunReviewModalWidget()
        .environment(sourceControl)
        .environment(ModalRouter.previewMock())
        .environment(LanguageManager.shared)
        .appAppearanceEnvironment(palette: .warmGraphite, locale: .current)
}
