// ABOUTME: FeatureChat/Timeline/ChatToolAndDirectiveCardsView.swift
// ROLE: Компактный аккордеон шагов инструментов/хуков и интерактивные карточки /grill-me и /learn в ленте чата.
// BOUNDARIES: Чистые SwiftUI-вьюхи поверх DesignSystem без бизнес-логики и прямых обращений к рантайму.
// CONTEXT: spec/swift6-modular-architecture-sdd.md (Раздел 6, FeatureChat)

import DesignSystem
import Domain
import SwiftUI

private enum CardSymbols {
    static let terminal = "terminal"
    static let globe = "globe"
    static let wrench = "wrench.and.screwdriver"
    static let sparkle = "wand.and.stars"
    static let copy = "doc.on.doc"
}

struct ChatStepsAccordionView: View {
    let hookSteps: [ConversationAgentStepItem]
    let executionSteps: [ConversationAgentStepItem]
    let turnID: UUID
    let languageManager: LanguageManager

    @Environment(\.theme) private var theme
    @State private var isExpanded = false

    private var allSteps: [ConversationAgentStepItem] {
        hookSteps + executionSteps
    }

    private var totalDurationMs: Int {
        allSteps.compactMap(\.durationMilliseconds).reduce(0, +)
    }

    var body: some View {
        if !allSteps.isEmpty {
            VStack(alignment: .leading, spacing: DSSpacing.xs) {
                Button {
                    withAnimation(DSAnimation.micro) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: DSSpacing.sm) {
                        Image(systemName: isExpanded ? AppSymbols.chevronDown : AppSymbols.chevronRight)
                            .font(DSTypography.caption)
                            .foregroundStyle(theme.textMuted)
                        Image(systemName: summarySymbol)
                            .font(DSTypography.caption)
                            .foregroundStyle(summaryToneColor)
                        Text(summaryTitle)
                            .font(DSTypography.captionMedium)
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                        Spacer(minLength: DSSpacing.xs)
                        if totalDurationMs > 0 {
                            Text(formattedDuration(ms: totalDurationMs))
                                .font(DSTypography.monoCaption)
                                .foregroundStyle(theme.textMuted)
                        }
                    }
                    .padding(.horizontal, DSSpacing.sm)
                    .padding(.vertical, DSSpacing.xs)
                    .background(theme.surfaceInput)
                    .clipShape(RoundedRectangle(cornerRadius: DSRadius.sm))
                    .overlay(
                        RoundedRectangle(cornerRadius: DSRadius.sm)
                            .stroke(theme.borderSubtle, lineWidth: DSStroke.subtle)
                    )
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .pointingHandCursor()
                .accessibilityIdentifier(AppAccessibilityIDs.Chat.stepsAccordion(turnID))

                if isExpanded {
                    VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                        ForEach(allSteps) { step in
                            stepRow(step)
                        }
                    }
                    .padding(DSSpacing.sm)
                    .background(theme.surfaceInput)
                    .clipShape(RoundedRectangle(cornerRadius: DSRadius.sm))
                    .overlay(
                        RoundedRectangle(cornerRadius: DSRadius.sm)
                            .stroke(theme.borderSubtle, lineWidth: DSStroke.subtle)
                    )
                }
            }
        }
    }

    private func stepRow(_ step: ConversationAgentStepItem) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            HStack(spacing: DSSpacing.xs) {
                Image(systemName: symbol(for: step))
                    .font(DSTypography.caption)
                    .foregroundStyle(color(for: step.status))
                    .frame(width: DSControlMetrics.iconSlot)

                Text(title(for: step))
                    .font(DSTypography.captionMedium)
                    .foregroundStyle(theme.textPrimary)

                if let target = step.targetLabel, !target.isEmpty {
                    Text(target)
                        .font(DSTypography.monoCaption)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer(minLength: DSSpacing.xs)

                if let duration = step.durationMilliseconds, duration > 0 {
                    Text(formattedDuration(ms: duration))
                        .font(DSTypography.monoMicro)
                        .foregroundStyle(theme.textMuted)
                }
            }

            if let detail = step.detailContent?.trimmedNonEmpty {
                Text(detail)
                    .font(DSTypography.monoMicro)
                    .foregroundStyle(theme.textMuted)
                    .lineLimit(3)
                    .padding(.leading, DSControlMetrics.iconSlot + DSSpacing.xs)
            }
        }
        .padding(.vertical, DSSpacing.xxs)
    }

    private var summaryTitle: String {
        if let first = allSteps.last {
            return "\(allSteps.count) · \(title(for: first))"
        }
        return "\(allSteps.count)"
    }

    private var summarySymbol: String {
        if allSteps.contains(where: { $0.status == .running }) {
            return AppSymbols.bolt
        }
        if allSteps.contains(where: { $0.status == .failed }) {
            return AppSymbols.statusError
        }
        if allSteps.contains(where: { $0.status == .warning }) {
            return AppSymbols.statusWarning
        }
        return AppSymbols.statusSuccess
    }

    private var summaryToneColor: Color {
        if allSteps.contains(where: { $0.status == .running }) {
            return theme.accentPrimary
        }
        if allSteps.contains(where: { $0.status == .failed }) {
            return theme.statusError
        }
        if allSteps.contains(where: { $0.status == .warning }) {
            return theme.statusWarning
        }
        return theme.statusSuccess
    }

    private func color(for status: ConversationStepExecutionStatus) -> Color {
        switch status {
        case .running:
            return theme.accentPrimary
        case .succeeded:
            return theme.statusSuccess
        case .warning:
            return theme.statusWarning
        case .failed:
            return theme.statusError
        }
    }

    private func symbol(for step: ConversationAgentStepItem) -> String {
        switch step.kind {
        case .thinking:
            return AppSymbols.sparkles
        case .tool(let toolKind):
            switch toolKind {
            case .readFile, .writeFile, .editFile:
                return AppSymbols.document
            case .searchCodebase, .queryContext:
                return AppSymbols.search
            case .runCommand:
                return CardSymbols.terminal
            case .delegateSubagent:
                return AppSymbols.cpu
            case .browserNavigate, .browserSnapshot, .browserAct, .browserScreenshot:
                return CardSymbols.globe
            }
        case .externalHook:
            return CardSymbols.wrench
        case .subagentSpawn:
            return AppSymbols.cpu
        case .cognitiveNode:
            return AppSymbols.bolt
        case .custom:
            return CardSymbols.sparkle
        }
    }

    private func title(for step: ConversationAgentStepItem) -> String {
        switch step.kind {
        case .tool(let toolKind):
            return AppStrings.Chat.toolActionTitle(toolKind, manager: languageManager)
        case .externalHook:
            return AppStrings.Chat.hookTitle(step.title, manager: languageManager)
        case .cognitiveNode(let module):
            return AppStrings.cognitiveNodeTitle(module, manager: languageManager)
        case .thinking, .subagentSpawn, .custom:
            return step.title
        }
    }

    private func formattedDuration(ms: Int) -> String {
        if ms >= 1_000 {
            let seconds = Double(ms) / 1_000.0
            return String(format: "%.1fs", seconds)
        }
        return "\(ms)ms"
    }
}

