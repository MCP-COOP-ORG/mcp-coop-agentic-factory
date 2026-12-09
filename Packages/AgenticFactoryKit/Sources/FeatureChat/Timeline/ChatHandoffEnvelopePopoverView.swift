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
            DSHandoffEnvelopeBodyView(
                envelope: loadedEnvelope,
                isLoading: isLoading,
                languageManager: languageManager
            )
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
            tone: chip.status.dsTone
        ) {
            DSBadge(
                text: AppStrings.SquadHandoffs.handoffOutcomeStatus(chip.status, manager: languageManager),
                tone: chip.status.dsTone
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
}

/// Горизонтальная лента интерактивных чипов `#H-N` с общим поповером `ChatHandoffEnvelopePopoverView`.
struct ChatHandoffChipStripView: View {
    @State private var inspectedHandoffID: HandoffID?

    let chips: [HandoffChipProjection]
    let sessionID: UUID?
    let languageManager: LanguageManager

    init(
        chips: [HandoffChipProjection],
        sessionID: UUID?,
        languageManager: LanguageManager = .shared
    ) {
        self.chips = chips
        self.sessionID = sessionID
        self.languageManager = languageManager
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.xs) {
                ForEach(chips) { chip in
                    DSChip(
                        text: chip.headline,
                        codePrefix: chip.id.displayTag,
                        systemImage: AppSymbols.handoffEnvelope,
                        tone: chip.status.dsTone,
                        accessibilityID: AppAccessibilityIDs.Chat.chatHandoffChip(chip.id.rawValue),
                        onTap: {
                            inspectedHandoffID = inspectedHandoffID == chip.id ? nil : chip.id
                        }
                    )
                    .popover(
                        isPresented: Binding(
                            get: { inspectedHandoffID == chip.id },
                            set: { isPresented in
                                if !isPresented, inspectedHandoffID == chip.id {
                                    inspectedHandoffID = nil
                                }
                            }
                        ),
                        arrowEdge: .bottom
                    ) {
                        ChatHandoffEnvelopePopoverView(
                            chip: chip,
                            sessionID: sessionID,
                            languageManager: languageManager
                        )
                    }
                }
            }
        }
    }
}
