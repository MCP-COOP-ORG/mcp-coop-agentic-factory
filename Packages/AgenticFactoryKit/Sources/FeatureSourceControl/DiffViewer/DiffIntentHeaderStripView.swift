// ABOUTME: FeatureSourceControl/DiffViewer/DiffIntentHeaderStripView.swift
// ROLE: Компактные кнопки контекста (#H-N / .context/) и возврата правок автору в заголовке Diff Viewer.
// BOUNDARIES: Чистый SwiftUI-виджет поверх Domain и DesignSystem; не импортирует Engine* и другие Feature*-модули.
// CONTEXT: Встраивается в заголовок MultiFileDiffViewerModalWidget и ShadowDryRunReviewModalWidget с поповером по клику.

import DesignSystem
import Domain
import SwiftUI

/// Компактная группа кнопок архитектурного контекста (`#H-N`, `.context/`) и возврата фидбэка автору.
struct DiffIntentHeaderStripView: View {
    private enum Tokens {
        static let countSeparator = " · "
    }

    @State private var isContextPopoverPresented = false
    @State private var isRejectPopoverPresented = false

    private let metadata: DiffIntentMetadata
    private let relativePath: String?
    private let languageManager: LanguageManager
    private let onRejectFeedback: ((DiffHunkRejectionFeedback) -> Void)?

    init(
        metadata: DiffIntentMetadata,
        relativePath: String?,
        languageManager: LanguageManager,
        onRejectFeedback: ((DiffHunkRejectionFeedback) -> Void)? = nil
    ) {
        self.metadata = metadata
        self.relativePath = relativePath
        self.languageManager = languageManager
        self.onRejectFeedback = onRejectFeedback
    }

    private var canonicalPath: String? {
        relativePath.map(ContextSteeringScope.canonicalRelativePath)
    }

    private var resolvedAttribution: DiffFileAttribution? {
        if let relativePath {
            return metadata.attribution(for: relativePath)
        }
        return aggregateAttribution()
    }

    private var hasUntrackedBadge: Bool {
        if let canonicalPath {
            return metadata.impact.untrackedRelativePaths.contains(canonicalPath)
        }
        return !metadata.impact.untrackedRelativePaths.isEmpty
    }

    private var impactNodesCount: Int {
        metadata.impact.affectedModuleIDs.count + metadata.impact.affectedContractIDs.count
    }

    private var hasContextDetails: Bool {
        resolvedAttribution != nil || impactNodesCount > 0 || hasUntrackedBadge
    }

    private var contextButtonTitle: String {
        if let latestTag = resolvedAttribution?.handoffIDs.last?.displayTag {
            return impactNodesCount > 0
                ? "\(latestTag)\(Tokens.countSeparator)\(impactNodesCount)"
                : latestTag
        }
        if impactNodesCount > 0 {
            let base = AppStrings.SourceControl.diffIntentContextButton(manager: languageManager)
            return "\(base)\(Tokens.countSeparator)\(impactNodesCount)"
        }
        return relativePath == nil
            ? AppStrings.SourceControl.diffIntentUntrackedCount(
                metadata.impact.untrackedRelativePaths.count,
                manager: languageManager
            )
            : AppStrings.SourceControl.diffIntentUntrackedBadge(manager: languageManager)
    }

    private var contextButtonSymbol: String {
        if resolvedAttribution != nil {
            return AppSymbols.handoffEnvelope
        }
        if impactNodesCount == 0, hasUntrackedBadge {
            return AppSymbols.statusWarning
        }
        return AppSymbols.contextGraph
    }

    private var contextButtonTone: DSTone {
        if let status = resolvedAttribution?.latestStatus {
            return status.dsTone
        }
        return hasUntrackedBadge && impactNodesCount == 0 ? .warning : .info
    }

    var body: some View {
        if hasContextDetails || (relativePath != nil && onRejectFeedback != nil) {
            HStack(spacing: DSSpacing.xs) {
                if hasContextDetails {
                    contextTriggerButton
                }
                if let relativePath, let onRejectFeedback {
                    rejectFeedbackButton(relativePath: relativePath, onSubmit: onRejectFeedback)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.diffIntentHeaderStrip)
        }
    }

    private var contextTriggerButton: some View {
        Button {
            isContextPopoverPresented.toggle()
        } label: {
            DSButtonLabel(contextButtonTitle, leadingSymbol: contextButtonSymbol)
        }
        .buttonStyle(.ds(.pill(
            tone: contextButtonTone,
            size: .s,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.SourceControl.diffIntentContextTooltip(manager: languageManager)
            )
        )))
        .popover(isPresented: $isContextPopoverPresented, arrowEdge: .bottom) {
            DiffIntentContextPopoverView(
                metadata: metadata,
                attribution: resolvedAttribution,
                relativePath: relativePath,
                hasUntrackedBadge: hasUntrackedBadge,
                languageManager: languageManager
            )
        }
    }