struct ChatGrillQuestionCardView: View {
    let payload: InteractiveGrillQuestionPayload
    let languageManager: LanguageManager
    let onSubmit: (_ selectedOptionID: String, _ customAnswer: String?) -> Void

    @Environment(\.theme) private var theme
    @State private var selectedOptionID: String?
    @State private var customAnswer: String = ""

    private var canSubmit: Bool {
        selectedOptionID != nil || customAnswer.trimmedNonEmpty != nil
    }

    var body: some View {
        DSSurfaceCard(padding: DSSpacing.md) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                HStack(spacing: DSSpacing.xs) {
                    Image(systemName: AppSymbols.sparkles)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.accentViolet)
                    Text(AppStrings.Chat.grillHeader(manager: languageManager))
                        .font(DSTypography.captionMedium)
                        .foregroundStyle(theme.accentViolet)
                }

                Text(payload.question)
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.textPrimary)

                VStack(alignment: .leading, spacing: DSSpacing.xs) {
                    ForEach(payload.options) { option in
                        optionRow(option)
                    }
                }

                DSTextField(
                    placeholder: AppStrings.PromptComposer.placeholder(manager: languageManager),
                    text: $customAnswer,
                    accessibilityID: AppAccessibilityIDs.Chat.grillCustomAnswerField,
                    onSubmit: submitSelection
                )

                HStack {
                    Spacer()
                    DSButton(
                        title: AppStrings.Chat.undoConfirm(manager: languageManager),
                        leadingSymbol: AppSymbols.send,
                        variant: .primary,
                        size: .compact,
                        isDisabled: !canSubmit,
                        accessibilityID: AppAccessibilityIDs.Chat.grillSubmitButton,
                        action: submitSelection
                    )
                }
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.grillCard)
        .onAppear {
            if selectedOptionID == nil {
                selectedOptionID = payload.selectedOptionID ?? payload.options.first(where: \.isRecommended)?.id
            }
        }
    }

    private func optionRow(_ option: InteractiveGrillOption) -> some View {
        let isSelected = selectedOptionID == option.id
        return Button {
            selectedOptionID = option.id
        } label: {
            HStack(alignment: .top, spacing: DSSpacing.sm) {
                Image(systemName: isSelected ? AppSymbols.statusSuccess : AppSymbols.infoOutline)
                    .font(DSTypography.body)
                    .foregroundStyle(isSelected ? theme.accentPrimary : theme.textMuted)
                VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                    HStack(spacing: DSSpacing.xs) {
                        Text(option.title)
                            .font(DSTypography.bodyMedium)
                            .foregroundStyle(theme.textPrimary)
                        if option.isRecommended {
                            DSBadge(
                                text: AppStrings.Chat.grillRecommended(manager: languageManager),
                                tone: .accent
                            )
                        }
                    }
                    if let description = option.description, !description.isEmpty {
                        Text(description)
                            .font(DSTypography.caption)
                            .foregroundStyle(theme.textSecondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(DSSpacing.sm)
            .background(isSelected ? theme.surfaceSelected : theme.surfaceInput)
            .clipShape(RoundedRectangle(cornerRadius: DSRadius.sm))
            .overlay(
                RoundedRectangle(cornerRadius: DSRadius.sm)
                    .stroke(isSelected ? theme.accentPrimary : theme.borderSubtle, lineWidth: DSStroke.subtle)
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .pointingHandCursor()
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.grillOption(option.id))
    }

    private func submitSelection() {
        guard canSubmit else { return }
        let optionID = selectedOptionID ?? payload.options.first?.id ?? "custom"
        onSubmit(optionID, customAnswer.trimmedNonEmpty)
    }
}

struct ChatLearnProposalCardView: View {
    let proposal: HarnessLearnProposal
    let languageManager: LanguageManager
    let onDismiss: () -> Void
    let onAccept: (HarnessLearnProposal) -> Void

    @Environment(\.theme) private var theme
    @State private var showMarkdownPreview = false

    var body: some View {
        DSSurfaceCard(padding: DSSpacing.md) {
            VStack(alignment: .leading, spacing: DSSpacing.sm) {
                HStack(spacing: DSSpacing.xs) {
                    Image(systemName: AppSymbols.sparkles)
                        .font(DSTypography.caption)
                        .foregroundStyle(theme.accentTeal)
                    Text(AppStrings.Chat.learnBannerTitle(
                        kind: proposal.kind,
                        slug: proposal.suggestedSlug,
                        manager: languageManager
                    ))
                    .font(DSTypography.cardTitle)
                    .foregroundStyle(theme.textPrimary)
                    Spacer()
                }

                Text(proposal.summary)
                    .font(DSTypography.body)
                    .foregroundStyle(theme.textSecondary)

                if showMarkdownPreview {
                    ScrollView {
                        Text(proposal.markdownContent)
                            .font(DSTypography.monoCaption)
                            .foregroundStyle(theme.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(maxHeight: 160)
                    .padding(DSSpacing.sm)
                    .background(theme.surfaceInput)
                    .clipShape(RoundedRectangle(cornerRadius: DSRadius.sm))
                    .overlay(
                        RoundedRectangle(cornerRadius: DSRadius.sm)
                            .stroke(theme.borderSubtle, lineWidth: DSStroke.subtle)
                    )
                }

                HStack(spacing: DSSpacing.sm) {
                    DSButton(
                        title: AppStrings.Chat.learnPreviewButton(manager: languageManager),
                        variant: .ghost,
                        size: .compact
                    ) {
                        withAnimation(DSAnimation.micro) {
                            showMarkdownPreview.toggle()
                        }
                    }

                    Spacer()

                    DSButton(
                        title: AppStrings.Chat.learnDismissButton(manager: languageManager),
                        variant: .ghost,
                        size: .compact,
                        accessibilityID: AppAccessibilityIDs.Chat.learnDismissButton,
                        action: onDismiss
                    )

                    DSButton(
                        title: AppStrings.Chat.learnSaveButton(manager: languageManager),
                        leadingSymbol: AppSymbols.checkmark,
                        variant: .primary,
                        size: .compact,
                        accessibilityID: AppAccessibilityIDs.Chat.learnSaveButton
                    ) {
                        onAccept(proposal)
                    }
                }
            }
        }
        .accessibilityIdentifier(AppAccessibilityIDs.Chat.learnCard)
    }
}
