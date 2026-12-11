// ABOUTME: FeatureSourceControl/DiffViewer/ShadowDryRunArenaHeaderView.swift
// ROLE: Компактный заголовок сравнения двух кандидатов спекулятивной гонки (Arena Comparison) с выбором победителя.
// BOUNDARIES: Чистая SwiftUI-вьюха поверх DesignSystem и Domain; запрещены импорты Engine* и других Feature*-модулей.
// CONTEXT: Встраивается в ShadowDryRunReviewModalWidget для переключения Candidate A/B и показа метрик верификации и судьи.

import DesignSystem
import Domain
import SwiftUI

struct ShadowDryRunArenaHeaderView: View {
    @Environment(\.theme) private var theme

    private let outcome: SpeculativeRaceOutcome
    private let selectedCandidateID: UUID?
    private let languageManager: LanguageManager
    private let onSelectCandidate: (UUID) -> Void

    init(
        outcome: SpeculativeRaceOutcome,
        selectedCandidateID: UUID?,
        languageManager: LanguageManager,
        onSelectCandidate: @escaping (UUID) -> Void
    ) {
        self.outcome = outcome
        self.selectedCandidateID = selectedCandidateID
        self.languageManager = languageManager
        self.onSelectCandidate = onSelectCandidate
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            if outcome.status == .running || outcome.candidates.isEmpty {
                statusPlaceholderCard
            } else {
                candidateSelectorStrip
                if let activeCandidate = outcome.candidate(id: selectedCandidateID) {
                    candidateMetricsCard(activeCandidate)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.arenaHeader)
    }

    private var statusPlaceholderCard: some View {
        DSSurfaceCard(padding: DSSpacing.md) {
            HStack(spacing: DSSpacing.sm) {
                if outcome.status == .running {
                    ProgressView()
                        .controlSize(.small)
                }
                Text(
                    outcome.errorMessage ?? AppStrings.SourceControl.arenaRaceInProgress(manager: languageManager)
                )
                .font(DSTypography.callout)
                .foregroundStyle(outcome.status == .failed ? theme.statusError : theme.textSecondary)
                Spacer(minLength: 0)
            }
        }
    }

    private var candidateSelectorStrip: some View {
        let activeID = outcome.candidate(id: selectedCandidateID)?.id
        return HStack(spacing: DSSpacing.xs) {
            ForEach(outcome.candidates) { candidate in
                let isSelected = candidate.id == activeID
                let isRecommended = candidate.id == outcome.recommendedCandidateID
                Button {
                    onSelectCandidate(candidate.id)
                } label: {
                    HStack(spacing: DSSpacing.xs) {
                        Text(AppStrings.SourceControl.arenaCandidateLabel(candidate.label, manager: languageManager))
                        if isRecommended {
                            DSBadge(
                                text: AppStrings.SourceControl.arenaRecommendedBadge(manager: languageManager),
                                tone: .success
                            )
                        }
                    }
                }
                .buttonStyle(.ds(.pill(
                    tone: isSelected ? .accent : .neutral,
                    size: .s,
                    behavior: DSButtonBehavior(isActive: isSelected)
                )))
                .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.arenaCandidateButton(candidate.label))
            }
            Spacer(minLength: 0)
        }
    }

    private func candidateMetricsCard(_ candidate: SpeculativeRaceCandidateResult) -> some View {
        DSSurfaceCard(padding: DSSpacing.md) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DSSpacing.sm) {
                    primaryBadgesRow(candidate)
                    Spacer(minLength: DSSpacing.xs)
                    deltaAndTokensRow(candidate)
                }
                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    primaryBadgesRow(candidate)
                    deltaAndTokensRow(candidate)
                }
            }
        }
    }

    private func primaryBadgesRow(_ candidate: SpeculativeRaceCandidateResult) -> some View {
        HStack(spacing: DSSpacing.xs) {
            Text(candidate.modelDisplayName)
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
            DSBadge(
                text: AppStrings.SourceControl.arenaVerificationStatusTitle(
                    candidate.verificationStatus,
                    manager: languageManager
                ),
                tone: verificationTone(candidate.verificationStatus)
            )
            if let score = candidate.judgeScore {
                let formattedScore = score.formatted(.percent.precision(.fractionLength(0)))
                DSBadge(
                    text: AppStrings.SourceControl.arenaJudgeLabel(formattedScore, manager: languageManager),
                    tone: .info,
                    isMonospaced: true
                )
            }
        }
    }

    private func deltaAndTokensRow(_ candidate: SpeculativeRaceCandidateResult) -> some View {
        HStack(spacing: DSSpacing.sm) {
            Text(
                AppStrings.SourceControl.arenaDeltaShortSummary(
                    created: candidate.delta.createdCount,
                    modified: candidate.delta.modifiedCount,
                    deleted: candidate.delta.deletedCount,
                    manager: languageManager
                )
            )
            .font(DSTypography.monoCaption)
            .foregroundStyle(theme.textSecondary)

            Text(
                AppStrings.SourceControl.arenaTokensLabel(
                    candidate.totalTokens.formatted(),
                    manager: languageManager
                )
            )
            .font(DSTypography.monoCaption)
            .foregroundStyle(theme.textSecondary)
        }
    }

    private func verificationTone(_ status: SpeculativeRaceVerificationStatus) -> DSTone {
        switch status {
        case .passed:
            .success
        case .failed:
            .danger
        case .skipped:
            .neutral
        }
    }
}
