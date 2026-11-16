// ABOUTME: Modal review widget for speculative APFS Copy-on-Write shadow dry-run outcomes.
// ROLE: Presents command execution output, file delta summary, optional diff preview, and Apply/Discard actions.
// BOUNDARIES: Pure SwiftUI view reading SourceControlStore and ModalRouter from @Environment.
// CONTEXT: Presented by ModalRouter for .shadowDryRunReview(sessionID:) destination.

import DesignSystem
import Domain
import PresentationState
package import SwiftUI

private enum Metrics {
    static let modalWidth: CGFloat = 780
    static let bodyHeight: CGFloat = 460
    static let outputMaxHeight: CGFloat = 140
}

private enum Symbols {
    static let apply = "checkmark.circle"
    static let discard = "xmark.circle"
}

package struct ShadowDryRunReviewModalWidget: View {
    private let sessionID: UUID

    @Environment(SourceControlStore.self) private var sourceControlStore
    @Environment(ModalRouter.self) private var modalRouter
    @Environment(\.theme) private var theme
    @Environment(LanguageManager.self) private var injectedLanguageManager: LanguageManager?

    package init(sessionID: UUID) {
        self.sessionID = sessionID
    }

    private var languageManager: LanguageManager {
        injectedLanguageManager ?? .shared
    }

    package var body: some View {
        DSModalFrame(
            title: AppStrings.SourceControl.shadowBannerTitle(manager: languageManager),
            systemImage: AppSymbols.sparkles,
            tone: .info,
            width: Metrics.modalWidth,
            closeTooltip: AppStrings.SourceControl.diffCloseTooltip(manager: languageManager),
            accessibilityID: AppAccessibilityIDs.SourceControl.shadowReviewModal,
            closeAccessibilityID: AppAccessibilityIDs.SourceControl.shadowReviewCloseButton,
            onClose: {
                modalRouter.dismissSheet()
            },
            content: {
                modalContent
                    .frame(height: Metrics.bodyHeight)
            },
            footer: {
                modalFooter
            }
        )
    }

    @ViewBuilder
    private var modalContent: some View {
        if let outcome = sourceControlStore.shadowDryRunOutcome {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    summaryCard(outcome: outcome)
                    outputCard(executionResult: outcome.executionResult)
                    affectedPathsCard(delta: outcome.delta)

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
                .padding(DSSpacing.md)
            }
            .background(theme.surfaceContent)
        } else {
            DSEmptyState(
                systemImage: AppSymbols.sparkles,
                title: AppStrings.SourceControl.shadowNoOutcomeTitle(manager: languageManager)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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

    @ViewBuilder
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
        if sourceControlStore.shadowDryRunOutcome != nil {
            HStack(spacing: DSSpacing.sm) {
                DSButton(
                    title: AppStrings.SourceControl.shadowDiscardButton(manager: languageManager),
                    leadingSymbol: Symbols.discard,
                    variant: .destructive,
                    size: .regular,
                    isLoading: sourceControlStore.isBusy,
                    accessibilityID: AppAccessibilityIDs.SourceControl.shadowReviewDiscardButton
                ) {
                    Task {
                        await sourceControlStore.discardShadowDryRun()
                        modalRouter.dismissSheet()
                    }
                }

                Spacer(minLength: 0)

                DSButton(
                    title: AppStrings.SourceControl.shadowApplyButton(manager: languageManager),
                    leadingSymbol: Symbols.apply,
                    variant: .primary,
                    size: .regular,
                    isLoading: sourceControlStore.isBusy,
                    accessibilityID: AppAccessibilityIDs.SourceControl.shadowReviewApplyButton
                ) {
                    Task {
                        await sourceControlStore.applyShadowDryRun()
                        modalRouter.dismissSheet()
                    }
                }
            }
        }
    }
}

#Preview("Shadow Dry-Run Review") {
    let sourceControl = SourceControlStore.previewMock()
    ShadowDryRunReviewModalWidget(
        sessionID: sourceControl.activeSessionID ?? UUID()
    )
    .environment(sourceControl)
    .environment(ModalRouter.previewMock())
    .environment(LanguageManager.shared)
    .appAppearanceEnvironment(palette: .warmGraphite, locale: .current)
}
