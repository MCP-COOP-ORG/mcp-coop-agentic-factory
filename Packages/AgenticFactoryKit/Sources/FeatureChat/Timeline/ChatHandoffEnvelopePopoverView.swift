// ABOUTME: FeatureChat/Timeline/ChatHandoffEnvelopePopoverView.swift
// ROLE: Поповер детального просмотра хэндоффа #H-N с ленивой загрузкой полного HandoffEnvelope через DiagnosticsStore.
// BOUNDARIES: Чистое SwiftUI-представление на базе DSPopoverContainer; запрещены прямые вызовы Engine* и чтение JSONL.
// CONTEXT: Открывается при клике на чип #H-N в ленте чата или на артефакт хэндоффа в DiagnosticsArtifactsWidget.

package import DesignSystem
package import Domain
package import PresentationState
package import SwiftUI

/// Поповер паспорта хэндоффа `#H-N` с ленивой дозагрузкой полного конверта `HandoffEnvelope`.
package struct ChatHandoffEnvelopePopoverView: View {
    private enum Tokens {
        static let maxAnchorsVisible = 6
        static let maxRisksVisible = 6
        static let maxFilesVisible = 6
        static let linePrefix = "#L"
    }

    @Environment(\.theme) private var theme
    @Environment(DiagnosticsStore.self) private var injectedDiagnosticsStore: DiagnosticsStore?

    @State private var isLoading = false

    package let chip: HandoffChipProjection
    package let sessionID: UUID?
    package let languageManager: LanguageManager

    package init(
        chip: HandoffChipProjection,
        sessionID: UUID? = nil,
        languageManager: LanguageManager = .shared
    ) {
        self.chip = chip
        self.sessionID = sessionID
        self.languageManager = languageManager
    }

    private var loadedEnvelope: HandoffEnvelope? {
        injectedDiagnosticsStore?.loadedHandoffEnvelopesByID[chip.id]
    }

    package var body: some View {
        DSPopoverContainer(
            width: DSControlMetrics.popoverInspectorWidth,
            spacing: DSSpacing.sm,
            surface: .nativeGlass
        ) {
            headerSection
            routingSection
            countsRow
            DSDivider()
            envelopeBodySection
        }
        .task(id: chip.id) {
            guard let diagnosticsStore = injectedDiagnosticsStore else { return }
            isLoading = true
            defer { isLoading = false }
            await diagnosticsStore.loadHandoffEnvelopeIfNeeded(
                handoffID: chip.id,
                sessionID: sessionID
            )
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.chatHandoffPopover)
    }

    private var headerSection: some View {
        DSPopoverHeader(
            systemImage: AppSymbols.handoffEnvelope,
            title: chip.id.displayTag,
            subtitle: chip.headline,
            tone: chip.status.chatTone
        ) {
            DSBadge(
                text: AppStrings.SquadHandoffs.handoffOutcomeStatus(chip.status, manager: languageManager),
                tone: chip.status.chatTone
            )
        }
    }

    private var routingSection: some View {
        let recipientText = chip.recipientAgentID?.displayLabel
            ?? AppStrings.SquadHandoffs.chipBroadcastRecipient(manager: languageManager)
        return HStack(spacing: DSSpacing.sm) {
            DSBadge(
                text: "\(AppStrings.SquadHandoffs.chipAuthorLabel(manager: languageManager)): \(chip.authorAgentID.displayLabel)",
                tone: .neutral,
                isMonospaced: true
            )
            DSBadge(
                text: "\(AppStrings.SquadHandoffs.chipRecipientLabel(manager: languageManager)): \(recipientText)",
                tone: .info,
                isMonospaced: true
            )
            Spacer(minLength: .zero)
        }
    }

    private var countsRow: some View {
        let anchorCount = loadedEnvelope?.exactAnchors.count ?? chip.anchorCount
        let riskCount = loadedEnvelope?.openRisks.count ?? chip.openRiskCount
        return HStack(spacing: DSSpacing.xs) {
            DSBadge(
                text: AppStrings.SquadHandoffs.chipAnchorsCount(anchorCount, manager: languageManager),
                tone: .neutral,
                isMonospaced: true
            )
            DSBadge(
                text: AppStrings.SquadHandoffs.chipOpenRisksCount(riskCount, manager: languageManager),
                tone: riskCount > 0 ? .warning : .neutral,
                isMonospaced: true
            )
            if let envelope = loadedEnvelope, !envelope.modifiedRelativePaths.isEmpty {
                DSBadge(
                    text: AppStrings.SquadHandoffs.chipModifiedFilesCount(
                        envelope.modifiedRelativePaths.count,
                        manager: languageManager
                    ),
                    tone: .accent,
                    isMonospaced: true
                )
            }
            Spacer(minLength: .zero)
        }
    }

    @ViewBuilder
    private var envelopeBodySection: some View {
        if let envelope = loadedEnvelope {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                Text(envelope.summary)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if !envelope.exactAnchors.isEmpty {
                    anchorsSection(envelope.exactAnchors)
                }

                if !envelope.openRisks.isEmpty {
                    risksSection(envelope.openRisks)
                }

                if !envelope.modifiedRelativePaths.isEmpty {
                    modifiedFilesSection(envelope.modifiedRelativePaths)
                }
            }
        } else if isLoading {
            HStack(spacing: DSSpacing.xs) {
                ProgressView()
                    .controlSize(.small)
                Text(AppStrings.SquadHandoffs.chipBodyLoading(manager: languageManager))
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.textSecondary)
            }
        } else {
            Text(AppStrings.SquadHandoffs.chipBodyUnavailable(manager: languageManager))
                .font(DSTypography.caption)
                .foregroundStyle(theme.textMuted)
        }
    }

    private func anchorsSection(_ anchors: [HandoffExactAnchor]) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            ForEach(Array(anchors.prefix(Tokens.maxAnchorsVisible).enumerated()), id: \.offset) { _, anchor in
                Text(formatAnchor(anchor))
                    .font(DSTypography.monoMicro)
                    .foregroundStyle(theme.accentPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }

    private func risksSection(_ risks: [String]) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            ForEach(Array(risks.prefix(Tokens.maxRisksVisible).enumerated()), id: \.offset) { _, risk in
                Text(risk)
                    .font(DSTypography.caption)
                    .foregroundStyle(theme.statusWarning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func modifiedFilesSection(_ paths: [String]) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            Text(AppStrings.SquadHandoffs.chipModifiedFilesHeader(manager: languageManager))
                .font(DSTypography.captionMedium)
                .foregroundStyle(theme.textSecondary)

            ForEach(paths.prefix(Tokens.maxFilesVisible), id: \.self) { path in
                Text(path)
                    .font(DSTypography.monoMicro)
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }

    private func formatAnchor(_ anchor: HandoffExactAnchor) -> String {
        if let start = anchor.startLine, let end = anchor.endLine {
            return "\(anchor.relativePath)\(Tokens.linePrefix)\(start)-\(end)"
        }
        if let start = anchor.startLine {
            return "\(anchor.relativePath)\(Tokens.linePrefix)\(start)"
        }
        return anchor.relativePath
    }
}

private extension HandoffOutcomeStatus {
    var chatTone: DSTone {
        switch self {
        case .completed: .success
        case .partial: .warning
        case .architecturalBlocker: .danger
        }
    }
}
