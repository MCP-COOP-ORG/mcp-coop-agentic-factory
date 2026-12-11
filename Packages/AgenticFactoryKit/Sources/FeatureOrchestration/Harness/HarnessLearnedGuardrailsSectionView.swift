// ABOUTME: FeatureOrchestration/Harness/HarnessLearnedGuardrailsSectionView.swift
// ROLE: Секция управления эпизодическими уроками проекта (Learned Guardrails) в пульте Harness Control Deck.
// BOUNDARIES: Чистый SwiftUI View поверх DesignSystem и OrchestrationStore; запрещены прямые вызовы Engine* и дисковый I/O.
// CONTEXT: Отображает очередь кандидатов (.pendingReview) и подтверждённые правила (.active) с кнопками Approve, Dismiss и Delete.

import DesignSystem
import Domain
import PresentationState
import SwiftUI

/// Зона управления эпизодическими уроками проекта с очередью Write Admission (`.pendingReview`) и активными правилами.
struct HarnessLearnedGuardrailsSectionView: View {
    private enum Tokens {
        static let titleLineLimit = 1
        static let ruleLineLimit = 2
        static let counterVerticalPadding: CGFloat = 2
    }

    @Environment(\.theme) private var theme
    @Environment(OrchestrationStore.self) private var orchestrationStore
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    var body: some View {
        let pending = orchestrationStore.harnessState.pendingProjectLessons
        let active = orchestrationStore.harnessState.activeProjectLessons
        let dismissed = orchestrationStore.harnessState.dismissedProjectLessons
        let visibleLessons = pending + active + dismissed

        DSSurfaceCard(padding: DSSpacing.md) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                headerRow(pendingCount: pending.count, activeCount: active.count)

                Text(AppStrings.HarnessDeck.learnedGuardrailsDescription(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                if visibleLessons.isEmpty {
                    emptyStateRow
                } else {
                    VStack(alignment: .leading, spacing: DSSpacing.xs) {
                        ForEach(visibleLessons) { lesson in
                            lessonRow(lesson)
                        }
                    }
                }
            }
        }
        .task(id: orchestrationStore.activeSessionID) {
            await orchestrationStore.refreshProjectLessons()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.learnedGuardrailsZone)
    }