    private func rejectFeedbackButton(
        relativePath: String,
        onSubmit: @escaping (DiffHunkRejectionFeedback) -> Void
    ) -> some View {
        Button {
            isRejectPopoverPresented.toggle()
        } label: {
            DSButtonLabel(
                AppStrings.SourceControl.diffIntentRejectButton(manager: languageManager),
                leadingSymbol: AppSymbols.diffRejectFeedback
            )
        }
        .buttonStyle(.ds(.pill(
            tone: .danger,
            size: .s,
            behavior: DSButtonBehavior(
                tooltip: AppStrings.SourceControl.diffIntentRejectTooltip(manager: languageManager)
            )
        )))
        .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.diffIntentRejectButton)
        .popover(isPresented: $isRejectPopoverPresented, arrowEdge: .bottom) {
            DiffRejectFeedbackPopoverView(
                relativePath: relativePath,
                handoffCode: resolvedAttribution?.handoffIDs.last?.displayTag,
                affectedModuleIDs: metadata.impact.affectedModuleIDs,
                languageManager: languageManager,
                onCancel: { isRejectPopoverPresented = false },
                onSubmit: { feedback in
                    isRejectPopoverPresented = false
                    onSubmit(feedback)
                }
            )
        }
    }

    private func aggregateAttribution() -> DiffFileAttribution? {
        let orderedKeys = metadata.attributionsByPath.keys.sorted()
        guard !orderedKeys.isEmpty else { return nil }
        var seenHandoffs: Set<HandoffID> = []
        var handoffIDs: [HandoffID] = []
        var seenRoles: Set<String> = []
        var roleSlugs: [String] = []
        var latestEntry: DiffFileAttribution?
        var latestSequence = Int.min
        for key in orderedKeys {
            guard let entry = metadata.attributionsByPath[key] else { continue }
            for handoffID in entry.handoffIDs where seenHandoffs.insert(handoffID).inserted {
                handoffIDs.append(handoffID)
            }
            for role in entry.authorRoleSlugs where seenRoles.insert(role).inserted {
                roleSlugs.append(role)
            }
            if let maxSeq = entry.handoffIDs.map(\.sequenceNumber).max(), maxSeq > latestSequence {
                latestSequence = maxSeq
                latestEntry = entry
            }
        }
        handoffIDs.sort { $0.sequenceNumber < $1.sequenceNumber }
        guard !handoffIDs.isEmpty else { return nil }
        return DiffFileAttribution(
            handoffIDs: handoffIDs,
            authorRoleSlugs: roleSlugs,
            latestStatus: latestEntry?.latestStatus,
            latestHeadline: latestEntry?.latestHeadline
        )
    }
}

private struct DiffIntentContextPopoverView: View {
    private enum Tokens {
        static let commaSeparator = ", "
        static let itemLineLimit = 2
    }

    @Environment(\.theme) private var theme

    let metadata: DiffIntentMetadata
    let attribution: DiffFileAttribution?
    let relativePath: String?
    let hasUntrackedBadge: Bool
    let languageManager: LanguageManager

    var body: some View {
        DSPopoverContainer(width: DSControlMetrics.popoverInspectorWidth, spacing: DSSpacing.sm) {
            DSPopoverHeader(
                systemImage: AppSymbols.contextGraph,
                title: AppStrings.SourceControl.diffIntentContextPopoverTitle(manager: languageManager),
                subtitle: relativePath,
                tone: .info
            )

            DSAdaptivePopoverScrollView(
                maxHeight: DSControlMetrics.popoverMaxBodyHeight,
                spacing: DSSpacing.sm
            ) {
                if let attribution {
                    attributionSection(attribution)
                }
                if !metadata.impact.affectedModuleIDs.isEmpty {
                    impactListSection(
                        title: AppStrings.SourceControl.diffIntentModulesHeader(
                            metadata.impact.affectedModuleIDs.count,
                            manager: languageManager
                        ),
                        systemImage: AppSymbols.contextGraph,
                        tone: .info,
                        items: metadata.impact.affectedModuleIDs
                    )
                }
                if !metadata.impact.affectedContractIDs.isEmpty {
                    impactListSection(
                        title: AppStrings.SourceControl.diffIntentContractsHeader(
                            metadata.impact.affectedContractIDs.count,
                            manager: languageManager
                        ),
                        systemImage: AppSymbols.shieldCheck,
                        tone: .accent,
                        items: metadata.impact.affectedContractIDs
                    )
                }
                if hasUntrackedBadge {
                    untrackedSection
                }
            }
        }
    }

    private func attributionSection(_ attribution: DiffFileAttribution) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            HStack(spacing: DSSpacing.xs) {
                ForEach(attribution.handoffIDs, id: \.id) { handoffID in
                    DSBadge(
                        text: handoffID.displayTag,
                        systemImage: AppSymbols.handoffEnvelope,
                        tone: attribution.latestStatus?.dsTone ?? .accent,
                        isMonospaced: true
                    )
                }
                if !attribution.authorRoleSlugs.isEmpty {
                    DSBadge(
                        text: attribution.authorRoleSlugs.joined(separator: Tokens.commaSeparator),
                        tone: .neutral,
                        isMonospaced: true
                    )
                }
            }

            if let status = attribution.latestStatus {
                HStack(spacing: DSSpacing.xs) {
                    Image(systemName: status.dsSymbol)
                        .font(.system(size: DSControlMetrics.buttonSizeS, weight: .semibold))
                        .foregroundStyle(theme.toneColor(for: status.dsTone))
                    Text(AppStrings.SquadHandoffs.handoffOutcomeStatus(status, manager: languageManager))
                        .font(DSTypography.captionMedium)
                        .foregroundStyle(theme.toneColor(for: status.dsTone))
                }
            }

            if let headline = attribution.latestHeadline, !headline.isEmpty {
                Text(headline)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func impactListSection(
        title: String,
        systemImage: String,
        tone: DSTone,
        items: [String]
    ) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            HStack(spacing: DSSpacing.xs) {
                Image(systemName: systemImage)
                    .font(.system(size: DSControlMetrics.buttonSizeS, weight: .semibold))
                    .foregroundStyle(theme.toneColor(for: tone))
                Text(title)
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textPrimary)
            }

            ForEach(items, id: \.self) { item in
                Text(item)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(Tokens.itemLineLimit)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
        }
    }

    private var untrackedSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            let label = relativePath == nil
                ? AppStrings.SourceControl.diffIntentUntrackedCount(
                    metadata.impact.untrackedRelativePaths.count,
                    manager: languageManager
                )
                : AppStrings.SourceControl.diffIntentUntrackedBadge(manager: languageManager)
            DSBadge(
                text: label,
                systemImage: AppSymbols.statusWarning,
                tone: .warning,
                accessibilityID: AppAccessibilityIDs.SourceControl.diffIntentUntrackedBadge
            )
            Text(AppStrings.SourceControl.diffIntentUntrackedTooltip(manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if relativePath == nil {
                ForEach(metadata.impact.untrackedRelativePaths, id: \.self) { path in
                    Text(path)
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.textMuted)
                        .lineLimit(Tokens.itemLineLimit)
                        .truncationMode(.middle)
                }
            }
        }
    }
}

private struct DiffRejectFeedbackPopoverView: View {
    @Environment(\.theme) private var theme
    @State private var commentDraft = ""

    let relativePath: String
    let handoffCode: String?
    let affectedModuleIDs: [String]
    let languageManager: LanguageManager
    let onCancel: () -> Void
    let onSubmit: (DiffHunkRejectionFeedback) -> Void

    private var trimmedComment: String {
        commentDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        DSPopoverContainer(width: DSControlMetrics.popoverInspectorWidth, spacing: DSSpacing.sm) {
            DSPopoverHeader(
                systemImage: AppSymbols.diffRejectFeedback,
                title: AppStrings.SourceControl.diffIntentRejectPopoverTitle(manager: languageManager),
                tone: .danger
            )

            HStack(spacing: DSSpacing.xs) {
                if let handoffCode {
                    DSBadge(text: handoffCode, tone: .accent, isMonospaced: true)
                }
                Text(relativePath)
                    .font(DSTypography.monoCaption)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            DSTextField(
                placeholder: AppStrings.SourceControl.diffIntentRejectPlaceholder(manager: languageManager),
                text: $commentDraft,
                accessibilityID: AppAccessibilityIDs.SourceControl.diffIntentRejectField,
                onSubmit: submitFeedback
            )

            HStack(spacing: DSSpacing.md) {
                Spacer(minLength: 0)

                Button(action: onCancel) {
                    DSButtonLabel(AppStrings.SourceControl.revertAllCancelAction(manager: languageManager))
                }
                .buttonStyle(.ds(.pill(tone: .neutral, size: .m)))
                .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.diffIntentRejectCancelButton)

                Button(action: submitFeedback) {
                    DSButtonLabel(AppStrings.SourceControl.diffIntentRejectSubmitButton(manager: languageManager))
                }
                .buttonStyle(.ds(.pill(tone: .danger, size: .m)))
                .disabled(trimmedComment.isEmpty)
                .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.diffIntentRejectSubmitButton)
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.SourceControl.diffIntentRejectPopover)
    }

    private func submitFeedback() {
        let comment = trimmedComment
        guard !comment.isEmpty else { return }
        commentDraft = ""
        onSubmit(
            DiffHunkRejectionFeedback(
                relativePath: relativePath,
                userComment: comment,
                handoffCode: handoffCode,
                affectedModuleIDs: affectedModuleIDs
            )
        )
    }
}