    private func headerRow(pendingCount: Int, activeCount: Int) -> some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: AppSymbols.learnedGuardrail)
                .font(.system(size: DSControlMetrics.barIconSize, weight: .semibold))
                .foregroundStyle(theme.accentPrimary)

            Text(AppStrings.HarnessDeck.learnedGuardrailsTitle(manager: languageManager))
                .font(DSTypography.sectionTitle)
                .foregroundStyle(theme.textPrimary)
                .lineLimit(Tokens.titleLineLimit)
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

            if pendingCount > 0 {
                counterPill(
                    text: AppStrings.HarnessDeck.learnedGuardrailsPendingBadge(pendingCount, manager: languageManager),
                    tone: .warning
                )
            }
            if activeCount > 0 {
                counterPill(
                    text: AppStrings.HarnessDeck.learnedGuardrailsActiveBadge(activeCount, manager: languageManager),
                    tone: .success
                )
            }

            autoInjectToggleButton
        }
    }

    private var autoInjectToggleButton: some View {
        let isEnabled = orchestrationStore.harnessState.isLearnedGuardrailsInjectionEnabled
        return Button {
            orchestrationStore.setLearnedGuardrailsInjectionEnabled(!isEnabled)
        } label: {
            DSButtonLabel(
                AppStrings.HarnessDeck.learnedGuardrailsAutoInject(manager: languageManager),
                leadingSymbol: isEnabled ? AppSymbols.approveCircle : AppSymbols.steeringDefault
            )
        }
        .buttonStyle(.ds(.pill(
            tone: isEnabled ? .accent : .neutral,
            size: .s,
            behavior: DSButtonBehavior(
                isActive: isEnabled,
                tooltip: AppStrings.HarnessDeck.learnedGuardrailsAutoInjectTooltip(
                    isEnabled: isEnabled,
                    manager: languageManager
                )
            )
        )))
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.learnedGuardrailsAutoInjectToggle)
    }

    private func counterPill(text: String, tone: DSTone) -> some View {
        Text(text)
            .font(DSTypography.monoMicro)
            .lineLimit(Tokens.titleLineLimit)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(theme.toneColor(for: tone))
            .padding(.horizontal, DSSpacing.xs)
            .padding(.vertical, Tokens.counterVerticalPadding)
            .background(
                RoundedRectangle(cornerRadius: DSRadius.xs, style: .continuous)
                    .fill(theme.subtleFillColor(for: tone))
            )
    }

    private var emptyStateRow: some View {
        HStack(spacing: DSSpacing.xs) {
            Image(systemName: AppSymbols.learnedGuardrail)
                .font(.system(size: DSControlMetrics.barIconSize, weight: .regular))
                .foregroundStyle(theme.textMuted)
            Text(AppStrings.HarnessDeck.learnedGuardrailsEmpty(manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textMuted)
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, DSSpacing.xs)
    }

    private func lessonRow(_ lesson: ProjectLessonRecord) -> some View {
        let statusTone = tone(for: lesson.status)
        let isDismissed = lesson.status == .dismissed

        return VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            HStack(spacing: DSSpacing.xs) {
                Circle()
                    .fill(theme.toneColor(for: statusTone))
                    .frame(width: DSSpacing.sm, height: DSSpacing.sm)

                Text(lesson.title)
                    .font(DSTypography.bodyMedium)
                    .foregroundStyle(isDismissed ? theme.textMuted : theme.textPrimary)
                    .lineLimit(Tokens.titleLineLimit)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                if isDismissed {
                    counterPill(
                        text: AppStrings.HarnessDeck.learnedGuardrailsDismissedBadge(manager: languageManager),
                        tone: .neutral
                    )
                }

                rowActions(for: lesson)
            }

            Text(lesson.guardrailRule)
                .font(DSTypography.monoCaption)
                .foregroundStyle(isDismissed ? theme.textMuted : theme.textSecondary)
                .lineLimit(Tokens.ruleLineLimit)
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

            metadataLine(for: lesson)
        }
        .padding(DSSpacing.sm)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(theme.surfaceInput)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(theme.subtleBorderColor(for: statusTone), lineWidth: DSStroke.subtle)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.learnedGuardrailRow(lesson.id))
    }

    private func tone(for status: LessonAdmissionStatus) -> DSTone {
        switch status {
        case .pendingReview: .warning
        case .active: .success
        case .dismissed: .neutral
        }
    }

    private func metadataLine(for lesson: ProjectLessonRecord) -> some View {
        let sourceText = AppStrings.HarnessDeck.learnedGuardrailsSourceTitle(
            lesson.source,
            manager: languageManager
        )
        let moduleText = lesson.scopedModuleIDs.joined(separator: HarnessTokens.commaSeparator)
        let combined = moduleText.isEmpty ? sourceText : "\(sourceText)\(HarnessTokens.toolTargetSeparator)\(moduleText)"

        return Text(combined)
            .font(DSTypography.monoMicro)
            .foregroundStyle(theme.textMuted)
            .lineLimit(Tokens.titleLineLimit)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }

    private func rowActions(for lesson: ProjectLessonRecord) -> some View {
        HStack(spacing: DSSpacing.xs) {
            switch lesson.status {
            case .pendingReview:
                approveButton(for: lesson, isRestore: false)
                dismissButton(for: lesson)
            case .active:
                dismissButton(for: lesson)
                deleteButton(for: lesson)
            case .dismissed:
                approveButton(for: lesson, isRestore: true)
                deleteButton(for: lesson)
            }
        }
    }

    private func approveButton(for lesson: ProjectLessonRecord, isRestore: Bool) -> some View {
        let title = isRestore
            ? AppStrings.HarnessDeck.learnedGuardrailsRestore(manager: languageManager)
            : AppStrings.HarnessDeck.learnedGuardrailsApprove(manager: languageManager)
        return Button {
            Task {
                await orchestrationStore.approveProjectLesson(id: lesson.id)
            }
        } label: {
            DSButtonLabel(title, leadingSymbol: AppSymbols.approveCircle)
        }
        .buttonStyle(.ds(.pill(
            tone: isRestore ? .neutral : .accent,
            size: .s,
            behavior: DSButtonBehavior(tooltip: title)
        )))
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.learnedGuardrailApproveButton(lesson.id))
    }

    private func dismissButton(for lesson: ProjectLessonRecord) -> some View {
        Button {
            Task {
                await orchestrationStore.dismissProjectLesson(id: lesson.id)
            }
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.discardCircle)
        }
        .buttonStyle(.ds(.bare(
            tone: .neutral,
            size: .s,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.HarnessDeck.learnedGuardrailsDismiss(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.learnedGuardrailDismissButton(lesson.id))
    }

    private func deleteButton(for lesson: ProjectLessonRecord) -> some View {
        Button {
            Task {
                await orchestrationStore.deleteProjectLesson(id: lesson.id)
            }
        } label: {
            DSButtonLabel(leadingSymbol: AppSymbols.trash)
        }
        .buttonStyle(.ds(.bare(
            tone: .danger,
            size: .s,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.HarnessDeck.learnedGuardrailsDelete(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.Orchestration.learnedGuardrailDeleteButton(lesson.id))
    }
}
